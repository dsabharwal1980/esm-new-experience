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
    public virtual Map<String, Object> attention(String quoteId) { return EsmCoworkerApi.insights(quoteId); }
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
    public virtual Map<String, Object> applyToQuote(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) { return EsmCwEsm.applyToQuote(quoteId, cartId, groupIds, memberIds, batch); }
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
        String warning = null;
        try { EsmHarness.esm.ip('CloneModifyTo_SalesQLIs', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'GroupCartId' => cartId, 'RootItemIds' => ids }); }
        catch (Exception e) { warning = e.getMessage(); }
        Map<String, Object> fin = EsmCartApi.finishEdit(new Map<String, Object>{ 'quoteId' => quoteId, 'workingCartId' => cartId, 'oldRootIds' => roots, 'oldLineIds' => prep.get('oldLineIds') });
        if (fin.get('removedLines') != null && Integer.valueOf(String.valueOf(fin.get('removedLines'))) > 0) EsmCartApi.startReprice(quoteId);
        fin.put('warning', warning);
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
        return EsmHarness.esm.ip('ESM_BulkDeleteMembers', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'SalesQuoteName' => qn, 'memberIds' => ids, 'deleteAssociatedQLI' => withLines });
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
        delete as user [SELECT Id FROM Quote WHERE Id = :quoteId];
        if (String.isNotBlank(opportunityId)) delete as user [SELECT Id FROM Opportunity WHERE Id = :opportunityId AND Id NOT IN (SELECT OpportunityId FROM Quote)];
    }
    /** Discount approvals and orders, the app's ESM operations (EsmCartApi, EsmQuoteSetup). */
    public virtual Map<String, Object> applyApprovedDiscount(String quoteId, String discountId) { return EsmCartApi.applyApprovedDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => discountId }); }
    public virtual Map<String, Object> resubmitDiscount(String quoteId, String discountId, String reason) { return EsmCartApi.resubmitDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => discountId, 'reason' => reason }); }
    public virtual Map<String, Object> orderPreview(String quoteId) { return EsmQuoteSetup.orderPreview(quoteId); }
    public virtual Map<String, Object> createOrders(String quoteId) { return EsmQuoteSetup.createFinalOrders(quoteId); }
    public virtual Map<String, Object> submitOrders(String quoteId) { return EsmQuoteSetup.submitSuborders(new Map<String, Object>{ 'quoteId' => quoteId }); }
}
