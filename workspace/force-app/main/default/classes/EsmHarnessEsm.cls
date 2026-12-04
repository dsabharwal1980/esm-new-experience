/**
 * The ESM services the harness adapters use, in one place: the existing wrappers of the app (EsmCartApi) and coworker (EsmCwEsm and
 * helpers) plus ESM's own procedures. Nothing here prices, validates or configures; ESM does. Replaced in unit tests, where ESM cannot run.
 */
public virtual with sharing class EsmHarnessEsm {
    @TestVisible public static EsmHarnessEsm svc = new EsmHarnessEsm();

    /** Offers on the quote's price list: an exact name on the quote's price list first (fast), otherwise ESM's catalog search. */
    public virtual List<Map<String, Object>> findOffers(String quoteId, String words, Integer max) {
        if (String.isNotBlank(words)) {
            String w = words.trim();
            List<PricebookEntry> pe = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, Product2.Family FROM PricebookEntry
                                       WHERE IsActive = true AND Product2.IsActive = true AND Product2.Name = :w
                                       AND Product2Id IN (SELECT vlocity_cmt__Product2Id__c FROM vlocity_cmt__CatalogProductRelationship__c WHERE vlocity_cmt__IsActive__c = true AND vlocity_cmt__CatalogId__r.vlocity_cmt__IsActive__c = true)
                                       AND Pricebook2Id IN (SELECT Pricebook2Id FROM Quote WHERE Id = :quoteId) WITH USER_MODE LIMIT 2];
            if (pe.size() == 1) return new List<Map<String, Object>>{ new Map<String, Object>{ 'id' => pe[0].Product2Id, 'name' => pe[0].Product2.Name,
                'code' => pe[0].Product2.ProductCode, 'pricebookEntryId' => pe[0].Id, 'family' => pe[0].Product2.Family } };
        }
        return EsmCw_FindProducts.search(quoteId, words, max);
    }
    public virtual Map<String, Object> resolveSettings(Id productId, String text) { return EsmCwSettings.resolve(productId, text); }
    /** Read views reused from ESM and the app: catalog search with list prices, promotions in date, approved cart templates, the customer, and the quote's checks. */
    public virtual List<Map<String, Object>> catalogSearch(String quoteId, String words, Integer max) { return EsmCw_FindProducts.search(quoteId, words, max); }
    public virtual List<Map<String, Object>> promotionsFor(Set<String> offerNames) { return EsmCwPromotions.available(offerNames); }
    public virtual List<Map<String, Object>> templates(String quoteId, String words) { return String.isBlank(words) ? EsmCwTemplates.all(quoteId) : EsmCwTemplates.search(quoteId, words); }
    public virtual Map<String, Object> customer(String quoteId, String product) { return EsmQuoteSetup.account(quoteId, product); }
    /** What needs attention: the defined quote checks, and the process monitors over the event log (EsmProcessInsights). */
    public virtual Map<String, Object> attention(String quoteId) { return skipProcess ? EsmCoworkerApi.insights(quoteId) : withProcess(quoteId, EsmCoworkerApi.insights(quoteId), null); }
    /** Set while many quotes are checked at once: the process findings are then added in one go (EsmProcessInsights.findingsFor). */
    public static Boolean skipProcess = false;
    /** Adds the process monitors' findings to a quote's check results (precomputed for many quotes when given). */
    public static Map<String, Object> withProcess(String quoteId, Map<String, Object> r, Map<Id, List<Object>> pre) {
        try {
            List<Object> f = pre != null ? (pre.containsKey((Id) quoteId) ? pre.get((Id) quoteId) : new List<Object>()) : EsmProcessInsights.findings((Id) quoteId);
            if (f.isEmpty()) return r;
            Map<String, Object> out = r == null ? new Map<String, Object>() : new Map<String, Object>(r);
            List<Object> items = out.get('items') instanceof List<Object> ? new List<Object>((List<Object>) out.get('items')) : new List<Object>();
            items.addAll(f);
            out.put('items', items); out.put('count', items.size());
            return out;
        } catch (Exception e) { return r; }
    }
    public virtual Map<String, Object> matchPromotion(String words, String offer) { return EsmCwPromotions.match(words, offer); }
    public virtual String promotionNames(List<Map<String, Object>> ps) { return EsmCwPromotions.names(ps); }
    public virtual Map<String, Object> eligible(String quoteId, List<String> memberIds, List<String> groupIds, String productCode) {
        return EsmCw_PrepareCart.eligible(quoteId, new Map<String, List<String>>{ 'memberIds' => memberIds, 'groupIds' => groupIds }, productCode);
    }
    public virtual Map<String, List<String>> wholeGroups(String quoteId, List<String> memberIds, List<String> groupIds) { return EsmCw_PrepareCart.wholeGroups(quoteId, memberIds, groupIds); }
    public virtual String createWorkingCart(String quoteId) { return EsmCwEsm.createWorkingCart(quoteId); }
    public virtual void addProduct(String cartId, String pricebookEntryId, Boolean price) { EsmCwEsm.addProduct(cartId, pricebookEntryId, price); }
    public virtual void setAttribute(String cartId, String lineId, String code, String value, Boolean price) { EsmCwEsm.setAttribute(cartId, lineId, code, value, price); }
    /** A setting on any line of a bundle: ESM's standard attribute action, told which bundle line the component belongs to; ESM runs its rules (and prices when asked). */
    public virtual void setBundleAttribute(String cartId, String rootLineId, String lineId, String code, String value, Boolean price) {
        Map<String, Object> p = new Map<String, Object>{ 'cartId' => String.valueOf(cartId), 'itemId' => String.valueOf(lineId), 'attributeCode' => code, 'attributeValue' => value, 'price' => price, 'validate' => true };
        if (rootLineId != null && String.valueOf(rootLineId) != String.valueOf(lineId)) p.put('parentLineItemId', String.valueOf(rootLineId));
        EsmCwEsm.action('vlocity_cmt__CpqCartUpdateProductAttributesInvocable', p);
    }
    public virtual void applyPromotion(String cartId, String promotionId) { EsmCwEsm.applyPromotion(cartId, promotionId); }
    public virtual Map<String, Object> applyToQuote(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
        // no sites and no groups: ESM's own copy puts the cart's products on the Enterprise Quote itself, as the native ESM app does
        if ((groupIds == null || groupIds.isEmpty()) && (memberIds == null || memberIds.isEmpty()))
            return EsmHarness.esm.ip('AddQMQGToWC_CopyToEQ', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'WorkingCartId' => cartId, 'QuoteGroupIds' => new List<Object>(), 'MemberIds' => new List<Object>(), 'returnRootItemIds' => true });
        return EsmCwEsm.applyToQuote(quoteId, cartId, groupIds, memberIds, batch);
    }
    /**
     * Copies a working cart to its groups and sites as ESM does (one copy per group, then one for all the single sites, in the background
     * above the batch limit), keeping the quantity set in the cart: a single site gets that quantity, a group gets group size x quantity.
     * ESM removes the cart after each copy, so each further target gets a fresh cart cloned from the lines the previous copy created.
     */
    public virtual Map<String, Object> applyCart(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
        Decimal q = null; Boolean same = true;
        for (QuoteLineItem l : [SELECT Quantity FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) {
            Decimal x = l.Quantity == null || l.Quantity < 1 ? 1 : l.Quantity;
            if (q == null) q = x; else if (q != x) same = false;
        }
        Integer per = q == null || !same ? 1 : q.intValue();
        Map<String, Integer> sizes = groupIds.isEmpty() ? new Map<String, Integer>() : EsmCartApi.groupSizes(quoteId, String.join(groupIds, ','));
        List<String> targets = new List<String>(groupIds);
        if (!memberIds.isEmpty()) targets.add('members');
        String cart = cartId; List<String> created = new List<String>(); List<String> allCreated = new List<String>();
        Map<String, Object> out = new Map<String, Object>();
        for (Integer i = 0; i < targets.size(); i++) {
            String t = targets[i];
            if (i > 0) {
                if (created.isEmpty()) throw new EsmHarness.HarnessException('ESM did not say which lines it added, so the cart could not be applied to the next target.');
                List<Object> roots = new List<Object>();
                for (String r : created) roots.add(new Map<String, Object>{ 'Id' => r });
                Map<String, Object> c = EsmCwEsm.ip('CloneSalesQToWC_Discounts', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'RootItemIds' => roots });
                cart = c == null || c.get('WorkingCartId') == null ? null : String.valueOf(c.get('WorkingCartId'));
                if (cart == null) throw new EsmHarness.HarnessException('ESM could not prepare the cart for the next target.');
            }
            Boolean isGroup = t != 'members';
            // a group: one line per group, its quantity the sites in the group times the quantity chosen; single sites keep the cart's quantities
            if (isGroup) EsmCwEsm.ip('b2bExpress_updateQuantityAndReprice', new Map<String, Object>{ 'QuoteId' => cart, 'Quantity' => Math.max(1, sizes.containsKey(t) ? sizes.get(t) : 1) * per });
            else if (i > 0) EsmCwEsm.ip('b2bExpress_updateQuantityAndReprice', new Map<String, Object>{ 'QuoteId' => cart, 'Quantity' => per });
            Boolean bg = !isGroup && batch;
            Map<String, Object> input = new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'WorkingCartId' => cart, 'QuoteGroupIds' => ids(isGroup ? new List<String>{ t } : new List<String>()),
                'MemberIds' => ids(isGroup ? new List<String>() : memberIds), 'returnRootItemIds' => true };
            if (bg) input.put('BatchSize', 20);
            out = EsmCwEsm.ip(bg ? 'AddQMQGToWC_CopyToEQBatch' : 'AddQMQGToWC_CopyToEQ', input);
            Object err = out == null ? null : out.get('error');
            if (err != null && String.isNotBlank(String.valueOf(err)) && String.valueOf(err) != 'OK' && String.valueOf(err) != 'false')
                throw new EsmHarness.HarnessException('ESM could not apply the working cart: ' + String.valueOf(err).left(300));
            if (out == null) out = new Map<String, Object>();
            created = new List<String>();
            Object rid = out.get('createdRootQLIIds');
            if (rid instanceof List<Object>) { for (Object o : (List<Object>) rid) created.add(String.valueOf(o)); }
            else if (rid != null) { for (String x : String.valueOf(rid).replaceAll('[\\[\\]"\' ]', '').split(',')) if (String.isNotBlank(x)) created.add(x); }
            allCreated.addAll(created);
        }
        out.put('createdRootQLIIds', allCreated);
        out.put('quantityPerSite', per);
        return out;
    }
    static List<Object> ids(List<String> xs) { List<Object> o = new List<Object>(); for (String i : xs) o.add(new Map<String, Object>{ 'Id' => i }); return o; }

    public virtual Map<String, Object> discardCart(String quoteId, String cartId) { return EsmCwEsm.discardCart(quoteId, cartId); }
    public virtual Boolean asyncRunning(String quoteId) { return EsmCwEsm.asyncRunning(quoteId); }
    public virtual Map<String, Object> lineTree(String cartId, String lineId) { return EsmCartApi.getLineTree(cartId, lineId, null, false); }
    public virtual List<EsmCwSettings.Setting> settingsOf(Id productId) { return EsmCwSettings.of(productId); }
    /** ESM's edit: opens quote lines in a working cart with their discounts and adjustments. */
    public virtual String openForEdit(String quoteId, List<String> rootIds) {
        List<Object> ids = new List<Object>();
        for (String r : rootIds) ids.add(new Map<String, Object>{ 'Id' => r });
        Map<String, Object> out = EsmHarness.esm.ip('CloneSalesQToWC_Discounts', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'RootItemIds' => ids });
        String id = out == null || out.get('WorkingCartId') == null ? null : String.valueOf(out.get('WorkingCartId'));
        if (String.isBlank(id)) throw new EsmHarness.HarnessException('ESM did not open the lines in a working cart.');
        return id;
    }
    /** ESM's edit save, in the app's order: prepare, quantity for a group line, copy back (CloneModifyTo_SalesQLIs), finish, reprice. */
    public virtual Map<String, Object> saveEdit(String quoteId, String cartId, List<String> oldRootIds) {
        List<Object> roots = new List<Object>(); for (String r0 : oldRootIds) roots.add(r0);
        Map<String, Object> prep = EsmCartApi.prepareEditSave(new Map<String, Object>{ 'quoteId' => quoteId, 'cartId' => cartId, 'oldRootIds' => roots });
        if (prep.get('groupSize') != null) EsmHarness.esm.ip('b2bExpress_updateQuantityAndReprice', new Map<String, Object>{ 'QuoteId' => cartId, 'Quantity' => prep.get('groupSize') });
        List<Object> ids = new List<Object>();
        for (String r : oldRootIds) ids.add(new Map<String, Object>{ 'Id' => r });
        // quote discounts added in this working cart (approved templates) and not on the quote yet: they go with the edit
        Set<String> onQuote = new Set<String>();
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE]) onQuote.add(d.Name);
        List<Object> newDiscounts = new List<Object>();
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name, vlocity_cmt__DiscountTemplateId__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :cartId AND vlocity_cmt__DiscountTemplateId__c != null WITH USER_MODE])
            if (!onQuote.contains(d.Name)) newDiscounts.add(new Map<String, Object>{ 'name' => d.Name, 'templateId' => d.vlocity_cmt__DiscountTemplateId__c });
        String warning = null;
        try { EsmHarness.esm.ip('CloneModifyTo_SalesQLIs', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'GroupCartId' => cartId, 'RootItemIds' => ids }); }
        catch (Exception e) { warning = e.getMessage(); }
        Map<String, Object> fin = EsmCartApi.finishEdit(new Map<String, Object>{ 'quoteId' => quoteId, 'workingCartId' => cartId, 'oldRootIds' => roots, 'oldLineIds' => prep.get('oldLineIds') });
        Integer readjusted = 0, adjustments = 0; List<String> discountsAdded = new List<String>();
        if (fin.get('removedLines') != null && Integer.valueOf(String.valueOf(fin.get('removedLines'))) > 0) {
            // ESM-DEVIATION D-09: ESM's copy back stops before it carries manual price adjustments and quote discounts (as in the app's
            // edit save): the cart's adjustments go back on the copies through ESM's price adjustment, the cart's new discounts onto the quote
            Map<String, Object> byRef = fin.get('newLineByRef') instanceof Map<String, Object> ? (Map<String, Object>) fin.get('newLineByRef') : new Map<String, Object>();
            for (Object o : prep.get('adjustments') instanceof List<Object> ? (List<Object>) prep.get('adjustments') : new List<Object>()) {
                Map<String, Object> a = (Map<String, Object>) o; adjustments++;
                Object line = byRef.get(String.valueOf(a.get('ref')));
                if (line == null) continue;
                Boolean ot = a.get('charge') == 'oneTime';
                try { applyAdjustment(quoteId, String.valueOf(line), String.valueOf(a.get('method')), EsmHarness.toDecimal(a.get('value')), ot ? 'vlocity_cmt__OneTimeCharge__c' : 'vlocity_cmt__RecurringCharge__c', ot ? 'OT_STD_PRC' : 'REC_MNTH_STD_PRC'); readjusted++; }
                catch (Exception e) { warning = warning == null ? 'A price adjustment could not be applied again: ' + e.getMessage() : warning; }
            }
            if (!newDiscounts.isEmpty()) {
                try { EsmCartApi.syncDiscounts(new Map<String, Object>{ 'quoteId' => quoteId, 'add' => newDiscounts, 'remove' => new List<Object>() }); for (Object o : newDiscounts) discountsAdded.add(String.valueOf(((Map<String, Object>) o).get('name'))); }
                catch (Exception e) { warning = 'The quote discount could not be added: ' + e.getMessage(); }
            }
            // the whole quote is repriced; ESM's validation may still list details the order needs later (an installation contact,
            // an appointment): the edit is saved, and that is said as a warning rather than undoing it
            try { EsmCartApi.startReprice(quoteId); }
            catch (Exception e) { warning = warning == null ? 'Saved. ESM notes for later: ' + e.getMessage() : warning; }
        }
        fin.put('warning', warning); fin.put('adjustments', adjustments); fin.put('readjusted', readjusted); fin.put('discountsAdded', discountsAdded);
        return fin;
    }
    public virtual Map<String, Object> previewDiscount(Map<String, Object> b) { return EsmCartApi.previewDiscount(b); }
    public virtual Map<String, Object> addDiscount(Map<String, Object> b) { return EsmCartApi.addDiscount(b); }
    /** Sites the ESM way (EsmQuoteSetup): ESM's create-members action with its duplicate check, ESM's group procedures, ESM's address check. */
    public virtual Map<String, Object> addMembers(String quoteId, List<Object> members) { return EsmQuoteSetup.addMembers(new Map<String, Object>{ 'quoteId' => quoteId, 'members' => members }); }
    /** ESM's bulk delete of quote members (and their lines when asked). */
    public virtual Map<String, Object> deleteMembers(String quoteId, List<String> memberIds, Boolean withLines) {
        List<Object> ids = new List<Object>(); for (String i : memberIds) ids.add(new Map<String, Object>{ 'Id' => i });
        String qn = [SELECT Name FROM Quote WHERE Id = :quoteId WITH USER_MODE].Name;
        return EsmHarness.esm.ip('ESM_BulkDeleteMembers', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'SalesQuoteName' => qn, 'MemberIds' => ids, 'deleteAssociatedQLI' => withLines });
    }
    public virtual Map<String, Object> removeDiscount(String cartId, String discountId) { return EsmCartApi.removeDiscount(new Map<String, Object>{ 'cartId' => cartId, 'discountId' => discountId }); }
    public virtual Map<String, Object> discounts(String cartId) { return EsmCartApi.getDiscounts(cartId); }
    /** ESM's bulk delete of root quote lines (promotions on them are removed through ESM first). */
    public virtual Map<String, Object> deleteLines(String quoteId, List<String> rootIds) { return EsmCwEsm.deleteLines(quoteId, rootIds); }
    public virtual Map<String, Object> startReprice(String quoteId) { return EsmCartApi.startReprice(quoteId); }
    /** ESM's apply-template on the quote (no pricing; the caller reprices). Returns the root lines it added. */
    public virtual Map<String, Object> applyTemplate(String quoteId, String templateId) { return EsmCartApi.applyTemplate(new Map<String, Object>{ 'cartId' => quoteId, 'templateId' => templateId }); }
    /** ESM's group procedures: a new quote group with these sites, and removing a group (its sites stay on the quote). */
    public virtual Map<String, Object> createGroup(String quoteId, String name, List<String> memberIds) { return EsmCwEsm.createGroup(quoteId, name, memberIds); }
    /** ESM's AddMem_ToQG: sites into an existing quote group (they take the group's lines). */
    public virtual Map<String, Object> addToGroup(String quoteId, String groupId, List<String> memberIds) {
        List<Object> ms = new List<Object>(); for (String m : memberIds) ms.add(new Map<String, Object>{ 'Id' => m });
        return EsmHarness.esm.ip('AddMem_ToQG', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'QuoteGroupId' => groupId, 'Members' => ms });
    }
    public virtual Map<String, Object> removeGroup(String quoteId, String groupId) { return EsmCwEsm.removeGroup(quoteId, groupId); }
    public virtual Map<String, Object> repriceStatus(String jobId) { return EsmCartApi.repriceStatus(jobId); }
    /** A new deal the ESM way (EsmQuoteSetup): customers, their open opportunities, ESM's create-quote action. */
    public virtual List<Object> accounts(String words) { return (List<Object>) EsmQuoteSetup.accounts(words).get('accounts'); }
    public virtual List<Object> opportunities(String accountId) { return (List<Object>) EsmQuoteSetup.opportunities(accountId).get('opportunities'); }
    public virtual Map<String, Object> createQuote(Map<String, Object> b) { return EsmQuoteSetup.createQuote(b); }
    /** Undo of a new deal: the empty quote goes, and the opportunity too when the deal created it. */
    public virtual void deleteQuote(String quoteId, String opportunityId) {
        // ESM-DEVIATION D-10: Undo of a new deal removes the empty quote it created (ESM has no remove-quote action)
        delete as user [SELECT Id FROM Quote WHERE Id = :quoteId];
        // ESM-DEVIATION D-10: Undo of a new deal removes the empty quote it created (ESM has no remove-quote action)
        if (String.isNotBlank(opportunityId)) delete as user [SELECT Id FROM Opportunity WHERE Id = :opportunityId AND Id NOT IN (SELECT OpportunityId FROM Quote)];
    }
    /** Discount approvals and orders, the app's ESM operations (EsmCartApi, EsmQuoteSetup). */
    public virtual Map<String, Object> applyApprovedDiscount(String quoteId, String discountId) { return EsmCartApi.applyApprovedDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => discountId }); }
    public virtual Map<String, Object> resubmitDiscount(String quoteId, String discountId, String reason) { return EsmCartApi.resubmitDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => discountId, 'reason' => reason }); }
    public virtual Map<String, Object> orderPreview(String quoteId) { return EsmQuoteSetup.orderPreview(quoteId); }
    public virtual Map<String, Object> createOrders(String quoteId) { return EsmQuoteSetup.createFinalOrders(quoteId); }
    public virtual Map<String, Object> submitOrders(String quoteId) { return EsmQuoteSetup.submitSuborders(new Map<String, Object>{ 'quoteId' => quoteId }); }
    /** Lines already on the quote, through ESM's standard cart operations (as the app's screens did them). */
    /** A line field through ESM's cart: read the line as the cart has it, set the value, put it back; ESM validates and reprices. */
    public virtual void updateLineField(String quoteId, String lineId, String parentLineId, String field, String value) {
        Map<String, Object> rec = cartLine(quoteId, lineId);
        if (!(rec.get(field) instanceof Map<String, Object>)) throw new EsmHarness.HarnessException('ESM does not let ' + field + ' change on this line.');
        ((Map<String, Object>) rec.get(field)).put('value', field == 'Quantity' ? (Object) Decimal.valueOf(value) : (Object) value);
        cart('putCartsItems', new Map<String, Object>{ 'cartId' => quoteId, 'items' => new Map<String, Object>{ 'records' => new List<Object>{ rec } }, 'price' => true, 'validate' => true });
    }
    /** The line's fields as ESM's cart returns them (the shape ESM's cart updates take back). */
    public virtual Map<String, Object> cartLine(String quoteId, String lineId) {
        Map<String, Object> got = cart('getCartsItems', new Map<String, Object>{ 'cartId' => quoteId, 'id' => lineId, 'hierarchy' => -1, 'includeAttachment' => false, 'validate' => false, 'price' => false });
        List<Object> recs = got.get('records') instanceof List<Object> ? (List<Object>) got.get('records') : new List<Object>();
        for (Object o : recs) {
            Map<String, Object> r = (Map<String, Object>) o;
            Map<String, Object> f = r.get('fields') instanceof Map<String, Object> ? (Map<String, Object>) r.get('fields') : r;
            Object id = f.get('Id') instanceof Map<String, Object> ? ((Map<String, Object>) f.get('Id')).get('value') : f.get('Id');
            if (String.valueOf(id).left(15) == lineId.left(15)) return f;
        }
        throw new EsmHarness.HarnessException('ESM did not return the line ' + lineId + '.');
    }
    public virtual void applyAdjustment(String quoteId, String lineId, String method, Decimal value, String field, String variable) {
        EsmHarness.esm.action('vlocity_cmt__CpqCartApplyAdjustmentInvocable', new Map<String, Object>{ 'cartId' => quoteId, 'id' => lineId, 'AdjustmentMethod' => method,
            'AdjustmentValue' => value.round(System.RoundingMode.HALF_UP).intValue(), 'Field' => field, 'PricingVariableCode' => variable });
    }
    /** Removes a manual price adjustment with the request ESM's price detail offers for it; price the cart once afterwards. */
    public virtual void deleteAdjustment(String quoteId, String lineId, String adjustmentId) {
        cart('deleteAdjustment', new Map<String, Object>{ 'cartId' => quoteId, 'id' => lineId, 'adjustmentId' => adjustmentId, 'deleteAdjustment' => true });
    }
    /** ESM prices the cart once (after several removals). */
    public virtual void priceCart(String quoteId) { cart('getCartLineItemPrices', new Map<String, Object>{ 'cartId' => quoteId, 'price' => true }); }
    /** An optional component under a bundle, as ESM's working cart adds it: the bundle's record as parent, then ESM prices once. */
    public virtual void addChildItem(String quoteId, String rootLineId, String pricebookEntryId) {
        Map<String, Object> got = cart('getCartsItems', new Map<String, Object>{ 'cartId' => quoteId, 'id' => rootLineId, 'hierarchy' => -1, 'includeAttachment' => false, 'validate' => false, 'price' => false });
        List<Object> recs = got.get('records') instanceof List<Object> ? (List<Object>) got.get('records') : new List<Object>();
        if (recs.isEmpty()) throw new EsmHarness.HarnessException('ESM did not return the bundle line.');
        cart('postCartsItems', new Map<String, Object>{ 'cartId' => quoteId, 'items' => new List<Object>{ new Map<String, Object>{ 'itemId' => pricebookEntryId, 'parentRecord' => new Map<String, Object>{ 'records' => new List<Object>{ parentRecord((Map<String, Object>) recs[0]) } } } }, 'price' => true, 'validate' => true });
    }
    /** ESM's record as its cart sends it back: the fields at the top level, the Id as a plain value. */
    @TestVisible static Map<String, Object> parentRecord(Map<String, Object> r) {
        Map<String, Object> flat = new Map<String, Object>();
        for (String k : r.keySet()) if (k != 'fields') flat.put(k, r.get(k));
        if (r.get('fields') instanceof Map<String, Object>) flat.putAll((Map<String, Object>) r.get('fields'));
        Object id = flat.get('Id');
        if (id instanceof Map<String, Object>) flat.put('Id', ((Map<String, Object>) id).get('value'));
        return flat;
    }
    public virtual void deleteCartItem(String quoteId, String lineId) { EsmHarness.esm.action('vlocity_cmt__CpqCartDeleteItemInvocable', new Map<String, Object>{ 'cartId' => quoteId, 'itemId' => lineId }); }
    /** A promotion on a quote, with the request ESM's cart offers for it (its promotions list). */
    public virtual void applyQuotePromotion(String quoteId, String promotionId) {
        cart('postCartsPromoItems', new Map<String, Object>{ 'cartId' => quoteId, 'promotionId' => promotionId, 'items' => new List<Object>{ new Map<String, Object>{ 'itemId' => promotionId } }, 'price' => true, 'validate' => true });
    }
    public virtual void deleteAppliedPromotion(String quoteId, String appliedId) { EsmHarness.esm.ip('ESM_DeleteAppliedPromotions', new Map<String, Object>{ 'cartId' => quoteId, 'id' => appliedId, 'isAsync' => false }); }
    public virtual Map<String, Object> decideDiscount(String quoteId, String discountId, String decision, String comments) {
        return EsmCartApi.decideDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => discountId, 'decision' => decision, 'comments' => comments });
    }
    /** ESM's cart operations (CpqAppHandler); an error message from ESM stops the change. */
    public virtual Map<String, Object> cart(String method, Map<String, Object> input) {
        Map<String, Object> out = new Map<String, Object>();
        new vlocity_cmt.CpqAppHandler().invokeMethod(method, input, out, new Map<String, Object>());
        Map<String, Object> j = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(out));
        Object r = j.get('result');
        if (r instanceof Map<String, Object>) {
            Object ms = ((Map<String, Object>) r).get('messages');
            if (ms instanceof List<Object>) for (Object m : (List<Object>) ms)
                if (m instanceof Map<String, Object> && ((Map<String, Object>) m).get('severity') == 'ERROR') throw new EsmHarness.HarnessException('ESM: ' + ((Map<String, Object>) m).get('message'));
            return (Map<String, Object>) r;
        }
        return j;
    }
}
