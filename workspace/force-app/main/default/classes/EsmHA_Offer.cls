/**
 * Harness adapter: an offer for a set of sites, the way ESM does it. Works on what grounding found (real offer, sites, settings, promotion).
 *   eligible (try)  which of the sites can take the offer (ESM eligibility rules); whole quote groups stay groups
 *   prepare (try)   ESM builds a working cart with the offer, settings and promotion, and prices it
 *   apply           ESM copies the working cart to the sites and groups (AddQMQGToWC_CopyToEQ / ...Batch)
 *   removeLines     undo: ESM removes the lines it added (ESM_BulkDeleteQuoteLineItems)
 *   verify          the offer is now on those sites and groups (read back)
 *   discard         the working cart is removed through ESM
 */
public with sharing class EsmHA_Offer implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'eligible') return eligible(quoteId, input);
        if (op == 'prepare') return prepare(quoteId, input);
        if (op == 'apply') return apply(quoteId, input);
        if (op == 'removeLines') return removeLines(quoteId, input);
        if (op == 'verify') return verify(quoteId, input);
        if (op == 'discard') return discard(quoteId, input);
        if (op == 'ineligibleCheck') {
            Integer n = input.get('ineligible') == null ? 0 : Integer.valueOf(String.valueOf(input.get('ineligible')));
            return new Map<String, Object>{ 'ok' => n == 0, 'count' => n, 'message' => n == 0 ? 'Every site can take it' : n + ' site' + (n == 1 ? '' : 's') + ' cannot take it and were left out: ' + input.get('reasons') };
        }
        throw new EsmHarness.HarnessException('EsmHA_Offer has no operation ' + op);
    }

    Map<String, Object> eligible(String quoteId, Map<String, Object> input) {
        Map<String, Object> offer = mapOf(input.get('offer')), sites = mapOf(input.get('sites'));
        List<String> memberIds = strs(sites.get('memberIds')), groupIds = strs(sites.get('groupIds'));
        Map<String, Object> el = E.eligible(quoteId, memberIds, groupIds, String.valueOf(offer.get('code')));
        List<String> ok = (List<String>) el.get('memberIds');
        Map<String, List<String>> wg = E.wholeGroups(quoteId, ok, groupIds);
        Integer n = wg.get('memberIds').size() + (wg.get('groupIds').isEmpty() ? 0 : [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :wg.get('groupIds') WITH USER_MODE]);
        return new Map<String, Object>{ 'memberIds' => wg.get('memberIds'), 'groupIds' => wg.get('groupIds'), 'locations' => n, 'ineligible' => el.get('ineligible'), 'reasons' => el.get('reasons') };
    }

    Map<String, Object> prepare(String quoteId, Map<String, Object> input) {
        Map<String, Object> offer = mapOf(input.get('offer')), elig = mapOf(input.get('eligible')), setting = mapOf(input.get('settings')), promo = mapOf(input.get('promotion'));
        if (strs(elig.get('memberIds')).isEmpty() && strs(elig.get('groupIds')).isEmpty()) throw new EsmHarness.HarnessException('None of the sites can take ' + offer.get('name') + ': ' + elig.get('reasons') + '.');
        Id productId = (Id) String.valueOf(offer.get('id'));
        Map<String, Object> chosen = mapOf(setting.get('chosen')), labels = mapOf(setting.get('labels'));
        String promoId = promo.get('id') == null ? null : String.valueOf(promo.get('id'));
        String cartId = E.createWorkingCart(quoteId);
        EsmHarness.track(cartId);
        E.addProduct(cartId, String.valueOf(offer.get('pricebookEntryId')), chosen.isEmpty() && promoId == null);
        QuoteLineItem root = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        List<String> codes = new List<String>(chosen.keySet());
        for (Integer k = 0; k < codes.size(); k++) E.setAttribute(cartId, root.Id, codes[k], String.valueOf(chosen.get(codes[k])), k == codes.size() - 1 && promoId == null);
        if (promoId != null) E.applyPromotion(cartId, promoId);
        QuoteLineItem priced = [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c FROM QuoteLineItem WHERE Id = :root.Id WITH USER_MODE];
        Decimal rec = nz(priced.vlocity_cmt__EffectiveRecurringTotal__c != null ? priced.vlocity_cmt__EffectiveRecurringTotal__c : priced.vlocity_cmt__RecurringCalculatedPrice__c);
        Decimal ot = nz(priced.vlocity_cmt__EffectiveOneTimeTotal__c != null ? priced.vlocity_cmt__EffectiveOneTimeTotal__c : priced.vlocity_cmt__OneTimeCalculatedPrice__c);
        Integer n = elig.get('locations') == null ? 0 : Integer.valueOf(String.valueOf(elig.get('locations')));
        List<Object> steps = new List<Object>();
        try { steps = (List<Object>) ((Map<String, Object>) ((List<Object>) E.lineTree(cartId, root.Id).get('items'))[0]).get('recurringTrail'); } catch (Exception e) { steps = new List<Object>(); }
        List<String> settingsText = new List<String>();
        for (String c : chosen.keySet()) settingsText.add(labels.get(c) + ' ' + chosen.get(c));
        List<Object> facts = new List<Object>{ String.valueOf(mapOf(input.get('sites')).get('label')),
            offer.get('name') + (settingsText.isEmpty() ? '' : ' · ' + String.join(settingsText, ', ')) + (promo.get('name') == null ? '' : ' · ' + promo.get('name')),
            money(rec) + ' a month each · ' + money(rec * n) + ' a month in total', money(ot) + ' one-time each · ' + money(ot * n) + ' one-time in total' };
        Integer left = elig.get('ineligible') == null ? 0 : Integer.valueOf(String.valueOf(elig.get('ineligible')));
        if (left > 0) facts.add('Left out: ' + left + ' cannot take it (' + elig.get('reasons') + ')');
        return new Map<String, Object>{ 'kind' => 'cart', 'cartId' => cartId, 'rootLineId' => root.Id, 'productId' => productId, 'offer' => offer.get('name'),
            'memberIds' => elig.get('memberIds'), 'groupIds' => elig.get('groupIds'), 'locations' => n, 'ineligible' => left,
            'recurringEach' => rec, 'oneTimeEach' => ot, 'recurringTotal' => rec * n, 'oneTimeTotal' => ot * n, 'priceSteps' => steps,
            'title' => offer.get('name') + ' for ' + n + ' site' + (n == 1 ? '' : 's'), 'facts' => facts };
    }

    Map<String, Object> apply(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = mapOf(input.get('cart'));
        List<String> members = strs(cart.get('memberIds')), groups = strs(cart.get('groupIds'));
        Map<String, Object> out = E.applyToQuote(quoteId, String.valueOf(cart.get('cartId')), groups, members, members.size() > EsmHarnessSettings.get().batchApplyOver);
        List<String> created = new List<String>();
        Object ids = out.get('createdRootQLIIds');
        if (ids instanceof List<Object>) for (Object o : (List<Object>) ids) created.add(String.valueOf(o));
        return new Map<String, Object>{ 'applied' => true, 'groups' => groups.size(), 'sites' => members.size(), 'createdRootIds' => created, 'backgroundJob' => out.get('AddToMemberJobId') };
    }

    Map<String, Object> removeLines(String quoteId, Map<String, Object> input) {
        Map<String, Object> applied = mapOf(input.get('applied'));
        List<String> roots = strs(applied.get('createdRootIds'));
        if (roots.isEmpty()) {   // ESM did not say which lines it added: the lines of this offer created by this run
            Map<String, Object> cart = mapOf(input.get('cart'));
            Id productId = (Id) String.valueOf(cart.get('productId'));
            Datetime since = System.now().addHours(-2);
            for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND CreatedDate >= :since WITH USER_MODE]) roots.add(l.Id);
        }
        if (!roots.isEmpty()) E.deleteLines(quoteId, roots);
        return new Map<String, Object>{ 'removed' => roots.size() };
    }

    Map<String, Object> verify(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = mapOf(input.get('cart'));
        Id productId = (Id) String.valueOf(cart.get('productId'));
        List<String> members = strs(cart.get('memberIds')), groups = strs(cart.get('groupIds'));
        Integer onGroups = groups.isEmpty() ? 0 : [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :groups WITH USER_MODE];
        Integer onSites = members.isEmpty() ? 0 : [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c IN :members WITH USER_MODE];
        Boolean running = false;
        try { running = members.size() > EsmHarnessSettings.get().batchApplyOver && E.asyncRunning(quoteId); } catch (Exception e) { running = false; }
        Boolean ok = onGroups >= groups.size() && (onSites >= members.size() || running);
        return new Map<String, Object>{ 'ok' => ok, 'groupsExpected' => groups.size(), 'groupsFound' => onGroups, 'sitesExpected' => members.size(), 'sitesFound' => onSites, 'esmStillCopying' => running,
            'details' => cart.get('offer') + ': ' + onGroups + ' of ' + groups.size() + ' groups, ' + onSites + ' of ' + members.size() + ' sites' + (running ? ' (ESM is still copying in the background)' : '') };
    }

    Map<String, Object> discard(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = mapOf(input.get('cart'));
        if (cart.get('cartId') == null) return new Map<String, Object>{ 'discarded' => false };
        String cid = String.valueOf(cart.get('cartId'));
        List<Quote> wc = [SELECT Id FROM Quote WHERE Id = :cid AND RecordType.DeveloperName = 'WorkingCart' WITH USER_MODE LIMIT 1];
        if (!wc.isEmpty()) E.discardCart(quoteId, wc[0].Id);
        return new Map<String, Object>{ 'discarded' => !wc.isEmpty() };
    }

    public static Map<String, Object> mapOf(Object o) { return o instanceof Map<String, Object> ? (Map<String, Object>) o : new Map<String, Object>(); }
    public static List<String> strs(Object o) { List<String> out = new List<String>(); if (o instanceof List<Object>) for (Object x : (List<Object>) o) if (x != null) out.add(String.valueOf(x)); return out; }
    static Decimal nz(Decimal d) { return d == null ? 0 : d.setScale(2); }
    public static String money(Decimal d) { return EsmHarnessSettings.money(d); }
}
