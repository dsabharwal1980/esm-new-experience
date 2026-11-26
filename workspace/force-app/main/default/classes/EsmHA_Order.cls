/**
 * Harness adapter: discount approvals and orders, through the app's ESM operations. All are applied by the person and none can be undone.
 *   discount        find a discount in a given approval state (Approved to apply it, Rejected to send it again)
 *   approvedPreview / applyApproved / verifyApplied      an approved discount takes effect (ESM activates it and reprices)
 *   resubmitPreview / resubmit / verifyResubmitted       a rejected discount goes to approval again, with the new reason
 *   ordersPreview / createOrders / verifyOrders          ESM's order checks, then the final orders
 *   submitPreview / submitOrders / verifySubmitted       the suborders that are ready go to ESM
 */
public with sharing class EsmHA_Order implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        Map<String, Object> d = EsmHA_Offer.mapOf(input.get('discount'));
        switch on op {
            when 'discount' { return discount(quoteId, str(input.get('discount')), str(input.get('state'))); }
            when 'approvedPreview' { return new Map<String, Object>{ 'kind' => 'approved', 'title' => 'Apply the approved discount ' + d.get('name'), 'facts' => new List<Object>{
                'The discount was approved; ESM activates it and reprices the quote', 'Any copies held in open working carts are released', 'This cannot be undone here; remove the discount instead' } }; }
            when 'applyApproved' { Map<String, Object> r = E.applyApprovedDiscount(quoteId, str(d.get('id'))); try { E.startReprice(quoteId); } catch (Exception e) { } return new Map<String, Object>{ 'activated' => r.get('activated') }; }
            when 'verifyApplied' { String did = str(d.get('id'));
                Boolean priced = did != null && [SELECT COUNT() FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c = :did WITH USER_MODE] > 0;
                return new Map<String, Object>{ 'ok' => priced, 'details' => priced ? d.get('name') + ' is in the price of the quote' : d.get('name') + ' has no price yet: ESM did not activate it' }; }
            when 'resubmitPreview' { return new Map<String, Object>{ 'kind' => 'resubmit', 'title' => 'Send ' + d.get('name') + ' for approval again', 'facts' => new List<Object>{
                'It was rejected; it goes to the approver again', String.isBlank(str(input.get('reason'))) ? 'No new reason given' : 'With the reason: ' + input.get('reason'), 'Prices change only once it is approved' } }; }
            when 'resubmit' { E.resubmitDiscount(quoteId, str(d.get('id')), str(input.get('reason'))); return new Map<String, Object>{ 'sent' => true }; }
            when 'verifyResubmitted' { return verifyState(str(d.get('id')), new Set<String>{ 'Submitted', 'Pending' }, ' is waiting for approval'); }
            when 'ordersPreview' { return ordersPreview(quoteId); }
            when 'createOrders' { return E.createOrders(quoteId); }
            when 'verifyOrders' { Map<String, Object> c = EsmHA_Offer.mapOf(input.get('created')); Boolean ok = c.get('masterOrderId') != null;
                return new Map<String, Object>{ 'ok' => ok, 'details' => ok ? 'ESM created the primary order; ' + c.get('expectedSuborders') + ' suborders follow' : 'ESM did not create the orders' }; }
            when 'submitPreview' { return submitPreview(quoteId); }
            when 'submitOrders' { return E.submitOrders(quoteId); }
            when 'verifySubmitted' { Map<String, Object> r = EsmHA_Offer.mapOf(input.get('submitted'));
                return new Map<String, Object>{ 'ok' => r.get('failed') == null || r.get('failed') == 0, 'details' => r.get('done') == true ? r.get('submitted') + ' of ' + r.get('total') + ' suborders submitted' : 'ESM is submitting ' + r.get('total') + ' suborders in the background' }; }
        }
        throw new EsmHarness.HarnessException('EsmHA_Order has no operation ' + op);
    }

    Map<String, Object> discount(String quoteId, String words, String state) {
        List<vlocity_cmt__QuoteDiscount__c> all = [SELECT Id, Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ApprovalStatus__c = :state WITH USER_MODE ORDER BY Name LIMIT 50];
        String noun = state == 'Approved' ? 'approved' : 'rejected';
        // an approved discount that already has its price is in effect: there is nothing to apply
        if (state == 'Approved' && !all.isEmpty()) {
            Set<Id> priced = new Set<Id>();
            for (vlocity_cmt__QuoteDiscountPricing__c p : [SELECT vlocity_cmt__QuoteDiscountId__c FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c IN :new Map<Id, vlocity_cmt__QuoteDiscount__c>(all).keySet() WITH USER_MODE]) priced.add(p.vlocity_cmt__QuoteDiscountId__c);
            List<String> inPrice = new List<String>(); List<vlocity_cmt__QuoteDiscount__c> waiting = new List<vlocity_cmt__QuoteDiscount__c>();
            for (vlocity_cmt__QuoteDiscount__c d : all) if (priced.contains(d.Id)) inPrice.add(d.Name); else waiting.add(d);
            if (waiting.isEmpty()) return question('Fix', 'discount', (inPrice.size() == 1 ? inPrice[0] + ' is' : String.join(inPrice, ', ') + ' are') + ' already in the price of the quote. There is no approved discount waiting to be applied.', new List<Object>());
            all = waiting;
        }
        if (all.isEmpty()) return question('Fix', 'discount', 'This quote has no ' + noun + ' discount.', new List<Object>());
        String w = words == null ? '' : words.trim().toLowerCase();
        List<vlocity_cmt__QuoteDiscount__c> hits = new List<vlocity_cmt__QuoteDiscount__c>();
        for (vlocity_cmt__QuoteDiscount__c d : all) if (String.isBlank(w) || d.Name.toLowerCase().contains(w)) hits.add(d);
        if (hits.size() == 1) return new Map<String, Object>{ 'id' => hits[0].Id, 'name' => hits[0].Name, 'label' => hits[0].Name };
        List<Object> options = new List<Object>();
        for (vlocity_cmt__QuoteDiscount__c d : hits.isEmpty() ? all : hits) options.add(new Map<String, Object>{ 'label' => d.Name, 'value' => d.Name, 'detail' => noun });
        return question('Clarify', 'discount', 'Which ' + noun + ' discount?', options);
    }

    /** ESM's order checks: anything that blocks stops here, with the reason. */
    Map<String, Object> ordersPreview(String quoteId) {
        Map<String, Object> pv = E.orderPreview(quoteId);
        List<Object> facts = new List<Object>(); List<String> blocks = new List<String>();
        for (Object o : (List<Object>) pv.get('checks')) { Map<String, Object> c = (Map<String, Object>) o;
            facts.add((c.get('ok') == true ? '' : (c.get('blocking') == true ? 'Blocks: ' : 'Note: ')) + c.get('text'));
            if (c.get('blocking') == true && c.get('ok') != true) blocks.add(String.valueOf(c.get('text'))); }
        if (!blocks.isEmpty()) throw new EsmHarness.HarnessException('Orders cannot be created yet: ' + String.join(blocks, '; ') + '.');
        facts.add(0, 'ESM creates the primary order and ' + pv.get('suborders') + ' suborders (' + pv.get('forLocations') + ' for sites)');
        facts.add('This cannot be undone: orders are cancelled in order management');
        return new Map<String, Object>{ 'kind' => 'orders', 'title' => 'Create the final orders', 'locations' => pv.get('forLocations'), 'facts' => facts };
    }

    Map<String, Object> submitPreview(String quoteId) {
        List<Order> master = [SELECT Id, OrderNumber FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        if (master.isEmpty()) throw new EsmHarness.HarnessException('This quote has no final orders yet: create them first.');
        Integer ready = [SELECT COUNT() FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master[0].Id AND vlocity_cmt__OrderStatus__c = 'Ready To Submit' WITH USER_MODE];
        if (ready == 0) throw new EsmHarness.HarnessException('No suborders are ready to submit.');
        return new Map<String, Object>{ 'kind' => 'submit', 'title' => 'Submit ' + ready + ' suborder' + (ready == 1 ? '' : 's'), 'facts' => new List<Object>{
            'ESM submits the suborders of order ' + master[0].OrderNumber + ' that are Ready To Submit', ready > 1 ? 'More than one: ESM submits them in the background' : 'Done at once', 'This cannot be undone here' } };
    }

    Map<String, Object> verifyState(String id, Set<String> states, String words) {
        List<vlocity_cmt__QuoteDiscount__c> ds = [SELECT Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :id WITH USER_MODE];
        Boolean ok = !ds.isEmpty() && states.contains(ds[0].vlocity_cmt__ApprovalStatus__c);
        return new Map<String, Object>{ 'ok' => ok, 'details' => ds.isEmpty() ? 'The discount is gone' : ds[0].Name + (ok ? words : ' is ' + ds[0].vlocity_cmt__ApprovalStatus__c) };
    }
    static Map<String, Object> question(String kind, String input, String prompt, List<Object> options) {
        Map<String, Object> q = new Map<String, Object>{ 'kind' => kind, 'input' => input, 'prompt' => prompt, 'options' => options };
        if (!options.isEmpty()) q.put('suggested', ((Map<String, Object>) options[0]).get('value'));
        return new Map<String, Object>{ 'questions' => new List<Object>{ q } };
    }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
