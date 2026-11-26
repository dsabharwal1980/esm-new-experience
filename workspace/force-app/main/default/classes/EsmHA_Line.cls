/**
 * Harness adapter: changes to lines already on the quote, through ESM's standard cart operations (as the app's screens did them).
 *   find:    lines (an offer or component by name, optionally at some sites), component (a product to add under a bundle),
 *            promotion (applied on the quote), pendingDiscount (waiting for this approver)
 *   preview: quantityPreview, componentPreview, adjustmentPreview, promotionPreview, decisionPreview
 *   apply:   setQuantity (undo: restoreQuantity), addComponent (undo: removeComponents), adjust (undo: removeAdjustments),
 *            removePromotion (undo: reapplyPromotion), decide (no undo: an approval decision stands)
 *   verify:  verifyQuantity, verifyComponents, verifyAdjusted, verifyPromotionGone, verifyDecision
 */
public with sharing class EsmHA_Line implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }
    @TestVisible static final Integer MAX_LINES = 50;

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        Map<String, Object> lines = EsmHA_Offer.mapOf(input.get('lines'));
        switch on op {
            when 'lines' { return findLines(quoteId, str(input.get('item')), EsmHA_Offer.mapOf(input.get('sites')), input.get('forQuantity') == true, str(input.get('only'))); }
            when 'component' { return findComponent(quoteId, str(input.get('component'))); }
            when 'promotion' { return findPromotion(quoteId, str(input.get('promotion'))); }
            when 'pendingDiscount' { return findPending(quoteId, str(input.get('discount'))); }
            when 'quantityPreview' { return quantityPreview(lines, EsmHarness.toDecimal(input.get('quantity'))); }
            when 'componentPreview' { return componentPreview(lines, EsmHA_Offer.mapOf(input.get('component'))); }
            when 'adjustmentPreview' { return adjustmentPreview(quoteId, lines, input); }
            when 'promotionPreview' { Map<String, Object> p = EsmHA_Offer.mapOf(input.get('promotion'));
                return new Map<String, Object>{ 'kind' => 'removePromotion', 'title' => 'Remove the promotion ' + p.get('name'), 'facts' => new List<Object>{
                    'ESM removes ' + p.get('name') + ' from the ' + p.get('lines') + ' line' + (p.get('lines') == 1 ? '' : 's') + ' it covers, and reprices the quote',
                    'Prices go back to what they are without it', 'Undo applies the promotion again through ESM' } }; }
            when 'decisionPreview' { return decisionPreview(EsmHA_Offer.mapOf(input.get('discount')), str(input.get('decision')), str(input.get('comments'))); }
            when 'setQuantity' { return setQuantity(quoteId, lines, EsmHarness.toDecimal(input.get('quantity'))); }
            when 'restoreQuantity' { return restoreQuantity(quoteId, EsmHA_Offer.mapOf(input.get('changed'))); }
            when 'addComponent' { return addComponent(quoteId, lines, EsmHA_Offer.mapOf(input.get('component'))); }
            when 'removeComponents' { return removeComponents(quoteId, EsmHA_Offer.mapOf(input.get('added'))); }
            when 'adjust' { return adjust(quoteId, lines, input); }
            when 'removeAdjustments' { return removeAdjustments(quoteId, EsmHA_Offer.mapOf(input.get('adjusted'))); }
            when 'removePromotion' { return removePromotion(quoteId, EsmHA_Offer.mapOf(input.get('promotion'))); }
            when 'reapplyPromotion' { Map<String, Object> r = EsmHA_Offer.mapOf(input.get('removed'));
                E.applyQuotePromotion(quoteId, str(r.get('promotionId'))); return new Map<String, Object>{ 'reapplied' => true }; }
            when 'decide' { Map<String, Object> d = EsmHA_Offer.mapOf(input.get('discount'));
                E.decideDiscount(quoteId, str(d.get('id')), str(input.get('decision')) == 'Reject' ? 'Reject' : 'Approve', str(input.get('comments'))); return new Map<String, Object>{ 'decided' => input.get('decision') }; }
            when 'verifyQuantity' { return verifyQuantity(EsmHA_Offer.mapOf(input.get('changed')), EsmHarness.toDecimal(input.get('quantity'))); }
            when 'verifyComponents' { Map<String, Object> a = EsmHA_Offer.mapOf(input.get('added')); Integer n = EsmHA_Offer.strs(a.get('lineIds')).size();
                return new Map<String, Object>{ 'ok' => n > 0, 'details' => n > 0 ? 'ESM added ' + a.get('name') + ' to ' + n + ' bundle' + (n == 1 ? '' : 's') : 'ESM added nothing' }; }
            when 'verifyAdjusted' { Map<String, Object> a = EsmHA_Offer.mapOf(input.get('adjusted')); Integer n = EsmHA_Offer.strs(a.get('adjustmentIds')).size();
                return new Map<String, Object>{ 'ok' => n > 0, 'details' => n > 0 ? 'ESM recorded ' + n + ' price adjustment' + (n == 1 ? '' : 's') + ' on ' + a.get('lines') + ' line' + (a.get('lines') == 1 ? '' : 's') : 'ESM recorded no price adjustment' }; }
            when 'verifyPromotionGone' { Map<String, Object> p = EsmHA_Offer.mapOf(input.get('promotion')); String id = str(p.get('id'));
                Boolean gone = [SELECT COUNT() FROM vlocity_cmt__QuoteAppliedPromotion__c WHERE Id = :id WITH USER_MODE] == 0;
                return new Map<String, Object>{ 'ok' => gone, 'details' => gone ? p.get('name') + ' is no longer on the quote' : p.get('name') + ' is still applied' }; }
            when 'verifyDecision' { Map<String, Object> d = EsmHA_Offer.mapOf(input.get('discount')); String id = str(d.get('id'));
                List<vlocity_cmt__QuoteDiscount__c> ds = [SELECT Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :id WITH USER_MODE];
                return new Map<String, Object>{ 'ok' => !ds.isEmpty(), 'details' => ds.isEmpty() ? 'The discount is gone' : ds[0].Name + ': ' + ds[0].vlocity_cmt__ApprovalStatus__c }; }
        }
        throw new EsmHarness.HarnessException('EsmHA_Line has no operation ' + op);
    }

    /* ================================================================ find */

    /** Lines of an offer or component (by name) on the quote, optionally at some sites. Quantity skips quote-group lines (ESM sets those from the group size). */
    Map<String, Object> findLines(String quoteId, String item, Map<String, Object> sites, Boolean forQuantity, String only) {
        if (String.isBlank(item)) return question('Clarify', 'item', 'Which offer or component?', new List<Object>());
        List<String> memberIds = String.isBlank(only) ? new List<String>() : EsmHA_Offer.strs(sites.get('memberIds'));
        List<String> groupIds = String.isBlank(only) ? new List<String>() : EsmHA_Offer.strs(sites.get('groupIds'));
        Boolean scoped = !memberIds.isEmpty() || !groupIds.isEmpty();
        String w = item.trim();
        List<QuoteLineItem> all = [SELECT Id, Product2Id, Product2.Name, Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c,
                                          vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__RecurringCharge__c, vlocity_cmt__OneTimeCharge__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
                                   FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2.Name LIKE :('%' + w + '%') WITH USER_MODE LIMIT 2000];
        Set<String> names = new Set<String>();
        for (QuoteLineItem l : all) names.add(l.Product2.Name);
        String exact = null;
        for (String n : names) if (n.equalsIgnoreCase(w)) exact = n;
        if (exact == null && names.size() > 1) {
            List<Object> options = new List<Object>();
            for (String n : names) options.add(new Map<String, Object>{ 'label' => n, 'value' => n });
            return question('Clarify', 'item', 'Which do you mean by "' + item + '"?', options);
        }
        if (names.isEmpty()) return question('Fix', 'item', '"' + item + '" is not on this quote.', new List<Object>());
        String name = exact != null ? exact : new List<String>(names)[0];
        // the root line of each line, for its site
        Set<String> refs = new Set<String>();
        for (QuoteLineItem l : all) if (l.vlocity_cmt__RootItemId__c != null) refs.add(l.vlocity_cmt__RootItemId__c);
        Map<String, QuoteLineItem> rootByRef = new Map<String, QuoteLineItem>();
        for (QuoteLineItem r : [SELECT Id, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c FROM QuoteLineItem
                                WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__AssetReferenceId__c IN :refs WITH USER_MODE LIMIT 5000]) rootByRef.put(r.vlocity_cmt__AssetReferenceId__c, r);
        List<Object> out = new List<Object>(); Integer skipped = 0; Decimal rec = 0, one = 0, ownRec = 0, ownOne = 0;
        for (QuoteLineItem l : all) {
            if (l.Product2.Name != name) continue;
            QuoteLineItem root = l.vlocity_cmt__ParentItemId__c == null ? l : rootByRef.get(l.vlocity_cmt__RootItemId__c);
            if (root == null) continue;
            if (scoped && !(memberIds.contains(root.vlocity_cmt__QuoteMemberId__c) || groupIds.contains(root.vlocity_cmt__QuoteGroupId__c))) continue;
            if (forQuantity && l.vlocity_cmt__ParentItemId__c == null && l.vlocity_cmt__QuoteGroupId__c != null) { skipped++; continue; }
            out.add(new Map<String, Object>{ 'id' => l.Id, 'rootId' => root.Id, 'isRoot' => l.vlocity_cmt__ParentItemId__c == null, 'quantity' => l.Quantity,
                'recurring' => nz(l.vlocity_cmt__EffectiveRecurringTotal__c), 'oneTime' => nz(l.vlocity_cmt__EffectiveOneTimeTotal__c) });
            rec += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); one += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c);
            Decimal q = l.Quantity == null ? 1 : l.Quantity; ownRec += nz(l.vlocity_cmt__RecurringCharge__c) * q; ownOne += nz(l.vlocity_cmt__OneTimeCharge__c) * q;
        }
        if (out.isEmpty()) return question('Fix', 'item', skipped > 0 ? name + ' is only on quote-group lines here; ESM sets their quantity from the group size.' : name + ' is not on those sites.', new List<Object>());
        if (out.size() > MAX_LINES) return question('Restructure', 'sites', out.size() + ' lines is more than ' + MAX_LINES + ' at once. Which sites first?', new List<Object>());
        return new Map<String, Object>{ 'name' => name, 'lines' => out, 'count' => out.size(), 'skippedGroupLines' => skipped, 'recurring' => rec, 'oneTime' => one, 'ownRecurring' => ownRec, 'ownOneTime' => ownOne,
            'where' => scoped ? str(sites.get('label')) : 'the whole quote', 'label' => out.size() + ' ' + name + ' line' + (out.size() == 1 ? '' : 's') };
    }

    Map<String, Object> findComponent(String quoteId, String words) {
        if (String.isBlank(words)) return question('Clarify', 'component', 'Which component?', new List<Object>());
        Quote q = [SELECT Pricebook2Id FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        List<PricebookEntry> pbes = [SELECT Id, Product2Id, Product2.Name FROM PricebookEntry WHERE Pricebook2Id = :q.Pricebook2Id AND IsActive = true AND Product2.Name LIKE :('%' + words.trim() + '%') WITH USER_MODE LIMIT 10];
        for (PricebookEntry p : pbes) if (p.Product2.Name.equalsIgnoreCase(words.trim())) return new Map<String, Object>{ 'pricebookEntryId' => p.Id, 'productId' => p.Product2Id, 'name' => p.Product2.Name, 'label' => p.Product2.Name };
        if (pbes.size() == 1) return new Map<String, Object>{ 'pricebookEntryId' => pbes[0].Id, 'productId' => pbes[0].Product2Id, 'name' => pbes[0].Product2.Name, 'label' => pbes[0].Product2.Name };
        List<Object> options = new List<Object>();
        for (PricebookEntry p : pbes) options.add(new Map<String, Object>{ 'label' => p.Product2.Name, 'value' => p.Product2.Name });
        return question(options.isEmpty() ? 'Fix' : 'Clarify', 'component', options.isEmpty() ? '"' + words + '" is not on this quote\'s price list.' : 'Which component do you mean by "' + words + '"?', options);
    }

    Map<String, Object> findPromotion(String quoteId, String words) {
        String w = words == null ? '' : words.trim().toLowerCase();
        List<vlocity_cmt__QuoteAppliedPromotion__c> all = [SELECT Id, vlocity_cmt__PromotionId__c, vlocity_cmt__PromotionId__r.Name FROM vlocity_cmt__QuoteAppliedPromotion__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__PromotionId__c != null WITH USER_MODE LIMIT 50];
        if (all.isEmpty()) return question('Fix', 'promotion', 'No promotion is applied on this quote.', new List<Object>());
        Map<Id, Integer> linesOf = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteAppliedPromotionId__c a, COUNT(Id) n FROM vlocity_cmt__QuoteAppliedPromotionItem__c WHERE vlocity_cmt__QuoteAppliedPromotionId__c IN :all WITH USER_MODE GROUP BY vlocity_cmt__QuoteAppliedPromotionId__c])
            linesOf.put((Id) ar.get('a'), (Integer) ar.get('n'));
        List<vlocity_cmt__QuoteAppliedPromotion__c> hits = new List<vlocity_cmt__QuoteAppliedPromotion__c>();
        for (vlocity_cmt__QuoteAppliedPromotion__c a : all) if (String.isBlank(w) || String.valueOf(a.vlocity_cmt__PromotionId__r.Name).toLowerCase().contains(w)) hits.add(a);
        if (hits.size() == 1) { vlocity_cmt__QuoteAppliedPromotion__c a = hits[0];
            return new Map<String, Object>{ 'id' => a.Id, 'promotionId' => a.vlocity_cmt__PromotionId__c, 'name' => a.vlocity_cmt__PromotionId__r.Name, 'lines' => linesOf.containsKey(a.Id) ? linesOf.get(a.Id) : 0, 'label' => a.vlocity_cmt__PromotionId__r.Name }; }
        List<Object> options = new List<Object>();
        for (vlocity_cmt__QuoteAppliedPromotion__c a : hits.isEmpty() ? all : hits) options.add(new Map<String, Object>{ 'label' => a.vlocity_cmt__PromotionId__r.Name, 'value' => a.vlocity_cmt__PromotionId__r.Name, 'detail' => (linesOf.containsKey(a.Id) ? linesOf.get(a.Id) : 0) + ' lines' });
        return question('Clarify', 'promotion', 'Which promotion?', options);
    }

    /** A discount waiting for approval that this person can decide (an open approval item assigned to them). */
    Map<String, Object> findPending(String quoteId, String words) {
        Map<Id, vlocity_cmt__QuoteDiscount__c> pending = new Map<Id, vlocity_cmt__QuoteDiscount__c>([SELECT Id, Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ApprovalStatus__c IN ('Pending', 'Submitted') WITH USER_MODE LIMIT 50]);
        Set<Id> mine = new Set<Id>();
        for (ProcessInstanceWorkitem w : [SELECT ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :pending.keySet() AND ActorId = :UserInfo.getUserId()]) mine.add(w.ProcessInstance.TargetObjectId);
        if (mine.isEmpty()) return question('Fix', 'discount', pending.isEmpty() ? 'No discount on this quote is waiting for approval.' : 'The discounts waiting here are not assigned to you to approve.', new List<Object>());
        String w = words == null ? '' : words.trim().toLowerCase();
        List<vlocity_cmt__QuoteDiscount__c> hits = new List<vlocity_cmt__QuoteDiscount__c>();
        for (Id id : mine) if (String.isBlank(w) || pending.get(id).Name.toLowerCase().contains(w)) hits.add(pending.get(id));
        if (hits.size() == 1) return new Map<String, Object>{ 'id' => hits[0].Id, 'name' => hits[0].Name, 'label' => hits[0].Name };
        List<Object> options = new List<Object>();
        for (Id id : mine) options.add(new Map<String, Object>{ 'label' => pending.get(id).Name, 'value' => pending.get(id).Name });
        return question('Clarify', 'discount', 'Which discount?', options);
    }

    /* ================================================================ preview */

    Map<String, Object> quantityPreview(Map<String, Object> lines, Decimal qty) {
        if (qty == null || qty < 1) throw new EsmHarness.HarnessException('The quantity must be 1 or more.');
        Decimal before = 0, after = 0;
        for (Object o : (List<Object>) lines.get('lines')) { Map<String, Object> l = (Map<String, Object>) o;
            Decimal q = nz(EsmHarness.toDecimal(l.get('quantity'))); Decimal r = nz(EsmHarness.toDecimal(l.get('recurring')));
            before += r; after += q == 0 ? r : r / q * qty; }
        Integer n = Integer.valueOf(lines.get('count'));
        List<Object> facts = new List<Object>{ 'ESM sets ' + lines.get('name') + ' to quantity ' + qty.stripTrailingZeros().toPlainString() + ' on ' + n + ' line' + (n == 1 ? '' : 's') + ' (' + lines.get('where') + ')',
            'ESM checks the configuration and reprices; the amount after is an estimate until then', 'Undo puts the old quantities back' };
        if (Integer.valueOf(lines.get('skippedGroupLines')) > 0) facts.add(1, lines.get('skippedGroupLines') + ' quote-group line(s) left out: ESM sets those from the group size');
        return new Map<String, Object>{ 'kind' => 'quantity', 'title' => 'Quantity ' + qty.stripTrailingZeros().toPlainString() + ' for ' + lines.get('name'), 'monthlyBefore' => before, 'monthlyAfter' => after.setScale(2), 'facts' => facts };
    }

    Map<String, Object> componentPreview(Map<String, Object> lines, Map<String, Object> comp) {
        Set<String> roots = rootsOf(lines);
        return new Map<String, Object>{ 'kind' => 'component', 'title' => 'Add ' + comp.get('name') + ' to ' + roots.size() + ' ' + lines.get('name') + ' bundle' + (roots.size() == 1 ? '' : 's'),
            'facts' => new List<Object>{ 'ESM adds ' + comp.get('name') + ' under each bundle (' + lines.get('where') + ')', 'ESM checks the bundle allows it, then prices it', 'Undo removes the components it added' } };
    }

    Map<String, Object> adjustmentPreview(String quoteId, Map<String, Object> lines, Map<String, Object> input) {
        Decimal v = EsmHarness.toDecimal(input.get('value'));
        String method = str(input.get('method')) == 'amount' ? 'amount' : str(input.get('method')) == 'override' ? 'override' : 'percent';
        String charge = str(input.get('charge')) == 'oneTime' ? 'one-time' : 'monthly';
        Decimal base = charge == 'monthly' ? nz(EsmHarness.toDecimal(lines.get('recurring'))) : nz(EsmHarness.toDecimal(lines.get('oneTime')));
        Integer n = Integer.valueOf(lines.get('count'));
        // ESM adjusts each line's own charge (a bundle's components keep theirs), so the change is worked out on that charge
        Decimal own = charge == 'monthly' ? nz(EsmHarness.toDecimal(lines.get('ownRecurring'))) : nz(EsmHarness.toDecimal(lines.get('ownOneTime')));
        Decimal after = base - own + (method == 'percent' ? own * (1 + v / 100) : method == 'amount' ? own + v * n : v * n);
        String how = method == 'percent' ? v.stripTrailingZeros().toPlainString() + '%' : method == 'amount' ? EsmHarnessSettings.money(v) + ' per line' : 'a new price of ' + EsmHarnessSettings.money(v);
        Map<String, Object> out = new Map<String, Object>{ 'kind' => 'adjustment', 'title' => 'Adjust the ' + charge + ' price of ' + lines.get('name') + ' by ' + how,
            'facts' => new List<Object>{ 'ESM adjusts ' + n + ' line' + (n == 1 ? '' : 's') + ' (' + lines.get('where') + '), as in the working cart\'s Adjust price', 'It applies to the ' + charge + ' charge of ' + lines.get('name') + ' itself (' + EsmHarnessSettings.money(own) + ' now); the components in a bundle keep their prices', 'A negative value is a discount, a positive one an upcharge', 'Undo removes the adjustments it added' } };
        if (charge == 'monthly') { out.put('monthlyBefore', base); out.put('monthlyAfter', after.setScale(2)); }
        return out;
    }

    Map<String, Object> decisionPreview(Map<String, Object> d, String decision, String comments) {
        Boolean reject = decision == 'Reject';
        if (reject && String.isBlank(comments)) throw new EsmHarness.HarnessException('Say why the discount is rejected, so the sales user knows what to change.');
        return new Map<String, Object>{ 'kind' => 'decision', 'title' => (reject ? 'Reject ' : 'Approve ') + d.get('name'), 'facts' => new List<Object>{
            reject ? 'The discount goes back to the sales user with your reason: ' + comments : 'The discount is approved; the sales user applies it to the quote',
            'Recorded in the discount\'s approval history', 'An approval decision cannot be undone here' } };
    }

    /* ================================================================ apply and undo */

    Map<String, Object> setQuantity(String quoteId, Map<String, Object> lines, Decimal qty) {
        Map<String, Object> old = new Map<String, Object>(); Map<String, Object> parentOf = new Map<String, Object>();
        for (Object o : (List<Object>) lines.get('lines')) { Map<String, Object> l = (Map<String, Object>) o;
            String id = str(l.get('id')); old.put(id, l.get('quantity')); if (l.get('isRoot') != true) parentOf.put(id, l.get('rootId'));
            E.updateLineField(quoteId, id, l.get('isRoot') == true ? null : str(l.get('rootId')), 'Quantity', qty.stripTrailingZeros().toPlainString()); }
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'old' => old, 'parentOf' => parentOf };
    }

    Map<String, Object> restoreQuantity(String quoteId, Map<String, Object> changed) {
        Map<String, Object> old = EsmHA_Offer.mapOf(changed.get('old')), parentOf = EsmHA_Offer.mapOf(changed.get('parentOf'));
        for (String id : old.keySet()) E.updateLineField(quoteId, id, str(parentOf.get(id)), 'Quantity', EsmHarness.toDecimal(old.get(id)).stripTrailingZeros().toPlainString());
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'restored' => old.size() };
    }

    Map<String, Object> addComponent(String quoteId, Map<String, Object> lines, Map<String, Object> comp) {
        Id productId = (Id) str(comp.get('productId'));
        List<String> roots = new List<String>(rootsOf(lines));
        Set<String> refs = new Set<String>();
        for (QuoteLineItem r : [SELECT vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE Id IN :roots WITH USER_MODE]) refs.add(r.vlocity_cmt__AssetReferenceId__c);
        // the component lines already there, so undo removes only what this change added
        Set<Id> existing = new Map<Id, QuoteLineItem>([SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__RootItemId__c IN :refs AND vlocity_cmt__ParentItemId__c != null WITH USER_MODE]).keySet();
        for (String root : roots) E.addChildItem(quoteId, root, str(comp.get('pricebookEntryId')));
        List<String> added = new List<String>();
        for (QuoteLineItem c : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__RootItemId__c IN :refs AND vlocity_cmt__ParentItemId__c != null AND Id NOT IN :existing WITH USER_MODE]) added.add(c.Id);
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'lineIds' => added, 'name' => comp.get('name') };
    }

    Map<String, Object> removeComponents(String quoteId, Map<String, Object> added) {
        List<String> ids = EsmHA_Offer.strs(added.get('lineIds'));
        for (String id : ids) E.deleteCartItem(quoteId, id);
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'removed' => ids.size() };
    }

    Map<String, Object> adjust(String quoteId, Map<String, Object> lines, Map<String, Object> input) {
        Decimal v = EsmHarness.toDecimal(input.get('value'));
        String m = str(input.get('method'));
        Boolean oneTime = str(input.get('charge')) == 'oneTime';
        List<String> ids = new List<String>();
        for (Object o : (List<Object>) lines.get('lines')) ids.add(str(((Map<String, Object>) o).get('id')));
        Set<Id> before = new Map<Id, vlocity_cmt__QuotePricingAdjustment__c>([SELECT Id FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteItemId__c IN :ids WITH USER_MODE]).keySet();
        for (String id : ids) E.applyAdjustment(quoteId, id, m == 'amount' ? 'Absolute' : m == 'override' ? 'Override' : 'Percent', v, oneTime ? 'vlocity_cmt__OneTimeCharge__c' : 'vlocity_cmt__RecurringCharge__c', oneTime ? 'OT_STD_PRC' : 'REC_MNTH_STD_PRC');
        Map<String, Object> made = new Map<String, Object>();
        for (vlocity_cmt__QuotePricingAdjustment__c a : [SELECT Id, vlocity_cmt__QuoteItemId__c FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteItemId__c IN :ids AND Id NOT IN :before WITH USER_MODE])
            made.put(a.Id, a.vlocity_cmt__QuoteItemId__c);
        return new Map<String, Object>{ 'adjustmentIds' => new List<String>((Set<String>) JSON.deserialize(JSON.serialize(made.keySet()), Set<String>.class)), 'lineOf' => made, 'lines' => ids.size() };
    }

    Map<String, Object> removeAdjustments(String quoteId, Map<String, Object> adjusted) {
        Map<String, Object> lineOf = EsmHA_Offer.mapOf(adjusted.get('lineOf'));
        for (String adj : lineOf.keySet()) E.deleteAdjustment(quoteId, str(lineOf.get(adj)), adj);
        E.priceCart(quoteId);
        return new Map<String, Object>{ 'removed' => lineOf.size() };
    }

    Map<String, Object> removePromotion(String quoteId, Map<String, Object> p) {
        E.deleteAppliedPromotion(quoteId, str(p.get('id')));
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'promotionId' => p.get('promotionId'), 'name' => p.get('name') };
    }

    Map<String, Object> verifyQuantity(Map<String, Object> changed, Decimal qty) {
        List<String> ids = new List<String>(EsmHA_Offer.mapOf(changed.get('old')).keySet());
        Integer ok = [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :ids AND Quantity = :qty WITH USER_MODE];
        return new Map<String, Object>{ 'ok' => ok == ids.size(), 'details' => ok + ' of ' + ids.size() + ' lines have quantity ' + qty.stripTrailingZeros().toPlainString() };
    }

    /* ================================================================ helpers */

    static Set<String> rootsOf(Map<String, Object> lines) {
        Set<String> roots = new Set<String>();
        for (Object o : (List<Object>) lines.get('lines')) roots.add(str(((Map<String, Object>) o).get('rootId')));
        return roots;
    }
    static Map<String, Object> question(String kind, String input, String prompt, List<Object> options) {
        Map<String, Object> q = new Map<String, Object>{ 'kind' => kind, 'input' => input, 'prompt' => prompt, 'options' => options };
        if (!options.isEmpty()) q.put('suggested', ((Map<String, Object>) options[0]).get('value'));
        return new Map<String, Object>{ 'questions' => new List<Object>{ q } };
    }
    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
