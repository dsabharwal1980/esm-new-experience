/**
 * Intent tool: generate_orders_for_sites
 * Blueprint intent: "Generate orders across 1000s of sites".
 *   action=create : validate (cart errors) -> reuse or create master order + sub-orders (ESM IP b2bExpress_SalesOrder)
 *   action=submit : submit all sub-orders (ESM IP b2bExpress_SubmitSubOrders)
 *   action=status : sub-order status (ESM IP b2bExpress_getAllSuborders + order records)
 */
public with sharing class ESMIntentOrders {

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) validates and shows what will happen; commit runs it. Not needed for action=status.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview; required for commit with the same inputs.')
        public String previewToken;
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Action' description='create (default), submit or status.')
        public String action;
    }

    @InvocableMethod(label='generate_orders_for_sites' description='Turn an enterprise quote into orders: action=create validates the quote and creates the master order and one sub-order per site/group (never duplicates an existing master order); action=submit submits all sub-orders to fulfilment; action=status reports sub-order status. Create and submit need preview then commit.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('generate_orders_for_sites', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String action = String.isBlank(r.action) ? 'create' : r.action.toLowerCase();
        String mode = action == 'status' ? 'read' : (String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase());
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            Order master = masterOrder(q.Id);
            if (action == 'status') {
                if (master == null) return ESMIntentResult.ok('read', q.Id, 'No orders have been created for this quote yet.', null);
                Map<String, Object> st = status(master);
                ESMIntentResult res = ESMIntentResult.ok('read', q.Id, 'Master order ' + master.OrderNumber + ': ' + st.get('summary'), st);
                res.nextStep = (Integer) st.get('draft') > 0 ? 'Submit the draft sub-orders with action=submit.' : 'Orders are with fulfilment.';
                return res;
            }

            if (action == 'create') {
                Map<String, Object> summary = ESMIntentQuoteSummary.build(q.Id, false);
                Map<String, Object> details = new Map<String, Object>{
                    'existingMasterOrder' => master == null ? null : master.OrderNumber,
                    'sites' => summary.get('sites'), 'groups' => summary.get('groups'), 'rootLines' => summary.get('rootLines'),
                    'totals' => summary.get('totals'), 'hasErrors' => summary.get('hasErrors')
                };
                Map<String, Object> validation = (Map<String, Object>) summary.get('validation');
                if (summary.get('hasErrors') == true) {
                    return ESMIntentResult.fail(mode, q.Id, 'Validation found ' + validation.get('errors') + ' error(s) on ' + validation.get('sitesWithErrors') + ' site(s). Fix them (get_quote_errors shows them per site), validate again, then create orders.');
                }
                if (validation == null || validation.get('upToDate') != true) {
                    return ESMIntentResult.fail(mode, q.Id, 'The quote has not been validated since its last change. Run validate_quote, wait for it to finish (track_quote_jobs), then create orders.');
                }
                if ((Integer) summary.get('rootLines') == 0) {
                    return ESMIntentResult.fail(mode, q.Id, 'The quote has no products yet. Add products with configure_offer_for_sites first.');
                }
                String payload = 'create|' + summary.get('rootLines') + '|' + (master == null ? '' : master.Id);
                if (mode == 'preview') {
                    ESMIntentResult res = ESMIntentResult.ok('preview', q.Id, (master == null
                        ? 'Ready to create the master order and sub-orders for ' + summary.get('rootLines') + ' product lines across ' + ((Map<String, Object>) summary.get('sites')).get('total') + ' sites.'
                        : 'A master order (' + master.OrderNumber + ') already exists; confirming will add any missing sub-orders without duplicating it.') + ' Sub-orders are created in the background.', details);
                    res.previewToken = ESMIntentCore.previewToken('generate_orders_for_sites', q.Id, payload);
                    res.nextStep = 'Confirm with the user, then commit with this previewToken.';
                    return res;
                }
                ESMIntentCore.verifyToken(r.previewToken, 'generate_orders_for_sites', q.Id, payload);
                ESMIntentCore.assertNoRunningJob(q.Id);
                ESMIntentResult deferred = ESMIntentCore.deferToBackground('generate_orders_for_sites', q.Id, r, 'Creating the master order and sub-orders for quote ' + q.Name);
                if (deferred != null) return deferred;
                Map<String, Object> quoteNode = new Map<String, Object>{
                    'Id' => q.Id, 'Name' => q.Name, 'AccountId' => q.AccountId, 'OpportunityId' => q.OpportunityId,
                    'vlocity_cmt__PriceListId__c' => q.vlocity_cmt__PriceListId__c,
                    'vlocity_cmt__DefaultServiceAccountId__c' => q.vlocity_cmt__DefaultServiceAccountId__c,
                    'vlocity_cmt__DefaultBillingAccountId__c' => q.vlocity_cmt__DefaultBillingAccountId__c
                };
                Map<String, Object> ipOut = ESMIntentCore.runIp('b2bExpress_SalesOrder', new Map<String, Object>{
                    'Quote' => quoteNode, 'QuoteId' => q.Id, 'ContextId' => q.Id, 'cartId' => q.Id
                });
                Order created = masterOrder(q.Id);
                details.put('masterOrder', created == null ? null : new Map<String, Object>{ 'id' => created.Id, 'number' => created.OrderNumber, 'status' => created.Status });
                details.put('ipResponseKeys', new List<String>(ipOut.keySet()));
                ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, created == null
                    ? 'Order creation was started; the master order is not visible yet. Check again with action=status in a minute.'
                    : 'Master order ' + created.OrderNumber + ' is ready; sub-orders are being created in the background.', details);
                res.jobId = created == null ? null : created.Id;
                res.nextStep = 'Use action=status to follow sub-order creation, then action=submit to send them to fulfilment.';
                return res;
            }

            if (action == 'submit') {
                if (master == null) return ESMIntentResult.fail(mode, q.Id, 'No master order yet. Create orders first (action=create).');
                Map<String, Object> st = status(master);
                String payload = 'submit|' + master.Id + '|' + st.get('draft');
                if (mode == 'preview') {
                    ESMIntentResult res = ESMIntentResult.ok('preview', q.Id, 'Ready to submit ' + st.get('draft') + ' draft sub-orders of master order ' + master.OrderNumber + ' to fulfilment. This cannot be undone from here.', st);
                    res.previewToken = ESMIntentCore.previewToken('generate_orders_for_sites', q.Id, payload);
                    res.nextStep = 'Confirm with the user, then commit with this previewToken.';
                    return res;
                }
                ESMIntentCore.verifyToken(r.previewToken, 'generate_orders_for_sites', q.Id, payload);
                ESMIntentCore.assertNoRunningJob(q.Id);
                ESMIntentResult deferred = ESMIntentCore.deferToBackground('generate_orders_for_sites', q.Id, r, 'Submitting the sub-orders of master order ' + master.OrderNumber);
                if (deferred != null) return deferred;
                ESMIntentCore.runIp('b2bExpress_SubmitSubOrders', new Map<String, Object>{ 'cartId' => master.Id });
                ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Submit requested for the sub-orders of master order ' + master.OrderNumber + '. ESM processes each sub-order in the background; use action=status to confirm they leave Draft. If they stay Draft, ESM checkout failed for them (check in Salesforce).', status(master));
                res.jobId = master.Id;
                res.nextStep = 'Use action=status to follow fulfilment.';
                return res;
            }
            throw new ESMIntentCore.ToolException('Unknown action "' + r.action + '". Use create, submit or status.');
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, r.quoteId, e);
        }
    }

    public static Order masterOrder(Id quoteId) {
        List<Order> os = [SELECT Id, OrderNumber, Status FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        return os.isEmpty() ? null : os[0];
    }

    public static Map<String, Object> status(Order master) {
        Map<String, Integer> byStatus = new Map<String, Integer>();
        Integer total = 0, draft = 0;
        List<Object> rows = new List<Object>();
        for (Order o : [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__FulfilmentStatus__c, LastModifiedDate
                        FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master.Id WITH USER_MODE ORDER BY OrderNumber LIMIT 5000]) {
            total++;
            String s = String.isNotBlank(o.vlocity_cmt__FulfilmentStatus__c) ? o.vlocity_cmt__FulfilmentStatus__c : o.Status;
            byStatus.put(s, byStatus.containsKey(s) ? byStatus.get(s) + 1 : 1);
            if (o.Status == 'Draft' && (String.isBlank(o.vlocity_cmt__FulfilmentStatus__c) || o.vlocity_cmt__FulfilmentStatus__c == 'Draft')) draft++;
            if (rows.size() < 50) rows.add(new Map<String, Object>{ 'number' => o.OrderNumber, 'status' => o.Status, 'fulfilment' => o.vlocity_cmt__FulfilmentStatus__c, 'orderStatus' => o.vlocity_cmt__OrderStatus__c, 'updated' => o.LastModifiedDate });
        }
        List<String> parts = new List<String>();
        for (String k : byStatus.keySet()) parts.add(byStatus.get(k) + ' ' + k);
        return new Map<String, Object>{
            'masterOrder' => new Map<String, Object>{ 'id' => master.Id, 'number' => master.OrderNumber, 'status' => master.Status },
            'subOrders' => total, 'draft' => draft, 'byStatus' => byStatus, 'sample' => rows,
            'summary' => total == 0 ? 'no sub-orders yet (they may still be being created).' : total + ' sub-orders (' + String.join(parts, ', ') + ').'
        };
    }
}