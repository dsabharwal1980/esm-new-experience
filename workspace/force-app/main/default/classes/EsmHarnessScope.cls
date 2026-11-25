/**
 * Turns the words a person or a model uses for "which sites" into Quote Members and quote groups of one Enterprise Quote.
 * Understands: "all", "selected" (what is selected on screen), quote group names, city names, the org's access values (or "not checked"),
 * site names and postcodes, record ids, and exact expressions such as "group:<group> & city:<city>" (the form answers take).
 * Several terms separated by commas are added together; terms joined by "&" must all hold. Read with the user's own access.
 */
public with sharing class EsmHarnessScope {
    public class Scope {
        public List<String> memberIds = new List<String>();
        public List<String> groupIds = new List<String>();
        public List<String> matched = new List<String>();
        public List<String> unmatched = new List<String>();
        public String label = '';
        public Integer locations() {
            return memberIds.size() + (groupIds.isEmpty() ? 0 : [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds WITH USER_MODE]);
        }
        public Map<String, Object> toMap() {
            return new Map<String, Object>{ 'memberIds' => memberIds, 'groupIds' => groupIds, 'matched' => matched, 'unmatched' => unmatched, 'label' => label, 'locations' => locations() };
        }
    }

    /** The selection in words: up to three sites or groups by name, otherwise how many. */
    static String selectedLabel(List<String> sel) {
        if (sel.isEmpty() || sel.size() > 3) return sel.size() + ' selected';
        List<String> names = new List<String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__Title__c, Name FROM vlocity_cmt__QuoteMember__c WHERE Id IN :sel WITH USER_MODE]) names.add(String.isBlank(m.vlocity_cmt__Title__c) ? m.Name : m.vlocity_cmt__Title__c);
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Name FROM vlocity_cmt__QuoteGroup__c WHERE Id IN :sel WITH USER_MODE]) names.add(g.Name + ' group');
        return names.isEmpty() ? sel.size() + ' selected' : String.join(names, ', ');
    }

    public static Scope resolve(String quoteId, Object sites, Object selection) {
        Scope s = new Scope();
        List<String> words = sites == null ? new List<String>() : (sites instanceof List<Object> ? toStrings((List<Object>) sites) : EsmHarness.splitList(String.valueOf(sites)));
        List<String> sel = selection instanceof List<Object> ? toStrings((List<Object>) selection) : new List<String>();
        if (words.isEmpty() && !sel.isEmpty()) words.add('selected');
        Set<String> members = new Set<String>(), groups = new Set<String>();
        List<String> labels = new List<String>();
        for (String w : words) {
            String t = w.trim(), lw = t.toLowerCase();
            if (lw == 'all' || lw == 'all sites' || lw == 'every site') {
                for (vlocity_cmt__QuoteGroup__c g : [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE]) groups.add(g.Id);
                for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c = null WITH USER_MODE LIMIT 10000]) members.add(m.Id);
                s.matched.add(t); labels.add('all sites'); continue;
            }
            if (lw == 'selected' || lw == 'these' || lw == 'those' || lw == 'selection' || lw == 'these sites') {
                for (String id : sel) { if (id.startsWith(groupPrefix())) groups.add(id); else members.add(id); }
                s.matched.add(t); labels.add(selectedLabel(sel)); continue;
            }
            if (Pattern.matches('[a-zA-Z0-9]{15}|[a-zA-Z0-9]{18}', t)) {
                if (t.startsWith(groupPrefix())) groups.add(t); else members.add(t);
                s.matched.add(t); continue;
            }
            if (t.contains(':')) {   // exact expression, for example "group:<group> & city:<city>"
                List<String> ids = expression(quoteId, t);
                if (ids == null) { s.unmatched.add(t); continue; }
                Boolean wholeGroup = !t.contains('&') && lw.startsWith('group:');
                if (wholeGroup) {
                    List<vlocity_cmt__QuoteGroup__c> gs = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :t.substringAfter(':').trim() WITH USER_MODE LIMIT 1];
                    if (!gs.isEmpty()) groups.add(gs[0].Id);
                } else members.addAll(ids);
                s.matched.add(t); labels.add(describe(t)); continue;
            }
            List<vlocity_cmt__QuoteGroup__c> gs = [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :t WITH USER_MODE LIMIT 1];
            if (!gs.isEmpty()) { groups.add(gs[0].Id); s.matched.add(t); labels.add(gs[0].Name + ' (group)'); continue; }
            String acc = access(lw);
            if (acc != null) {
                for (vlocity_cmt__QuoteMember__c m : membersWhere(quoteId, 'access', acc)) members.add(m.Id);
                s.matched.add(t); labels.add(acc + ' sites'); continue;
            }
            String likeW = '%' + t + '%';
            List<vlocity_cmt__QuoteMember__c> ms = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId
                                                    AND (vlocity_cmt__City__c = :t OR vlocity_cmt__PostalCode__c = :t OR vlocity_cmt__Title__c LIKE :likeW OR Name LIKE :likeW)
                                                    WITH USER_MODE LIMIT 10000];
            if (ms.isEmpty()) { s.unmatched.add(t); continue; }
            for (vlocity_cmt__QuoteMember__c m : ms) members.add(m.Id);
            s.matched.add(t); labels.add(t);
        }
        s.memberIds = new List<String>(members);
        s.groupIds = new List<String>(groups);
        s.label = String.join(labels, ', ');
        return s;
    }

    /** "group:<group> & city:<city> & access:<value>" -> member ids where every part holds; null when a part is not understood. */
    public static List<String> expression(String quoteId, String expr) {
        Set<String> result = null;
        for (String part : expr.split('&')) {
            String key = part.substringBefore(':').trim().toLowerCase(), val = part.substringAfter(':').trim();
            if (String.isBlank(val) || !new Set<String>{ 'group', 'city', 'access', 'postcode' }.contains(key)) return null;
            Set<String> ids = new Set<String>();
            for (vlocity_cmt__QuoteMember__c m : membersWhere(quoteId, key, key == 'access' ? (access(val.toLowerCase()) == null ? val : access(val.toLowerCase())) : val)) ids.add(m.Id);
            if (result == null) result = ids; else result.retainAll(ids);
        }
        return result == null ? null : new List<String>(result);
    }

    static List<vlocity_cmt__QuoteMember__c> membersWhere(String quoteId, String key, String val) {
        if (key == 'group') return [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__r.Name = :val WITH USER_MODE LIMIT 10000];
        if (key == 'city') return [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__City__c = :val WITH USER_MODE LIMIT 10000];
        if (key == 'postcode') return [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__PostalCode__c = :val WITH USER_MODE LIMIT 10000];
        if (val == 'Not checked') return [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__BroadbandConnectionType__c = null WITH USER_MODE LIMIT 10000];
        return [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__BroadbandConnectionType__c = :val WITH USER_MODE LIMIT 10000];
    }

    /** A word for access technology -> the value of ESM's access picklist in this org ("fibre" -> "Fiber"), or null. */
    public static String access(String lw) { return EsmHarnessSettings.accessValue(lw); }

    /** "group:<group> & city:<city>" -> "<group> in <city>" */
    public static String describe(String expr) {
        String grp = null, city = null, acc = null, pc = null;
        for (String part : expr.split('&')) {
            String key = part.substringBefore(':').trim().toLowerCase(), val = part.substringAfter(':').trim();
            if (key == 'group') grp = val; else if (key == 'city') city = val; else if (key == 'access') acc = val; else if (key == 'postcode') pc = val;
        }
        String out = grp != null ? grp : 'Sites';
        if (acc != null) out = (grp != null ? grp + ' on ' : '') + acc + (grp == null ? ' sites' : '');
        if (city != null) out += ' in ' + city;
        if (pc != null) out += ' at ' + pc;
        return out;
    }

    /** Groups and cities on the quote, for building questions. */
    public static List<String> groupNames(String quoteId) { List<String> out = new List<String>(); for (vlocity_cmt__QuoteGroup__c g : [SELECT Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE ORDER BY Name]) out.add(g.Name); return out; }
    public static List<String> cities(String quoteId) { List<String> out = new List<String>(); for (AggregateResult ar : [SELECT vlocity_cmt__City__c c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__City__c != null WITH USER_MODE GROUP BY vlocity_cmt__City__c LIMIT 200]) out.add((String) ar.get('c')); return out; }
    public static Integer count(String quoteId, String expr) { List<String> ids = expression(quoteId, expr); return ids == null ? 0 : ids.size(); }

    static String gp;
    static String groupPrefix() { if (gp == null) gp = vlocity_cmt__QuoteGroup__c.SObjectType.getDescribe().getKeyPrefix(); return gp; }
    static List<String> toStrings(List<Object> l) { List<String> out = new List<String>(); for (Object o : l) if (o != null) out.add(String.valueOf(o)); return out; }
}
