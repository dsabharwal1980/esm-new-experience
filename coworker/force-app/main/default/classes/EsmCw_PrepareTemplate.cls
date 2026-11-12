/**
 * Coworker action: prepares a working cart from an approved cart template for the locations found or selected, as a proposal.
 * The template is applied as ESM does it (values, promotions and adjustments copied as they are, no validation), then the cart is
 * priced once. Only locations eligible for every product in the template are included. Nothing changes on the quote until Apply.
 */
public with sharing class EsmCw_PrepareTemplate {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='The template name, as returned by Find Templates, or the user\'s words for it.') public String templateName;
    }
    public class Output {
        @InvocableVariable(description='What was prepared with ESM prices and locations left out, or what is missing.') public String result;
        @InvocableVariable(description='True when a proposal card was prepared.') public Boolean prepared;
    }

    @InvocableMethod(label='ESM Coworker: Prepare Template' description='Prepares a priced working cart from a cart template for the eligible locations, as a proposal the user applies.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) outs.add(prepare(i));
        return outs;
    }

    static Output prepare(Input i) {
        Output o = new Output();
        o.prepared = false;
        ESM_Coworker_Request__c r;
        try {
            r = EsmCoworkerStore.load(i.requestId);
            String quoteId = r.Quote__c;
            Map<String, Object> ctx = EsmCoworkerStore.context(r);
            Map<String, List<String>> sc = EsmCoworkerStore.scope(ctx);
            if (sc.get('memberIds').isEmpty() && sc.get('groupIds').isEmpty()) { o.result = 'No locations yet: find them first, or select them in the screen.'; return o; }

            Map<String, Object> m = EsmCwTemplates.match(quoteId, i.templateName);
            Map<String, Object> t = (Map<String, Object>) m.get('template');
            if (t == null) {
                List<Map<String, Object>> hits = (List<Map<String, Object>>) m.get('matches');
                o.result = 'Not prepared. ' + (hits.size() > 1 ? 'Several templates match "' + i.templateName + '": ' + EsmCwTemplates.names(hits) + '; ask which one.'
                    : 'No approved template matches "' + i.templateName + '". Templates: ' + EsmCwTemplates.names(EsmCwTemplates.all(quoteId)) + '.');
                return o;
            }
            String templateId = String.valueOf(t.get('id')), templateName = String.valueOf(t.get('name'));
            List<String> productIds = new List<String>(), codes = new List<String>();
            for (Object x : (List<Object>) t.get('products')) {
                Map<String, Object> p = (Map<String, Object>) x;
                productIds.add(String.valueOf(p.get('productId')));
                if (p.get('code') != null) codes.add(String.valueOf(p.get('code')));
            }

            for (Object x : EsmCoworkerStore.proposals(r)) {
                Map<String, Object> ex = (Map<String, Object>) x;
                Map<String, Object> pl = (Map<String, Object>) ex.get('payload');
                if (ex.get('kind') == 'cart' && ex.get('state') == 'Open' && pl.get('templateId') == templateId) { o.result = 'Already prepared: ' + ex.get('title') + '.'; o.prepared = true; return o; }
            }

            // locations eligible for every product in the template (ESM eligibility rules)
            EsmCoworkerStore.status(r.Id, 'Checking eligibility…');
            List<String> memberIds = sc.get('memberIds'), groupIds = sc.get('groupIds');
            Integer left = 0; List<String> why = new List<String>();
            for (String code : codes) {
                Map<String, Object> el = EsmCw_PrepareCart.eligible(quoteId, new Map<String, List<String>>{ 'memberIds' => memberIds, 'groupIds' => groupIds }, code);
                Integer n = (Integer) el.get('ineligible');
                if (n > 0) { left += n; why.add(String.valueOf(el.get('reasons'))); memberIds = (List<String>) el.get('memberIds'); }
            }
            if (memberIds.isEmpty() && groupIds.isEmpty()) { o.result = 'None of the locations can take every product in ' + templateName + ': ' + String.join(why, '; ') + '.'; return o; }
            Map<String, List<String>> wg = EsmCw_PrepareCart.wholeGroups(quoteId, memberIds, groupIds);
            memberIds = wg.get('memberIds'); groupIds = wg.get('groupIds');

            // working cart, template as ESM applies it, one pricing
            EsmCoworkerStore.status(r.Id, 'Building a working cart…');
            String cartId = EsmCwEsm.createWorkingCart(quoteId);
            EsmCoworkerStore.status(r.Id, 'Applying the template ' + templateName + '…');
            EsmCwEsm.applyTemplate(cartId, templateId);
            EsmCoworkerStore.status(r.Id, 'Pricing…');
            if (!Test.isRunningTest()) EsmCwEsm.reprice(cartId, 20);

            Decimal rec = 0, ot = 0;
            List<String> lineIds = new List<String>();
            for (QuoteLineItem l : [SELECT Id, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null]) {
                rec += l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c;
                ot += l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c;
                lineIds.add(l.Id);
            }
            if (lineIds.isEmpty()) { EsmCwEsm.discardCart(quoteId, cartId); o.result = 'ESM added nothing from the template ' + templateName + '; nothing was prepared.'; return o; }
            rec = rec.setScale(2); ot = ot.setScale(2);
            Integer n = memberIds.size() + (groupIds.isEmpty() ? 0 : [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds]);
            List<Object> promos = t.get('promotions') == null ? new List<Object>() : (List<Object>) t.get('promotions');

            String label = ctx.get('foundLabel') == null ? '' : String.valueOf(ctx.get('foundLabel'));
            List<Object> facts = new List<Object>{
                n + ' location' + (n == 1 ? '' : 's') + (label.contains('(') ? ' from ' + label.substringAfter('(').substringBefore(')') : ''),
                'Template: ' + String.join(EsmCwTemplates.productNames(t), ', ') + (promos.isEmpty() ? '' : ' · ' + String.join(EsmCoworkerStore.strs(promos), ', ')),
                EsmCoworkerStore.money(rec) + ' a month each · ' + EsmCoworkerStore.money(rec * n) + ' in total',
                EsmCoworkerStore.money(ot) + ' one-time each · ' + EsmCoworkerStore.money(ot * n) + ' in total' };
            if (left > 0) facts.add('Not included: ' + left + ' not eligible (' + String.join(why, '; ') + ')');
            String title = templateName + ' for ' + n + ' location' + (n == 1 ? '' : 's');
            Map<String, Object> payload = new Map<String, Object>{ 'cartId' => cartId, 'templateId' => templateId, 'templateName' => templateName, 'productIds' => productIds,
                'productName' => templateName, 'memberIds' => memberIds, 'groupIds' => groupIds, 'locations' => n, 'ineligible' => left,
                'recurringEach' => rec, 'oneTimeEach' => ot, 'recurringTotal' => rec * n, 'oneTimeTotal' => ot * n };
            Map<String, Object> prop = new Map<String, Object>{ 'kind' => 'cart', 'title' => title, 'facts' => facts, 'payload' => payload, 'primary' => 'Apply to ' + n + ' location' + (n == 1 ? '' : 's') };
            prop.putAll(EsmCoworkerApi.stamp(quoteId));
            r = EsmCoworkerStore.load(r.Id);
            EsmCoworkerStore.addProposal(r, prop);
            EsmCoworkerStore.status(r.Id, null);
            o.prepared = true;
            o.result = 'Prepared a proposal card: ' + title + '. ' + String.join(facts, '. ') + '. Values come from the template as saved; prices from ESM. The user applies it from the card.';
        } catch (Exception e) {
            o.result = 'Could not prepare the template: ' + e.getMessage();
            if (r != null) EsmCoworkerStore.status(r.Id, null);
        }
        return o;
    }
}