/** Coworker action: eligibility of offers for the locations found or selected, from ESM eligibility rules. Read-only. */
public with sharing class EsmCw_CheckEligibility {
    @TestVisible static List<Object> catalogOverride;
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Offer names, comma separated, exactly as returned by Find Products. Empty to check every offer on the price list.') public String productNames;
    }
    public class Output {
        @InvocableVariable(description='Per offer: eligible and not eligible counts with reasons.') public String eligibility;
        @InvocableVariable(description='True when at least one location is eligible for every offer.') public Boolean anyEligible;
    }
    @InvocableMethod(label='ESM Coworker: Check Eligibility' description='Checks which of the locations found or selected can take the offers.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            o.anyEligible = false;
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                EsmCoworkerStore.status(r.Id, 'Checking eligibility…');
                Map<String, Object> ctx = EsmCoworkerStore.context(r);
                Map<String, List<String>> sc = EsmCoworkerStore.scope(ctx);
                // locations without an access check are checked first (the org's site check), so the answer reflects their real access
                String preChecked = checkUnchecked(r.Id, r.Quote__c, sc);
                Map<String, Object> el = EsmCartApi.getEligibility(r.Quote__c, String.join(sc.get('groupIds'), ','), String.join(sc.get('memberIds'), ','), null, null, null);
                Integer total = (Integer) el.get('total');
                Map<String, Object> byCode = (Map<String, Object>) el.get('products');
                List<String> lines = new List<String>();
                Boolean all = true;
                Map<String, Object> checked = new Map<String, Object>();
                List<Object> catalog = catalogOverride != null ? catalogOverride : (List<Object>) EsmCartApi.getCatalog(r.Quote__c, null).get('products');
                Integer selN = sc.get('memberIds').size() + sc.get('groupIds').size();
                String who = selN == 0 ? 'all ' + total + ' locations on the quote (nothing selected or found)'
                    : (EsmCoworkerStore.usesSelection(ctx) ? 'the ' + total + ' selected location' + (total == 1 ? '' : 's')
                    : 'the ' + total + ' location' + (total == 1 ? '' : 's') + ' found' + (ctx.get('foundLabel') == null ? '' : ' (' + String.valueOf(ctx.get('foundLabel')).substringAfter('(').substringBeforeLast(')') + ')'));
                if (String.isBlank(i.productNames)) {
                    // no offer named: every offer on the price list, grouped
                    Map<String, List<String>> allByFamily = new Map<String, List<String>>();
                    List<String> some = new List<String>(), none = new List<String>();
                    Integer allCount = 0;
                    for (Object x : catalog) {
                        Map<String, Object> p = (Map<String, Object>) x;
                        Map<String, Object> e = (Map<String, Object>) byCode.get(String.valueOf(p.get('code')));
                        Integer bad = e == null ? 0 : (Integer) e.get('ineligible');
                        if (bad == 0) {
                            String fam = p.get('family') == null || p.get('family') == 'None' ? 'Other' : String.valueOf(p.get('family'));
                            if (!allByFamily.containsKey(fam)) allByFamily.put(fam, new List<String>());
                            allByFamily.get(fam).add(String.valueOf(p.get('name')));
                            allCount++;
                        } else {
                            List<String> why = new List<String>();
                            for (Object y : (List<Object>) e.get('reasons')) { Map<String, Object> rr = (Map<String, Object>) y; why.add(unchecked(rr) ? 'their access has not been checked yet (run the access check; they may be eligible after it)' : String.valueOf(rr.get('message') == null ? 'do not meet ' + rr.get('field') : rr.get('message'))); }
                            (bad >= total ? none : some).add(p.get('name') + (bad >= total ? '' : ' (' + bad + ' of ' + total + ' cannot)') + ': ' + String.join(why, '; '));
                        }
                    }
                    List<String> fams = new List<String>();
                    for (String f : allByFamily.keySet()) fams.add(f + ': ' + String.join(allByFamily.get(f), ', '));
                    if (preChecked != null) lines.add(preChecked);
                    lines.add('Checked ' + who + ' against all ' + catalog.size() + ' offers on the price list.');
                    lines.add('All of them can take ' + allCount + ' offers. ' + String.join(fams, '. ') + '.');
                    if (!some.isEmpty()) lines.add('Some cannot take: ' + String.join(some, ' | ') + '.');
                    if (!none.isEmpty()) lines.add('None can take: ' + String.join(none, ' | ') + '.');
                    o.eligibility = String.join(lines, '\n');
                    o.anyEligible = allCount > 0;
                    outs.add(o);
                    continue;
                }
                if (preChecked != null) lines.add(preChecked);
                lines.add('Checked ' + who + '.');
                for (String name : EsmCoworkerStore.strs(i.productNames)) {
                    Map<String, Object> p = EsmCw_FindProducts.byName(catalog, name);
                    if (p == null) { lines.add(name + ': not on this quote\'s price list.'); all = false; continue; }
                    Map<String, Object> e = (Map<String, Object>) byCode.get(String.valueOf(p.get('code')));
                    Integer bad = e == null ? 0 : (Integer) e.get('ineligible');
                    String line = p.get('name') + ': ' + (total - bad) + ' of ' + total + ' eligible' + (byCode.containsKey(String.valueOf(p.get('code'))) ? '' : ' (ESM has no eligibility rule for this offer, so every location is eligible)');
                    if (bad > 0) {
                        List<String> why = new List<String>();
                        for (Object x : (List<Object>) e.get('reasons')) { Map<String, Object> rr = (Map<String, Object>) x; why.add(rr.get('count') + (unchecked(rr) ? ' because their access has not been checked yet (run the access check; they may be eligible after it)' : ' because ' + (rr.get('message') == null ? 'they do not meet ' + rr.get('field') : rr.get('message')) + ' (found ' + JSON.serialize(rr.get('found')) + ')')); }
                        line += '; ' + bad + ' not eligible: ' + String.join(why, '; ');
                    }
                    lines.add(line + '.');
                    if (total - bad <= 0) all = false;
                    checked.put(String.valueOf(p.get('id')), new Map<String, Object>{ 'eligible' => total - bad, 'ineligible' => bad, 'total' => total });
                }
                o.eligibility = String.join(lines, '\n');
                o.anyEligible = all && total > 0;
                EsmCoworkerStore.mergeContext(r, new Map<String, Object>{ 'eligibilityChecked' => checked });
            } catch (Exception e) { o.eligibility = 'Could not check eligibility: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    /** A rule failed only because the location has no value yet (no access check), not because of what it has. */
    @TestVisible static Boolean unchecked(Map<String, Object> rr) {
        // ESM counts locations without a value under an empty label: {"": 4}
        if (!(rr.get('found') instanceof Map<String, Object>)) return rr.get('found') == null;
        Map<String, Object> f = (Map<String, Object>) rr.get('found');
        for (String k : f.keySet()) if (String.isNotBlank(k)) return false;
        return true;
    }


    /** Runs the org's site check on the in-scope locations that have no access value yet (up to 200); returns a sentence, or null when there were none. */
    @TestVisible static String checkUnchecked(Id requestId, String quoteId, Map<String, List<String>> sc) {
        List<String> gIds = sc.get('groupIds'), mIds = sc.get('memberIds');
        List<vlocity_cmt__QuoteMember__c> ms;
        if (gIds.isEmpty() && mIds.isEmpty())
            ms = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c = 'Location' AND vlocity_cmt__BroadbandConnectionType__c = null LIMIT 200];
        else
            ms = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c = 'Location' AND vlocity_cmt__BroadbandConnectionType__c = null
                  AND (Id IN :mIds OR vlocity_cmt__QuoteGroupId__c IN :gIds) LIMIT 200];
        if (ms.isEmpty()) return null;
        List<String> ids = new List<String>(); for (vlocity_cmt__QuoteMember__c m : ms) ids.add(m.Id);
        EsmCoworkerStore.status(requestId, 'Checking access for ' + ids.size() + ' locations…');
        String res = EsmCoworkerPlanJob.siteCheck(quoteId, ids);
        return res == 'checked'
            ? 'First ran the access check for ' + ids.size() + ' location' + (ids.size() == 1 ? '' : 's') + ' that had not been checked; the result below uses their access.'
            : ids.size() + ' location' + (ids.size() == 1 ? ' has' : 's have') + ' not had their access check yet and it could not be run (' + res + '); they may become eligible after it.';
    }
}