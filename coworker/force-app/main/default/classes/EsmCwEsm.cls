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

    /** Reprices a cart or quote with ESM: small carts at once, large quotes with ESM's background bulk pricing (maxSteps kept for callers). */
    public static void reprice(String cartId, Integer maxSteps) {
        EsmCartApi.startReprice(cartId);
    }

    public static Map<String, Object> discardCart(String quoteId, String cartId) {
        return EsmCartApi.finishEdit(new Map<String, Object>{ 'quoteId' => quoteId, 'workingCartId' => cartId, 'oldRootIds' => new List<Object>() });
    }

    static List<Object> idObjs(List<String> ids) { List<Object> o = new List<Object>(); for (String i : ids) o.add(new Map<String, Object>{ 'Id' => i }); return o; }

    /**
     * ESM's own sequence: a line on a quote group carries one unit per location in the group, so the working cart's quantity is set to the
     * group's size (b2bExpress_updateQuantityAndReprice) before each group is copied; single locations are copied with quantity 1.
     */
    public static Map<String, Object> applyToQuote(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
        // ESM's copy deletes the working cart once it has copied it: each further target gets a fresh cart that ESM clones from the lines
        // the previous copy created (CloneSalesQToWC_Discounts keeps their settings, adjustments and discounts)
        Map<String, Object> out = new Map<String, Object>();
        Map<String, Integer> sizes = groupIds.isEmpty() ? new Map<String, Integer>() : EsmCartApi.groupSizes(quoteId, String.join(groupIds, ','));
        List<String> targets = new List<String>(groupIds);
        if (!memberIds.isEmpty()) targets.add('members');
        String cart = cartId; List<String> created = new List<String>();
        for (Integer i = 0; i < targets.size(); i++) {
            String t = targets[i];
            if (i > 0) {
                if (created.isEmpty()) throw new EsmCallException('ESM did not say which lines it added, so the cart could not be applied to the next target.');
                List<Object> roots = new List<Object>();
                for (String r : created) roots.add(new Map<String, Object>{ 'Id' => r });
                Map<String, Object> c = ip('CloneSalesQToWC_Discounts', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'RootItemIds' => roots });
                cart = c == null || c.get('WorkingCartId') == null ? null : String.valueOf(c.get('WorkingCartId'));
                if (cart == null) throw new EsmCallException('ESM could not prepare the cart for the next target.');
            }
            Boolean isGroup = t != 'members';
            ip('b2bExpress_updateQuantityAndReprice', new Map<String, Object>{ 'QuoteId' => cart, 'Quantity' => isGroup ? Math.max(1, sizes.containsKey(t) ? sizes.get(t) : 1) : 1 });
            out = isGroup ? copy(quoteId, cart, new List<String>{ t }, new List<String>(), false) : copy(quoteId, cart, new List<String>(), memberIds, batch);
            created = new List<String>();
            Object ids = out.get('createdRootQLIIds');
            if (ids instanceof List<Object>) { for (Object o : (List<Object>) ids) created.add(String.valueOf(o)); }
            else if (ids != null) { for (String x : String.valueOf(ids).replaceAll('[\\[\\]"\' ]', '').split(',')) if (String.isNotBlank(x)) created.add(x); }
        }
        return out;
    }
    static Map<String, Object> copy(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
        Map<String, Object> input = new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'WorkingCartId' => cartId, 'QuoteGroupIds' => idObjs(groupIds), 'MemberIds' => idObjs(memberIds), 'returnRootItemIds' => true };
        if (batch) input.put('BatchSize', 20);
        Map<String, Object> out = ip(batch ? 'AddQMQGToWC_CopyToEQBatch' : 'AddQMQGToWC_CopyToEQ', input);
        Object err = out == null ? null : out.get('error');
        if (err != null && String.isNotBlank(String.valueOf(err)) && String.valueOf(err) != 'OK' && String.valueOf(err) != 'false')
            throw new EsmCallException('ESM could not apply the working cart: ' + String.valueOf(err).left(300));
        return out == null ? new Map<String, Object>() : out;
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
    /** Promotions removed whole because they also covered other lines: to apply again once these lines are gone. */
    public static List<String> sharedRemoved = new List<String>();

    /** Remembers the shared promotions just removed on the card's result, for reapplyNext. */
    public static void rememberShared(Map<String, Object> res) {
        if (sharedRemoved.isEmpty()) return;
        Set<String> all = new Set<String>(EsmCoworkerStore.strs(res.get('reapplyPromotions')));
        all.addAll(sharedRemoved);
        res.put('reapplyPromotions', new List<String>(all));
        sharedRemoved = new List<String>();
    }

    /** Applies the next remembered shared promotion again through ESM (one per run, within ESM's limits). True when one was applied. */
    public static Boolean reapplyNext(String quoteId, Map<String, Object> res) {
        List<String> todo = EsmCoworkerStore.strs(res.get('reapplyPromotions'));
        if (todo.isEmpty()) return false;
        String promo = todo.remove(0);
        res.put('reapplyPromotions', todo);
        applyPromotion(quoteId, promo);
        return true;
    }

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
        // ESM removes an applied promotion only as a whole (ESM_DeleteAppliedPromotions and deleteAppliedPromoItems both ignore
        // which lines are named, tested 15 Nov), and will not delete a line that still has one. So every applied promotion on
        // these lines is removed through ESM; one that also covers other lines is applied again through ESM once these lines
        // are gone (reapplyNext), so ESM puts it back on the remaining eligible lines. Nothing is deleted directly (D-08 resolved).
        Set<Id> applied = new Set<Id>();
        for (vlocity_cmt__QuoteAppliedPromotionItem__c it : items) applied.add(it.vlocity_cmt__QuoteAppliedPromotionId__c);
        Set<Id> shared = new Set<Id>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteAppliedPromotionId__c a FROM vlocity_cmt__QuoteAppliedPromotionItem__c
                                   WHERE vlocity_cmt__QuoteAppliedPromotionId__c IN :applied AND vlocity_cmt__QuoteLineItemId__c NOT IN :lineIds GROUP BY vlocity_cmt__QuoteAppliedPromotionId__c])
            shared.add((Id) ar.get('a'));
        if (!shared.isEmpty())
            for (vlocity_cmt__QuoteAppliedPromotion__c ap : [SELECT vlocity_cmt__PromotionId__c FROM vlocity_cmt__QuoteAppliedPromotion__c WHERE Id IN :shared AND vlocity_cmt__PromotionId__c != null])
                sharedRemoved.add(String.valueOf(ap.vlocity_cmt__PromotionId__c));
        for (Id a : applied) ip('ESM_DeleteAppliedPromotions', new Map<String, Object>{ 'cartId' => quoteId, 'id' => a, 'isAsync' => false });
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
