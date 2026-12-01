/**
 * Harness adapter: copy a configuration (Ankit's "apply the configuration of Leeds Briggate to York and Hull"). Reads the offer and its
 * settings where they already are (a site's own line, the line of its quote group, or a group named), so they can be prepared on other
 * sites through Add an offer to sites: ESM checks, builds and prices it in a working cart, and applies it on Apply (Undo removes it).
 *   source (ground)  the source site or group, the offer there and its settings, said as "Setting = value; ..."
 */
public with sharing class EsmHA_Copy implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'source') return source(quoteId, str(input.get('from')), str(input.get('offer')));
        throw new EsmHarness.HarnessException('EsmHA_Copy has no operation ' + op);
    }

    Map<String, Object> source(String quoteId, String fromWords, String offerWords) {
        if (fromWords == null) return question('from', 'Which site (or quote group) has the configuration to copy?', new List<Object>());
        String w = fromWords.trim().toLowerCase().removeStart('the ').removeEnd(' site').removeEnd(' sites').trim();
        // a site by its name, street or title; else a quote group by name
        List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c
                                             WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 5000]) {
            String t = (m.vlocity_cmt__Title__c == null ? '' : m.vlocity_cmt__Title__c).toLowerCase(), n = m.Name.toLowerCase();
            if (t == w || n == w) { ms = new List<vlocity_cmt__QuoteMember__c>{ m }; break; }
            if (t.contains(w) || n.contains(w)) ms.add(m);
        }
        Id memberId = null, groupId = null; String label;
        if (ms.size() == 1) { memberId = ms[0].Id; groupId = ms[0].vlocity_cmt__QuoteGroupId__c; label = ms[0].vlocity_cmt__Title__c == null ? ms[0].Name : ms[0].vlocity_cmt__Title__c; }
        else if (ms.size() > 1) {
            List<Object> opts = new List<Object>();
            for (Integer i = 0; i < Math.min(ms.size(), 6); i++) { String l = ms[i].vlocity_cmt__Title__c == null ? ms[i].Name : ms[i].vlocity_cmt__Title__c; opts.add(new Map<String, Object>{ 'label' => l, 'value' => l }); }
            return question('from', 'Which site do you mean by "' + fromWords + '"?', opts);
        } else {
            for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 200])
                if (g.Name.toLowerCase() == w || g.Name.toLowerCase().contains(w) || w.contains(g.Name.toLowerCase())) { groupId = g.Id; label = g.Name + ' (group)'; break; }
            if (groupId == null) return question('from', 'No site or quote group on this quote is called "' + fromWords + '". Which one has the configuration to copy?', new List<Object>());
        }
        // the offers there: on the site's own line first, else on its group's line
        List<QuoteLineItem> roots = new List<QuoteLineItem>();
        if (memberId != null) roots = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, PricebookEntryId, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem
                                       WHERE QuoteId = :quoteId AND vlocity_cmt__QuoteMemberId__c = :memberId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 20];
        if (roots.isEmpty() && groupId != null) roots = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, PricebookEntryId, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem
                                       WHERE QuoteId = :quoteId AND vlocity_cmt__QuoteGroupId__c = :groupId AND vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 20];
        if (roots.isEmpty()) return question('from', label + ' has no offer to copy. Which site has the configuration?', new List<Object>());
        QuoteLineItem pick = null;
        if (offerWords != null) for (QuoteLineItem r : roots) if (r.Product2.Name.equalsIgnoreCase(offerWords) || r.Product2.Name.toLowerCase().contains(offerWords.toLowerCase())) { pick = r; break; }
        if (pick == null && roots.size() == 1) pick = roots[0];
        if (pick == null) {
            List<Object> opts = new List<Object>();
            for (QuoteLineItem r : roots) opts.add(new Map<String, Object>{ 'label' => r.Product2.Name, 'value' => r.Product2.Name });
            return question('offer', label + ' has ' + roots.size() + ' offers. Which one should be copied?', opts);
        }
        // its settings as the seller sees them: "Label = value", the offer's own settings
        Map<String, Object> vals = new Map<String, Object>();
        if (String.isNotBlank(pick.vlocity_cmt__AttributeSelectedValues__c)) try { vals = (Map<String, Object>) JSON.deserializeUntyped(pick.vlocity_cmt__AttributeSelectedValues__c); } catch (Exception e) { }
        List<String> parts = new List<String>();
        for (EsmCwSettings.Setting st : E.settingsOf(pick.Product2Id)) {
            Object v = vals.get(st.code);
            if (v == null || String.isBlank(String.valueOf(v)) || st.values == null || st.values.isEmpty() || st.label.equalsIgnoreCase('Tangible')) continue;
            parts.add(st.label + ' = ' + String.valueOf(v));
        }
        Map<String, Object> offer = new Map<String, Object>{ 'id' => pick.Product2Id, 'name' => pick.Product2.Name, 'code' => pick.Product2.ProductCode, 'pricebookEntryId' => pick.PricebookEntryId };
        return new Map<String, Object>{ 'offer' => offer, 'settings' => String.join(parts, '; '), 'from' => label,
            'summary' => pick.Product2.Name + (parts.isEmpty() ? '' : ' · ' + String.join(parts, ', ').replace(' = ', ' ')) + ', as on ' + label };
    }

    static Map<String, Object> question(String input, String prompt, List<Object> options) {
        return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => input, 'prompt' => prompt, 'options' => options } } };
    }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o).trim(); }
}
