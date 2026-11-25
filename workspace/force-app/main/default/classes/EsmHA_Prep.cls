/**
 * Harness adapter: the checks behind prepared work (ESM_Harness_Prep__mdt). Each returns suggestions, a change's inputs and why,
 * for one quote; nothing is changed here.
 *   sitesWithoutOffer  quote groups (or sites outside a group) with no offer while the rest of the quote has one: the offer used most
 *   unpricedLines      lines ESM has not priced yet
 */
public with sharing class EsmHA_Prep implements EsmHarness.Adapter {
    /** prepared work stays small and quick; anything bigger is left to the seller (it still shows as a quote check) */
    @TestVisible static Integer MAX_SITES = 50;
    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'sitesWithoutOffer') return sitesWithoutOffer(quoteId);
        if (op == 'unpricedLines') return unpricedLines(quoteId);
        throw new EsmHarness.HarnessException('EsmHA_Prep has no operation ' + op);
    }

    Map<String, Object> sitesWithoutOffer(String quoteId) {
        List<Object> out = new List<Object>();
        // the offer the quote uses most
        String offer = null; Integer best = 0;
        for (AggregateResult ar : [SELECT Product2.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY Product2.Name]) {
            Integer c = (Integer) ar.get('c');
            if (c > best) { best = c; offer = (String) ar.get('n'); }
        }
        if (offer == null) return new Map<String, Object>{ 'suggestions' => out };
        Set<Id> withLines = new Set<Id>(), groupsWithLines = new Set<Id>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 5000]) {
            if (l.vlocity_cmt__QuoteMemberId__c != null) withLines.add(l.vlocity_cmt__QuoteMemberId__c);
            if (l.vlocity_cmt__QuoteGroupId__c != null) groupsWithLines.add(l.vlocity_cmt__QuoteGroupId__c);
        }
        Map<Id, List<Id>> emptyByGroup = new Map<Id, List<Id>>(); Map<Id, Integer> sizeOf = new Map<Id, Integer>(); Map<Id, String> nameOf = new Map<Id, String>();
        List<String> loose = new List<String>(); Map<String, String> siteName = new Map<String, String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 5000]) {
            Id g = m.vlocity_cmt__QuoteGroupId__c;
            siteName.put(m.Id, String.isBlank(m.vlocity_cmt__Title__c) ? m.Name : m.vlocity_cmt__Title__c);
            if (g != null) { sizeOf.put(g, (sizeOf.containsKey(g) ? sizeOf.get(g) : 0) + 1); nameOf.put(g, m.vlocity_cmt__QuoteGroupId__r.Name); }
            if (withLines.contains(m.Id) || (g != null && groupsWithLines.contains(g))) continue;
            if (g == null) loose.add(m.Id);
            else { if (!emptyByGroup.containsKey(g)) emptyByGroup.put(g, new List<Id>()); emptyByGroup.get(g).add(m.Id); }
        }
        // a whole group with no offer: the offer for the group; part of a group or sites outside one: those sites
        for (Id g : emptyByGroup.keySet()) {
            Integer n = emptyByGroup.get(g).size();
            if (n > MAX_SITES) continue;
            if (n == sizeOf.get(g)) out.add(new Map<String, Object>{ 'inputs' => new Map<String, Object>{ 'offer' => offer, 'sites' => 'group:' + nameOf.get(g) },
                'why' => 'The quote group ' + nameOf.get(g) + ' (' + n + ' site' + (n == 1 ? '' : 's') + ') has no offer yet; the rest of the quote has ' + offer + '.' });
            else loose.addAll((List<String>) JSON.deserialize(JSON.serialize(emptyByGroup.get(g)), List<String>.class));
        }
        if (!loose.isEmpty() && loose.size() <= MAX_SITES) out.add(new Map<String, Object>{ 'inputs' => new Map<String, Object>{ 'offer' => offer, 'sites' => 'selected' }, 'selection' => loose,
            'why' => namesOf(loose, siteName) + (loose.size() == 1 ? ' has' : ' have') + ' no offer yet; the rest of the quote has ' + offer + '.' });
        return new Map<String, Object>{ 'suggestions' => out };
    }
    /** Up to two sites by name, then how many more: "Store 12 and Store 14", "3 sites (Store 12, Store 14 and 1 more)". */
    static String namesOf(List<String> ids, Map<String, String> names) {
        List<String> shown = new List<String>();
        for (String id : ids) { if (shown.size() == 2) break; shown.add(names.containsKey(id) ? names.get(id) : 'a site'); }
        Integer more = ids.size() - shown.size();
        String joined = more > 0 ? String.join(shown, ', ') + ' and ' + more + ' more' : String.join(shown, ' and ');
        return ids.size() == 1 ? 'The site ' + joined : ids.size() + ' sites (' + joined + ')';
    }

    Map<String, Object> unpricedLines(String quoteId) {
        Integer n = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__EffectiveRecurringTotal__c = null AND vlocity_cmt__EffectiveOneTimeTotal__c = null WITH USER_MODE];
        if (n == 0) return new Map<String, Object>{ 'suggestions' => new List<Object>() };
        return new Map<String, Object>{ 'suggestions' => new List<Object>{ new Map<String, Object>{ 'inputs' => new Map<String, Object>(), 'why' => n + ' line' + (n == 1 ? ' has' : 's have') + ' no price yet.' } } };
    }
}
