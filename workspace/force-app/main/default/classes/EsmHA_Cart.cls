/**
 * Harness adapter: a whole working cart from Add products, applied as one change. The person built the cart(s) in the screen
 * (locations, products, templates, promotions, settings, adjustments), so each configuration arrives with its working cart and its
 * groups and locations (already checked against ESM's eligibility rules).
 *   preview (try)    what each cart adds, to how many locations, and the quote's totals before and after
 *   applyOne         ESM copies one cart to its groups (quantity = group size) and locations (in the background above the limit)
 *   removeOne        undo: ESM removes the root lines of that cart's products that this change added
 *   tidyDiscounts    ESM's copy brings the cart's quote discounts along: copies of discounts already on the quote are removed
 *   verify           the products are now on those groups and locations (read back)
 *   discard          the working carts are removed through ESM
 */
public with sharing class EsmHA_Cart implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        switch on op {
            when 'preview' { return preview(quoteId, EsmHA_Offer.mapOf(input.get('cart'))); }
            when 'applyOne' { return applyOne(quoteId, EsmHA_Offer.mapOf(input.get('item'))); }
            when 'removeOne' { return removeOne(quoteId, EsmHA_Offer.mapOf(input.get('item')), EsmHA_Offer.mapOf(input.get('result'))); }
            when 'tidyDiscounts' { return new Map<String, Object>{ 'removed' => tidy(quoteId) }; }
            when 'discounts' { return discounts(quoteId, EsmHA_Offer.mapOf(EsmHA_Offer.mapOf(input.get('cart')).get('discounts')), false); }
            when 'undoDiscounts' { Map<String, Object> d = new Map<String, Object>(EsmHA_Offer.mapOf(EsmHA_Offer.mapOf(input.get('cart')).get('discounts')));
                // only the discounts this change really removed are put back
                Set<String> gone = new Set<String>(EsmHA_Offer.strs(EsmHA_Offer.mapOf(input.get('done')).get('removedNames')));
                List<Object> back = new List<Object>(); for (Object o : d.get('remove') instanceof List<Object> ? (List<Object>) d.get('remove') : new List<Object>()) if (gone.contains(String.valueOf(EsmHA_Offer.mapOf(o).get('name')))) back.add(o);
                d.put('remove', back); return discounts(quoteId, d, true); }
            when 'keep' { return new Map<String, Object>{ 'kept' => true }; }
            when 'verify' { return verify(quoteId, EsmHA_Offer.mapOf(input.get('preview')), input.get('applied')); }
            when 'discard' { return discard(quoteId, EsmHA_Offer.mapOf(input.get('cart'))); }
        }
        throw new EsmHarness.HarnessException('EsmHA_Cart has no operation ' + op);
    }

    /** The configurations as sent by the screen: each with its working cart, groups and locations. */
    static List<Map<String, Object>> configs(Map<String, Object> cart) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        if (cart.get('configs') instanceof List<Object>) for (Object o : (List<Object>) cart.get('configs')) {
            Map<String, Object> c = EsmHA_Offer.mapOf(o);
            if (c.get('cartId') != null && (!EsmHA_Offer.strs(c.get('groupIds')).isEmpty() || !EsmHA_Offer.strs(c.get('memberIds')).isEmpty())) out.add(c);
        }
        return out;
    }

    Map<String, Object> preview(String quoteId, Map<String, Object> cart) {
        List<Map<String, Object>> cs = configs(cart);
        if (cs.isEmpty()) throw new EsmHarness.HarnessException('The working cart has no locations to apply to.');
        Decimal rec = 0, one = 0, recNow = 0, oneNow = 0;
        for (AggregateResult ar : [SELECT SUM(vlocity_cmt__EffectiveRecurringTotal__c) r, SUM(vlocity_cmt__EffectiveOneTimeTotal__c) o FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) {
            recNow = nz((Decimal) ar.get('r')); oneNow = nz((Decimal) ar.get('o'));
        }
        List<Object> items = new List<Object>(), facts = new List<Object>();
        Integer locations = 0, products = 0;
        for (Map<String, Object> c : cs) {
            String cartId = String.valueOf(c.get('cartId'));
            List<String> groups = EsmHA_Offer.strs(c.get('groupIds')), members = EsmHA_Offer.strs(c.get('memberIds'));
            Map<String, Integer> sizes = groups.isEmpty() ? new Map<String, Integer>() : EsmCartApi.groupSizes(quoteId, String.join(groups, ','));
            Integer n = members.size();
            for (String g : groups) n += sizes.containsKey(g) ? Math.max(1, sizes.get(g)) : 1;
            Decimal cRec = 0, cOne = 0;
            List<String> names = new List<String>(), productIds = new List<String>(), qtyNote = new List<String>();
            for (QuoteLineItem l : [SELECT Product2Id, Product2.Name, Quantity, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
                                    FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c]) {
                Decimal q = l.Quantity == null || l.Quantity == 0 ? 1 : l.Quantity;
                cRec += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); cOne += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c);   // for one location, at the quantity chosen in the cart
                if (q > 1) qtyNote.add(l.Product2.Name + ' × ' + q.stripTrailingZeros().toPlainString() + ' per site');
                names.add(l.Product2.Name); productIds.add(l.Product2Id);
            }
            if (names.isEmpty()) throw new EsmHarness.HarnessException('A working cart is empty: add a product or template, or remove that configuration.');
            rec += cRec * n; one += cOne * n; locations += n; products += names.size();
            String place = String.isNotBlank(String.valueOf(c.get('label'))) && c.get('label') != null ? String.valueOf(c.get('label')) : n + ' location' + (n == 1 ? '' : 's');
            facts.add(String.join(names, ', ') + ' → ' + place + ': ' + money(cRec) + ' a month each' + (cOne > 0 ? ', ' + money(cOne) + ' one-time' : ''));
            if (!qtyNote.isEmpty()) facts.add('Quantity: ' + String.join(qtyNote, ', ') + (groups.isEmpty() ? '' : '; a group gets group size × that quantity'));
            if (c.get('leftOut') != null && String.valueOf(c.get('leftOut')) != '0') facts.add(String.valueOf(c.get('leftOut')) + ' location(s) left out by ESM\'s eligibility rules' + (c.get('why') == null ? '' : ': ' + c.get('why')));
            items.add(new Map<String, Object>{ 'cartId' => cartId, 'name' => c.get('name'), 'groupIds' => groups, 'memberIds' => members, 'productIds' => productIds, 'products' => names,
                'locations' => n, 'recurringEach' => cRec.setScale(2), 'oneTimeEach' => cOne.setScale(2), 'batch' => members.size() > EsmHarnessSettings.get().batchApplyOver });
        }
        // discount changes made in the cart go with it, in the same change
        Map<String, Object> disc = EsmHA_Offer.mapOf(cart.get('discounts'));
        for (Object o : disc.get('add') instanceof List<Object> ? (List<Object>) disc.get('add') : new List<Object>()) { Map<String, Object> d = EsmHA_Offer.mapOf(o);
            facts.add('Adds the quote discount ' + d.get('name') + (d.get('templateId') == null ? ' (goes to approval)' : '')); }
        for (Object o : disc.get('remove') instanceof List<Object> ? (List<Object>) disc.get('remove') : new List<Object>()) facts.add('Removes the quote discount ' + EsmHA_Offer.mapOf(o).get('name'));
        facts.add('ESM copies each cart with its settings, promotions and adjustments; a whole group gets one line for the group');
        facts.add('Undo removes the lines this change adds' + (disc.isEmpty() || (EsmHA_Offer.strs(disc.get('add')).isEmpty() && EsmHA_Offer.strs(disc.get('remove')).isEmpty()) ? '' : ' and reverses the discount changes (a discount put back goes to approval again)'));
        return new Map<String, Object>{ 'kind' => 'cart',
            'title' => 'Add ' + products + ' product' + (products == 1 ? '' : 's') + ' to ' + locations + ' location' + (locations == 1 ? '' : 's'),
            'facts' => facts, 'items' => items, 'locations' => locations,
            'monthlyBefore' => recNow, 'monthlyAfter' => (recNow + rec).setScale(2), 'oneTimeBefore' => oneNow, 'oneTimeAfter' => (oneNow + one).setScale(2) };
    }

    Map<String, Object> applyOne(String quoteId, Map<String, Object> item) {
        Datetime started = System.now().addSeconds(-5);
        List<String> groups = EsmHA_Offer.strs(item.get('groupIds')), members = EsmHA_Offer.strs(item.get('memberIds'));
        Map<String, Object> out = E.applyCart(quoteId, String.valueOf(item.get('cartId')), groups, members, item.get('batch') == true);
        return new Map<String, Object>{ 'applied' => true, 'startedAt' => started.getTime(), 'groups' => groups.size(), 'sites' => members.size(), 'backgroundJob' => out.get('AddToMemberJobId') };
    }

    /** The root lines of this cart's products that this change added (on the quote, by this person, since it started applying). */
    Map<String, Object> removeOne(String quoteId, Map<String, Object> item, Map<String, Object> result) {
        Set<Id> productIds = new Set<Id>();
        for (String p : EsmHA_Offer.strs(item.get('productIds'))) productIds.add((Id) p);
        Datetime since = result.get('startedAt') == null ? System.now().addHours(-2) : Datetime.newInstance(Long.valueOf(String.valueOf(result.get('startedAt'))));
        Id me = UserInfo.getUserId();
        List<String> roots = new List<String>();
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :productIds AND vlocity_cmt__ParentItemId__c = null AND CreatedDate >= :since AND CreatedById = :me WITH USER_MODE LIMIT 5000]) roots.add(l.Id);
        if (!roots.isEmpty()) E.deleteLines(quoteId, roots);
        return new Map<String, Object>{ 'removed' => roots.size() };
    }

    /** The cart's discount changes on the quote (or, for undo, the reverse: added ones removed, removed ones put back), then ESM reprices. */
    Map<String, Object> discounts(String quoteId, Map<String, Object> disc, Boolean reverse) {
        List<Object> add = disc.get('add') instanceof List<Object> ? (List<Object>) disc.get('add') : new List<Object>();
        List<Object> rem = disc.get('remove') instanceof List<Object> ? (List<Object>) disc.get('remove') : new List<Object>();
        if (add.isEmpty() && rem.isEmpty()) return new Map<String, Object>{ 'removed' => reverse ? 0 : tidy(quoteId) };
        List<Object> names = new List<Object>();
        for (Object o : reverse ? add : rem) names.add(EsmHA_Offer.mapOf(o).get('name'));
        List<String> removedNames = new List<String>();
        if (!reverse) for (vlocity_cmt__QuoteDiscount__c q : [SELECT Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name IN :new List<String>((List<String>) JSON.deserialize(JSON.serialize(names), List<String>.class)) WITH USER_MODE]) removedNames.add(q.Name);
        Map<String, Object> r = EsmCartApi.syncDiscounts(new Map<String, Object>{ 'quoteId' => quoteId, 'add' => reverse ? rem : add, 'remove' => names });
        try { E.startReprice(quoteId); } catch (Exception e) { }
        Map<String, Object> out = new Map<String, Object>(r); out.put('removedNames', removedNames);
        return out;
    }

    Integer tidy(String quoteId) {
        try { return EsmCartApi.removeCopiedDuplicates(quoteId); } catch (Exception e) { return 0; }
    }

    Map<String, Object> verify(String quoteId, Map<String, Object> preview, Object appliedObj) {
        List<Object> items = preview.get('items') instanceof List<Object> ? (List<Object>) preview.get('items') : new List<Object>();
        List<Object> applied = appliedObj instanceof List<Object> ? (List<Object>) appliedObj : new List<Object>();
        Boolean ok = true; List<String> parts = new List<String>(); Boolean running = false;
        for (Integer i = 0; i < items.size(); i++) {
            Map<String, Object> it = (Map<String, Object>) items[i];
            Map<String, Object> res = i < applied.size() ? EsmHA_Offer.mapOf(applied[i]) : new Map<String, Object>();
            Set<Id> productIds = new Set<Id>();
            for (String p : EsmHA_Offer.strs(it.get('productIds'))) productIds.add((Id) p);
            Datetime since = res.get('startedAt') == null ? System.now().addHours(-2) : Datetime.newInstance(Long.valueOf(String.valueOf(res.get('startedAt'))));
            List<String> groups = EsmHA_Offer.strs(it.get('groupIds')), members = EsmHA_Offer.strs(it.get('memberIds'));
            Integer onGroups = groups.isEmpty() ? 0 : [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :productIds AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :groups AND CreatedDate >= :since WITH USER_MODE];
            Integer onSites = members.isEmpty() ? 0 : [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :productIds AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c IN :members AND CreatedDate >= :since WITH USER_MODE];
            Boolean bg = it.get('batch') == true;
            if (bg) { try { running = running || E.asyncRunning(quoteId); } catch (Exception e) { } }
            Integer want = productIds.size();
            if (onGroups < groups.size() * want || (onSites < members.size() * want && !bg)) ok = false;
            parts.add(String.join(EsmHA_Offer.strs(it.get('products')), ', ') + ': ' + (groups.isEmpty() ? '' : onGroups + ' line(s) on ' + groups.size() + ' group(s)' + (members.isEmpty() ? '' : ', '))
                + (members.isEmpty() ? '' : onSites + ' line(s) on ' + members.size() + ' location(s)' + (bg ? ' (ESM copies the rest in the background)' : '')));
        }
        return new Map<String, Object>{ 'ok' => ok, 'esmStillCopying' => running, 'details' => String.join(parts, ' · ') };
    }

    Map<String, Object> discard(String quoteId, Map<String, Object> cart) {
        Integer n = 0;
        for (Map<String, Object> c : configs(cart)) {
            String cid = String.valueOf(c.get('cartId'));
            List<Quote> wc = [SELECT Id FROM Quote WHERE Id = :cid AND RecordType.DeveloperName = 'WorkingCart' WITH USER_MODE LIMIT 1];
            if (!wc.isEmpty()) { try { E.discardCart(quoteId, wc[0].Id); n++; } catch (Exception e) { } }
        }
        return new Map<String, Object>{ 'discarded' => n };
    }

    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
    static String money(Decimal d) { return EsmHarnessSettings.money(d.setScale(2)); }
}
