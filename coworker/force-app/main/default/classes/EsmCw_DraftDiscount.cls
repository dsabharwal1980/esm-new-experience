/**
 * Coworker action: drafts a quote discount as a proposal. Works out the effect with the ESM preview (from list prices), matches a
 * discount template when one gives the same value (pre-approved), otherwise drafts a custom discount that goes to the deal desk.
 * Nothing is created until the user applies it.
 */
public with sharing class EsmCw_DraftDiscount {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='The discount size as a number, for example 8 for 8% or 20 for 20.00 off.') public Decimal value;
        @InvocableVariable(description='percent or amount. Default percent.') public String method;
        @InvocableVariable(description='recurring (monthly) or oneTime. Default recurring.') public String charge;
        @InvocableVariable(description='Offer names it applies to, comma separated, or words like broadband. Empty for all lines.') public String productNames;
        @InvocableVariable(description='Why the customer should get it, in the user\'s words, for the approver. Leave empty to draft one from the request.') public String reason;
    }
    public class Output {
        @InvocableVariable(description='What was drafted: effect from ESM, whether approval is needed, the reason; or what is missing.') public String result;
        @InvocableVariable(description='True when a proposal card was prepared.') public Boolean prepared;
    }

    @InvocableMethod(label='ESM Coworker: Draft Discount' description='Drafts a quote discount with its effect and approval need, as a proposal the user applies.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) outs.add(draft(i));
        return outs;
    }

    static Output draft(Input i) {
        Output o = new Output();
        o.prepared = false;
        ESM_Coworker_Request__c r;
        try {
            r = EsmCoworkerStore.load(i.requestId);
            String quoteId = r.Quote__c;
            if (i.value == null || i.value <= 0) { o.result = 'Say how big the discount is.'; return o; }
            String method = String.isNotBlank(i.method) && i.method.containsIgnoreCase('amount') ? 'amount' : 'percent';
            String charge = String.isNotBlank(i.charge) && (i.charge.containsIgnoreCase('one') || i.charge.containsIgnoreCase('ot')) ? 'oneTime' : 'recurring';
            if (method == 'percent' && i.value > 100) { o.result = 'A percentage discount cannot be above 100%.'; return o; }
            EsmCoworkerStore.status(r.Id, 'Working out the effect…');

            // which offers: match names or words against the offers on the quote
            Map<String, Object> dl = EsmCartApi.getDiscounts(quoteId);
            List<Object> quoteProducts = (List<Object>) dl.get('products');
            List<String> productIds = new List<String>(), productNames = new List<String>();
            if (String.isNotBlank(i.productNames)) {
                for (String want : EsmCoworkerStore.strs(i.productNames)) {
                    for (Object x : quoteProducts) {
                        Map<String, Object> qp = (Map<String, Object>) x;
                        String nm = String.valueOf(qp.get('name'));
                        if ((nm.containsIgnoreCase(want) || want.containsIgnoreCase(nm) || familyMatch(String.valueOf(qp.get('id')), want)) && !productIds.contains(String.valueOf(qp.get('id')))) { productIds.add(String.valueOf(qp.get('id'))); productNames.add(nm); }
                    }
                }
                if (productIds.isEmpty()) { o.result = 'No offer on this quote matches "' + i.productNames + '". Offers on the quote: ' + offerNames(quoteProducts) + '.'; return o; }
            }

            Map<String, Object> pv = EsmCartApi.previewDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'charge' => charge, 'method' => method, 'value' => i.value, 'productIds' => productIds });
            Integer locs = pv.get('locations') == null ? 0 : Integer.valueOf(String.valueOf(pv.get('locations')));
            Integer lns = pv.get('lines') == null ? 0 : Integer.valueOf(String.valueOf(pv.get('lines')));
            if (locs == 0 && lns == 0) { o.result = 'Not drafted: the quote has no ' + (productIds.isEmpty() ? '' : 'matching ') + 'lines yet, so the discount would change nothing. Add the products first.'; EsmCoworkerStore.status(r.Id, null); return o; }

            // a template with the same value is pre-approved
            Map<String, Object> template = null;
            for (Object x : (List<Object>) dl.get('templates')) {
                Map<String, Object> t = (Map<String, Object>) x;
                for (Object pr : (List<Object>) t.get('pricing')) {
                    Map<String, Object> pm = (Map<String, Object>) pr;
                    Decimal tv = pm.get('value') == null ? null : Math.abs(Decimal.valueOf(String.valueOf(pm.get('value'))));
                    if (pm.get('charge') == charge && pm.get('method') == method && tv == i.value && (t.get('appliesToAll') == true) == productIds.isEmpty()) template = t;
                }
            }
            String valueText = (method == 'percent' ? i.value.stripTrailingZeros().toPlainString() + '%' : EsmCoworkerStore.money(i.value)) + ' off ' + (charge == 'recurring' ? 'monthly' : 'one-time');
            String appliesTo = productIds.isEmpty() ? 'all lines' : String.join(productNames, ', ');
            String name = template != null ? String.valueOf(template.get('name')) : (productIds.isEmpty() ? 'Quote' : shortName(productNames)) + ' ' + valueText.substringBefore(' off') + ' (customer request)';
            String reason = String.isNotBlank(i.reason) ? i.reason.trim() : 'Customer request: ' + r.Request_Text__c.left(200);
            Decimal total = pv.get('total') == null ? 0 : Decimal.valueOf(String.valueOf(pv.get('total')));
            List<Object> facts = new List<Object>{ valueText + ' · ' + appliesTo,
                'About ' + EsmCoworkerStore.money(-total.abs()) + (charge == 'recurring' ? ' a month' : ' one-time') + ' across ' + pv.get('locations') + ' locations (from list prices)',
                template != null ? 'Uses the pre-approved template ' + template.get('name') + ', no approval needed' : 'Custom discount: goes to the deal desk for approval',
                template != null ? 'Reason not needed' : 'Reason: ' + reason };
            Map<String, Object> def = new Map<String, Object>{ 'name' => name, 'description' => valueText + ' · ' + appliesTo, 'reason' => reason, 'charge' => charge, 'method' => method, 'value' => i.value, 'productIds' => productIds };
            if (template != null) def.put('templateId', template.get('id'));
            Map<String, Object> prop = new Map<String, Object>{ 'kind' => 'discount', 'title' => 'Quote discount · ' + name, 'facts' => facts,
                'payload' => new Map<String, Object>{ 'def' => def, 'preview' => pv, 'needsApproval' => template == null },
                'primary' => template == null ? 'Save and send for approval' : 'Add discount' };
            prop.putAll(EsmCoworkerApi.stamp(quoteId));
            r = EsmCoworkerStore.load(r.Id);
            EsmCoworkerStore.addProposal(r, prop);
            EsmCoworkerStore.status(r.Id, null);
            o.prepared = true;
            o.result = 'Prepared a discount proposal card: ' + String.join(facts, '. ') + '. The user applies it from the card; they can edit the reason first.';
        } catch (Exception e) {
            o.result = 'Could not draft the discount: ' + e.getMessage();
            if (r != null) EsmCoworkerStore.status(r.Id, null);
        }
        return o;
    }

    static Boolean familyMatch(String productId, String word) {
        List<Product2> ps = [SELECT Family FROM Product2 WHERE Id = :productId LIMIT 1];
        return !ps.isEmpty() && ps[0].Family != null && (ps[0].Family.containsIgnoreCase(word) || word.containsIgnoreCase(ps[0].Family));
    }
    static String offerNames(List<Object> ps) { List<String> n = new List<String>(); for (Object x : ps) n.add(String.valueOf(((Map<String, Object>) x).get('name'))); return String.join(n, ', '); }
    static String shortName(List<String> names) { return names.size() == 1 ? names[0] : names[0] + ' +' + (names.size() - 1); }
}