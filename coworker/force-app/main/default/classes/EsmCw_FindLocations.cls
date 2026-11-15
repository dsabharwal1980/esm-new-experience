/** Coworker action: finds quote locations by words, a pasted list, city, access type or quote group. Read-only; remembers the result for the next steps. */
public with sharing class EsmCw_FindLocations {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Words to search in location name, street, city, postcode or group, for example "Leeds".') public String searchText;
        @InvocableVariable(description='A pasted list of exact location names, postcodes or street addresses, one per line or comma separated.') public String pastedList;
        @InvocableVariable(description='City, for example Leeds.') public String city;
        @InvocableVariable(description='Access type, for example Fiber or Copper, or "not checked" for locations that have not had an access check yet.') public String connectionType;
        @InvocableVariable(description='Quote group name, for example Retail stores, or "none" for locations not in a group.') public String groupName;
    }
    public class Output {
        @InvocableVariable(description='What was found: counts per group and access type, and list entries not found.') public String summary;
        @InvocableVariable(description='Number of locations found.') public Integer count;
    }

    @InvocableMethod(label='ESM Coworker: Find Locations' description='Finds locations on the quote and remembers them for the next steps.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) outs.add(find(i));
        return outs;
    }

    static Output find(Input i) {
        Output o = new Output();
        try {
            ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
            EsmCoworkerStore.status(r.Id, 'Finding locations…');
            String quoteId = r.Quote__c;
            Map<String, Object> f = new Map<String, Object>();
            List<String> pasted = EsmCoworkerStore.strs(i.pastedList);
            if (!pasted.isEmpty()) f.put('list', pasted);
            if (String.isNotBlank(i.city)) f.put('cities', new List<String>{ i.city.trim() });
            if (String.isNotBlank(i.connectionType)) {
                String ct = i.connectionType.trim();
                // locations without an access check have no access type: the location filter calls them "notchecked"
                if (Pattern.matches('(?i).*(not ?checked|unchecked|no access check|none|unknown|without).*', ct)) ct = 'notchecked';
                f.put('connectionTypes', new List<String>{ ct });
            }
            if (String.isNotBlank(i.groupName)) {
                String gid = groupId(quoteId, i.groupName);
                if (gid == null) { o.summary = 'There is no quote group called "' + i.groupName + '" on this quote.'; o.count = 0; return o; }
                f.put('groupIds', new List<String>{ gid });
            }
            Map<String, Object> res = EsmCartApi.getMemberListIds(quoteId, i.searchText, JSON.serialize(f));
            List<String> ids = EsmCoworkerStore.strs(res.get('ids'));
            // entries not matched exactly: try the start of the location name and the postcode without spaces
            List<String> ambiguous = new List<String>();
            if (!pasted.isEmpty()) {
                List<String> left = EsmCoworkerStore.strs(res.get('unmatched'));
                if (!left.isEmpty()) {
                    Map<String, Object> loose = looseMatch(quoteId, left);
                    Set<String> idSet = new Set<String>(ids);
                    for (String id : (List<String>) loose.get('ids')) if (idSet.add(id)) ids.add(id);
                    res.put('unmatched', loose.get('unmatched'));
                    ambiguous = (List<String>) loose.get('ambiguous');
                    regroup(ids, res);
                }
            }
            o.count = ids.size();
            List<String> parts = new List<String>();
            for (Object g : (List<Object>) res.get('inGroups')) { Map<String, Object> gm = (Map<String, Object>) g; parts.add(gm.get('count') + ' in ' + gm.get('name')); }
            Integer ungrouped = (Integer) res.get('ungrouped');
            if (ungrouped != null && ungrouped > 0) parts.add(ungrouped + ' not in a group');
            String access = accessBreakdown(ids);
            String label = describe(i) ;
            o.summary = 'Found ' + ids.size() + ' location' + (ids.size() == 1 ? '' : 's') + (label == '' ? '' : ' (' + label + ')')
                + (parts.isEmpty() ? '' : ': ' + String.join(parts, ', ')) + '.'
                + (access == '' ? '' : ' Access: ' + access + '.');
            List<String> unmatched = EsmCoworkerStore.strs(res.get('unmatched'));
            if (!unmatched.isEmpty()) o.summary += ' Not found on the quote (' + unmatched.size() + '): ' + String.join(unmatched.size() > 10 ? sub(unmatched, 10) : unmatched, '; ') + (unmatched.size() > 10 ? '; …' : '') + '.';
            if (!ambiguous.isEmpty()) o.summary += ' Unclear, several locations match (' + ambiguous.size() + '): ' + String.join(ambiguous.size() > 10 ? sub(ambiguous, 10) : ambiguous, '; ') + (ambiguous.size() > 10 ? '; …' : '') + '.';
            if (ids.size() >= 10000) o.summary += ' Only the first 10,000 are used.';
            EsmCoworkerStore.mergeContext(r, new Map<String, Object>{ 'foundNow' => true, 'foundIds' => ids, 'foundLabel' => ids.size() + ' locations' + (label == '' ? '' : ' (' + label + ')'),
                'foundUngroupedIds' => res.get('ungroupedIds'), 'foundUnmatched' => unmatched });
        } catch (Exception e) {
            o.summary = 'Could not search the locations: ' + e.getMessage();
            o.count = 0;
        }
        return o;
    }

    static String describe(Input i) {
        List<String> d = new List<String>();
        if (String.isNotBlank(i.searchText)) d.add('"' + i.searchText + '"');
        if (String.isNotBlank(i.city)) d.add(i.city);
        if (String.isNotBlank(i.connectionType)) d.add(Pattern.matches('(?i).*(not ?checked|unchecked|no access check|none|unknown|without).*', i.connectionType) ? 'no access check yet' : i.connectionType);
        if (String.isNotBlank(i.groupName)) d.add(i.groupName);
        if (String.isNotBlank(i.pastedList)) d.add('pasted list');
        return String.join(d, ', ');
    }

    /** Exact group name first; then a unique group whose name contains the words (singular or plural, "DCs" for distribution centres). */
    @TestVisible static String groupId(String quoteId, String name) {
        String want = name.trim().toLowerCase();
        if (want == 'none' || want == 'no group' || want == 'not in a group') return 'none';
        List<vlocity_cmt__QuoteGroup__c> gs = [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId LIMIT 500];
        for (vlocity_cmt__QuoteGroup__c g : gs) if (g.Name.equalsIgnoreCase(want)) return g.Id;
        if (want == 'dc' || want == 'dcs') want = 'distribution centre';
        String stem = want.removeEnd('s').removeEnd('re').removeEnd('er');
        List<String> hits = new List<String>();
        for (vlocity_cmt__QuoteGroup__c g : gs) if (g.Name.toLowerCase().contains(stem) || stem.contains(g.Name.toLowerCase().removeEnd('s'))) hits.add(g.Id);
        return hits.size() == 1 ? hits[0] : null;
    }

    static String accessBreakdown(List<String> ids) {
        if (ids.isEmpty()) return '';
        List<String> parts = new List<String>();
        Integer notChecked = 0;
        for (AggregateResult ar : [SELECT vlocity_cmt__BroadbandConnectionType__c t, vlocity_cmt__AddressValidationResult__c v, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids GROUP BY vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__AddressValidationResult__c]) {
            if (ar.get('t') == null || ar.get('v') != 'Valid') notChecked += (Integer) ar.get('n');
            else parts.add(ar.get('n') + ' ' + ar.get('t'));
        }
        if (notChecked > 0) parts.add(notChecked + ' not checked yet');
        return String.join(parts, ', ');
    }


    /** For list entries that did not match exactly: unique name-start match, or postcode ignoring spaces and case. */
    public static Map<String, Object> looseMatch(String quoteId, List<String> entries) {
        List<String> ids = new List<String>(), unmatched = new List<String>(), ambiguous = new List<String>();
        for (Integer start = 0; start < entries.size(); start += 200) {
            List<String> chunk = new List<String>(), patterns = new List<String>(), codes = new List<String>();
            for (Integer k = start; k < Math.min(entries.size(), start + 200); k++) {
                String e = entries[k].trim();
                chunk.add(e); patterns.add(e + '%');
                String pc = e.toUpperCase().deleteWhitespace();
                if (pc.length() >= 5 && pc.length() <= 8) { codes.add(pc); codes.add(pc.left(pc.length() - 3) + ' ' + pc.right(3)); }
            }
            List<vlocity_cmt__QuoteMember__c> cands = [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__PostalCode__c FROM vlocity_cmt__QuoteMember__c
                WHERE vlocity_cmt__QuoteId__c = :quoteId AND (Name LIKE :patterns OR vlocity_cmt__Title__c LIKE :patterns OR vlocity_cmt__PostalCode__c IN :codes) LIMIT 5000];
            for (String e : chunk) {
                String el = e.toLowerCase(), pc = e.toUpperCase().deleteWhitespace();
                List<Id> hit = new List<Id>();
                for (vlocity_cmt__QuoteMember__c m : cands) {
                    String nm = EsmCartApi.siteName(m);
                    Boolean byName = nm != null && nm.toLowerCase().startsWith(el) && (nm.length() == e.length() || !nm.substring(e.length(), e.length() + 1).isAlphanumeric());
                    Boolean byCode = m.vlocity_cmt__PostalCode__c != null && m.vlocity_cmt__PostalCode__c.toUpperCase().deleteWhitespace() == pc;
                    if (byName || byCode) hit.add(m.Id);
                }
                if (hit.size() == 1) ids.add(hit[0]);
                else if (hit.isEmpty()) unmatched.add(e);
                else ambiguous.add(e + ' (' + hit.size() + ' matches)');
            }
        }
        return new Map<String, Object>{ 'ids' => ids, 'unmatched' => unmatched, 'ambiguous' => ambiguous };
    }

    /** Recounts groups and ungrouped after loose matches were added. */
    static void regroup(List<String> ids, Map<String, Object> res) {
        Map<String, Integer> inGroups = new Map<String, Integer>();
        List<String> ungroupedIds = new List<String>();
        for (Integer start = 0; start < ids.size(); start += 2000) {
            List<String> chunk = new List<String>();
            for (Integer k = start; k < Math.min(ids.size(), start + 2000); k++) chunk.add(ids[k]);
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE Id IN :chunk]) {
                String g = m.vlocity_cmt__QuoteGroupId__r.Name;
                if (g == null) ungroupedIds.add(m.Id); else inGroups.put(g, (inGroups.containsKey(g) ? inGroups.get(g) : 0) + 1);
            }
        }
        List<Object> groups = new List<Object>();
        for (String g : inGroups.keySet()) groups.add(new Map<String, Object>{ 'name' => g, 'count' => inGroups.get(g) });
        res.put('inGroups', groups); res.put('ungrouped', ungroupedIds.size()); res.put('ungroupedIds', ungroupedIds);
    }

    static List<String> sub(List<String> l, Integer n) { List<String> o = new List<String>(); for (Integer k = 0; k < n && k < l.size(); k++) o.add(l[k]); return o; }
}