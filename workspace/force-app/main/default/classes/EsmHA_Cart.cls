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
            when 'editPreview' { return editPreview(quoteId, EsmHA_Offer.mapOf(input.get('cart'))); }
            when 'editSave' { return editSave(quoteId, EsmHA_Offer.mapOf(input.get('preview'))); }
            when 'editRevert' { return editRevert(quoteId, EsmHA_Offer.mapOf(input.get('preview')), EsmHA_Offer.mapOf(input.get('saved'))); }
            when 'editVerify' { return editVerify(quoteId, EsmHA_Offer.mapOf(input.get('preview')), EsmHA_Offer.mapOf(input.get('saved'))); }
            when 'editDiscard' { return editDiscard(quoteId, EsmHA_Offer.mapOf(input.get('cart')), EsmHA_Offer.mapOf(input.get('preview'))); }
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
            for (QuoteLineItem l : [SELECT Product2Id, Product2.Name, Quantity, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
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

    /* ---------------------------------------------------------------- lines already on the quote, edited in the working cart */

    /** What the edited cart changes: the lines now and as edited. ESM keeps an untouched copy of the original lines, which Undo puts back. */
    Map<String, Object> editPreview(String quoteId, Map<String, Object> cart) {
        String cartId = String.valueOf(cart.get('cartId'));
        List<String> rootIds = EsmHA_Offer.strs(cart.get('rootIds'));
        if (String.isBlank(cartId) || rootIds.isEmpty()) throw new EsmHarness.HarnessException('Open a line in the working cart first.');
        Decimal recOld = 0, otOld = 0, recNew = 0, otNew = 0, recNow = 0, otNow = 0;
        Set<String> names = new Set<String>(), productIds = new Set<String>(), places = new Set<String>();
        // ESM's save also changes the other lines that came from the same copy (same root reference): they are part of the change
        Set<String> refs = new Set<String>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :rootIds AND QuoteId = :quoteId WITH USER_MODE]) if (l.vlocity_cmt__RootItemId__c != null) refs.add(l.vlocity_cmt__RootItemId__c);
        List<String> allRoots = new List<String>(rootIds);
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__RootItemId__c IN :refs AND Id NOT IN :rootIds WITH USER_MODE]) allRoots.add(l.Id);
        // a quote-group line takes its quantity from the group size (ESM keeps it on save); the cart holds it once, so the cart's price is per unit
        Map<String, Decimal> qtyOnQuote = new Map<String, Decimal>();
        Integer siteCount = 0;
        for (QuoteLineItem l : [SELECT Product2Id, Product2.Name, Quantity, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c
                                FROM QuoteLineItem WHERE Id IN :allRoots AND QuoteId = :quoteId WITH USER_MODE]) {
            recOld += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); otOld += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c);
            qtyOnQuote.put(l.Product2Id, (qtyOnQuote.containsKey(l.Product2Id) ? qtyOnQuote.get(l.Product2Id) : 0) + (l.Quantity == null ? 1 : l.Quantity));
            siteCount += l.vlocity_cmt__QuoteGroupId__c != null && l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c != null ? Integer.valueOf(l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c) : 1;
            names.add(l.Product2.Name); productIds.add(l.Product2Id);
            places.add(l.vlocity_cmt__QuoteGroupId__r.Name != null ? l.vlocity_cmt__QuoteGroupId__r.Name + ' (group)' : l.vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c != null ? l.vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c : l.vlocity_cmt__QuoteMemberId__r.Name);
        }
        if (names.isEmpty()) throw new EsmHarness.HarnessException('Those lines are no longer on the quote.');
        Map<String, Decimal> qtyInCart = new Map<String, Decimal>();
        List<QuoteLineItem> cartRoots = [SELECT Product2Id, Quantity, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE];
        for (QuoteLineItem l : cartRoots) qtyInCart.put(l.Product2Id, (qtyInCart.containsKey(l.Product2Id) ? qtyInCart.get(l.Product2Id) : 0) + (l.Quantity == null ? 1 : l.Quantity));
        for (QuoteLineItem l : cartRoots) {
            // scaled to the quantity the line has on the quote (the group size), as ESM saves it
            Decimal f = qtyOnQuote.containsKey(l.Product2Id) && qtyInCart.get(l.Product2Id) > 0 && qtyOnQuote.get(l.Product2Id) > qtyInCart.get(l.Product2Id) ? qtyOnQuote.get(l.Product2Id) / qtyInCart.get(l.Product2Id) : 1;
            recNew += nz(l.vlocity_cmt__EffectiveRecurringTotal__c) * f; otNew += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c) * f; productIds.add(l.Product2Id);
        }
        for (AggregateResult ar : [SELECT SUM(vlocity_cmt__EffectiveRecurringTotal__c) r, SUM(vlocity_cmt__EffectiveOneTimeTotal__c) o FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) { recNow = nz((Decimal) ar.get('r')); otNow = nz((Decimal) ar.get('o')); }
        String backup = E.openForEdit(quoteId, rootIds);
        String what = String.join(new List<String>(names), ', '), at = String.join(new List<String>(places), ', ');
        return new Map<String, Object>{ 'kind' => 'edit', 'title' => 'Save the changes to ' + what + (String.isBlank(at) ? '' : ' at ' + at),
            'facts' => new List<Object>{ what + ': ' + money(recOld) + ' → ' + money(recNew) + ' a month' + (otOld != otNew ? ', one-time ' + money(otOld) + ' → ' + money(otNew) : '') + settingsChanged(quoteId, cartId, rootIds),
                'ESM replaces the line' + (rootIds.size() == 1 ? '' : 's') + ' with the version edited in the working cart (settings, quantity, adjustments, promotions)' + cartExtras(quoteId, cartId),
                'Undo puts the original back: ESM keeps an untouched copy of it' },
            'monthlyBefore' => recNow, 'monthlyAfter' => (recNow - recOld + recNew).setScale(2), 'oneTimeBefore' => otNow, 'oneTimeAfter' => (otNow - otOld + otNew).setScale(2),
            'editCartId' => cartId, 'backupCartId' => backup, 'rootIds' => rootIds, 'allRootIds' => allRoots, 'productIds' => new List<String>(productIds), 'locations' => siteCount };
    }

    /** What else the edit cart carries to the quote: its manual price adjustments and the quote discounts added in it. */
    @TestVisible static String cartExtras(String quoteId, String cartId) {
        try {
            Integer adj = [SELECT COUNT() FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteId__c = :cartId AND vlocity_cmt__Source__c = 'Agent' AND vlocity_cmt__QuoteItemId__c != null WITH USER_MODE];
            Set<String> onQuote = new Set<String>();
            for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE]) onQuote.add(d.Name);
            List<String> disc = new List<String>();
            for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :cartId AND vlocity_cmt__DiscountTemplateId__c != null WITH USER_MODE]) if (!onQuote.contains(d.Name)) disc.add(d.Name);
            String out = '';
            if (adj > 0) out += '; keeps ' + adj + ' price adjustment' + (adj == 1 ? '' : 's');
            if (!disc.isEmpty()) out += '; adds the quote discount' + (disc.size() == 1 ? ' ' : 's ') + String.join(disc, ', ');
            return out;
        } catch (Exception e) { return ''; }
    }

    /** The settings that differ between the line on the quote and the edited one, as the person sees them ("Resilience: Dual → Single"). */
    @TestVisible static String settingsChanged(String quoteId, String cartId, List<String> rootIds) {
        try {
            Map<String, String> before = new Map<String, String>(), after = new Map<String, String>();
            Set<String> ids = new Set<String>(rootIds);
            for (Object o : (List<Object>) EsmHA_Quote.lines(quoteId, null, 100).get('rows')) { Map<String, Object> r = (Map<String, Object>) o; if (ids.contains(String.valueOf(r.get('lineId')))) put(before, String.valueOf(r.get('settings'))); }
            for (Object o : (List<Object>) EsmHA_Quote.lines(cartId, null, 100).get('rows')) put(after, String.valueOf(((Map<String, Object>) o).get('settings')));
            List<String> diff = new List<String>();
            for (String k : after.keySet()) if (before.containsKey(k) && before.get(k) != after.get(k)) diff.add(k + ': ' + before.get(k) + ' → ' + after.get(k));
            return diff.isEmpty() ? '' : '; ' + String.join(diff, ', ');
        } catch (Exception e) { return ''; }
    }
    static void put(Map<String, String> m, String settings) {
        if (String.isBlank(settings) || settings == 'null') return;
        for (String p : settings.split(' · ')) if (p.contains(': ')) m.put(p.substringBefore(': '), p.substringAfter(': '));
    }

    Map<String, Object> editSave(String quoteId, Map<String, Object> pv) {
        Datetime started = System.now().addSeconds(-5);
        Map<String, Object> out = E.saveEdit(quoteId, String.valueOf(pv.get('editCartId')), EsmHA_Offer.strs(pv.get('rootIds')));
        return new Map<String, Object>{ 'startedAt' => started.getTime(), 'newRootIds' => newRoots(quoteId, pv, started), 'warning' => out.get('warning'),
            'adjustments' => out.get('adjustments'), 'readjusted' => out.get('readjusted'), 'discountsAdded' => out.get('discountsAdded') };
    }
    List<String> newRoots(String quoteId, Map<String, Object> pv, Datetime since) {
        Set<Id> pids = new Set<Id>(); for (String p : EsmHA_Offer.strs(pv.get('productIds'))) pids.add((Id) p);
        Id me = UserInfo.getUserId(); List<String> out = new List<String>();
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :pids AND vlocity_cmt__ParentItemId__c = null AND CreatedDate >= :since AND CreatedById = :me WITH USER_MODE]) out.add(l.Id);
        return out;
    }
    /** Undo: the untouched copy of the original lines replaces the edited ones, through ESM's edit save again. */
    Map<String, Object> editRevert(String quoteId, Map<String, Object> pv, Map<String, Object> saved) {
        List<String> now = EsmHA_Offer.strs(saved.get('newRootIds'));
        if (now.isEmpty() && saved.get('startedAt') != null) now = newRoots(quoteId, pv, Datetime.newInstance(Long.valueOf(String.valueOf(saved.get('startedAt')))));
        if (now.isEmpty()) throw new EsmHarness.HarnessException('The edited lines are no longer on the quote.');
        E.saveEdit(quoteId, String.valueOf(pv.get('backupCartId')), now);
        // the discounts this edit added go too
        List<String> added = EsmHA_Offer.strs(saved.get('discountsAdded'));
        if (!added.isEmpty()) { try { EsmCartApi.syncDiscounts(new Map<String, Object>{ 'quoteId' => quoteId, 'add' => new List<Object>(), 'remove' => added }); E.startReprice(quoteId); } catch (Exception e) { } }
        return new Map<String, Object>{ 'reverted' => now.size(), 'discountsRemoved' => added.size() };
    }
    Map<String, Object> editVerify(String quoteId, Map<String, Object> pv, Map<String, Object> saved) {
        List<String> old = EsmHA_Offer.strs(pv.get(pv.containsKey('allRootIds') ? 'allRootIds' : 'rootIds')), now = EsmHA_Offer.strs(saved.get('newRootIds'));
        Integer stillOld = [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :old WITH USER_MODE];
        Boolean ok = stillOld == 0 && !now.isEmpty();
        // what the working cart held besides the settings must be on the quote too: its price adjustments and its new discounts
        Integer adj = saved.get('adjustments') == null ? 0 : Integer.valueOf(String.valueOf(saved.get('adjustments')));
        Integer readj = saved.get('readjusted') == null ? 0 : Integer.valueOf(String.valueOf(saved.get('readjusted')));
        List<String> disc = EsmHA_Offer.strs(saved.get('discountsAdded'));
        Integer discOn = disc.isEmpty() ? 0 : [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name IN :disc WITH USER_MODE];
        Boolean carried = readj == adj && discOn == disc.size();
        String details = !ok ? (stillOld > 0 ? 'the original line is still on the quote' : 'ESM did not say which lines it saved')
            : 'the edited version replaced ' + old.size() + ' line' + (old.size() == 1 ? '' : 's')
              + (adj > 0 ? '; ' + readj + ' of ' + adj + ' price adjustment' + (adj == 1 ? '' : 's') + ' kept' : '')
              + (disc.isEmpty() ? '' : '; ' + discOn + ' of ' + disc.size() + ' discount' + (disc.size() == 1 ? '' : 's') + ' on the quote');
        return new Map<String, Object>{ 'ok' => ok && carried, 'details' => details };
    }
    Map<String, Object> editDiscard(String quoteId, Map<String, Object> cart, Map<String, Object> pv) {
        Integer n = 0;
        for (Object c : new List<Object>{ cart.get('cartId'), pv.get('backupCartId') }) {
            if (c == null) continue; String cid = String.valueOf(c);
            if (![SELECT Id FROM Quote WHERE Id = :cid AND RecordType.DeveloperName = 'WorkingCart' WITH USER_MODE].isEmpty()) { try { E.discardCart(quoteId, cid); n++; } catch (Exception e) { } }
        }
        return new Map<String, Object>{ 'discarded' => n };
    }

    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
    static String money(Decimal d) { return EsmHarnessSettings.money(d.setScale(2)); }
}
