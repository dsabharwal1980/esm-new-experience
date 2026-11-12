/** Coworker action: the price steps of quote lines (list price, promotions, discounts, manual adjustments) from the ESM pricing log. Read-only. */
public with sharing class EsmCw_ExplainPrice {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='Offer name on the quote, for example BT Net 1G.') public String offerName;
        @InvocableVariable(description='Optional quote group or location name to narrow the lines, for example Distribution centres.') public String groupOrSite;
    }
    public class Output {
        @InvocableVariable(description='Per matching line: where it applies, the monthly and one-time price steps, and the price per location.') public String steps;
    }
    @InvocableMethod(label='ESM Coworker: Explain Price' description='Explains how a quote line price is built, step by step, from the ESM pricing log.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                EsmCoworkerStore.status(r.Id, 'Reading the price steps…');
                Map<String, Object> res = EsmCartApi.getSummaryLines(r.Quote__c, '1', '50', i.offerName, null);
                List<String> blocks = new List<String>();
                // a line selected in the screen narrows the answer to it when no group or location is named
                Map<String, Object> sel = (Map<String, Object>) EsmCoworkerStore.context(r).get('selection');
                Set<String> selLines = new Set<String>(EsmCoworkerStore.strs(sel == null ? null : sel.get('lineIds')));
                Boolean useSel = false;
                if (String.isBlank(i.groupOrSite) && !selLines.isEmpty())
                    for (Object rowO : (List<Object>) res.get('rows')) for (Object vO : (List<Object>) ((Map<String, Object>) rowO).get('variants'))
                        if (selLines.contains(String.valueOf(((Map<String, Object>) vO).get('lineId')))) useSel = true;
                for (Object rowO : (List<Object>) res.get('rows')) {
                    Map<String, Object> row = (Map<String, Object>) rowO;
                    if (!String.valueOf(row.get('name')).containsIgnoreCase(i.offerName.trim())) continue;
                    for (Object vO : (List<Object>) row.get('variants')) {
                        Map<String, Object> v = (Map<String, Object>) vO;
                        String appliesTo = v.get('member') != null ? String.valueOf(v.get('member')) : (v.get('site') != null ? String.valueOf(v.get('site')) : 'quote');
                        if (String.isNotBlank(i.groupOrSite) && !appliesTo.containsIgnoreCase(i.groupOrSite.trim())) continue;
                        if (useSel && !selLines.contains(String.valueOf(v.get('lineId')))) continue;
                        Integer n = v.get('count') == null ? 1 : (Integer) v.get('count');
                        String b = row.get('name') + ' · ' + appliesTo + ' · ' + n + ' location' + (n == 1 ? '' : 's') + '\n'
                            + '  Monthly: ' + trail((List<Object>) v.get('recurringTrail')) + ' = ' + EsmCoworkerStore.money(v.get('recurringNet')) + ' per location\n'
                            + '  One-time: ' + trail((List<Object>) v.get('oneTimeTrail')) + ' = ' + EsmCoworkerStore.money(v.get('oneTimeNet')) + ' per location'
                            + (v.get('components') != null && (Integer) v.get('components') > 0
                                ? '\n  These steps are for the offer itself. With its ' + v.get('components') + ' items the price per location is ' + EsmCoworkerStore.money(v.get('bundleRecurring')) + ' a month and ' + EsmCoworkerStore.money(v.get('bundleOneTime')) + ' one-time (as the Summary tab shows)'
                                : '');
                        blocks.add(b);
                        if (blocks.size() >= 6) break;
                    }
                    if (blocks.size() >= 6) break;
                }
                if (blocks.isEmpty()) {
                    // say plainly where the offer is (or that it is not on the quote), from the quote lines
                    EsmCw_FindQuoteLines.Input q = new EsmCw_FindQuoteLines.Input();
                    q.requestId = i.requestId; q.offerName = i.offerName;
                    String whereText = EsmCw_FindQuoteLines.run(new List<EsmCw_FindQuoteLines.Input>{ q })[0].lines;
                    o.steps = 'No line with ' + i.offerName + (String.isBlank(i.groupOrSite) ? '' : ' at ' + i.groupOrSite) + ' on this quote, so there is no quote price to explain'
                        + ' (a price seen elsewhere may be the list price from the catalog). Where it is: ' + whereText;
                } else o.steps = String.join(blocks, '\n');
            } catch (Exception e) { o.steps = 'Could not read the price steps: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    public static String trail(List<Object> steps) {
        if (steps == null || steps.isEmpty()) return 'no steps recorded';
        List<String> parts = new List<String>();
        for (Object sO : steps) {
            Map<String, Object> s = (Map<String, Object>) sO;
            Decimal amt = s.get('amount') == null ? 0 : Decimal.valueOf(String.valueOf(s.get('amount')));
            String lbl = String.valueOf(s.get('label'));
            String how = s.get('how') == null ? '' : ' (' + s.get('how') + ')';
            parts.add(s.get('kind') == 'list' ? lbl + ' ' + EsmCoworkerStore.money(amt) : lbl + how + ' ' + (amt < 0 ? '' : '+') + EsmCoworkerStore.money(amt));
        }
        return String.join(parts, ' → ');
    }
}