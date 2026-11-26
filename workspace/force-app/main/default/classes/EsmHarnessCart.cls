/**
 * The working cart, as in ESM's own working cart screens: an offer is added to a cart of its own, configured, priced, given promotions
 * and adjustments, and the person sees the price waterfall after every choice. Every step is one ESM call (configure, price, promote,
 * adjust) on that cart; nothing reaches the quote. "Review and apply" then hands the same cart to the harness (Add offer to sites),
 * which previews it for the chosen sites, applies it with the person's confirmation, checks it and can undo it.
 */
public with sharing class EsmHarnessCart {
    public class CartException extends Exception {}
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    /** A new working cart for the quote with the offer in it, priced. */
    public static Map<String, Object> start(String quoteId, String offer) {
        if (String.isBlank(quoteId) || String.isBlank(offer)) throw new CartException('Choose a quote and an offer.');
        List<PricebookEntry> pbe = [SELECT Id, Product2Id, Product2.Name FROM PricebookEntry WHERE Product2.Name = :offer.trim() AND IsActive = true WITH USER_MODE LIMIT 1];
        if (pbe.isEmpty()) throw new CartException('The offer "' + offer + '" is not in the catalogue.');
        String cartId = E.createWorkingCart(quoteId);
        E.addProduct(cartId, pbe[0].Id, true);
        List<QuoteLineItem> root = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2Id = :pbe[0].Product2Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        if (root.isEmpty()) throw new CartException('ESM did not add ' + offer + ' to the working cart.');
        return state(quoteId, cartId, root[0].Id);
    }

    /** Everything the card shows: the settings with their choices, the price waterfall, the components, promotions and adjustments. */
    public static Map<String, Object> state(String quoteId, String cartId, String rootId) {
        QuoteLineItem root = [SELECT Id, Product2Id, Product2.Name, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE Id = :rootId WITH USER_MODE];
        Map<String, Object> selected = String.isBlank(root.vlocity_cmt__AttributeSelectedValues__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(root.vlocity_cmt__AttributeSelectedValues__c);
        Map<String, Object> tree = E.lineTree(cartId, rootId);
        List<Object> items = tree.get('items') instanceof List<Object> ? (List<Object>) tree.get('items') : new List<Object>();
        Map<String, Object> top = items.isEmpty() ? new Map<String, Object>() : (Map<String, Object>) items[0];
        if (top.get('values') instanceof Map<String, Object>) selected.putAll((Map<String, Object>) top.get('values'));
        List<Object> settings = new List<Object>();
        for (EsmCwSettings.Setting s : E.settingsOf(root.Product2Id)) {
            Object cur = selected.get(s.code);
            settings.add(new Map<String, Object>{ 'code' => s.code, 'label' => s.label, 'values' => s.values, 'value' => cur == null ? s.defaultValue : String.valueOf(cur), 'default' => s.defaultValue,
                'changed' => cur != null && s.defaultValue != null && String.valueOf(cur) != s.defaultValue });
        }
        List<Object> components = new List<Object>();
        for (Integer i = 1; i < items.size(); i++) { Map<String, Object> it = (Map<String, Object>) items[i];
            components.add(new Map<String, Object>{ 'lineId' => it.get('lineId'), 'name' => it.get('name'), 'monthly' => it.get('recurring'), 'oneTime' => it.get('oneTime') }); }
        // the promotions that apply to this offer, and the ones on the cart
        List<Object> promos = new List<Object>();
        Set<String> applied = new Set<String>();
        try { for (Object o : (List<Object>) EsmCartApi.getAppliedPromotions(cartId).get('promotions')) applied.add(String.valueOf(((Map<String, Object>) o).get('promotionId'))); } catch (Exception e) { }
        for (vlocity_cmt__PromotionItem__c pi : [SELECT vlocity_cmt__PromotionId__c, vlocity_cmt__PromotionId__r.Name, vlocity_cmt__PromotionId__r.vlocity_cmt__Description__c FROM vlocity_cmt__PromotionItem__c
                                                WHERE vlocity_cmt__ProductId__c = :root.Product2Id AND vlocity_cmt__PromotionId__r.vlocity_cmt__IsActive__c = true WITH USER_MODE LIMIT 50])
            promos.add(new Map<String, Object>{ 'id' => pi.vlocity_cmt__PromotionId__c, 'name' => pi.vlocity_cmt__PromotionId__r.Name, 'description' => pi.vlocity_cmt__PromotionId__r.vlocity_cmt__Description__c,
                'applied' => applied.contains(pi.vlocity_cmt__PromotionId__c) });
        List<Object> adjustments = new List<Object>();
        for (vlocity_cmt__QuotePricingAdjustment__c a : [SELECT Id, vlocity_cmt__AdjustmentValue__c, vlocity_cmt__Amount__c, vlocity_cmt__PricingVariableCode__c FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteItemId__c = :rootId AND vlocity_cmt__Source__c = 'Agent' WITH USER_MODE])
            adjustments.add(new Map<String, Object>{ 'id' => a.Id, 'value' => a.vlocity_cmt__AdjustmentValue__c, 'amount' => a.vlocity_cmt__Amount__c, 'charge' => a.vlocity_cmt__PricingVariableCode__c != null && a.vlocity_cmt__PricingVariableCode__c.startsWith('OT') ? 'oneTime' : 'monthly' });
        return new Map<String, Object>{ 'quoteId' => quoteId, 'cartId' => cartId, 'rootLineId' => rootId, 'offer' => root.Product2.Name, 'productId' => root.Product2Id,
            'settings' => settings, 'monthly' => top.get('recurring'), 'oneTime' => top.get('oneTime'), 'monthlyTrail' => top.get('recurringTrail'), 'oneTimeTrail' => top.get('oneTimeTrail'),
            'components' => components, 'promotions' => promos, 'adjustments' => adjustments, 'message' => top.get('message') };
    }

    public static Map<String, Object> setValue(String quoteId, String cartId, String rootId, String code, String value) {
        E.setAttribute(cartId, rootId, code, value, true);
        return state(quoteId, cartId, rootId);
    }

    public static Map<String, Object> promotion(String quoteId, String cartId, String rootId, String promotionId, Boolean applyIt) {
        if (applyIt) E.applyPromotion(cartId, promotionId);
        else for (Object o : (List<Object>) EsmCartApi.getAppliedPromotions(cartId).get('promotions')) {
            Map<String, Object> p = (Map<String, Object>) o;
            if (String.valueOf(p.get('promotionId')) == promotionId) E.deleteAppliedPromotion(cartId, String.valueOf(p.get('id')));
        }
        return state(quoteId, cartId, rootId);
    }

    /** As ESM's Adjust Price: percent or amount (negative is a discount), or a new price; monthly or one-time. */
    public static Map<String, Object> adjust(String quoteId, String cartId, String rootId, String charge, String method, Decimal value) {
        Boolean oneTime = charge == 'oneTime';
        E.applyAdjustment(cartId, rootId, method == 'amount' ? 'Absolute' : method == 'override' ? 'Override' : 'Percent', value,
            oneTime ? 'vlocity_cmt__OneTimeCharge__c' : 'vlocity_cmt__RecurringCharge__c', oneTime ? 'OT_STD_PRC' : 'REC_MNTH_STD_PRC');
        return state(quoteId, cartId, rootId);
    }

    public static Map<String, Object> removeAdjustment(String quoteId, String cartId, String rootId, String adjustmentId) {
        E.deleteAdjustment(cartId, rootId, adjustmentId);
        E.priceCart(cartId);
        return state(quoteId, cartId, rootId);
    }

    public static Map<String, Object> discard(String quoteId, String cartId) {
        E.discardCart(quoteId, cartId);
        return new Map<String, Object>{ 'discarded' => true };
    }
}
