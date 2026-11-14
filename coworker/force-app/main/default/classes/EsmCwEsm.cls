/** Thin wrappers around the standard ESM operations the coworker uses. No pricing or configuration logic lives here. */
public with sharing class EsmCwEsm {
    public class EsmCallException extends Exception {}
    public static final List<Object> FIELDS_TO_COPY = new List<Object>{ 'Name', 'OpportunityId', 'Pricebook2Id', 'vlocity_cmt__PriceListId__c', 'vlocity_cmt__PriceListId__r.Name' };

    @TestVisible static Caller caller = new LiveCaller();
    @TestVisible static Caller live() { return new LiveCaller(); }
    public interface Caller {
        Map<String, Object> ip(String key, Map<String, Object> input);
        Map<String, Object> action(String name, Map<String, Object> params);
    }

    /** Standard integration procedure (Type_SubType). */
    public static Map<String, Object> ip(String key, Map<String, Object> input) { return caller.ip(key, input); }
    /** Standard ESM invocable action; throws when it reports an error (ESM sometimes reports success with an error message). */
    public static Map<String, Object> action(String name, Map<String, Object> params) { return caller.action(name, params); }

    public static String createWorkingCart(String quoteId) {
        Map<String, Object> out = ip('create_WorkingCart', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'FieldsToCopy' => FIELDS_TO_COPY, 'DefaultFieldValues' => new Map<String, Object>() });
        String id = out == null ? null : (String) out.get('WorkingCartId');
        if (String.isBlank(id)) throw new EsmCallException('ESM did not create a working cart: ' + JSON.serialize(out).left(300));
        return id;
    }

    public static void addProduct(String cartId, String pricebookEntryId, Boolean price) {
        action('vlocity_cmt__CpqCartAddProductInvocable', new Map<String, Object>{ 'cartId' => cartId, 'itemId' => pricebookEntryId, 'price' => price, 'validate' => true });
    }

    public static void setAttribute(String cartId, String lineId, String code, String value, Boolean price) {
        action('vlocity_cmt__CpqCartUpdateProductAttributesInvocable', new Map<String, Object>{ 'cartId' => cartId, 'itemId' => lineId, 'attributeCode' => code, 'attributeValue' => value, 'price' => price, 'validate' => true });
    }

    /** Applies a promotion to the cart lines it names (standard cart promotion action), then prices and validates. */
    public static void applyPromotion(String cartId, String promotionId) {
        action('vlocity_cmt__CpqCartAddPromotionInvocable', new Map<String, Object>{ 'cartId' => cartId, 'promotionId' => promotionId, 'price' => true, 'validate' => true });
    }

    /** Applies an approved cart template to the cart as ESM does it: values, promotions and adjustments copied as saved, no validation, no pricing (price once afterwards). */
    public static void applyTemplate(String cartId, String templateId) {
        Map<String, Object> out = action('vlocity_cmt__SalesConfigTemplateApplyInvocable', new Map<String, Object>{ 'cartId' => cartId, 'templateId' => templateId, 'validation' => false, 'pricing' => false });
        if (out.get('success') == false) throw new EsmCallException('ESM could not apply the template: ' + String.valueOf(out.get('messages')).left(300));
    }

    /** Reprices a cart or quote in the standard batches until done (max steps). */
    public static void reprice(String cartId, Integer maxSteps) {
        String last = null;
        for (Integer i = 0; i < maxSteps; i++) {
            Map<String, Object> r = EsmCartApi.repriceStep(new Map<String, Object>{ 'cartId' => cartId, 'lastRecordId' => last });
            String next = (String) r.get('next');
            if (String.isBlank(next) || next == last) return;
            last = next;
        }
    }

    public static Map<String, Object> discardCart(String quoteId, String cartId) {
        return EsmCartApi.finishEdit(new Map<String, Object>{ 'quoteId' => quoteId, 'workingCartId' => cartId, 'oldRootIds' => new List<Object>() });
    }

    static List<Object> idObjs(List<String> ids) { List<Object> o = new List<Object>(); for (String i : ids) o.add(new Map<String, Object>{ 'Id' => i }); return o; }

    public static Map<String, Object> applyToQuote(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
        Map<String, Object> input = new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'WorkingCartId' => cartId, 'QuoteGroupIds' => idObjs(groupIds), 'MemberIds' => idObjs(memberIds) };
        if (batch) input.put('BatchSize', 20);
        Map<String, Object> out = ip(batch ? 'AddQMQGToWC_CopyToEQBatch' : 'AddQMQGToWC_CopyToEQ', input);
        Object err = out == null ? null : out.get('error');
        if (err != null && String.isNotBlank(String.valueOf(err)) && String.valueOf(err) != 'OK' && String.valueOf(err) != 'false')
            throw new EsmCallException('ESM could not apply the working cart: ' + String.valueOf(err).left(300));
        return out;
    }

    public static Map<String, Object> createGroup(String quoteId, String name, List<String> memberIds) {
        return ip('create_NewGroupAssignMembers', new Map<String, Object>{ 'GroupName' => name, 'MemberType' => 'Location', 'SalesQuoteId' => quoteId, 'Members' => idObjs(memberIds) });
    }

    public static Map<String, Object> removeGroup(String quoteId, String groupId) {
        return ip('Remove_QuoteGroup', new Map<String, Object>{ 'EnterpriseQuoteId' => quoteId, 'QuoteGroupId' => groupId });
    }

    /** Starts the standard ESM bulk delete (background). It takes a plain list of root line ids; throws when ESM does not accept the job. */
    public static Map<String, Object> deleteLines(String quoteId, List<String> rootIds) {
        clearPromotions(quoteId, rootIds);
        List<Object> plain = new List<Object>();
        for (String id : rootIds) plain.add(id);
        Map<String, Object> out = ip('ESM_BulkDeleteQuoteLineItems', new Map<String, Object>{ 'quoteId' => quoteId, 'RootItemIds' => plain });
        Object code = out == null ? null : out.get('code');
        if (code != null && String.valueOf(code) != '202' && String.valueOf(code) != '200') throw new EsmCallException('ESM did not start removing the lines: ' + out.get('statusMessage') + ' ' + out.get('error'));
        return out;
    }

    /**
     * ESM will not delete a line that still has an active promotion ("delete the promotion(s) first"). Before the coworker removes
     * lines it added, it removes the promotion entries of exactly those lines (and their child lines). Quote discounts are not touched.
     */
    public static Integer clearPromotions(String quoteId, List<String> rootIds) {
        List<String> valid = new List<String>();
        if (rootIds != null) for (String r : rootIds) if (r != null && Pattern.matches('[a-zA-Z0-9]{15}|[a-zA-Z0-9]{18}', r)) valid.add(r);
        if (valid.isEmpty()) return 0;
        rootIds = valid;
        Set<String> refs = new Set<String>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE Id IN :rootIds]) if (l.vlocity_cmt__AssetReferenceId__c != null) refs.add(l.vlocity_cmt__AssetReferenceId__c);
        Set<Id> lineIds = new Set<Id>();
        for (String r : rootIds) lineIds.add((Id) r);
        if (!refs.isEmpty()) for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :refs LIMIT 9000]) lineIds.add(l.Id);
        List<vlocity_cmt__QuoteAppliedPromotionItem__c> items = [SELECT Id, vlocity_cmt__QuoteAppliedPromotionId__c FROM vlocity_cmt__QuoteAppliedPromotionItem__c
            WHERE vlocity_cmt__QuoteAppliedPromotionId__r.vlocity_cmt__QuoteId__c = :quoteId
              AND vlocity_cmt__QuoteAppliedPromotionId__r.vlocity_cmt__PromotionId__r.RecordType.DeveloperName = 'Promotion'
              AND vlocity_cmt__QuoteLineItemId__c IN :lineIds LIMIT 9000];
        // an applied promotion that covers only these lines is removed with ESM's standard procedure (it also reprices and
        // reverses the promotion's attribute changes). ESM has no removal for some lines of a shared applied promotion: its
        // lineItemIds input is not honoured (tested in esm264), so only then are these lines' own items removed
        // (ESM-DEVIATION D-08, reduced to the shared case).
        Set<Id> applied = new Set<Id>();
        for (vlocity_cmt__QuoteAppliedPromotionItem__c it : items) applied.add(it.vlocity_cmt__QuoteAppliedPromotionId__c);
        Set<Id> shared = new Set<Id>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteAppliedPromotionId__c a FROM vlocity_cmt__QuoteAppliedPromotionItem__c
                                   WHERE vlocity_cmt__QuoteAppliedPromotionId__c IN :applied AND vlocity_cmt__QuoteLineItemId__c NOT IN :lineIds GROUP BY vlocity_cmt__QuoteAppliedPromotionId__c])
            shared.add((Id) ar.get('a'));
        List<vlocity_cmt__QuoteAppliedPromotionItem__c> own = new List<vlocity_cmt__QuoteAppliedPromotionItem__c>();
        for (Id a : applied) if (!shared.contains(a)) ip('ESM_DeleteAppliedPromotions', new Map<String, Object>{ 'cartId' => quoteId, 'id' => a, 'isAsync' => false });
        for (vlocity_cmt__QuoteAppliedPromotionItem__c it : items) if (shared.contains(it.vlocity_cmt__QuoteAppliedPromotionId__c)) own.add(it);
        if (!own.isEmpty()) delete own;
        return items.size();
    }

    /** True while ESM background jobs run on the quote. */
    public static Boolean asyncRunning(String quoteId) {
        Map<String, Object> out = action('vlocity_cmt__B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'quoteId' => quoteId });
        return out.get('asyncJobFound') == true;
    }

    class LiveCaller implements Caller {
        public Map<String, Object> ip(String key, Map<String, Object> input) {
            Object out = vlocity_cmt.IntegrationProcedureService.runIntegrationService(key, input, new Map<String, Object>());
            if (out instanceof Map<String, Object>) return (Map<String, Object>) out;
            return new Map<String, Object>{ 'result' => out };
        }
        public Map<String, Object> action(String name, Map<String, Object> params) {
            Invocable.Action a = Invocable.Action.createCustomAction('apex', name);
            for (String k : params.keySet()) a.setInvocationParameter(k, params.get(k));
            Invocable.Action.Result r = a.invoke()[0];
            Map<String, Object> out = r.getOutputParameters();
            List<String> errs = new List<String>();
            if (!r.isSuccess()) for (Invocable.Action.Error e : r.getErrors()) errs.add(e.getMessage());
            Object err = out == null ? null : out.get('error');
            if (err != null && String.isNotBlank(String.valueOf(err))) errs.add(String.valueOf(err));
            if (out != null && out.get('isSuccess') == false && errs.isEmpty()) errs.add('ESM reported a failure');
            if (!errs.isEmpty()) throw new EsmCallException(String.join(errs, '; '));
            return out == null ? new Map<String, Object>() : out;
        }
    }
}
