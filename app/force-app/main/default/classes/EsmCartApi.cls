/**
 * EsmCartApi - backend for the new ESM working cart experience (React / Multi-Framework).
 *
 * Routes (GET):  /services/apexrest/esmcart/context?quoteId=..
 *                /services/apexrest/esmcart/catalog?quoteId=..[&search=..]
 *                /services/apexrest/esmcart/cart?cartId=..
 * Routes (POST): /services/apexrest/esmcart/add       {quoteId, productId, memberIds[]}
 *                /services/apexrest/esmcart/attributes{cartId, lineId, attributes{}}
 *                /services/apexrest/esmcart/price     {cartId}
 *                /services/apexrest/esmcart/save      {cartId, quoteId}
 *
 * The cart returns a PRICE TRAIL per line (list -> quote-level promotions/discounts ->
 * cart-level manual adjustment -> net) so the user never has to leave the cart to
 * understand a price.
 */
@RestResource(urlMapping='/esmcart/*')
global with sharing class EsmCartApi {

    // ---------- helpers ----------
    private static String action() {
        String uri = RestContext.request.requestURI;
        return uri.substringAfterLast('/').toLowerCase();
    }
    private static Map<String, Object> body() {
        String b = RestContext.request.requestBody == null ? '{}' : RestContext.request.requestBody.toString();
        if (String.isBlank(b)) b = '{}';
        return (Map<String, Object>) JSON.deserializeUntyped(b);
    }
    private static Decimal dec(Object o) { return o == null ? 0 : (Decimal) o; }
    private static Decimal fld(SObject r, String f) {
        try { Object v = r.get(f); return v == null ? 0 : (Decimal) v; } catch (Exception e) { return 0; }
    }

    private static Map<String, Object> step(String src, String kind, String label, String how, Decimal amount) {
        return new Map<String, Object>{ 'source' => src, 'kind' => kind, 'label' => label, 'how' => how, 'amount' => amount };
    }

    // ---------- GET ----------
    @HttpGet
    global static void doGet() {
        RestContext.response.addHeader('Content-Type', 'application/json');
        Map<String, Object> out = new Map<String, Object>();
        try {
            String a = action();
            Map<String, String> p = RestContext.request.params;
            if (a == 'quotes')       out = getQuotes();
            else if (a == 'context') out = getContext(p.get('quoteId'), p.get('groupIds'), p.get('memberIds'));
            else if (a == 'members') out = getMembers(p.get('quoteId'), p.get('groupIds'), p.get('memberIds'),
                                                      p.get('search'), p.get('groupId'), p.get('page'), p.get('pageSize'),
                                                      p.get('targetGroupIds'), p.get('connectionType'), p.get('city'));
            else if (a == 'catalog') out = getCatalog(p.get('quoteId'), p.get('search'));
            else if (a == 'cart')    out = getCart(p.get('cartId'));
            else if (a == 'groupsizes') out = groupSizes(p.get('quoteId'), p.get('groupIds'));
            else if (a == 'quotelines') out = getQuoteLines(p.get('quoteId'), p.get('groupIds'), p.get('memberIds'));
            else if (a == 'summarylines') out = getSummaryLines(p.get('quoteId'), p.get('page'), p.get('pageSize'), p.get('search'), p.get('filters'));
            else if (a == 'rootitems') out = getRootItems(p.get('quoteId'), p.get('lineId'));
            else if (a == 'summaryfacets') out = getSummaryFacets(p.get('quoteId'), p.get('rootProductIds'));
            else if (a == 'memberlist') out = getMemberList(p.get('quoteId'), p.get('page'), p.get('pageSize'), p.get('search'), p.get('filters'));
            else if (a == 'memberlistids') out = getMemberListIds(p.get('quoteId'), p.get('search'), p.get('filters'));
            else if (a == 'memberfacets') out = getMemberFacets(p.get('quoteId'));
            else if (a == 'appliedpromotions') out = getAppliedPromotions(p.get('cartId'));
            else if (a == 'repricestatus') out = repriceStatus(p.get('jobId'));
            else if (a == 'linetree') out = getLineTree(p.get('cartId'), p.get('lineId'), p.get('products'), String.isBlank(p.get('products')));
            else if (a == 'bundlestructure') out = bundleStructure(p.get('cartId'), p.get('lineId'));
            else if (a == 'templates') out = getTemplates(p.get('quoteId'));
            else if (a == 'discounts') out = getDiscounts(p.get('cartId'));
            else if (a == 'eligibility') out = getEligibility(p.get('quoteId'), p.get('groupIds'), p.get('memberIds'), p.get('targetGroupIds'), p.get('connectionType'), p.get('city'));
            else if (a == 'memberids') out = getMemberIds(p.get('quoteId'), p.get('groupIds'), p.get('memberIds'), p.get('targetGroupIds'), p.get('connectionType'), p.get('city'));
            else { out.put('error', 'Unknown action: ' + a); RestContext.response.statusCode = 404; }
        } catch (Exception e) {
            out = new Map<String, Object>{ 'error' => e.getMessage(), 'line' => e.getLineNumber(), 'type' => e.getTypeName() };
            RestContext.response.statusCode = 500;
        }
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(out));
    }

    /**
     * Bundle view of one root line in a cart: every line under it (any depth) with quantity, prices, attribute values and cardinality
     * message; the bundle's catalog structure (included and optional children with limits and list prices) so the UI can offer add-ons;
     * rules that auto-add or exclude products in this bundle; and Relies On relationships with the current links.
     */
    public static Map<String, Object> getLineTree(String cartId, String lineId) { return getLineTree(cartId, lineId, null, true); }
    /** productsCsv: the bundle's products as returned by bundlestructure (the screen keeps it per session); withStructure: also return the structure. */
    public static Map<String, Object> getLineTree(String cartId, String lineId, String productsCsv, Boolean withStructure) {
        QuoteLineItem root = [SELECT Id, Product2Id, vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id = :lineId];
        String rootRef = root.vlocity_cmt__RootItemId__c;
        List<QuoteLineItem> lines = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, Quantity, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__ParentItemId__c,
                                     vlocity_cmt__LineNumber__c, vlocity_cmt__Action__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c,
                                     vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__CpqCardinalityMessage__c, vlocity_cmt__PricingLogData__c,
                                     vlocity_cmt__RecurringManualDiscount__c, vlocity_cmt__OneTimeManualDiscount__c
                                     FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__RootItemId__c = :rootRef ORDER BY vlocity_cmt__LineNumber__c LIMIT 500];
        // each line's own price steps (list, quote discount, promotion, price adjustment), from its pricing log
        Map<Id, Map<String, Object>> lineLogs = new Map<Id, Map<String, Object>>();
        Set<String> linePromoIds = new Set<String>();
        for (QuoteLineItem l : lines) {
            Map<String, Object> ld = new Map<String, Object>();
            try { if (l.vlocity_cmt__PricingLogData__c != null) { Map<String, Object> pl = (Map<String, Object>) System.JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c); if (pl.get('LogData') != null) ld = (Map<String, Object>) pl.get('LogData'); } } catch (Exception e) { }
            lineLogs.put(l.Id, ld);
            for (String code : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                List<Object> es = (List<Object>) ld.get(code);
                if (es != null) for (Object e : es) { Object pr = ((Map<String, Object>) e).get('PromotionId'); if (pr != null) linePromoIds.add(String.valueOf(pr)); }
            }
        }
        Map<String, String> linePromoNames = new Map<String, String>();
        if (!linePromoIds.isEmpty()) {
            try { for (SObject pm : Database.query('SELECT Id, Name FROM vlocity_cmt__Promotion__c WHERE Id IN :linePromoIds')) linePromoNames.put(String.valueOf(pm.Id).left(15), (String) pm.get('Name')); } catch (Exception e) { }
        }
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem l : lines) productIds.add(l.Product2Id);
        // the bundle's structure (every child the catalog allows, with limits and list prices) comes from ESM: bundleStructure
        Set<Id> structProducts = new Set<Id>(productIds); structProducts.add(root.Product2Id);
        List<Object> structure = new List<Object>();
        if (withStructure == true) {
            Map<String, Object> bs = bundleStructure(cartId, lineId);
            structure = (List<Object>) bs.get('structure');
            for (Object o : (List<Object>) bs.get('productIds')) structProducts.add((Id) String.valueOf(o));
        } else if (String.isNotBlank(productsCsv)) {
            for (String x : productsCsv.split(',')) if (x.trim() instanceof Id) structProducts.add((Id) x.trim());
        }
        // rules in this bundle: products that a rule adds automatically, and products a rule excludes (with the rule name as the reason)
        List<Object> autoAdds = new List<Object>(); List<Object> excludes = new List<Object>();
        List<vlocity_cmt__ProductRelationship__c> rels = [SELECT Id, Name, vlocity_cmt__Product2Id__c, vlocity_cmt__RelatedProductId__c, vlocity_cmt__RelatedProductId__r.Name, vlocity_cmt__RelationshipType__c
                                                          FROM vlocity_cmt__ProductRelationship__c WHERE vlocity_cmt__Product2Id__c IN :structProducts
                                                          AND vlocity_cmt__RelationshipType__c IN ('Auto-Add', 'Excludes')];
        // the reason in business terms, taken from the rule's own condition: "<attribute> is <value>"
        Map<Id, String> because = new Map<Id, String>();
        Set<Id> relIds = new Set<Id>(); for (vlocity_cmt__ProductRelationship__c r : rels) relIds.add(r.Id);
        if (!relIds.isEmpty()) {
            Map<Id, Id> ruleOfRel = new Map<Id, Id>();
            for (vlocity_cmt__RuleAction__c a : [SELECT vlocity_cmt__RuleId__c, vlocity_cmt__ProductRelationshipId__c FROM vlocity_cmt__RuleAction__c WHERE vlocity_cmt__ProductRelationshipId__c IN :relIds AND vlocity_cmt__RuleId__r.vlocity_cmt__IsActive__c = true])
                ruleOfRel.put(a.vlocity_cmt__ProductRelationshipId__c, a.vlocity_cmt__RuleId__c);
            Map<Id, Id> filterOfRule = new Map<Id, Id>();
            for (vlocity_cmt__RuleFilter__c f : [SELECT vlocity_cmt__RuleId__c, vlocity_cmt__EntityFilterId__c FROM vlocity_cmt__RuleFilter__c WHERE vlocity_cmt__RuleId__c IN :ruleOfRel.values()])
                filterOfRule.put(f.vlocity_cmt__RuleId__c, f.vlocity_cmt__EntityFilterId__c);
            Map<Id, String> condOfFilter = new Map<Id, String>();
            for (vlocity_cmt__EntityFilterCondition__c c : [SELECT vlocity_cmt__EntityFilterId__c, vlocity_cmt__FieldName__c, vlocity_cmt__Operator__c, vlocity_cmt__Value__c FROM vlocity_cmt__EntityFilterCondition__c WHERE vlocity_cmt__EntityFilterId__c IN :filterOfRule.values()]) {
                String f = c.vlocity_cmt__FieldName__c == null ? '' : c.vlocity_cmt__FieldName__c;
                String attr = f.contains('.') ? f.substringAfterLast('.').substringBefore(':') : f;
                String op = c.vlocity_cmt__Operator__c == '=' || c.vlocity_cmt__Operator__c == '==' ? 'is' : c.vlocity_cmt__Operator__c == '≠' || c.vlocity_cmt__Operator__c == '!=' ? 'is not' : c.vlocity_cmt__Operator__c;
                condOfFilter.put(c.vlocity_cmt__EntityFilterId__c, attr + ' ' + op + ' ' + c.vlocity_cmt__Value__c);
            }
            for (Id rid : ruleOfRel.keySet()) { Id ef = filterOfRule.get(ruleOfRel.get(rid)); if (ef != null && condOfFilter.containsKey(ef)) because.put(rid, condOfFilter.get(ef)); }
        }
        for (vlocity_cmt__ProductRelationship__c r : rels) {
            Map<String, Object> m = new Map<String, Object>{ 'rule' => r.Name, 'because' => because.get(r.Id), 'triggerProductId' => r.vlocity_cmt__Product2Id__c, 'productId' => r.vlocity_cmt__RelatedProductId__c, 'productName' => r.vlocity_cmt__RelatedProductId__r.Name };
            if (r.vlocity_cmt__RelationshipType__c == 'Auto-Add') autoAdds.add(m); else excludes.add(m);
        }
        // Relies On: relationships where a product in this bundle is the source or the target, and the links that exist in the cart
        List<Object> reliesOn = new List<Object>();
        for (vlocity_cmt__ProductRelationship__c r : [SELECT Name, vlocity_cmt__Product2Id__c, vlocity_cmt__Product2Id__r.Name, vlocity_cmt__RelatedProductId__c, vlocity_cmt__RelatedProductId__r.Name,
                                                      vlocity_cmt__MaxQuantity__c, vlocity_cmt__DefaultQuantity__c
                                                      FROM vlocity_cmt__ProductRelationship__c WHERE vlocity_cmt__RelationshipType__c = 'ReliesOn'
                                                      AND (vlocity_cmt__Product2Id__c IN :structProducts OR vlocity_cmt__RelatedProductId__c IN :structProducts)]) {
            reliesOn.add(new Map<String, Object>{ 'id' => r.Id, 'name' => r.Name, 'sourceProductId' => r.vlocity_cmt__Product2Id__c, 'sourceName' => r.vlocity_cmt__Product2Id__r.Name,
                'targetProductId' => r.vlocity_cmt__RelatedProductId__c, 'targetName' => r.vlocity_cmt__RelatedProductId__r.Name, 'max' => r.vlocity_cmt__MaxQuantity__c });
        }
        List<Object> links = new List<Object>();
        // the link stores the target as a line id or as the target line's asset reference id
        Map<String, QuoteLineItem> byRef = new Map<String, QuoteLineItem>();
        for (QuoteLineItem q : [SELECT Id, Product2.Name, vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null LIMIT 500]) {
            byRef.put(q.Id, q); if (q.vlocity_cmt__AssetReferenceId__c != null) byRef.put(q.vlocity_cmt__AssetReferenceId__c, q);
        }
        for (vlocity_cmt__QuoteLineItemRelationship__c x : [SELECT Id, vlocity_cmt__QuoteLineItemId__c, vlocity_cmt__QuoteLineItemId__r.Product2.Name, vlocity_cmt__RelatedQuoteLineItemId__c,
                                                            vlocity_cmt__RelatedAssetReferenceId__c, vlocity_cmt__RelationshipType__c
                                                            FROM vlocity_cmt__QuoteLineItemRelationship__c WHERE vlocity_cmt__QuoteId__c = :cartId]) {
            String key = x.vlocity_cmt__RelatedQuoteLineItemId__c != null ? String.valueOf(x.vlocity_cmt__RelatedQuoteLineItemId__c) : x.vlocity_cmt__RelatedAssetReferenceId__c;
            QuoteLineItem t = key == null ? null : byRef.get(key);
            links.add(new Map<String, Object>{ 'id' => x.Id, 'sourceLineId' => x.vlocity_cmt__QuoteLineItemId__c, 'sourceName' => x.vlocity_cmt__QuoteLineItemId__r.Product2.Name,
                'targetLineId' => t == null ? null : t.Id, 'targetName' => t == null ? null : t.Product2.Name, 'type' => x.vlocity_cmt__RelationshipType__c });
        }
        // attribute labels for the value summaries
        Map<String, String> label = new Map<String, String>();
        Set<String> codes = new Set<String>();
        List<Object> items = new List<Object>();
        for (QuoteLineItem l : lines) {
            Map<String, Object> vals = new Map<String, Object>();
            try { if (l.vlocity_cmt__AttributeSelectedValues__c != null) vals = (Map<String, Object>) System.JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c); } catch (Exception e) { }
            codes.addAll(vals.keySet());
            items.add(new Map<String, Object>{ 'lineId' => l.Id, 'productId' => l.Product2Id, 'name' => l.Product2.Name, 'code' => l.Product2.ProductCode, 'quantity' => l.Quantity,
                'ref' => l.vlocity_cmt__AssetReferenceId__c, 'parentRef' => l.vlocity_cmt__ParentItemId__c, 'lineNumber' => l.vlocity_cmt__LineNumber__c, 'action' => l.vlocity_cmt__Action__c,
                'recurring' => l.vlocity_cmt__RecurringCalculatedPrice__c, 'oneTime' => l.vlocity_cmt__OneTimeCalculatedPrice__c, 'values' => vals, 'message' => l.vlocity_cmt__CpqCardinalityMessage__c,
                'recurringTrail' => logTrail(lineLogs.get(l.Id), 'REC_MNTH_STD_PRC', l.vlocity_cmt__RecurringManualDiscount__c, l.vlocity_cmt__RecurringCalculatedPrice__c, linePromoNames),
                'oneTimeTrail' => logTrail(lineLogs.get(l.Id), 'OT_STD_PRC', l.vlocity_cmt__OneTimeManualDiscount__c, l.vlocity_cmt__OneTimeCalculatedPrice__c, linePromoNames) });
        }
        if (!codes.isEmpty()) for (vlocity_cmt__Attribute__c a : [SELECT Name, vlocity_cmt__Code__c FROM vlocity_cmt__Attribute__c WHERE vlocity_cmt__Code__c IN :codes]) label.put(a.vlocity_cmt__Code__c, a.Name);
        return new Map<String, Object>{ 'rootLineId' => root.Id, 'rootProductId' => root.Product2Id, 'items' => items, 'structure' => structure, 'autoAdds' => autoAdds,
            'excludes' => excludes, 'reliesOn' => reliesOn, 'links' => links, 'labels' => label };
    }

    /**
     * The bundle's structure from ESM's getCartsItems (the same read ESM's cart uses): the lines already in the bundle and the
     * child products the catalog allows but are not added yet, each with its parent, min/max quantity and price book entry.
     * List prices come from the cart's price list, because ESM gives no monthly price for children not yet added.
     */
    @TestVisible static Map<String, Object> mockCartsItems;
    public static Map<String, Object> bundleStructure(String cartId, String lineId) {
        QuoteLineItem root = [SELECT Id, Product2Id FROM QuoteLineItem WHERE Id = :lineId];
        Map<String, Object> res = mockCartsItems != null ? mockCartsItems
            : cpqJson('getCartsItems', new Map<String, Object>{ 'cartId' => cartId, 'id' => lineId, 'hierarchy' => -1, 'includeAttachment' => false, 'validate' => false, 'price' => false });
        List<Object> structure = new List<Object>();
        Set<String> seen = new Set<String>();
        Set<Id> structProducts = new Set<Id>{ root.Product2Id };
        walkStructure((List<Object>) res.get('records'), null, 0, structure, seen, structProducts);
        Map<Id, Map<String, Object>> price = new Map<Id, Map<String, Object>>();
        Id priceList = [SELECT vlocity_cmt__PriceListId__c FROM Quote WHERE Id = :cartId].vlocity_cmt__PriceListId__c;
        for (vlocity_cmt__PriceListEntry__c e : [SELECT vlocity_cmt__ProductId__c, vlocity_cmt__PricingElementId__r.vlocity_cmt__Amount__c, vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c
                                                 FROM vlocity_cmt__PriceListEntry__c WHERE vlocity_cmt__ProductId__c IN :structProducts AND vlocity_cmt__PriceListId__c = :priceList
                                                 AND vlocity_cmt__IsBasePrice__c = true AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__PromotionId__c = null]) {
            if (!price.containsKey(e.vlocity_cmt__ProductId__c)) price.put(e.vlocity_cmt__ProductId__c, new Map<String, Object>{ 'recurring' => 0, 'oneTime' => 0 });
            String code = e.vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c;
            price.get(e.vlocity_cmt__ProductId__c).put(code == 'OT_STD_PRC' ? 'oneTime' : 'recurring', e.vlocity_cmt__PricingElementId__r.vlocity_cmt__Amount__c);
        }
        for (Object o : structure) { Map<String, Object> m = (Map<String, Object>) o; m.put('price', price.get((Id) String.valueOf(m.get('productId')))); }
        List<String> ids = new List<String>(); for (Id x : structProducts) ids.add(x);
        return new Map<String, Object>{ 'structure' => structure, 'productIds' => ids };
    }
    static Object esmValue(Map<String, Object> f, String k) {
        Object x = f.get(k);
        if (x instanceof Map<String, Object> && ((Map<String, Object>) x).containsKey('value')) return ((Map<String, Object>) x).get('value');
        return x;
    }
    static void walkStructure(List<Object> recs, Object parentProductId, Integer depth, List<Object> out, Set<String> seen, Set<Id> products) {
        if (recs == null) return;
        for (Object o : recs) {
            if (!(o instanceof Map<String, Object>)) continue;
            Map<String, Object> r = (Map<String, Object>) o;
            Map<String, Object> f = r.get('fields') instanceof Map<String, Object> ? (Map<String, Object>) r.get('fields') : r;
            Map<String, Object> nr = r.get('nameResult') instanceof Map<String, Object> ? (Map<String, Object>) r.get('nameResult') : new Map<String, Object>();
            Object pid = esmValue(f, 'Product2Id');
            if (pid == null) continue;
            if (depth > 0 && parentProductId != null && seen.add(String.valueOf(parentProductId) + '|' + String.valueOf(pid))) {
                out.add(new Map<String, Object>{ 'parentProductId' => parentProductId, 'productId' => pid, 'name' => esmValue(f, 'Name'),
                    'min' => esmValue(f, 'minQuantity'), 'max' => esmValue(f, 'maxQuantity'), 'defaultQty' => esmValue(f, 'defaultQuantity'),
                    'depth' => depth, 'pricebookEntryId' => esmValue(f, 'PricebookEntryId') });
                products.add((Id) String.valueOf(pid));
            }
            for (String k : new List<String>{ 'lineItems', 'childProducts' }) {
                Object c = nr.get(k);
                if (c instanceof Map<String, Object>) walkStructure((List<Object>) ((Map<String, Object>) c).get('records'), pid, depth + 1, out, seen, products);
            }
        }
    }

    /**
     * Applied promotions on a cart (working cart or quote), from ESM's CPQ_GetPromotionsAppliedToCart: the applied-promotion record per
     * promotion (the id ESM's own remove action uses), its promotion, name and description. ESM leaves out applied records whose promotion
     * no longer exists. The promotion's definition (code, validity, duration, combining) is catalog data and is read from the promotion.
     */
    @TestVisible static List<Object> mockAppliedPromotions;
    public static Map<String, Object> getAppliedPromotions(String cartId) {
        List<Object> recs;
        if (mockAppliedPromotions != null) recs = mockAppliedPromotions;
        else {
            Object out = vlocity_cmt.IntegrationProcedureService.runIntegrationService('CPQ_GetPromotionsAppliedToCart', new Map<String, Object>{ 'cartId' => cartId }, new Map<String, Object>());
            Object resp = out instanceof Map<String, Object> ? ((Map<String, Object>) out).get('response') : null;
            recs = resp instanceof Map<String, Object> && ((Map<String, Object>) resp).get('records') instanceof List<Object> ? (List<Object>) ((Map<String, Object>) resp).get('records') : new List<Object>();
        }
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        Set<Id> promoIds = new Set<Id>();
        for (Object o : recs) {
            if (!(o instanceof Map<String, Object>)) continue;
            Map<String, Object> r = (Map<String, Object>) o;
            String pid = fieldValue(r, 'vlocity_cmt__PromotionId__c');
            if (pid != null) promoIds.add((Id) pid);
            rows.add(new Map<String, Object>{ 'id' => fieldValue(r, 'Id'), 'promotionId' => pid, 'name' => firstNonBlank(fieldValue(r, 'name'), fieldValue(r, 'Name')),
                'lineId' => fieldValue(r, 'vlocity_cmt__QuoteLineItemId__c'), 'description' => fieldValue(r, 'Description'), 'cannotBeCombined' => false });
        }
        if (!promoIds.isEmpty()) {
            Map<Id, vlocity_cmt__Promotion__c> defs = new Map<Id, vlocity_cmt__Promotion__c>([SELECT Id, vlocity_cmt__Code__c, vlocity_cmt__Description__c, vlocity_cmt__EffectiveStartDate__c,
                vlocity_cmt__EffectiveEndDate__c, vlocity_cmt__Duration__c, vlocity_cmt__DurationUnitOfMeasure__c, vlocity_cmt__CannotBeCombined__c FROM vlocity_cmt__Promotion__c WHERE Id IN :promoIds]);
            for (Map<String, Object> row : rows) {
                vlocity_cmt__Promotion__c pr = row.get('promotionId') == null ? null : defs.get((Id) (String) row.get('promotionId'));
                if (pr == null) continue;
                row.put('code', pr.vlocity_cmt__Code__c);
                if (row.get('description') == null) row.put('description', pr.vlocity_cmt__Description__c);
                row.put('startDate', pr.vlocity_cmt__EffectiveStartDate__c); row.put('endDate', pr.vlocity_cmt__EffectiveEndDate__c);
                row.put('duration', pr.vlocity_cmt__Duration__c); row.put('durationUnit', pr.vlocity_cmt__DurationUnitOfMeasure__c);
                row.put('cannotBeCombined', pr.vlocity_cmt__CannotBeCombined__c == true);
            }
        }
        return new Map<String, Object>{ 'promotions' => rows };
    }
    /** A field of an ESM cart record: either the plain value or ESM's field object with a "value". */
    static String fieldValue(Map<String, Object> r, String f) {
        Object v = r.get(f);
        if (v instanceof Map<String, Object>) v = ((Map<String, Object>) v).get('value');
        return v == null || String.valueOf(v) == '' ? null : String.valueOf(v);
    }
    static String firstNonBlank(String a, String b) { return String.isNotBlank(a) ? a : b; }

    // ================= cart templates (ESM "Cart Templates" tab) =================
    /** Calls the standard CPQ handler; isolated so tests can run without the managed implementation. */
    @TestVisible private static Map<String, Object> mockHandler;
    private static Map<String, Object> cpq(String method, Map<String, Object> input) {
        if (Test.isRunningTest()) return mockHandler == null ? new Map<String, Object>() : mockHandler;
        Map<String, Object> out = new Map<String, Object>();
        new vlocity_cmt.CpqAppHandler().invokeMethod(method, input, out, new Map<String, Object>());
        return out;
    }

    /**
     * Approved cart templates the user can apply on this quote: same price list, built from a quote (order templates can't be applied
     * to a quote). Description, tags and totals come from the standard template search; the contents (root products with quantity and
     * chosen options, promotions, price adjustments) are read from the template's quote so View details can show them.
     */
    public static Map<String, Object> getTemplates(String quoteId) {
        Quote q = [SELECT vlocity_cmt__PriceListId__c FROM Quote WHERE Id = :quoteId];
        Map<Id, Map<String, Object>> meta = new Map<Id, Map<String, Object>>();
        try {
            Map<String, Object> res = cpq('searchSalesConfigTemplate', new Map<String, Object>{ 'pageSize' => 200 });
            Object r = res.get('result');
            List<Object> recs = r instanceof Map<String, Object> ? (List<Object>) ((Map<String, Object>) r).get('records') : new List<Object>();
            for (Object o : recs) { Map<String, Object> m = (Map<String, Object>) o; meta.put((Id) m.get('Id'), m); }
        } catch (Exception e) { /* contents below still work without the search metadata */ }
        List<vlocity_cmt__SalesConfigTemplate__c> tpls = [SELECT Id, Name, vlocity_cmt__Category__c, vlocity_cmt__TemplateQuoteId__c,
                vlocity_cmt__TemplateQuoteId__r.vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__TemplateQuoteId__r.vlocity_cmt__EffectiveOneTimeTotal__c
            FROM vlocity_cmt__SalesConfigTemplate__c
            WHERE vlocity_cmt__Status__c = 'Approved' AND vlocity_cmt__TemplateQuoteId__c != null
              AND vlocity_cmt__TemplateQuoteId__r.vlocity_cmt__PriceListId__c = :q.vlocity_cmt__PriceListId__c ORDER BY Name LIMIT 200];
        Set<Id> tq = new Set<Id>();
        for (vlocity_cmt__SalesConfigTemplate__c t : tpls) tq.add(t.vlocity_cmt__TemplateQuoteId__c);
        Map<Id, List<Object>> contents = new Map<Id, List<Object>>();
        Map<Id, Integer> adjusted = new Map<Id, Integer>();
        Map<Id, List<Object>> allLines = new Map<Id, List<Object>>();
        for (QuoteLineItem l : [SELECT QuoteId, Product2Id, Product2.Name, Product2.ProductCode, Product2.vlocity_cmt__JSONAttribute__c, Quantity,
                                       vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__ParentItemId__c, vlocity_cmt__AttributeSelectedValues__c,
                                       vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringCalculatedPrice__c,
                                       vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__PricingLogData__c
                                FROM QuoteLineItem WHERE QuoteId IN :tq ORDER BY vlocity_cmt__LineNumber__c]) {
            Boolean adj = l.vlocity_cmt__PricingLogData__c != null && l.vlocity_cmt__PricingLogData__c.contains('"PricingAdjustmentId"');
            if (adj) adjusted.put(l.QuoteId, (adjusted.containsKey(l.QuoteId) ? adjusted.get(l.QuoteId) : 0) + 1);
            Boolean isRoot = l.vlocity_cmt__ParentItemId__c == null;
            List<Object> opts = presetOptions(l.vlocity_cmt__AttributeSelectedValues__c, l.Product2.vlocity_cmt__JSONAttribute__c);
            Map<String, Object> row = new Map<String, Object>{ 'productId' => l.Product2Id, 'name' => l.Product2.Name, 'code' => l.Product2.ProductCode,
                'quantity' => l.Quantity, 'ref' => l.vlocity_cmt__AssetReferenceId__c, 'parentRef' => l.vlocity_cmt__ParentItemId__c,
                'recurring' => isRoot ? l.vlocity_cmt__EffectiveRecurringTotal__c : l.vlocity_cmt__RecurringCalculatedPrice__c,
                'oneTime' => isRoot ? l.vlocity_cmt__EffectiveOneTimeTotal__c : l.vlocity_cmt__OneTimeCalculatedPrice__c,
                'options' => opts, 'adjusted' => adj };
            if (!allLines.containsKey(l.QuoteId)) allLines.put(l.QuoteId, new List<Object>());
            allLines.get(l.QuoteId).add(row);
            if (!isRoot) continue;
            if (!contents.containsKey(l.QuoteId)) contents.put(l.QuoteId, new List<Object>());
            contents.get(l.QuoteId).add(row);
        }
        Map<Id, List<String>> promos = new Map<Id, List<String>>();
        for (vlocity_cmt__QuoteAppliedPromotion__c a : [SELECT vlocity_cmt__QuoteId__c, vlocity_cmt__PromotionId__r.Name FROM vlocity_cmt__QuoteAppliedPromotion__c WHERE vlocity_cmt__QuoteId__c IN :tq]) {
            if (!promos.containsKey(a.vlocity_cmt__QuoteId__c)) promos.put(a.vlocity_cmt__QuoteId__c, new List<String>());
            promos.get(a.vlocity_cmt__QuoteId__c).add(a.vlocity_cmt__PromotionId__r.Name);
        }
        List<Object> rows = new List<Object>();
        for (vlocity_cmt__SalesConfigTemplate__c t : tpls) {
            Map<String, Object> m = meta.containsKey(t.Id) ? meta.get(t.Id) : new Map<String, Object>();
            Id qid = t.vlocity_cmt__TemplateQuoteId__c;
            rows.add(new Map<String, Object>{ 'id' => t.Id, 'name' => t.Name, 'category' => t.vlocity_cmt__Category__c,
                'description' => m.get('vlocity_cmt__Description__c'), 'tags' => m.containsKey('Tags') ? m.get('Tags') : new List<Object>(),
                'recurring' => t.vlocity_cmt__TemplateQuoteId__r.vlocity_cmt__EffectiveRecurringTotal__c, 'oneTime' => t.vlocity_cmt__TemplateQuoteId__r.vlocity_cmt__EffectiveOneTimeTotal__c,
                'products' => contents.containsKey(qid) ? contents.get(qid) : new List<Object>(),
                'lines' => allLines.containsKey(qid) ? allLines.get(qid) : new List<Object>(),
                'promotions' => promos.containsKey(qid) ? promos.get(qid) : new List<String>(),
                'adjustedLines' => adjusted.containsKey(qid) ? adjusted.get(qid) : 0 });
        }
        return new Map<String, Object>{ 'templates' => rows };
    }

    /**
     * The attribute values saved on a template line: label, value, and whether the template changed it from the catalog default
     * (pre-configured), so View details can show what the template sets for the user.
     */
    private static List<Object> presetOptions(String selected, String productJson) {
        List<Object> out = new List<Object>();
        if (String.isBlank(selected)) return out;
        Map<String, String> names = new Map<String, String>(), defaults = new Map<String, String>();
        try {
            for (Object cat : ((Map<String, Object>) JSON.deserializeUntyped(productJson)).values())
                for (Object a : (List<Object>) cat) {
                    Map<String, Object> attr = (Map<String, Object>) a;
                    String code = (String) attr.get('attributeuniquecode__c');
                    names.put(code, (String) attr.get('attributedisplayname__c'));
                    defaults.put(code, attr.get('value__c') == null ? null : String.valueOf(attr.get('value__c')));
                }
        } catch (Exception e) { /* fall back to codes */ }
        Map<String, Object> vals = (Map<String, Object>) JSON.deserializeUntyped(selected);
        List<String> keys = new List<String>(vals.keySet());
        keys.sort();
        for (String k : keys) {
            if (vals.get(k) == null || String.valueOf(vals.get(k)) == '') continue;
            String v = String.valueOf(vals.get(k));
            out.add(new Map<String, Object>{ 'label' => names.containsKey(k) && names.get(k) != null ? names.get(k) : k, 'value' => v,
                'preset' => defaults.containsKey(k) && defaults.get(k) != v, 'defaultValue' => defaults.get(k) });
        }
        return out;
    }

    /** Apply Template: clones the template's products, promotions and adjustments into the working cart (standard service). Pricing follows. */
    public static Map<String, Object> applyTemplate(Map<String, Object> b) {
        String cartId = (String) b.get('cartId');
        Set<Id> before = new Map<Id, QuoteLineItem>([SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId]).keySet();
        Map<String, Object> res = cpq('applySalesConfigTemplate', new Map<String, Object>{ 'cartId' => cartId, 'templateId' => b.get('templateId'), 'price' => false, 'validate' => true });
        Boolean ok = res.get('success') == true;
        List<String> messages = new List<String>();
        Object r = res.get('result');
        if (r instanceof Map<String, Object>) for (Object m : (List<Object>) ((Map<String, Object>) r).get('messages')) messages.add(String.valueOf(((Map<String, Object>) m).get('message')));
        List<Id> added = new List<Id>();
        for (QuoteLineItem l : [SELECT Id, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :cartId AND Id NOT IN :before])
            if (l.vlocity_cmt__RootItemId__c == null || l.vlocity_cmt__RootItemId__c == l.vlocity_cmt__AssetReferenceId__c) added.add(l.Id);
        return new Map<String, Object>{ 'success' => ok, 'messages' => messages, 'addedRootLineIds' => added };
    }


    // ================= product eligibility per quote member (ESM context rules / ProductEligibilityMatrix) =================
    /** Context names used in ESM eligibility expressions (b2bEligibilityContextValue) mapped to Quote Member fields. */
    /**
     * For the selected locations (and an optional configuration target), how many locations each product is NOT eligible for and why.
     * Delegates to the Bulk Eligibility API (EsmEligibility, ESM-DEVIATION R-02): ESM's eligibility matrix, each distinct location context evaluated once.
     */
    public static Map<String, Object> getEligibility(String quoteId, String groupCsv, String memberCsv, String targetGroupCsv, String connectionType, String city) {
        return EsmEligibility.evaluate(quoteId, idList(groupCsv), idList(memberCsv), idList(targetGroupCsv), connectionType, city, null, false);
    }

    /** Bulk Eligibility API (POST): body quoteId, groupIds, memberIds, targetGroupIds, connectionType, city, productCodes, withMembers. */
    public static Map<String, Object> bulkEligibility(Map<String, Object> b) {
        Set<String> codes = new Set<String>(strs(b.get('productCodes')));
        return EsmEligibility.evaluate(String.valueOf(b.get('quoteId')), toIds(b.get('groupIds')), toIds(b.get('memberIds')), toIds(b.get('targetGroupIds')),
            (String) b.get('connectionType'), (String) b.get('city'), codes.isEmpty() ? null : codes, b.get('withMembers') == true);
    }
    private static List<Id> toIds(Object o) {
        List<Id> out = new List<Id>();
        for (String s : strs(o)) if (String.isNotBlank(s)) out.add((Id) s);
        return out;
    }

    // ---------- POST ----------
    @HttpPost
    global static void doPost() {
        RestContext.response.addHeader('Content-Type', 'application/json');
        Map<String, Object> out = new Map<String, Object>();
        try {
            String a = action();
            Map<String, Object> b = body();
            if (a == 'save')            out = saveToQuote(b);
            else if (a == 'finishedit') out = finishEdit(b);
            else if (a == 'prepareeditsave') out = prepareEditSave(b);
            else if (a == 'applytemplate') out = applyTemplate(b);
            else if (a == 'discountpreview') out = previewDiscount(b);
            else if (a == 'adddiscount') out = addDiscount(b);
            else if (a == 'removediscount') out = removeDiscount(b);
            else if (a == 'syncdiscounts') out = syncDiscounts(b);
            else if (a == 'removecopieddiscounts') out = new Map<String, Object>{ 'removed' => removeCopiedDuplicates(String.valueOf(b.get('quoteId'))) };
            else if (a == 'reprice') out = startReprice(String.valueOf(b.get('cartId')));
            else if (a == 'decidediscount') out = decideDiscount(b);
            else if (a == 'bulkeligibility') out = bulkEligibility(b);
            else if (a == 'resubmitdiscount') out = resubmitDiscount(b);
            else if (a == 'applydiscount') out = applyApprovedDiscount(b);
            else if (a == 'memberlist') out = getMemberList(String.valueOf(b.get('quoteId')), b.get('page') == null ? null : String.valueOf(b.get('page')), b.get('pageSize') == null ? null : String.valueOf(b.get('pageSize')), (String) b.get('search'), b.get('filters') == null ? null : JSON.serialize(b.get('filters')));
            else if (a == 'memberlistids') out = getMemberListIds(String.valueOf(b.get('quoteId')), (String) b.get('search'), b.get('filters') == null ? null : JSON.serialize(b.get('filters')));
            else { out.put('error', 'Unknown action: ' + a); RestContext.response.statusCode = 404; }
        } catch (Exception e) {
            out = new Map<String, Object>{ 'error' => e.getMessage(), 'line' => e.getLineNumber(), 'type' => e.getTypeName() };
            RestContext.response.statusCode = 500;
        }
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(out));
    }

    // ================= recent enterprise quotes (quote picker) =================
    global static Map<String, Object> getQuotes() {
        Set<Id> ids = new Set<Id>();
        List<Quote> qs = [
            SELECT Id, Name, Status, Account.Name, CreatedDate
            FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote'
            ORDER BY LastModifiedDate DESC LIMIT 25
        ];
        for (Quote q : qs) ids.add(q.Id);
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT vlocity_cmt__QuoteId__c qid, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c
            WHERE vlocity_cmt__QuoteId__c IN :ids GROUP BY vlocity_cmt__QuoteId__c
        ]) counts.put((Id) ar.get('qid'), (Integer) ar.get('c'));
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Quote q : qs) {
            out.add(new Map<String, Object>{
                'id' => q.Id, 'name' => q.Name, 'status' => q.Status,
                'accountName' => q.Account == null ? null : q.Account.Name,
                'members' => counts.containsKey(q.Id) ? counts.get(q.Id) : 0
            });
        }
        return new Map<String, Object>{ 'quotes' => out };
    }

    // ================= context: quote, locations, what the quote already applied =================
    // ---- scope helpers: the selection ESM passes in (quote groups and/or members); empty = whole quote ----
    private static List<Id> idList(String csv) {
        List<Id> out = new List<Id>();
        if (String.isBlank(csv)) return out;
        for (String part : csv.split(',')) { if (String.isNotBlank(part)) out.add((Id) part.trim()); }
        return out;
    }
    private static String scopeWhere(List<Id> groupIds, List<Id> memberIds) {
        String w = 'vlocity_cmt__QuoteId__c = :quoteId';
        if (!groupIds.isEmpty() && !memberIds.isEmpty()) w += ' AND (vlocity_cmt__QuoteGroupId__c IN :groupIds OR Id IN :memberIds)';
        else if (!groupIds.isEmpty()) w += ' AND vlocity_cmt__QuoteGroupId__c IN :groupIds';
        else if (!memberIds.isEmpty()) w += ' AND Id IN :memberIds';
        return w;
    }
    private static List<Map<String, Object>> buckets(String quoteId, List<Id> groupIds, List<Id> memberIds, String field, Integer lim) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        String soql = 'SELECT ' + field + ' k, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE ' + scopeWhere(groupIds, memberIds) +
                      ' GROUP BY ' + field + ' ORDER BY COUNT(Id) DESC LIMIT ' + lim;
        for (AggregateResult ar : Database.query(soql)) {
            out.add(new Map<String, Object>{ 'key' => ar.get('k') == null ? 'Not set' : String.valueOf(ar.get('k')), 'count' => ar.get('c') });
        }
        return out;
    }

    global static Map<String, Object> getContext(String quoteId, String groupCsv, String memberCsv) {
        Quote q = [
            SELECT Id, Name, Status, AccountId, Account.Name, OpportunityId, ExpirationDate,
                   vlocity_cmt__PriceListId__c, vlocity_cmt__PriceListId__r.Name,
                   vlocity_cmt__OneTimeTotal__c, vlocity_cmt__RecurringTotal__c
            FROM Quote WHERE Id = :quoteId LIMIT 1
        ];
        List<Id> groupIds = idList(groupCsv);
        List<Id> memberIds = idList(memberCsv);
        Integer total = Database.countQuery('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + scopeWhere(groupIds, memberIds));
        Integer quoteTotal = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId];
        // group names for the buckets
        Map<Id, String> groupNames = new Map<Id, String>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId LIMIT 500]) groupNames.put(g.Id, g.Name);
        List<Map<String, Object>> byGroup = buckets(quoteId, groupIds, memberIds, 'vlocity_cmt__QuoteGroupId__c', 50);
        for (Map<String, Object> b : byGroup) {
            String k = (String) b.get('key');
            if (k != 'Not set' && groupNames.containsKey((Id) k)) { b.put('id', k); b.put('key', groupNames.get((Id) k)); }
            else if (k == 'Not set') b.put('key', 'Not in a group');
        }
        Map<String, Object> scope = new Map<String, Object>{
            'total' => total, 'quoteTotal' => quoteTotal,
            'groupIds' => groupIds, 'memberIds' => memberIds,
            'byGroup' => byGroup,
            'byConnectionType' => buckets(quoteId, groupIds, memberIds, 'vlocity_cmt__BroadbandConnectionType__c', 20),
            'byCity' => buckets(quoteId, groupIds, memberIds, 'vlocity_cmt__City__c', 10),
            'byAddressStatus' => buckets(quoteId, groupIds, memberIds, 'vlocity_cmt__AddressValidationResult__c', 10)
        };
        List<Map<String, Object>> members = new List<Map<String, Object>>(); // kept for compatibility; use /members for paging
        // promotions already applied on the quote, from ESM
        List<Map<String, Object>> promos = new List<Map<String, Object>>();
        try {
            for (Object o : (List<Object>) getAppliedPromotions(quoteId).get('promotions')) {
                Map<String, Object> a = (Map<String, Object>) o;
                promos.add(new Map<String, Object>{ 'id' => a.get('id'), 'name' => a.get('name'), 'status' => 'Applied' });
            }
        } catch (Exception e) { System.debug(LoggingLevel.WARN, 'Applied promotions: ' + e.getMessage()); }

        return new Map<String, Object>{
            'quote' => new Map<String, Object>{
                'id' => q.Id, 'name' => q.Name, 'status' => q.Status,
                'accountId' => q.AccountId, 'accountName' => q.Account.Name,
                'priceListId' => q.vlocity_cmt__PriceListId__c, 'priceList' => q.vlocity_cmt__PriceListId__r.Name,
                // quote totals across locations: each root line's offer total times the locations it applies to
                'oneTimeTotal' => headerTotals(quoteId).get('o'), 'recurringTotal' => headerTotals(quoteId).get('r'),
                'oneTimeExpected' => headerTotals(quoteId).get('oe'), 'recurringExpected' => headerTotals(quoteId).get('re')
            },
            'members' => members,
            'scope' => scope,
            'appliedPromotions' => promos,
            'quoteAdjustments' => quoteAdjustments(quoteId)
        };
    }

    // ================= quote discounts: list, preview, create, remove (same records the standard Price Changes creates) =================
    private static Map<String, Object> cpqJson(String method, Map<String, Object> input) {
        Map<String, Object> raw = cpq(method, input);
        Map<String, Object> out = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(raw));
        Object r = out.get('result');
        if (r instanceof Map<String, Object>) {
            Object ms = ((Map<String, Object>) r).get('messages');
            if (ms instanceof List<Object>) for (Object m : (List<Object>) ms)
                if (m instanceof Map<String, Object> && ((Map<String, Object>) m).get('severity') == 'ERROR')
                    throw new EsmException(String.valueOf(((Map<String, Object>) m).get('message')));
            return (Map<String, Object>) r;
        }
        return out;
    }
    public class EsmException extends Exception {}

    /** Discounts on a quote or working cart (grouped, with their price changes), the discount templates still available, and the products on it. */
    public static Map<String, Object> getDiscounts(String cartId) {
        Map<String, Map<String, Object>> byId = new Map<String, Map<String, Object>>();
        for (Map<String, Object> a : quoteAdjustments(cartId)) {
            if (a.get('kind') != 'discount') continue;
            String id = (String) a.get('id');
            Map<String, Object> d = byId.get(id);
            if (d == null) {
                d = new Map<String, Object>(a); d.remove('charge'); d.remove('method'); d.remove('value'); d.put('pricing', new List<Object>());
                byId.put(id, d);
            }
            ((List<Object>) d.get('pricing')).add(new Map<String, Object>{ 'charge' => a.get('charge'), 'method' => a.get('method'), 'value' => a.get('value') });
        }
        Set<String> usedTemplates = new Set<String>(), usedNames = new Set<String>();
        List<Quote> parent = [SELECT vlocity_cmt__ParentQuoteId__c FROM Quote WHERE Id = :cartId LIMIT 1];
        Set<Id> quotes = new Set<Id>{ (Id) cartId };
        if (!parent.isEmpty() && parent[0].vlocity_cmt__ParentQuoteId__c != null) quotes.add(parent[0].vlocity_cmt__ParentQuoteId__c);
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Id, Name, vlocity_cmt__DiscountTemplateId__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c IN :quotes]) {
            if (byId.containsKey(d.Id)) byId.get(d.Id).put('templateId', d.vlocity_cmt__DiscountTemplateId__c);
            if (d.vlocity_cmt__DiscountTemplateId__c != null) usedTemplates.add(d.vlocity_cmt__DiscountTemplateId__c);
            if (d.Name != null) usedNames.add(d.Name.trim().toLowerCase());
        }
        List<Object> templates = new List<Object>();
        try {
            Map<String, Object> res = cpqJson('getCartsDiscounts', new Map<String, Object>{ 'cartId' => cartId });
            Object recs = res.get('records');
            if (recs instanceof List<Object>) for (Object o : (List<Object>) recs) {
                Map<String, Object> t = (Map<String, Object>) o;
                if (t.get('fields') instanceof Map<String, Object>) t = (Map<String, Object>) t.get('fields');   // ESM returns the details inside "fields"
                String id = String.valueOf(t.get('id') != null ? t.get('id') : t.get('Id'));
                if (String.isBlank(id) || id == 'null' || t.get('name') == null) continue;
                if (usedTemplates.contains(id) || usedNames.contains(String.valueOf(t.get('name')).trim().toLowerCase())) continue;
                List<Object> pricing = new List<Object>();
                if (t.get('Discount') instanceof List<Object>) for (Object p : (List<Object>) t.get('Discount')) {
                    Map<String, Object> pm = (Map<String, Object>) p;
                    pricing.add(new Map<String, Object>{ 'charge' => pm.get('chargeType') == 'One-time' ? 'oneTime' : 'recurring', 'method' => pm.get('selectedAdjustmentMethod') == '%' ? 'percent' : 'amount', 'value' => pm.get('value'), 'label' => pm.get('label') });
                }
                templates.add(new Map<String, Object>{ 'id' => id, 'name' => t.get('name'), 'code' => t.get('code'), 'description' => t.get('description'),
                    'appliesToAll' => t.get('vlocity_cmt__AppliesToAllItems__c') == true, 'pricing' => pricing });
            }
        } catch (Exception e) { /* templates not available */ }
        List<Object> products = new List<Object>();
        for (AggregateResult ar : [SELECT Product2Id pid, Product2.Name pname, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :cartId GROUP BY Product2Id, Product2.Name ORDER BY Product2.Name LIMIT 200])
            products.add(new Map<String, Object>{ 'id' => ar.get('pid'), 'name' => ar.get('pname'), 'count' => ar.get('c') });
        addApprovalInfo(byId);
        List<String> approverNames = new List<String>();
        for (User u : approvers()) approverNames.add(u.Name);
        return new Map<String, Object>{ 'discounts' => byId.values(), 'templates' => templates, 'products' => products,
            'approval' => new Map<String, Object>{ 'active' => approvalReady(), 'approvers' => approverNames, 'queue' => 'ESM Discount Approvals' } };
    }

    private static List<String> strs(Object o) {
        List<String> out = new List<String>();
        if (o instanceof List<Object>) for (Object x : (List<Object>) o) if (x != null && String.isNotBlank(String.valueOf(x))) out.add(String.valueOf(x));
        return out;
    }

    /**
     * What a discount would take off, before it is saved: each line it covers (all lines, or the lines for the chosen products),
     * from the line's list price, times quantity and the locations the root line applies to (a quote group: its locations).
     */
    public static Map<String, Object> previewDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        Set<String> prods = new Set<String>(strs(b.get('productIds')));
        String charge = b.get('charge') == 'oneTime' ? 'oneTime' : 'recurring';
        Boolean pct = b.get('method') != 'amount';
        Decimal value = b.get('value') == null ? 0 : Math.abs(Decimal.valueOf(String.valueOf(b.get('value'))));
        List<QuoteLineItem> ls = [SELECT Id, Product2Id, Quantity, vlocity_cmt__RecurringCharge__c, vlocity_cmt__OneTimeCharge__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__ParentItemId__c,
                                         vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c, vlocity_cmt__QuoteMemberId__c
                                  FROM QuoteLineItem WHERE QuoteId = :cartId LIMIT 20000];
        // list prices from the cart's price list: a discount is worked out from the list price, as the pricing engine does
        Set<Id> lineProducts = new Set<Id>();
        for (QuoteLineItem l : ls) lineProducts.add(l.Product2Id);
        Map<String, Decimal> listPrice = new Map<String, Decimal>();
        Id priceList = [SELECT vlocity_cmt__PriceListId__c FROM Quote WHERE Id = :cartId].vlocity_cmt__PriceListId__c;
        for (vlocity_cmt__PriceListEntry__c e : [SELECT vlocity_cmt__ProductId__c, vlocity_cmt__PricingElementId__r.vlocity_cmt__Amount__c, vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c
                                                 FROM vlocity_cmt__PriceListEntry__c WHERE vlocity_cmt__ProductId__c IN :lineProducts AND vlocity_cmt__PriceListId__c = :priceList
                                                 AND vlocity_cmt__IsBasePrice__c = true AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__PromotionId__c = null]) {
            String code = e.vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c;
            listPrice.put(e.vlocity_cmt__ProductId__c + (code == 'OT_STD_PRC' ? '|oneTime' : '|recurring'), e.vlocity_cmt__PricingElementId__r.vlocity_cmt__Amount__c);
        }
        Map<String, Decimal> rootN = new Map<String, Decimal>();
        // where each root line applies: its quote group (counted once) or its location, so a location is not counted once per line
        Map<String, String> rootPlace = new Map<String, String>();
        for (QuoteLineItem l : ls) if (l.vlocity_cmt__ParentItemId__c == null)
            rootPlace.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__QuoteGroupId__c != null ? 'g' + l.vlocity_cmt__QuoteGroupId__c : 'm' + (l.vlocity_cmt__QuoteMemberId__c != null ? String.valueOf(l.vlocity_cmt__QuoteMemberId__c) : String.valueOf(l.Id)));
        for (QuoteLineItem l : ls) if (l.vlocity_cmt__ParentItemId__c == null)
            rootN.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__QuoteGroupId__c == null ? 1 : (l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c == null ? 0 : l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c));
        Decimal total = 0, perSet = 0; Integer lines = 0; Set<String> roots = new Set<String>();
        for (QuoteLineItem l : ls) {
            if (!prods.isEmpty() && !prods.contains(l.Product2Id)) continue;
            Decimal base = listPrice.get(l.Product2Id + '|' + charge);
            if (base == null) base = charge == 'oneTime' ? l.vlocity_cmt__OneTimeCharge__c : l.vlocity_cmt__RecurringCharge__c;
            if (base == null) base = charge == 'oneTime' ? l.vlocity_cmt__OneTimeCalculatedPrice__c : l.vlocity_cmt__RecurringCalculatedPrice__c;
            if (base == null || base <= 0) continue;
            Decimal off = pct ? base * value / 100 : Math.min(value, base);
            Decimal q = (l.Quantity == null ? 1 : l.Quantity) / groupQty(l);
            String root = l.vlocity_cmt__RootItemId__c == null ? l.vlocity_cmt__AssetReferenceId__c : l.vlocity_cmt__RootItemId__c;
            Decimal n = rootN.containsKey(root) ? rootN.get(root) : 1;
            total += off * q * n; perSet += off * q; lines++; roots.add(root);
        }
        Decimal locs = 0;
        Set<String> places = new Set<String>();
        for (String r : roots) {
            String place = rootPlace.containsKey(r) ? rootPlace.get(r) : r;
            if (places.add(place)) locs += rootN.containsKey(r) ? rootN.get(r) : 1;
        }
        return new Map<String, Object>{ 'lines' => lines, 'rootLines' => roots.size(), 'locations' => locs, 'total' => total.setScale(2), 'perLocation' => perSet.setScale(2), 'charge' => charge };
    }

    private static Id pricingVariable(String charge, Boolean pct) {
        String code = (charge == 'oneTime' ? 'OT_STD_PRC_ADJ_' : 'REC_MNTH_STD_PRC_ADJ_') + (pct ? 'PCT' : 'ABS');
        return [SELECT Id FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = :code LIMIT 1].Id;
    }

    /** Creates one discount on a cart without repricing: from a discount template (standard engine), or a custom one (same records). */
    private static Id createDiscount(String cartId, Map<String, Object> def) {
        String templateId = (String) def.get('templateId');
        if (String.isNotBlank(templateId)) {
            cpqJson('postCartsDiscounts', new Map<String, Object>{ 'cartId' => cartId, 'discountTemplateIds' => new List<Object>{ templateId } });
            List<vlocity_cmt__QuoteDiscount__c> ds = [SELECT Id FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :cartId AND vlocity_cmt__DiscountTemplateId__c = :templateId ORDER BY CreatedDate DESC LIMIT 1];
            return ds.isEmpty() ? null : ds[0].Id;
        }
        String name = String.valueOf(def.get('name') == null ? '' : def.get('name')).trim();
        if (String.isBlank(name)) throw new EsmException('Give the discount a name.');
        Decimal value = def.get('value') == null ? 0 : Math.abs(Decimal.valueOf(String.valueOf(def.get('value'))));
        Boolean pct = def.get('method') != 'amount';
        if (value <= 0) throw new EsmException('Enter how much the discount takes off.');
        if (pct && value > 100) throw new EsmException('A percentage discount can take off at most 100%.');
        String charge = def.get('charge') == 'oneTime' ? 'oneTime' : 'recurring';
        List<String> prods = strs(def.get('productIds'));
        Boolean hold = approvalReady();
        // no approval hold and every eligible line: created by ESM itself, with the request ESM's Create Custom Discount screen sends
        if (!hold && prods.isEmpty()) return createCustomThroughEsm(cartId, name.left(80), charge, pct, value);
        vlocity_cmt__QuoteDiscount__c d = new vlocity_cmt__QuoteDiscount__c(Name = name.left(80), vlocity_cmt__QuoteId__c = cartId, vlocity_cmt__Action__c = 'New',
            vlocity_cmt__AppliesToAllItems__c = prods.isEmpty(), vlocity_cmt__ApprovalStatus__c = 'Not Submitted', vlocity_cmt__DiscountType__c = 'Order',
            vlocity_cmt__DurationUnitOfMeasure__c = 'Month', vlocity_cmt__Status__c = 'Not Activated',
            vlocity_cmt__Description__c = def.get('description') == null ? null : String.valueOf(def.get('description')).left(255),
            vlocity_cmt__ReferenceNumber__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128)));
        if (hold) d.vlocity_cmt__Description__c = withHeld(d.vlocity_cmt__Description__c, charge, pct ? 'percent' : 'amount', value);
        insert d;   // ESM-DEVIATION D-01: custom discount written directly, held unpriced until approved (see docs/DEVIATIONS.md)
        // a custom discount needs approval: it is held (no pricing, so no price changes anywhere) until it is approved, then activated
        if (!hold) insert new vlocity_cmt__QuoteDiscountPricing__c(Name = name.left(80), vlocity_cmt__QuoteDiscountId__c = d.Id, vlocity_cmt__AdjustmentValue__c = -value, vlocity_cmt__PricingVariableId__c = pricingVariable(charge, pct));
        List<vlocity_cmt__QuoteDiscountItem__c> items = new List<vlocity_cmt__QuoteDiscountItem__c>();
        for (String p : prods) items.add(new vlocity_cmt__QuoteDiscountItem__c(Name = name.left(80), vlocity_cmt__QuoteDiscountId__c = d.Id, vlocity_cmt__ProductId__c = p));
        if (!items.isEmpty()) insert items;
        // sent for approval straight away (custom discounts are always created on the Enterprise Quote, see addDiscount)
        if (hold) submitForApproval(d.Id, def.get('reason') == null ? null : String.valueOf(def.get('reason')));
        return d.Id;
    }

    /**
     * A custom discount created by ESM (CpqAppHandler.postCartsDiscounts, as CPQ_ApplyDiscount does for createCustomDiscount):
     * the items block is the one ESM's Create Custom Discount screen sends (captured in esm264, 15 Nov). ESM creates the
     * discount, its pricing row and its status; the cart is repriced afterwards as for any discount.
     */
    public static Id createCustomThroughEsm(String cartId, String name, String charge, Boolean pct, Decimal value) {
        List<Object> types = new List<Object>{ new Map<String, Object>{ 'method' => 'Percent', 'detailType' => 'Discount', 'value' => '%' },
                                               new Map<String, Object>{ 'method' => 'Absolute', 'detailType' => 'Discount', 'value' => 'abs' } };
        Map<String, Object> rec = new Map<String, Object>{
            'Discount Name' => new Map<String, Object>{ 'label' => 'Discount Name', 'value' => name },
            'Allocation' => new Map<String, Object>{ 'label' => 'Discount Type', 'selectedDiscountType' => new Map<String, Object>{ 'value' => 'Order', 'name' => 'Order' } },
            'All items in cart' => new Map<String, Object>{ 'label' => 'All items in cart', 'value' => true },
            'Product' => new Map<String, Object>{ 'label' => 'Product', 'products' => new List<Object>(), 'value' => '' },
            'Category' => new Map<String, Object>{ 'label' => 'Category', 'categories' => new List<Object>(), 'value' => '' },
            'Duration unit' => new Map<String, Object>{ 'label' => 'Duration unit', 'value' => 'Month' },
            'End date' => new Map<String, Object>{ 'label' => 'End Date', 'value' => null },
            'Active period' => new Map<String, Object>{ 'label' => 'Active Period', 'value' => null },
            'Discount' => new Map<String, Object>{ 'label' => 'Discount', 'value' => '', 'discounts' => new List<Object>{
                new Map<String, Object>{ 'chargeType' => 'Recurring', 'types' => types, 'value' => charge == 'recurring' ? (Object) value : null,
                    'selectedAdjustmentMethod' => new Map<String, Object>{ 'value' => pct ? '%' : 'abs' } },
                new Map<String, Object>{ 'chargeType' => 'One-time', 'types' => types, 'value' => charge == 'oneTime' ? (Object) value : null,
                    'selectedAdjustmentMethod' => new Map<String, Object>{ 'value' => pct ? '%' : 'abs' } } } }
        };
        cpqJson('postCartsDiscounts', new Map<String, Object>{ 'cartId' => cartId, 'items' => new Map<String, Object>{ 'records' => new List<Object>{ rec } } });
        List<vlocity_cmt__QuoteDiscount__c> ds = [SELECT Id FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :cartId AND Name = :name AND vlocity_cmt__DiscountTemplateId__c = null ORDER BY CreatedDate DESC LIMIT 1];
        if (ds.isEmpty() && !Test.isRunningTest()) throw new EsmException('ESM did not create the discount.');
        return ds.isEmpty() ? null : ds[0].Id;
    }

    // ================= held discounts: a custom discount changes no price until it is approved =================
    private static final String HELD = '[esm-held ';
    private static String withHeld(String description, String charge, String method, Decimal value) {
        return (String.isBlank(description) ? '' : description + '\n') + HELD + charge + '|' + method + '|' + value.stripTrailingZeros().toPlainString() + ']';
    }
    @TestVisible private static Map<String, Object> heldPricing(String description) {
        if (String.isBlank(description) || !description.contains(HELD)) return null;
        List<String> p = description.substringAfter(HELD).substringBefore(']').split('\\|');
        if (p.size() < 3) return null;
        return new Map<String, Object>{ 'charge' => p[0], 'method' => p[1], 'value' => Decimal.valueOf(p[2]) };
    }
    private static String stripHeld(String description) {
        if (String.isBlank(description) || !description.contains(HELD)) return description;
        String s = (description.substringBefore(HELD) + description.substringAfter(HELD).substringAfter(']')).trim();
        return String.isBlank(s) ? null : s;
    }
    /** Applies an approved held custom discount: its pricing is added (the quote is then repriced). Returns how many. */
    @TestVisible private static Integer activateApproved(String quoteId, Id onlyId) {
        List<vlocity_cmt__QuoteDiscount__c> ready = new List<vlocity_cmt__QuoteDiscount__c>();
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Id, Name, vlocity_cmt__Description__c, (SELECT Id FROM vlocity_cmt__QuoteDiscountPricing__r LIMIT 1) FROM vlocity_cmt__QuoteDiscount__c
                                                WHERE vlocity_cmt__QuoteId__c = :quoteId AND Id = :onlyId AND vlocity_cmt__ApprovalStatus__c = 'Approved' AND vlocity_cmt__DiscountTemplateId__c = null LIMIT 50])
            if (d.vlocity_cmt__QuoteDiscountPricing__r.isEmpty() && heldPricing(d.vlocity_cmt__Description__c) != null) ready.add(d);
        if (ready.isEmpty()) return 0;
        List<vlocity_cmt__QuoteDiscountPricing__c> rows = new List<vlocity_cmt__QuoteDiscountPricing__c>();
        for (vlocity_cmt__QuoteDiscount__c d : ready) {
            Map<String, Object> h = heldPricing(d.vlocity_cmt__Description__c);
            rows.add(new vlocity_cmt__QuoteDiscountPricing__c(Name = d.Name, vlocity_cmt__QuoteDiscountId__c = d.Id, vlocity_cmt__AdjustmentValue__c = -1 * (Decimal) h.get('value'),
                vlocity_cmt__PricingVariableId__c = pricingVariable(String.valueOf(h.get('charge')), h.get('method') != 'amount')));
            d.vlocity_cmt__Description__c = stripHeld(d.vlocity_cmt__Description__c);
        }
        // ESM-DEVIATION D-01: the held value becomes ESM's pricing row on approval
        insert rows;
        update ready;
        return ready.size();
    }

    // ================= discount approval (ESM custom discount approval, ESM Discount Approvals queue) =================
    private static final String APPROVAL_PROCESS = 'ESM_Custom_Discount_Approval';
    private static final String APPROVAL_QUEUE = 'ESM_Discount_Approvals';
    private static Map<String, Boolean> eqCache = new Map<String, Boolean>();
    private static Boolean isEnterpriseQuote(String cartId) {
        if (!eqCache.containsKey(cartId)) {
            List<Quote> q = [SELECT RecordType.DeveloperName FROM Quote WHERE Id = :cartId LIMIT 1];
            eqCache.put(cartId, !q.isEmpty() && q[0].RecordType != null && q[0].RecordType.DeveloperName == 'EnterpriseQuote');
        }
        return eqCache.get(cartId);
    }
    private static Boolean approvalReadyCache;
    private static Boolean approvalReady() {
        if (approvalReadyCache == null) approvalReadyCache = [SELECT COUNT() FROM ProcessDefinition WHERE DeveloperName = :APPROVAL_PROCESS AND State = 'Active'] > 0;
        return approvalReadyCache;
    }
    private static List<User> approversCache;
    /** Members of the deal-desk queue (users only). */
    private static List<User> approvers() {
        if (approversCache != null) return approversCache;
        Set<Id> ids = new Set<Id>();
        for (GroupMember m : [SELECT UserOrGroupId FROM GroupMember WHERE Group.DeveloperName = :APPROVAL_QUEUE AND Group.Type = 'Queue'])
            if (String.valueOf(m.UserOrGroupId).startsWith('005')) ids.add(m.UserOrGroupId);
        approversCache = [SELECT Id, Name FROM User WHERE Id IN :ids AND IsActive = true ORDER BY Name];
        return approversCache;
    }
    /** The queue member with the fewest open approvals, so the deal desk shares the work. */
    private static Id pickApprover() {
        List<User> us = approvers();
        if (us.isEmpty()) return null;
        Map<Id, Integer> load = new Map<Id, Integer>();
        for (User u : us) load.put(u.Id, 0);
        for (AggregateResult ar : [SELECT ActorId a, COUNT(Id) c FROM ProcessInstanceWorkitem WHERE ActorId IN :load.keySet() GROUP BY ActorId])
            load.put((Id) ar.get('a'), (Integer) ar.get('c'));
        Id best = us[0].Id;
        for (User u : us) if (load.get(u.Id) < load.get(best)) best = u.Id;
        return best;
    }
    /** Submits a custom discount for approval. Template discounts are pre-approved and never submitted. */
    private static void submitForApproval(Id discountId, String reason) {
        vlocity_cmt__QuoteDiscount__c d = [SELECT Id, vlocity_cmt__DiscountTemplateId__c, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :discountId];
        if (d.vlocity_cmt__DiscountTemplateId__c != null || d.vlocity_cmt__ApprovalStatus__c == 'Approved' || d.vlocity_cmt__ApprovalStatus__c == 'Pending') return;
        if (!approvalReady()) return;
        Id approver = pickApprover();
        if (approver == null) throw new EsmException('No one is in the ESM Discount Approvals queue yet, so the discount could not be sent for approval. Ask your admin to add the deal desk to the queue.');
        Approval.ProcessSubmitRequest r = new Approval.ProcessSubmitRequest();
        r.setObjectId(discountId);
        r.setProcessDefinitionNameOrId(APPROVAL_PROCESS);
        r.setNextApproverIds(new List<Id>{ approver });
        r.setComments(String.isBlank(reason) ? 'Custom quote discount from the ESM New Experience' : reason.left(4000));
        Approval.process(r);
    }
    private static ProcessInstanceWorkitem openWorkitem(Id discountId) {
        List<ProcessInstanceWorkitem> w = [SELECT Id, ActorId, Actor.Name, CreatedDate FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId = :discountId AND ProcessInstance.Status = 'Pending' ORDER BY CreatedDate DESC LIMIT 1];
        return w.isEmpty() ? null : w[0];
    }
    private static Boolean isAdmin() {
        return [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :UserInfo.getUserId() AND PermissionSet.PermissionsModifyAllData = true] > 0;
    }
    /** Approve or reject a discount (the assigned approver, or an admin). */
    public static Map<String, Object> decideDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        Id discountId = (Id) String.valueOf(b.get('discountId'));
        String decision = String.valueOf(b.get('decision')) == 'Reject' ? 'Reject' : 'Approve';
        ProcessInstanceWorkitem w = openWorkitem(discountId);
        if (w == null) throw new EsmException('This discount is not waiting for approval.');
        if (decision == 'Reject' && String.isBlank((String) b.get('comments'))) throw new EsmException('Say why the discount is rejected, so the sales user knows what to change.');
        Approval.ProcessWorkitemRequest r = new Approval.ProcessWorkitemRequest();
        r.setWorkitemId(w.Id);
        r.setAction(decision);
        if (b.get('comments') != null) r.setComments(String.valueOf(b.get('comments')).left(4000));
        Approval.process(r);
        return getDiscounts(cartId);   // approved: still not applied; the user applies it to the quote separately
    }
    /** Applies an approved custom discount to the quote, when the user chooses to (approving and applying are separate). The UI then reprices. */
    public static Map<String, Object> applyApprovedDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        Id discountId = (Id) String.valueOf(b.get('discountId'));
        vlocity_cmt__QuoteDiscount__c d = [SELECT Id, vlocity_cmt__ApprovalStatus__c, vlocity_cmt__QuoteId__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :discountId];
        if (d.vlocity_cmt__ApprovalStatus__c != 'Approved') throw new EsmException('This discount is not approved yet, so it cannot be applied.');
        Integer n = activateApproved(d.vlocity_cmt__QuoteId__c, discountId);
        // also when it was applied to the quote earlier: copies still held in open working carts are released
        Integer copies = releaseCartCopies(d.vlocity_cmt__QuoteId__c, discountId);
        if (n == 0 && copies == 0) throw new EsmException('This discount is already applied.');
        Map<String, Object> out = getDiscounts(cartId);
        out.put('activated', n);
        out.put('cartCopiesReleased', copies);
        return out;
    }
    /**
     * A working cart opened from the quote while a discount waited for approval carries its own held copy (same name). When the quote's
     * discount is approved and applied, the copies in the quote's open working carts are released too, so those carts price with it.
     */
    @TestVisible private static Integer releaseCartCopies(String quoteId, Id discountId) {
        String name = [SELECT Name FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :discountId].Name;
        List<vlocity_cmt__QuoteDiscount__c> copies = [SELECT Id, vlocity_cmt__QuoteId__c FROM vlocity_cmt__QuoteDiscount__c WHERE Name = :name AND Id != :discountId
                                                      AND vlocity_cmt__QuoteId__r.vlocity_cmt__ParentQuoteId__c = :quoteId AND vlocity_cmt__QuoteId__r.RecordType.DeveloperName = 'WorkingCart'
                                                      AND vlocity_cmt__DiscountTemplateId__c = null LIMIT 50];
        Integer added = addToOpenCarts(quoteId, discountId, copies);
        if (copies.isEmpty()) return added;
        // ESM-DEVIATION D-01: the copy follows the quote's approval decision, then its held value becomes ESM's pricing row
        List<vlocity_cmt__QuoteDiscount__c> upd = new List<vlocity_cmt__QuoteDiscount__c>();
        for (vlocity_cmt__QuoteDiscount__c c : copies) upd.add(new vlocity_cmt__QuoteDiscount__c(Id = c.Id, vlocity_cmt__ApprovalStatus__c = 'Approved'));
        update upd;
        Integer n = added;
        for (vlocity_cmt__QuoteDiscount__c c : copies) n += activateApproved(c.vlocity_cmt__QuoteId__c, c.Id);
        return n;
    }
    /**
     * An open working cart opened before the discount was created has no copy of it: once approved and applied to the quote, the
     * discount is added to the cart too. On all eligible lines ESM creates it (as its Create Custom Discount); for chosen products the
     * quote's discount is copied with its pricing and products.
     */
    @TestVisible private static Integer addToOpenCarts(String quoteId, Id discountId, List<vlocity_cmt__QuoteDiscount__c> copies) {
        Set<Id> withCopy = new Set<Id>();
        for (vlocity_cmt__QuoteDiscount__c c : copies) withCopy.add(c.vlocity_cmt__QuoteId__c);
        List<Quote> carts = [SELECT Id FROM Quote WHERE vlocity_cmt__ParentQuoteId__c = :quoteId AND RecordType.DeveloperName = 'WorkingCart' AND Id NOT IN :withCopy LIMIT 20];
        if (carts.isEmpty()) return 0;
        vlocity_cmt__QuoteDiscount__c d = [SELECT Id, Name, vlocity_cmt__DiscountTemplateId__c, vlocity_cmt__AppliesToAllItems__c, vlocity_cmt__Description__c,
                                                  (SELECT vlocity_cmt__AdjustmentValue__c, vlocity_cmt__PricingVariableId__c, vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c FROM vlocity_cmt__QuoteDiscountPricing__r),
                                                  (SELECT vlocity_cmt__ProductId__c FROM vlocity_cmt__QuoteDiscountItems__r)
                                           FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :discountId];
        Map<String, Object> def = definitionOf(d);
        if (def.get('value') == null) return 0;
        Integer n = 0;
        for (Quote c : carts) {
            if (d.vlocity_cmt__AppliesToAllItems__c == true && !Test.isRunningTest()) {
                createCustomThroughEsm(c.Id, d.Name, String.valueOf(def.get('charge')), def.get('method') != 'amount', (Decimal) def.get('value'));
            } else {
                // ESM-DEVIATION D-01: a discount for chosen products is copied to the open cart with its pricing and products (ESM's custom discount screen covers all items only)
                vlocity_cmt__QuoteDiscount__c x = new vlocity_cmt__QuoteDiscount__c(Name = d.Name, vlocity_cmt__QuoteId__c = c.Id, vlocity_cmt__AppliesToAllItems__c = d.vlocity_cmt__AppliesToAllItems__c,
                                                                                    vlocity_cmt__Description__c = stripHeld(d.vlocity_cmt__Description__c));
                insert x;
                List<vlocity_cmt__QuoteDiscountPricing__c> ps = new List<vlocity_cmt__QuoteDiscountPricing__c>();
                for (vlocity_cmt__QuoteDiscountPricing__c p : d.vlocity_cmt__QuoteDiscountPricing__r)
                    ps.add(new vlocity_cmt__QuoteDiscountPricing__c(Name = d.Name, vlocity_cmt__QuoteDiscountId__c = x.Id, vlocity_cmt__AdjustmentValue__c = p.vlocity_cmt__AdjustmentValue__c, vlocity_cmt__PricingVariableId__c = p.vlocity_cmt__PricingVariableId__c));
                insert ps;
                List<vlocity_cmt__QuoteDiscountItem__c> its = new List<vlocity_cmt__QuoteDiscountItem__c>();
                for (vlocity_cmt__QuoteDiscountItem__c i : d.vlocity_cmt__QuoteDiscountItems__r)
                    its.add(new vlocity_cmt__QuoteDiscountItem__c(vlocity_cmt__QuoteDiscountId__c = x.Id, vlocity_cmt__ProductId__c = i.vlocity_cmt__ProductId__c));
                insert its;
            }
            n++;
        }
        return n;
    }
    /** Send a discount for approval again (after a rejection, or if it was not sent). */
    public static Map<String, Object> resubmitDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        submitForApproval((Id) String.valueOf(b.get('discountId')), b.get('reason') == null ? null : String.valueOf(b.get('reason')));
        return getDiscounts(cartId);
    }
    /** Approval details for the panel: who it is with, since when, whether this user can decide, and the last decision with its comment. */
    private static void addApprovalInfo(Map<String, Map<String, Object>> byId) {
        if (byId.isEmpty()) return;
        Set<Id> ids = new Set<Id>();
        for (String k : byId.keySet()) ids.add((Id) k);
        Boolean admin = isAdmin();
        List<ProcessInstanceWorkitem> ws = [SELECT ProcessInstance.TargetObjectId, ActorId, CreatedDate FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :ids AND ProcessInstance.Status = 'Pending'];
        List<ProcessInstance> pis = [SELECT TargetObjectId, Status, LastModifiedDate, (SELECT StepStatus, Comments, ActorId, CreatedDate FROM StepsAndWorkitems WHERE StepStatus IN ('Approved', 'Rejected') ORDER BY CreatedDate DESC LIMIT 1)
                                     FROM ProcessInstance WHERE TargetObjectId IN :ids ORDER BY CreatedDate DESC];
        Set<Id> people = new Set<Id>();
        for (ProcessInstanceWorkitem w : ws) people.add(w.ActorId);
        for (ProcessInstance pi : pis) for (ProcessInstanceHistory h : pi.StepsAndWorkitems) people.add(h.ActorId);
        Map<Id, String> nameOf = new Map<Id, String>();
        for (User u : [SELECT Id, Name FROM User WHERE Id IN :people]) nameOf.put(u.Id, u.Name);
        for (ProcessInstanceWorkitem w : ws) {
            Map<String, Object> d = byId.get(w.ProcessInstance.TargetObjectId);
            d.put('approver', nameOf.get(w.ActorId)); d.put('submittedDate', w.CreatedDate);
            d.put('canDecide', w.ActorId == UserInfo.getUserId() || admin);
        }
        for (ProcessInstance pi : pis) {
            Map<String, Object> d = byId.get(pi.TargetObjectId);
            if (d.containsKey('decisionBy') || pi.StepsAndWorkitems.isEmpty()) continue;
            ProcessInstanceHistory h = pi.StepsAndWorkitems[0];
            d.put('decisionBy', nameOf.get(h.ActorId)); d.put('decisionDate', h.CreatedDate); d.put('decisionComment', h.Comments);
        }
    }

    /**
     * Reprices one batch of root lines (the standard engine prices 20 per call, so large quotes stay within limits). The UI calls this
     * until 'next' is empty and shows the progress; 'priced' is the number of lines priced in this batch.
     */
    public static Map<String, Object> repriceStep(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        String last = b.get('lastRecordId') == null ? null : String.valueOf(b.get('lastRecordId'));
        Map<String, Object> input = new Map<String, Object>{ 'cartId' => cartId, 'pagesize' => 20 };
        if (String.isNotBlank(last)) input.put('lastRecordId', last);
        // the engine leaves out the next-batch pointer when it sees a REST request, so call it outside the REST context
        RestRequest req = RestContext.request; RestResponse resp = RestContext.response;
        Map<String, Object> res;
        try { RestContext.request = null; res = cpqJson('priceCart', input); }
        finally { RestContext.request = req; RestContext.response = resp; }
        String next = null; Integer priced = 0;
        if (res.get('totalSize') != null) priced = Integer.valueOf(String.valueOf(res.get('totalSize')));
        try {
            Map<String, Object> np = (Map<String, Object>) ((Map<String, Object>) res.get('actions')).get('nextproducts');
            Object nx = ((Map<String, Object>) ((Map<String, Object>) np.get('remote')).get('params')).get('lastRecordId');
            if (nx != null && priced > 0 && String.valueOf(nx) != last) next = String.valueOf(nx);
        } catch (Exception e) { next = null; }
        Integer total = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null];
        return new Map<String, Object>{ 'next' => next, 'priced' => priced, 'total' => total };
    }

    /**
     * Reprices a quote or working cart with ESM. Up to 20 root lines: one call to ESM's priceCart (its page size), done at once.
     * More: ESM's background bulk pricing (VOIAsyncProcess with ESM_ExecuteBulkPriceLineItems, the step ESM's own bulk
     * configuration uses), so large quotes are priced on the server and keep going if the screen is closed; the screen follows
     * it with repricestatus. Items are the root lines' asset reference ids, as ESM_PriceLineItems passes them.
     */
    @TestVisible static Boolean forceBackgroundPricing = false;
    @TestVisible static Integer BACKGROUND_FROM_LOCATIONS = 200;
    public static Map<String, Object> startReprice(String cartId) {
        List<String> refs = new List<String>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null LIMIT 10000])
            if (l.vlocity_cmt__AssetReferenceId__c != null) refs.add(l.vlocity_cmt__AssetReferenceId__c);
        // a quote with many locations takes ESM longer than one request allows to price, even with few lines (its quote
        // discounts are checked across every location), so it is priced in the background like a quote with many lines
        Boolean manyLocations = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :cartId LIMIT 201] > BACKGROUND_FROM_LOCATIONS;
        if (refs.size() <= 20 && !manyLocations && !forceBackgroundPricing) {
            Map<String, Object> r = repriceStep(new Map<String, Object>{ 'cartId' => cartId });
            return new Map<String, Object>{ 'done' => true, 'priced' => r.get('priced'), 'total' => refs.size() };
        }
        Map<String, Object> input = new Map<String, Object>{
            'additionalData' => new Map<String, Object>{ 'cartId' => cartId, 'cartType' => 'Quote', 'userId' => UserInfo.getUserId() },
            'asyncProcessName' => 'Bulk price for ' + cartId, 'itemsToProcessList' => refs,
            'referenceId' => cartId + '_bulk_price_' + String.valueOf(System.currentTimeMillis()),
            'asyncProcessSteps' => new List<Object>{ new Map<String, Object>{ 'stepName' => 'Bulk Price', 'asyncJobDetails' => new Map<String, Object>{
                'executeProcess' => new Map<String, Object>{ 'asyncJobNumberOfRetriesOnFail' => 0, 'executeAsyncJobsInSequence' => true,
                    'itemsToProcessPerAsyncJob' => 1, 'name' => 'ESM_ExecuteBulkPriceLineItems', 'type' => 'Integration Procedure' } } } }
        };
        Map<String, Object> out = new Map<String, Object>();
        if (mockAsyncStart != null) out = mockAsyncStart;
        else ((vlocity_cmt.VlocityOpenInterface) Type.forName('vlocity_cmt', 'VOIAsyncProcess').newInstance()).invokeMethod('startAsyncJob', input, out, new Map<String, Object>());
        if (out.get('asyncProcessId') == null) throw new EsmException('ESM did not start the pricing: ' + String.valueOf(out.get('statusMessage')));
        return new Map<String, Object>{ 'done' => false, 'jobId' => out.get('asyncProcessId'), 'total' => refs.size() };
    }
    @TestVisible static Map<String, Object> mockAsyncStart;

    /** Progress of ESM's background pricing: lines priced so far, and whether it finished (or failed, with ESM's message). */
    public static Map<String, Object> repriceStatus(String jobId) {
        List<vlocity_cmt__AsyncProcess__c> ps = [SELECT vlocity_cmt__Status__c, vlocity_cmt__Message__c, vlocity_cmt__ItemsToProcessList__c FROM vlocity_cmt__AsyncProcess__c WHERE Id = :jobId];
        if (ps.isEmpty()) throw new EsmException('That pricing job no longer exists.');
        Integer ok = 0, failed = 0;
        for (AggregateResult ar : [SELECT vlocity_cmt__Status__c s, COUNT(Id) n FROM vlocity_cmt__AsyncProcessJob__c WHERE vlocity_cmt__AsyncProcessId__c = :jobId GROUP BY vlocity_cmt__Status__c]) {
            String st = String.valueOf(ar.get('s')); Integer n = (Integer) ar.get('n');
            if (st == 'Success') ok += n; else if (st == 'Failed' || st == 'Error') failed += n;
        }
        String status = ps[0].vlocity_cmt__Status__c;
        Integer total = 0;
        try { total = ((List<Object>) JSON.deserializeUntyped(ps[0].vlocity_cmt__ItemsToProcessList__c)).size(); } catch (Exception e) { total = ok + failed; }
        Boolean done = status == 'Success' || status == 'Failed' || status == 'Error' || status == 'Cancelled';
        return new Map<String, Object>{ 'done' => done, 'status' => status, 'priced' => Math.min(ok, total), 'failed' => failed, 'total' => total,
            'message' => done && status != 'Success' ? ps[0].vlocity_cmt__Message__c : null };
    }

    /** Adds a discount and reprices the cart; returns the discounts and header totals as they are now. */
    public static Map<String, Object> addDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        if (String.isBlank((String) b.get('templateId')) && !isEnterpriseQuote(cartId)) {
            List<Quote> wc = [SELECT vlocity_cmt__ParentQuoteId__c FROM Quote WHERE Id = :cartId LIMIT 1];
            if (!wc.isEmpty() && wc[0].vlocity_cmt__ParentQuoteId__c != null) cartId = wc[0].vlocity_cmt__ParentQuoteId__c;
        }
        Id id = createDiscount(cartId, b);   // the UI then reprices the cart (startReprice)
        Map<String, Object> out = getDiscounts(cartId);
        out.put('createdId', id);
        out.put('totals', lineTotals(Database.query('SELECT ' + TOTAL_FIELDS + ' FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null LIMIT 20000')));
        return out;
    }

    /** Removes a discount with the standard engine (it reprices the cart). */
    public static Map<String, Object> removeDiscount(Map<String, Object> b) {
        String cartId = String.valueOf(b.get('cartId'));
        String id = String.valueOf(b.get('discountId'));
        vlocity_cmt__QuoteDiscount__c d = [SELECT Id, Name, vlocity_cmt__DiscountTemplateId__c, vlocity_cmt__AppliesToAllItems__c, vlocity_cmt__Description__c,
                                                  (SELECT vlocity_cmt__AdjustmentValue__c, vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c FROM vlocity_cmt__QuoteDiscountPricing__r),
                                                  (SELECT vlocity_cmt__ProductId__c FROM vlocity_cmt__QuoteDiscountItems__r)
                                           FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :id AND vlocity_cmt__QuoteId__c = :cartId];
        Map<String, Object> removed = definitionOf(d);
        recallIfPending(d.Id);
        cpqJson('deleteCartDiscount', new Map<String, Object>{ 'cartId' => cartId, 'id' => id, 'price' => false });
        Map<String, Object> out = getDiscounts(cartId);
        out.put('removed', removed);
        out.put('totals', lineTotals(Database.query('SELECT ' + TOTAL_FIELDS + ' FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null LIMIT 20000')));
        return out;
    }

    /** A pending approval is recalled before the discount is removed, so nothing is left in the approver's list. */
    private static void recallIfPending(Id discountId) {
        ProcessInstanceWorkitem w = openWorkitem(discountId);
        if (w == null) return;
        Approval.ProcessWorkitemRequest r = new Approval.ProcessWorkitemRequest();
        r.setWorkitemId(w.Id); r.setAction('Removed'); r.setComments('Discount removed from the quote');
        Approval.process(r);
    }

    /** A discount as a definition that can be created again (Undo, or copying a working cart's change to the quote). */
    private static Map<String, Object> definitionOf(vlocity_cmt__QuoteDiscount__c d) {
        if (d.vlocity_cmt__DiscountTemplateId__c != null) return new Map<String, Object>{ 'templateId' => d.vlocity_cmt__DiscountTemplateId__c, 'name' => d.Name };
        Map<String, Object> def = new Map<String, Object>{ 'name' => d.Name, 'description' => d.vlocity_cmt__Description__c };
        for (vlocity_cmt__QuoteDiscountPricing__c p : d.vlocity_cmt__QuoteDiscountPricing__r) {
            String code = p.vlocity_cmt__PricingVariableId__r == null ? null : p.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c;
            def.put('charge', charge(code)); def.put('method', method(code)); def.put('value', p.vlocity_cmt__AdjustmentValue__c == null ? 0 : Math.abs(p.vlocity_cmt__AdjustmentValue__c));
        }
        Map<String, Object> held = heldPricing(d.vlocity_cmt__Description__c);
        if (held != null && !def.containsKey('value')) { def.putAll(held); def.put('description', stripHeld(d.vlocity_cmt__Description__c)); }
        List<String> prods = new List<String>();
        for (vlocity_cmt__QuoteDiscountItem__c i : d.vlocity_cmt__QuoteDiscountItems__r) prods.add(i.vlocity_cmt__ProductId__c);
        def.put('productIds', prods);
        return def;
    }

    /**
     * After a working cart is applied: its discount changes reach the Enterprise Quote. Added discounts are created on the quote,
     * removed ones (matched by name) are deleted there, then the quote is priced once. Nothing happens if the cart was cancelled.
     */
    /**
     * ESM's apply copies the working cart's discounts onto the Enterprise Quote. A discount that was already on the quote (the cart only
     * held a copy, to show its effect) then appears twice. The newer duplicates (same name, template, products and pricing) are removed
     * with ESM's delete; the oldest stays, with its approval history. Returns how many were removed (the caller reprices when > 0).
     */
    public static Integer removeCopiedDuplicates(String quoteId) {
        Map<String, Id> keep = new Map<String, Id>();
        List<Id> extra = new List<Id>();
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Id, Name, vlocity_cmt__DiscountTemplateId__c, vlocity_cmt__AppliesToAllItems__c,
                                                       (SELECT vlocity_cmt__AdjustmentValue__c, vlocity_cmt__PricingVariableId__c FROM vlocity_cmt__QuoteDiscountPricing__r ORDER BY vlocity_cmt__PricingVariableId__c),
                                                       (SELECT vlocity_cmt__ProductId__c FROM vlocity_cmt__QuoteDiscountItems__r ORDER BY vlocity_cmt__ProductId__c)
                                                FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId ORDER BY CreatedDate, Id LIMIT 200]) {
            List<String> parts = new List<String>{ d.Name, String.valueOf(d.vlocity_cmt__DiscountTemplateId__c), String.valueOf(d.vlocity_cmt__AppliesToAllItems__c) };
            for (vlocity_cmt__QuoteDiscountPricing__c p : d.vlocity_cmt__QuoteDiscountPricing__r) parts.add(p.vlocity_cmt__PricingVariableId__c + '=' + p.vlocity_cmt__AdjustmentValue__c);
            for (vlocity_cmt__QuoteDiscountItem__c i : d.vlocity_cmt__QuoteDiscountItems__r) parts.add(String.valueOf(i.vlocity_cmt__ProductId__c));
            String k = String.join(parts, '|');
            if (keep.containsKey(k)) extra.add(d.Id); else keep.put(k, d.Id);
        }
        for (Id x : extra) {
            recallIfPending(x);
            if (Test.isRunningTest()) delete new vlocity_cmt__QuoteDiscount__c(Id = x);   // unit tests only: ESM's delete cannot run in tests
            else cpqJson('deleteCartDiscount', new Map<String, Object>{ 'cartId' => quoteId, 'id' => x, 'price' => false });
        }
        return extra.size();
    }

    public static Map<String, Object> syncDiscounts(Map<String, Object> b) {
        String quoteId = String.valueOf(b.get('quoteId'));
        Integer added = 0, removed = 0;
        for (String name : strs(b.get('remove'))) {
            for (vlocity_cmt__QuoteDiscount__c d : [SELECT Id FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name]) {
                recallIfPending(d.Id);
                cpqJson('deleteCartDiscount', new Map<String, Object>{ 'cartId' => quoteId, 'id' => d.Id, 'price' => false });
                removed++;
            }
        }
        if (b.get('add') instanceof List<Object>) for (Object o : (List<Object>) b.get('add')) {
            Map<String, Object> def = (Map<String, Object>) o;
            String name = String.valueOf(def.get('name'));
            // the standard apply may already have copied the cart's discount onto the quote: then it only needs repricing
            if (name == null || [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name] == 0) createDiscount(quoteId, def);
            else for (vlocity_cmt__QuoteDiscount__c q : [SELECT Id FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name AND vlocity_cmt__DiscountTemplateId__c = null])
                submitForApproval(q.Id, def.get('reason') == null ? null : String.valueOf(def.get('reason')));   // copied onto the quote by the standard apply: send it for approval now
            added++;
        }
        Integer duplicates = removeCopiedDuplicates(quoteId);
        return new Map<String, Object>{ 'added' => added, 'removed' => removed, 'duplicatesRemoved' => duplicates };   // the UI then reprices the quote in batches
    }

    // ================= price waterfall support =================
    private static Decimal num(Object o) { return o == null ? null : Decimal.valueOf(String.valueOf(o)); }
    private static String charge(String code) { return code != null && code.startsWith('OT') ? 'oneTime' : 'recurring'; }
    private static String method(String code) { return code != null && code.endsWith('_PCT') ? 'percent' : 'amount'; }

    /** Promotions and discounts on the Enterprise Quote, as rules the UI can use to ESTIMATE new working-cart lines. */
    private static List<Map<String, Object>> quoteAdjustments(String quoteId) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        try {
            for (SObject d : Database.query(
                'SELECT Id, Name, vlocity_cmt__DiscountType__c, vlocity_cmt__AppliesToAllItems__c, vlocity_cmt__Status__c, vlocity_cmt__Description__c, vlocity_cmt__ApprovalStatus__c, ' +
                'vlocity_cmt__EffectiveStartDate__c, vlocity_cmt__EffectiveEndDate__c, vlocity_cmt__Duration__c, vlocity_cmt__DurationUnitOfMeasure__c, CreatedBy.Name, CreatedDate, ' +
                '(SELECT vlocity_cmt__AdjustmentValue__c, vlocity_cmt__Amount__c, vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c FROM vlocity_cmt__QuoteDiscountPricing__r), ' +
                '(SELECT vlocity_cmt__ProductId__c, vlocity_cmt__ProductId__r.Name FROM vlocity_cmt__QuoteDiscountItems__r) ' +
                'FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId LIMIT 50')) {
                List<String> prods = new List<String>(); List<String> prodNames = new List<String>();
                List<SObject> items = d.getSObjects('vlocity_cmt__QuoteDiscountItems__r');
                if (items != null) for (SObject i : items) if (i.get('vlocity_cmt__ProductId__c') != null) {
                    prods.add((String) i.get('vlocity_cmt__ProductId__c'));
                    SObject pr0 = i.getSObject('vlocity_cmt__ProductId__r'); if (pr0 != null) prodNames.add((String) pr0.get('Name'));
                }
                SObject creator = d.getSObject('CreatedBy');
                List<SObject> prices = d.getSObjects('vlocity_cmt__QuoteDiscountPricing__r');
                if (prices == null || prices.isEmpty()) {
                    Map<String, Object> held = heldPricing((String) d.get('vlocity_cmt__Description__c'));
                    if (held == null) continue;
                    out.add(new Map<String, Object>{
                        'id' => d.Id, 'name' => (String) d.get('Name'), 'kind' => 'discount', 'charge' => held.get('charge'), 'method' => held.get('method'),
                        'value' => -1 * (Decimal) held.get('value'), 'appliesToAll' => d.get('vlocity_cmt__AppliesToAllItems__c') == true, 'productIds' => prods, 'applied' => false, 'held' => true,
                        'status' => (String) d.get('vlocity_cmt__Status__c'), 'scope' => (String) d.get('vlocity_cmt__DiscountType__c'),
                        'description' => stripHeld((String) d.get('vlocity_cmt__Description__c')), 'approvalStatus' => (String) d.get('vlocity_cmt__ApprovalStatus__c'),
                        'productNames' => prodNames, 'createdBy' => creator == null ? null : (String) creator.get('Name'), 'createdDate' => d.get('CreatedDate') });
                    continue;
                }
                for (SObject pr : prices) {
                    SObject pv = pr.getSObject('vlocity_cmt__PricingVariableId__r');
                    String code = pv == null ? null : (String) pv.get('vlocity_cmt__Code__c');
                    Decimal v = num(pr.get('vlocity_cmt__AdjustmentValue__c'));
                    if (v == null) v = num(pr.get('vlocity_cmt__Amount__c'));
                    if (v == null) continue;
                    out.add(new Map<String, Object>{
                        'id' => d.Id, 'name' => (String) d.get('Name'), 'kind' => 'discount', 'charge' => charge(code), 'method' => method(code),
                        'value' => v, 'appliesToAll' => d.get('vlocity_cmt__AppliesToAllItems__c') == true, 'productIds' => prods, 'applied' => true,
                        'status' => (String) d.get('vlocity_cmt__Status__c'), 'scope' => (String) d.get('vlocity_cmt__DiscountType__c'),
                        'description' => stripHeld((String) d.get('vlocity_cmt__Description__c')), 'approvalStatus' => (String) d.get('vlocity_cmt__ApprovalStatus__c'),
                        'startDate' => d.get('vlocity_cmt__EffectiveStartDate__c'), 'endDate' => d.get('vlocity_cmt__EffectiveEndDate__c'),
                        'duration' => d.get('vlocity_cmt__Duration__c'), 'durationUnit' => (String) d.get('vlocity_cmt__DurationUnitOfMeasure__c'),
                        'productNames' => prodNames, 'createdBy' => creator == null ? null : (String) creator.get('Name'), 'createdDate' => d.get('CreatedDate')
                    });
                }
            }
        } catch (Exception e) { /* discounts not available in this org */ }
        try {
            Set<Id> applied = new Set<Id>();
            for (Object o : (List<Object>) getAppliedPromotions(quoteId).get('promotions')) {   // from ESM
                Object pid = ((Map<String, Object>) o).get('promotionId');
                if (pid != null) applied.add((Id) String.valueOf(pid));
            }
            // promotions available on the quote's price list (eligible), so new lines can be estimated before they are applied
            Id plId = [SELECT vlocity_cmt__PriceListId__c FROM Quote WHERE Id = :quoteId].vlocity_cmt__PriceListId__c;
            Set<Id> promoIds = new Set<Id>(applied);
            for (SObject e : Database.query('SELECT vlocity_cmt__PromotionId__c FROM vlocity_cmt__PriceListEntry__c WHERE vlocity_cmt__PriceListId__c = :plId AND vlocity_cmt__PromotionId__c != null AND vlocity_cmt__ProductId__c != null AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__PromotionId__r.vlocity_cmt__IsActive__c = true AND vlocity_cmt__PromotionId__r.RecordType.DeveloperName = \'Promotion\' LIMIT 500'))
                promoIds.add((Id) e.get('vlocity_cmt__PromotionId__c'));
            if (!promoIds.isEmpty()) {
                for (SObject e : Database.query(
                    'SELECT vlocity_cmt__ProductId__c, vlocity_cmt__PromotionId__c, vlocity_cmt__PromotionId__r.Name, ' +
                    'vlocity_cmt__PricingElementId__r.vlocity_cmt__AdjustmentValue__c, vlocity_cmt__PricingElementId__r.vlocity_cmt__Amount__c, ' +
                    'vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Code__c ' +
                    'FROM vlocity_cmt__PriceListEntry__c WHERE vlocity_cmt__PromotionId__c IN :promoIds AND vlocity_cmt__ProductId__c != null AND vlocity_cmt__IsActive__c = true LIMIT 500')) {
                    SObject pe = e.getSObject('vlocity_cmt__PricingElementId__r');
                    if (pe == null) continue;
                    SObject pv = pe.getSObject('vlocity_cmt__PricingVariableId__r');
                    String code = pv == null ? null : (String) pv.get('vlocity_cmt__Code__c');
                    Decimal v = num(pe.get('vlocity_cmt__AdjustmentValue__c'));
                    if (v == null) v = num(pe.get('vlocity_cmt__Amount__c'));
                    if (v == null) continue;
                    SObject pm = e.getSObject('vlocity_cmt__PromotionId__r');
                    out.add(new Map<String, Object>{
                        'id' => e.get('vlocity_cmt__PromotionId__c'), 'name' => pm == null ? 'Promotion' : (String) pm.get('Name'), 'kind' => 'promotion',
                        'charge' => charge(code), 'method' => method(code), 'value' => v, 'appliesToAll' => false,
                        'applied' => applied.contains((Id) e.get('vlocity_cmt__PromotionId__c')),
                        'productIds' => new List<String>{ (String) e.get('vlocity_cmt__ProductId__c') }
                    });
                }
            }
        } catch (Exception e) { /* promotions not available */ }
        return out;
    }

    /**
     * Products already on the Enterprise Quote for the locations in scope, with the ACTUAL step-by-step price waterfall
     * read from each line's pricing log (list -> promotion -> discount -> manual adjustment -> net).
     * Lines are grouped by product and net price so a product on 1,000 locations returns a handful of variants, not 1,000 rows.
     */
    global static Map<String, Object> getQuoteLines(String quoteId, String groupCsv, String memberCsv) {
        List<Id> groupIds = idList(groupCsv);
        List<Id> memberIds = idList(memberCsv);
        // scope = lines on the selected locations, plus group-level lines on the selected quote groups
        List<Id> scopeMemberIds = new List<Id>();
        if (!groupIds.isEmpty() || !memberIds.isEmpty())
            for (SObject m : Database.query('SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE ' + scopeWhere(groupIds, memberIds) + ' LIMIT 5000')) scopeMemberIds.add(m.Id);
        String mw = (groupIds.isEmpty() && memberIds.isEmpty()) ? '' :
            ' AND (vlocity_cmt__QuoteMemberId__c IN :scopeMemberIds' + (groupIds.isEmpty() ? '' : ' OR vlocity_cmt__QuoteGroupId__c IN :groupIds') + ')';
        String priced = ' AND (vlocity_cmt__RecurringCalculatedPrice__c != 0 OR vlocity_cmt__OneTimeCalculatedPrice__c != 0)';
        Boolean isCart = [SELECT RecordType.DeveloperName FROM Quote WHERE Id = :quoteId].RecordType.DeveloperName == 'WorkingCart';
        // count lines per product, then bucket each product's lines by net price (price fields are not groupable in SOQL)
        List<AggregateResult> prodAgg = Database.query(
            'SELECT Product2Id pid, Product2.Name pname, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId' + priced + mw +
            ' GROUP BY Product2Id, Product2.Name ORDER BY ' + (isCart ? 'MIN(vlocity_cmt__LineNumber__c) ASC' : 'COUNT(Id) DESC') + ' LIMIT 25'); // working cart: in the order added (line number), as in ESM
        List<Map<String, Object>> groups = new List<Map<String, Object>>();
        for (AggregateResult pa : prodAgg) {
            Id pid = (Id) pa.get('pid');
            Map<String, Map<String, Object>> buckets = new Map<String, Map<String, Object>>();
            // a line on a quote group stands for every location in the group; a member line for one location
            for (QuoteLineItem l : Database.query('SELECT Id, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :pid AND vlocity_cmt__ParentItemId__c = null' + priced + mw + ' LIMIT 5000')) {
                String grp = l.vlocity_cmt__QuoteGroupId__c == null ? '' : String.valueOf(l.vlocity_cmt__QuoteGroupId__c);
                // in a working cart every root line is its own line (clones, separate configurations); on the quote, identical lines are summarised
                String k = isCart ? String.valueOf(l.Id) : String.valueOf(l.vlocity_cmt__RecurringCalculatedPrice__c) + '|' + String.valueOf(l.vlocity_cmt__OneTimeCalculatedPrice__c) + '|' + grp;
                Integer n = l.vlocity_cmt__QuoteGroupId__c != null && l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c != null ? Integer.valueOf(l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c) : 1;
                if (!buckets.containsKey(k)) buckets.put(k, new Map<String, Object>{ 'pid' => pid, 'pname' => pa.get('pname'), 'r' => l.vlocity_cmt__RecurringCalculatedPrice__c, 'o' => l.vlocity_cmt__OneTimeCalculatedPrice__c, 'c' => 0, 'rep' => l.Id,
                    'member' => l.vlocity_cmt__QuoteGroupId__c != null ? l.vlocity_cmt__QuoteGroupId__r.Name + ' (group)' : null,
                    'groupId' => l.vlocity_cmt__QuoteGroupId__c, 'memberIds' => new List<Object>(),
                    'site' => siteName(l.vlocity_cmt__QuoteMemberId__r) });
                Map<String, Object> bk = buckets.get(k); bk.put('c', (Integer) bk.get('c') + n);
                if (l.vlocity_cmt__QuoteGroupId__c == null && l.vlocity_cmt__QuoteMemberId__c != null && ((List<Object>) bk.get('memberIds')).size() < 2000) ((List<Object>) bk.get('memberIds')).add(l.vlocity_cmt__QuoteMemberId__c);
            }
            Integer n = 0;
            for (Map<String, Object> bk : buckets.values()) { if (n++ < 6) groups.add(bk); }
        }
        Set<Id> repIds = new Set<Id>();
        for (Map<String, Object> g : groups) repIds.add((Id) g.get('rep'));
        List<QuoteLineItem> reps = [SELECT Id, Product2Id, Quantity, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__ParentItemId__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c,
                                    vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RootItemId__c,
                                    vlocity_cmt__RecurringManualDiscount__c, vlocity_cmt__OneTimeManualDiscount__c, vlocity_cmt__PricingLogData__c
                                    FROM QuoteLineItem WHERE Id IN :repIds];
        // components under each representative root line: only lines with components use the bundle (effective) totals
        Set<String> rootRefs = new Set<String>();
        for (QuoteLineItem l : reps) if (l.vlocity_cmt__RootItemId__c != null) rootRefs.add(l.vlocity_cmt__RootItemId__c);
        Map<String, Integer> componentCount = new Map<String, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__RootItemId__c r, COUNT(Id) c FROM QuoteLineItem
                                   WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :rootRefs AND vlocity_cmt__ParentItemId__c != null
                                   GROUP BY vlocity_cmt__RootItemId__c])
            componentCount.put((String) ar.get('r'), (Integer) ar.get('c'));
        Map<Id, Map<String, Object>> logs = new Map<Id, Map<String, Object>>();
        Set<String> promoIds = new Set<String>();
        for (QuoteLineItem l : reps) {
            Map<String, Object> ld = new Map<String, Object>();
            try {
                Map<String, Object> pl = (Map<String, Object>) System.JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c);
                if (pl.get('LogData') != null) ld = (Map<String, Object>) pl.get('LogData');
            } catch (Exception e) { }
            logs.put(l.Id, ld);
            for (String code : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                List<Object> es = (List<Object>) ld.get(code);
                if (es != null) for (Object e : es) { Object pr = ((Map<String, Object>) e).get('PromotionId'); if (pr != null) promoIds.add(String.valueOf(pr)); }
            }
        }
        Map<String, String> promoNames = new Map<String, String>();
        if (!promoIds.isEmpty()) {
            try { for (SObject pm : Database.query('SELECT Id, Name FROM vlocity_cmt__Promotion__c WHERE Id IN :promoIds')) promoNames.put(String.valueOf(pm.Id).left(15), (String) pm.get('Name')); }
            catch (Exception e) { }
        }
        Map<Id, Map<String, Object>> byProduct = new Map<Id, Map<String, Object>>();
        List<Id> order = new List<Id>();
        Integer i = 0;
        for (Map<String, Object> g : groups) {
            Id pid = (Id) g.get('pid');
            if (!byProduct.containsKey(pid)) {
                byProduct.put(pid, new Map<String, Object>{ 'productId' => pid, 'name' => (String) g.get('pname'), 'lines' => 0, 'variants' => new List<Object>() });
                order.add(pid);
            }
            Map<String, Object> prod = byProduct.get(pid);
            Integer c = (Integer) g.get('c');
            prod.put('lines', (Integer) prod.get('lines') + c);
            Object memberLabel = g.get('member'); Object siteLabel = g.get('site');
            QuoteLineItem rep = null;
            for (QuoteLineItem l : reps) if (l.Id == (Id) g.get('rep')) { rep = l; break; }
            Map<String, Object> ld = rep == null ? new Map<String, Object>() : logs.get(rep.Id);
            ((List<Object>) prod.get('variants')).add(new Map<String, Object>{
                'count' => c, 'lineId' => rep == null ? null : rep.Id, 'member' => memberLabel, 'site' => siteLabel,
                'quantity' => rep == null ? 1 : (rep.Quantity == null ? 1 : rep.Quantity / groupQty(rep)), 'groupId' => g.get('groupId'), 'memberIds' => g.get('memberIds'),
                'components' => rep == null || !componentCount.containsKey(rep.vlocity_cmt__RootItemId__c) ? 0 : componentCount.get(rep.vlocity_cmt__RootItemId__c),
                'recurringNet' => g.get('r'), 'oneTimeNet' => g.get('o'),
                // bundle totals (the offer with all its components and add-ons), from the root line's effective totals
                'bundleRecurring' => rep == null ? null : perLocation(rep.vlocity_cmt__EffectiveRecurringTotal__c, rep), 'bundleOneTime' => rep == null ? null : perLocation(rep.vlocity_cmt__EffectiveOneTimeTotal__c, rep),
                'recurringTrail' => logTrail(ld, 'REC_MNTH_STD_PRC', rep == null ? null : rep.vlocity_cmt__RecurringManualDiscount__c, (Decimal) g.get('r'), promoNames),
                'oneTimeTrail' => logTrail(ld, 'OT_STD_PRC', rep == null ? null : rep.vlocity_cmt__OneTimeManualDiscount__c, (Decimal) g.get('o'), promoNames)
            });
        }
        List<Object> products = new List<Object>();
        for (Id pid : order) products.add(byProduct.get(pid));
        return new Map<String, Object>{ 'products' => products };
    }

    /** Summary tab, as in ESM: one row per root line (a location or a quote group), never merged; paged and in line order. */
    global static Map<String, Object> getSummaryLines(String quoteId, String pageS, String sizeS, String search) {
        return getSummaryLines(quoteId, pageS, sizeS, search, null);
    }

    // ================= filters, sorting and filter options for the Summary and Location tabs =================
    private static Map<String, Object> parseFilters(String json) {
        if (String.isBlank(json)) return new Map<String, Object>();
        try { return (Map<String, Object>) System.JSON.deserializeUntyped(json); } catch (Exception e) { return new Map<String, Object>(); }
    }
    private static List<String> strList(Map<String, Object> f, String k) {
        List<String> out = new List<String>();
        Object v = f.get(k);
        if (v instanceof List<Object>) for (Object o : (List<Object>) v) if (o != null && String.isNotBlank(String.valueOf(o))) out.add(String.valueOf(o));
        return out;
    }
    private static String str(Map<String, Object> f, String k) { Object v = f.get(k); return v == null ? null : String.valueOf(v); }
    /** Search words: every word must match one of the searched fields (up to 5 words). */
    @TestVisible private static List<String> terms(String search) {
        List<String> out = new List<String>();
        if (String.isBlank(search)) return out;
        for (String t : search.trim().split('\\s+')) if (String.isNotBlank(t) && out.size() < 5) out.add(t);
        return out;
    }
    private static String likeLit(String t) { return '\'%' + String.escapeSingleQuotes(t) + '%\''; }
    /**
     * Summary search clause: each term must match the offer (name or code), the line's location (name, city, postcode),
     * its quote group, or a location inside its quote group (so a postcode finds the group lines that cover it).
     */
    private static String summarySearch(String quoteId, List<String> ts) {
        String out = '';
        for (String t : ts) {
            String lt = likeLit(t);
            Set<Id> viaGroup = new Set<Id>();
            for (AggregateResult ar : Database.query('SELECT vlocity_cmt__QuoteGroupId__c g FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c != null AND (Name LIKE ' + lt + ' OR vlocity_cmt__Title__c LIKE ' + lt +
                    ' OR vlocity_cmt__City__c LIKE ' + lt + ' OR vlocity_cmt__PostalCode__c LIKE ' + lt + ' OR vlocity_cmt__StreetAddress__c LIKE ' + lt + ' OR vlocity_cmt__Address1__c LIKE ' + lt + ') GROUP BY vlocity_cmt__QuoteGroupId__c LIMIT 500'))
                viaGroup.add((Id) ar.get('g'));
            out += ' AND (Product2.Name LIKE ' + lt + ' OR Product2.ProductCode LIKE ' + lt + ' OR vlocity_cmt__QuoteMemberId__r.Name LIKE ' + lt + ' OR vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c LIKE ' + lt +
                ' OR vlocity_cmt__QuoteMemberId__r.vlocity_cmt__City__c LIKE ' + lt + ' OR vlocity_cmt__QuoteMemberId__r.vlocity_cmt__PostalCode__c LIKE ' + lt +
                ' OR vlocity_cmt__QuoteMemberId__r.vlocity_cmt__StreetAddress__c LIKE ' + lt + ' OR vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Address1__c LIKE ' + lt + ' OR vlocity_cmt__QuoteGroupId__r.Name LIKE ' + lt +
                (viaGroup.isEmpty() ? '' : ' OR vlocity_cmt__QuoteGroupId__c IN ' + idList(viaGroup)) + ')';
        }
        return out;
    }
    /** Summary search with settings: a term also matches a line whose offer or items have a setting with that name or value. */
    private static String summarySearch(String quoteId, List<String> ts, Map<String, String> settingText) {
        if (settingText == null || settingText.isEmpty()) return summarySearch(quoteId, ts);
        // each term's clause also accepts a line with a matching setting
        String rebuilt = '';
        for (String t : ts) {
            String clause = summarySearch(quoteId, new List<String>{ t });
            Set<String> refs = new Set<String>();
            String lt = t.toLowerCase();
            for (String ref : settingText.keySet()) { if (settingText.get(ref).contains(lt)) refs.add(ref); if (refs.size() >= 2000) break; }
            if (!refs.isEmpty()) {
                List<String> q = new List<String>(); for (String r : refs) q.add('\'' + String.escapeSingleQuotes(r) + '\'');
                clause = clause.removeEnd(')') + ' OR vlocity_cmt__RootItemId__c IN (' + String.join(q, ',') + '))';
            }
            rebuilt += clause;
        }
        return rebuilt;
    }

    /**
     * Settings of the lines on the quote, per root line (the offer and the items inside it), in line order:
     * [{item, root, label, value}]. Only these root lines when given.
     */
    @TestVisible private static Map<String, List<Object>> settingIndex(String quoteId, Set<String> onlyRoots) {
        Map<String, List<Object>> out = new Map<String, List<Object>>();
        String q = 'SELECT vlocity_cmt__RootItemId__c, vlocity_cmt__ParentItemId__c, Product2Id, Product2.Name, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem ' +
                   'WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c != null' + (onlyRoots == null ? '' : ' AND vlocity_cmt__RootItemId__c IN :onlyRoots') +
                   ' ORDER BY vlocity_cmt__LineNumber__c LIMIT 20000';
        List<QuoteLineItem> ls = Database.query(q);
        Set<Id> pids = new Set<Id>();
        for (QuoteLineItem l : ls) pids.add(l.Product2Id);
        Map<Id, Map<String, List<Object>>> defs = new Map<Id, Map<String, List<Object>>>();
        for (Product2 p : [SELECT Id, vlocity_cmt__JSONAttribute__c FROM Product2 WHERE Id IN :pids]) defs.put(p.Id, EsmQuoteSetup.attrDefs(p.vlocity_cmt__JSONAttribute__c));
        for (QuoteLineItem l : ls) {
            List<Object> bucket = out.get(l.vlocity_cmt__RootItemId__c);
            if (bucket == null) { bucket = new List<Object>(); out.put(l.vlocity_cmt__RootItemId__c, bucket); }
            Map<String, List<Object>> d = defs.containsKey(l.Product2Id) ? defs.get(l.Product2Id) : new Map<String, List<Object>>();
            for (Object o : EsmQuoteSetup.attributesOf(l.vlocity_cmt__AttributeSelectedValues__c, d)) {
                Map<String, Object> a = (Map<String, Object>) o;
                bucket.add(new Map<String, Object>{ 'item' => l.Product2.Name, 'root' => l.vlocity_cmt__ParentItemId__c == null, 'label' => a.get('label'), 'value' => a.get('value') });
            }
        }
        return out;
    }
    private static Map<String, String> settingText(Map<String, List<Object>> idx) {
        Map<String, String> out = new Map<String, String>();
        for (String ref : idx.keySet()) {
            List<String> parts = new List<String>();
            for (Object o : idx.get(ref)) { Map<String, Object> a = (Map<String, Object>) o; parts.add(a.get('label') + ' ' + a.get('value')); }
            out.put(ref, String.join(parts, ' | ').toLowerCase());
        }
        return out;
    }
    /** root lines whose settings match every chosen setting name (any of the chosen values for that name); choices are "name=value" */
    @TestVisible private static Set<String> settingMatches(Map<String, List<Object>> idx, List<String> chosen) {
        Map<String, Set<String>> byLabel = new Map<String, Set<String>>();
        for (String c : chosen) {
            String label = c.substringBefore('='), value = c.substringAfter('=');
            if (!byLabel.containsKey(label)) byLabel.put(label, new Set<String>());
            byLabel.get(label).add(value);
        }
        Set<String> out = new Set<String>();
        for (String ref : idx.keySet()) {
            Set<String> hit = new Set<String>();
            for (Object o : idx.get(ref)) {
                Map<String, Object> a = (Map<String, Object>) o;
                String label = String.valueOf(a.get('label'));
                if (byLabel.containsKey(label) && byLabel.get(label).contains(String.valueOf(a.get('value')))) hit.add(label);
            }
            if (hit.size() == byLabel.size()) out.add(ref);
        }
        return out;
    }
    private static String idList(Set<Id> ids) {
        if (ids.isEmpty()) return '(\'000000000000000\')';
        List<String> q = new List<String>(); for (Id i : ids) q.add('\'' + i + '\'');
        return '(' + String.join(q, ',') + ')';
    }
    /**
     * "Added" bounds. The screen sends exact UTC times (start of the user's day in their browser, end exclusive), so the
     * result does not depend on the Salesforce user's time zone; a plain day (yyyy-mm-dd) is still accepted (end day included).
     */
    @TestVisible private static Datetime addedFrom(String d) {
        if (String.isBlank(d)) return null;
        return d.contains('T') ? (Datetime) System.JSON.deserialize('"' + d + '"', Datetime.class) : Datetime.newInstance(Date.valueOf(d), Time.newInstance(0, 0, 0, 0));
    }
    @TestVisible private static Datetime addedTo(String d) {
        if (String.isBlank(d)) return null;
        return d.contains('T') ? (Datetime) System.JSON.deserialize('"' + d + '"', Datetime.class) : Datetime.newInstance(Date.valueOf(d), Time.newInstance(0, 0, 0, 0)).addDays(1);
    }
    @TestVisible private static String toIso(Datetime d) { return d == null ? null : d.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\''); }

    /**
     * Summary tab: the items of one root line (the offer and everything it includes), each with its own monthly and one-time
     * price and the steps behind it (list price, quote discount, promotion, manual adjustment), read from its pricing log.
     */
    global static Map<String, Object> getRootItems(String quoteId, String lineId) {
        QuoteLineItem root = [SELECT Id, vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id = :lineId AND QuoteId = :quoteId];
        String rootRef = root.vlocity_cmt__RootItemId__c;
        List<QuoteLineItem> lines = rootRef == null ? new List<QuoteLineItem>() : [SELECT Id, Product2.Name, Product2.ProductCode, Quantity, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__ParentItemId__c, vlocity_cmt__QuoteGroupId__c,
            vlocity_cmt__LineNumber__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__RecurringManualDiscount__c,
            vlocity_cmt__OneTimeManualDiscount__c, vlocity_cmt__PricingLogData__c
            FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c = :rootRef ORDER BY vlocity_cmt__LineNumber__c LIMIT 500];
        Map<Id, Map<String, Object>> logs = new Map<Id, Map<String, Object>>(); Set<String> promoIds = new Set<String>();
        Map<String, String> parentOf = new Map<String, String>();
        for (QuoteLineItem l : lines) {
            Map<String, Object> ld = new Map<String, Object>();
            try { if (l.vlocity_cmt__PricingLogData__c != null) { Map<String, Object> pl = (Map<String, Object>) System.JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c); if (pl.get('LogData') != null) ld = (Map<String, Object>) pl.get('LogData'); } } catch (Exception e) { }
            logs.put(l.Id, ld);
            for (String code : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                List<Object> es = (List<Object>) ld.get(code);
                if (es != null) for (Object e : es) { Object pr = ((Map<String, Object>) e).get('PromotionId'); if (pr != null) promoIds.add(String.valueOf(pr)); }
            }
            if (l.vlocity_cmt__AssetReferenceId__c != null) parentOf.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__ParentItemId__c);
        }
        Map<String, String> promoNames = new Map<String, String>();
        if (!promoIds.isEmpty()) { try { for (SObject pm : Database.query('SELECT Id, Name FROM vlocity_cmt__Promotion__c WHERE Id IN :promoIds')) promoNames.put(String.valueOf(pm.Id).left(15), (String) pm.get('Name')); } catch (Exception e) { } }
        List<Object> items = new List<Object>();
        Decimal recurringTotal = 0, oneTimeTotal = 0;
        for (QuoteLineItem l : lines) {
            Integer depth = 0; String p = l.vlocity_cmt__ParentItemId__c;
            while (p != null && depth < 10) { depth++; p = parentOf.get(p); }
            // per location: a group offer's quantity is the number of locations in its group (the Summary multiplies by the locations)
            Decimal q = (l.Quantity == null ? 1 : l.Quantity) / groupQty(l);
            recurringTotal += (l.vlocity_cmt__RecurringCalculatedPrice__c == null ? 0 : l.vlocity_cmt__RecurringCalculatedPrice__c) * q;
            oneTimeTotal += (l.vlocity_cmt__OneTimeCalculatedPrice__c == null ? 0 : l.vlocity_cmt__OneTimeCalculatedPrice__c) * q;
            items.add(new Map<String, Object>{ 'lineId' => l.Id, 'name' => l.Product2.Name, 'code' => l.Product2.ProductCode, 'quantity' => q, 'depth' => depth,
                'root' => l.Id == root.Id, 'recurringNet' => l.vlocity_cmt__RecurringCalculatedPrice__c, 'oneTimeNet' => l.vlocity_cmt__OneTimeCalculatedPrice__c,
                'recurringTrail' => logTrail(logs.get(l.Id), 'REC_MNTH_STD_PRC', l.vlocity_cmt__RecurringManualDiscount__c, l.vlocity_cmt__RecurringCalculatedPrice__c, promoNames),
                'oneTimeTrail' => logTrail(logs.get(l.Id), 'OT_STD_PRC', l.vlocity_cmt__OneTimeManualDiscount__c, l.vlocity_cmt__OneTimeCalculatedPrice__c, promoNames) });
        }
        return new Map<String, Object>{ 'items' => items, 'recurringTotal' => recurringTotal, 'oneTimeTotal' => oneTimeTotal };
    }

    /** Filter options for the Summary tab: root products, child products (optionally under the chosen roots), groups, actions, dates. */
    global static Map<String, Object> getSummaryFacets(String quoteId, String rootCsv) {
        List<Object> roots = new List<Object>(), groups = new List<Object>(), actions = new List<Object>(), children = new List<Object>();
        for (AggregateResult ar : [SELECT Product2Id p, Product2.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null GROUP BY Product2Id, Product2.Name ORDER BY Product2.Name LIMIT 200])
            roots.add(new Map<String, Object>{ 'id' => ar.get('p'), 'name' => ar.get('n'), 'count' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, vlocity_cmt__QuoteGroupId__r.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name ORDER BY vlocity_cmt__QuoteGroupId__r.Name LIMIT 200])
            groups.add(new Map<String, Object>{ 'id' => ar.get('g'), 'name' => ar.get('n'), 'count' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__Action__c a, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null GROUP BY vlocity_cmt__Action__c LIMIT 20])
            actions.add(new Map<String, Object>{ 'name' => ar.get('a') == null ? 'Add' : ar.get('a'), 'count' => ar.get('c') });
        // child products, counted once per root line; limited to the chosen root products when given
        List<String> rootProducts = String.isBlank(rootCsv) ? new List<String>() : rootCsv.split(',');
        Set<String> refs = new Set<String>();
        if (!rootProducts.isEmpty())
            for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id IN :rootProducts AND vlocity_cmt__RootItemId__c != null LIMIT 10000])
                refs.add(l.vlocity_cmt__RootItemId__c);
        String cq = 'SELECT Product2Id p, Product2.Name n, COUNT_DISTINCT(vlocity_cmt__RootItemId__c) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c != null' +
                    (rootProducts.isEmpty() ? '' : ' AND vlocity_cmt__RootItemId__c IN :refs') + ' GROUP BY Product2Id, Product2.Name ORDER BY Product2.Name LIMIT 300';
        for (AggregateResult ar : (List<AggregateResult>) Database.query(cq))
            children.add(new Map<String, Object>{ 'id' => ar.get('p'), 'name' => ar.get('n'), 'count' => ar.get('c') });
        AggregateResult span = [SELECT MIN(CreatedDate) mn, MAX(CreatedDate) mx, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null];
        // settings and their values, counted once per line (limited to the chosen offers when given)
        Map<String, Map<String, Set<String>>> sv = new Map<String, Map<String, Set<String>>>();
        Map<String, List<Object>> idx = settingIndex(quoteId, rootProducts.isEmpty() ? null : refs);
        for (String ref : idx.keySet()) for (Object o : idx.get(ref)) {
            Map<String, Object> a = (Map<String, Object>) o;
            String label = String.valueOf(a.get('label')), value = String.valueOf(a.get('value'));
            if (!sv.containsKey(label)) sv.put(label, new Map<String, Set<String>>());
            if (!sv.get(label).containsKey(value)) sv.get(label).put(value, new Set<String>());
            sv.get(label).get(value).add(ref);
        }
        List<String> labels = new List<String>(sv.keySet()); labels.sort();
        List<Object> settings = new List<Object>();
        for (String label : labels) {
            List<String> vs = new List<String>(sv.get(label).keySet()); vs.sort();
            List<Object> vals = new List<Object>();
            for (String v : vs) { vals.add(new Map<String, Object>{ 'value' => v, 'count' => sv.get(label).get(v).size() }); if (vals.size() >= 40) break; }
            settings.add(new Map<String, Object>{ 'label' => label, 'values' => vals });
            if (settings.size() >= 80) break;
        }
        return new Map<String, Object>{ 'rootProducts' => roots, 'childProducts' => children, 'groups' => groups, 'actions' => actions, 'settings' => settings,
            'firstAdded' => toIso((Datetime) span.get('mn')), 'lastAdded' => toIso((Datetime) span.get('mx')), 'total' => span.get('c') };
    }

    /** WHERE clause for the Location tab list from the search text and filters; binds are returned in the map. */
    private static String memberWhere(String quoteId, String search, Map<String, Object> f, Map<String, Object> binds) {
        String w = 'vlocity_cmt__QuoteId__c = \'' + String.escapeSingleQuotes(quoteId) + '\'';
        Integer ti = 0;
        for (String t : terms(search)) {
            String b = 'term' + ti++; binds.put(b, '%' + t + '%');
            w += ' AND (Name LIKE :' + b + ' OR vlocity_cmt__Title__c LIKE :' + b + ' OR vlocity_cmt__StreetAddress__c LIKE :' + b + ' OR vlocity_cmt__Address1__c LIKE :' + b + ' OR vlocity_cmt__City__c LIKE :' + b + ' OR vlocity_cmt__PostalCode__c LIKE :' + b + ' OR vlocity_cmt__QuoteGroupId__r.Name LIKE :' + b + ')';
        }
        // a pasted list (from Excel): exact location names, postcodes or street addresses
        List<String> pasted = strList(f, 'list');
        if (!pasted.isEmpty()) {
            binds.put('pasted', pasted);
            // a full street line ("10 High Street") matches the house number (Address1) and the street together, as ESM keeps them
            String lines = '';
            Integer pi = 0;
            for (String v : pasted) {
                List<String> st = EsmQuoteSetup.splitStreet(v);
                if (st[0] == null || pi >= 100) continue;
                binds.put('pn' + pi, st[0]); binds.put('ps' + pi, st[1]);
                lines += ' OR (vlocity_cmt__Address1__c = :pn' + pi + ' AND vlocity_cmt__StreetAddress__c = :ps' + pi + ')';
                pi++;
            }
            w += ' AND (Name IN :pasted OR vlocity_cmt__Title__c IN :pasted OR vlocity_cmt__PostalCode__c IN :pasted OR vlocity_cmt__StreetAddress__c IN :pasted' + lines + ')';
        }
        // specific locations (for example the ones a coworker card covers): these locations and every location of these quote groups
        List<String> onlyIds = strList(f, 'ids'), idGroups = strList(f, 'idGroups');
        if (!onlyIds.isEmpty() || !idGroups.isEmpty()) {
            binds.put('onlyIds', onlyIds); binds.put('idGroups', idGroups);
            w += ' AND (Id IN :onlyIds OR vlocity_cmt__QuoteGroupId__c IN :idGroups)';
        }
        // locations that already have one of these offers on the quote, directly or through their quote group
        List<String> offers = strList(f, 'offerIds');
        if (!offers.isEmpty()) {
            Set<Id> om = new Set<Id>(), og = new Set<Id>();
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteMemberId__c m FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id IN :offers AND vlocity_cmt__QuoteMemberId__c != null GROUP BY vlocity_cmt__QuoteMemberId__c LIMIT 2000]) om.add((Id) ar.get('m'));
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id IN :offers AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c LIMIT 2000]) og.add((Id) ar.get('g'));
            binds.put('om', om); binds.put('og', og);
            w += ' AND (Id IN :om OR vlocity_cmt__QuoteGroupId__c IN :og)';
        }
        Datetime fromDt = addedFrom(str(f, 'addedFrom')), toDt = addedTo(str(f, 'addedTo'));
        if (fromDt != null) { binds.put('fromDt', fromDt); w += ' AND CreatedDate >= :fromDt'; }
        if (toDt != null) { binds.put('toDt', toDt); w += ' AND CreatedDate < :toDt'; }
        List<String> g = strList(f, 'groupIds');
        if (!g.isEmpty()) {
            Boolean none = g.contains('none'); List<String> ids = new List<String>();
            for (String x : g) if (x != 'none') ids.add(x);
            binds.put('gids', ids);
            w += none ? (ids.isEmpty() ? ' AND vlocity_cmt__QuoteGroupId__c = null' : ' AND (vlocity_cmt__QuoteGroupId__c = null OR vlocity_cmt__QuoteGroupId__c IN :gids)') : ' AND vlocity_cmt__QuoteGroupId__c IN :gids';
        }
        List<String> cities = strList(f, 'cities'); if (!cities.isEmpty()) { binds.put('cities', cities); w += ' AND vlocity_cmt__City__c IN :cities'; }
        // access is only known after the address is verified and serviceability checked; 'notchecked' selects the rest
        List<String> conn = strList(f, 'connectionTypes');
        if (!conn.isEmpty()) {
            Boolean notChecked = conn.contains('notchecked'); List<String> types = new List<String>();
            for (String x : conn) if (x != 'notchecked') types.add(x);
            List<String> parts = new List<String>();
            if (!types.isEmpty()) { binds.put('conn', types); parts.add('(vlocity_cmt__AddressValidationResult__c = \'Valid\' AND vlocity_cmt__BroadbandConnectionType__c IN :conn)'); }
            if (notChecked) parts.add('(vlocity_cmt__AddressValidationResult__c != \'Valid\' OR vlocity_cmt__BroadbandConnectionType__c = null)');
            w += ' AND (' + String.join(parts, ' OR ') + ')';
        }
        List<String> addr = strList(f, 'addressStatuses'); if (!addr.isEmpty()) { binds.put('addr', addr); w += ' AND vlocity_cmt__AddressValidationResult__c IN :addr'; }
        String prods = str(f, 'products');
        if (prods == 'with' || prods == 'without') {
            Set<Id> mids = new Set<Id>(), gidsWith = new Set<Id>();
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteMemberId__c m FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c != null GROUP BY vlocity_cmt__QuoteMemberId__c LIMIT 2000]) mids.add((Id) ar.get('m'));
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c LIMIT 2000]) gidsWith.add((Id) ar.get('g'));
            binds.put('mids', mids); binds.put('gidsWith', gidsWith);
            w += prods == 'with' ? ' AND (Id IN :mids OR vlocity_cmt__QuoteGroupId__c IN :gidsWith)'
                                 : ' AND Id NOT IN :mids AND (vlocity_cmt__QuoteGroupId__c = null OR vlocity_cmt__QuoteGroupId__c NOT IN :gidsWith)';
        }
        return w;
    }
    private static String memberOrder(String sortKey) {
        if (sortKey == 'newest') return ' ORDER BY CreatedDate DESC, Name';
        if (sortKey == 'oldest') return ' ORDER BY CreatedDate ASC, Name';
        if (sortKey == 'city') return ' ORDER BY vlocity_cmt__City__c, Name';
        if (sortKey == 'group') return ' ORDER BY vlocity_cmt__QuoteGroupId__r.Name NULLS LAST, Name';
        return ' ORDER BY Name';
    }

    /** A location's name as the customer gave it: ESM names a location after its street and keeps the customer's site name in Title. */
    public static String siteName(vlocity_cmt__QuoteMember__c m) {
        if (m == null) return null;
        return String.isNotBlank(m.vlocity_cmt__Title__c) ? m.vlocity_cmt__Title__c : m.Name;
    }

    /** Location tab: locations of the quote with search, filters (added date, group, city, access, address status, with or without products) and sorting. */
    global static Map<String, Object> getMemberList(String quoteId, String pageS, String sizeS, String search, String filters) {
        Map<String, Object> f = parseFilters(filters), binds = new Map<String, Object>();
        Integer pageSize = String.isBlank(sizeS) ? 15 : Math.min(200, Integer.valueOf(sizeS));
        Integer page = String.isBlank(pageS) ? 1 : Math.max(1, Integer.valueOf(pageS));
        String w = memberWhere(quoteId, search, f, binds);
        Integer total = Database.countQueryWithBinds('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + w, binds, AccessLevel.SYSTEM_MODE);
        binds.put('pageSize', pageSize); binds.put('offsetRows', Math.min(2000, (page - 1) * pageSize));
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (vlocity_cmt__QuoteMember__c m : (List<vlocity_cmt__QuoteMember__c>) Database.queryWithBinds(
            'SELECT Id, Name, vlocity_cmt__Title__c, CreatedDate, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__State__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__Country__c, vlocity_cmt__MaxUploadSpeed__c, ' +
            'vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__AddressValidationResult__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name ' +
            'FROM vlocity_cmt__QuoteMember__c WHERE ' + w + memberOrder(str(f, 'sort')) + ' LIMIT :pageSize OFFSET :offsetRows', binds, AccessLevel.SYSTEM_MODE)) {
            rows.add(new Map<String, Object>{
                'id' => m.Id, 'name' => siteName(m), 'street' => EsmQuoteSetup.streetLine(m), 'state' => m.vlocity_cmt__State__c, 'maxUpload' => m.vlocity_cmt__MaxUploadSpeed__c,
                'city' => m.vlocity_cmt__City__c, 'postalCode' => m.vlocity_cmt__PostalCode__c, 'country' => m.vlocity_cmt__Country__c,
                'connectionType' => m.vlocity_cmt__BroadbandConnectionType__c, 'maxDownload' => m.vlocity_cmt__MaxDownloadSpeed__c,
                'addressStatus' => m.vlocity_cmt__AddressValidationResult__c, 'group' => m.vlocity_cmt__QuoteGroupId__r.Name, 'groupId' => m.vlocity_cmt__QuoteGroupId__c,
                'createdDate' => toIso(m.CreatedDate)
            });
        }
        return new Map<String, Object>{ 'total' => total, 'page' => page, 'pageSize' => pageSize, 'rows' => rows };
    }

    /** Ids of every location matching the Location tab search and filters (up to 10,000), for "select all matching". */
    global static Map<String, Object> getMemberListIds(String quoteId, String search, String filters) {
        Map<String, Object> binds = new Map<String, Object>();
        String w = memberWhere(quoteId, search, parseFilters(filters), binds);
        Map<String, Object> f = parseFilters(filters);
        List<String> ids = new List<String>();
        Set<String> seen = new Set<String>();
        Map<String, Integer> inGroups = new Map<String, Integer>();
        Integer ungrouped = 0;
        List<String> ungroupedIds = new List<String>();
        for (vlocity_cmt__QuoteMember__c m : (List<vlocity_cmt__QuoteMember__c>) Database.queryWithBinds('SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__PostalCode__c, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE ' + w + ' LIMIT 10000', binds, AccessLevel.SYSTEM_MODE)) {
            ids.add(m.Id);
            for (String v : new List<String>{ m.Name, m.vlocity_cmt__Title__c, m.vlocity_cmt__PostalCode__c, m.vlocity_cmt__StreetAddress__c, EsmQuoteSetup.streetLine(m) }) if (v != null) seen.add(v.toLowerCase());
            String g = m.vlocity_cmt__QuoteGroupId__r.Name;
            if (g == null) { ungrouped++; ungroupedIds.add(m.Id); } else inGroups.put(g, (inGroups.containsKey(g) ? inGroups.get(g) : 0) + 1);
        }
        List<String> unmatched = new List<String>();
        for (String v : strList(f, 'list')) if (!seen.contains(v.toLowerCase())) unmatched.add(v);
        List<Object> groups = new List<Object>();
        for (String g : inGroups.keySet()) groups.add(new Map<String, Object>{ 'name' => g, 'count' => inGroups.get(g) });
        return new Map<String, Object>{ 'ids' => ids, 'total' => ids.size(), 'unmatched' => unmatched, 'inGroups' => groups, 'ungrouped' => ungrouped, 'ungroupedIds' => ungroupedIds };
    }

    /** Filter options for the Location tab with counts. */
    global static Map<String, Object> getMemberFacets(String quoteId) {
        List<Object> groups = new List<Object>(), cities = new List<Object>(), conn = new List<Object>(), addr = new List<Object>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, vlocity_cmt__QuoteGroupId__r.Name n, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId GROUP BY vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name ORDER BY vlocity_cmt__QuoteGroupId__r.Name NULLS LAST LIMIT 200])
            groups.add(new Map<String, Object>{ 'id' => ar.get('g') == null ? 'none' : ar.get('g'), 'name' => ar.get('n') == null ? 'Not in a group' : ar.get('n'), 'count' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__City__c k, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__City__c != null GROUP BY vlocity_cmt__City__c ORDER BY vlocity_cmt__City__c LIMIT 200])
            cities.add(new Map<String, Object>{ 'name' => ar.get('k'), 'count' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__BroadbandConnectionType__c k, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__BroadbandConnectionType__c != null AND vlocity_cmt__AddressValidationResult__c = 'Valid' GROUP BY vlocity_cmt__BroadbandConnectionType__c LIMIT 50])
            conn.add(new Map<String, Object>{ 'name' => ar.get('k'), 'count' => ar.get('c') });
        Integer notChecked = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND (vlocity_cmt__AddressValidationResult__c != 'Valid' OR vlocity_cmt__BroadbandConnectionType__c = null)];
        Map<String, Object> bq = new Map<String, Object>(), bn = new Map<String, Object>();
        Integer quoted = Database.countQueryWithBinds('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + memberWhere(quoteId, null, new Map<String, Object>{ 'products' => 'with' }, bq), bq, AccessLevel.SYSTEM_MODE);
        Integer notQuoted = Database.countQueryWithBinds('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + memberWhere(quoteId, null, new Map<String, Object>{ 'products' => 'without' }, bn), bn, AccessLevel.SYSTEM_MODE);
        for (AggregateResult ar : [SELECT vlocity_cmt__AddressValidationResult__c k, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__AddressValidationResult__c != null GROUP BY vlocity_cmt__AddressValidationResult__c LIMIT 50])
            addr.add(new Map<String, Object>{ 'name' => ar.get('k'), 'count' => ar.get('c') });
        List<Object> offers = new List<Object>();
        for (AggregateResult ar : [SELECT Product2Id p, Product2.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null GROUP BY Product2Id, Product2.Name ORDER BY Product2.Name LIMIT 200])
            offers.add(new Map<String, Object>{ 'id' => ar.get('p'), 'name' => ar.get('n'), 'count' => ar.get('c') });
        AggregateResult span = [SELECT MIN(CreatedDate) mn, MAX(CreatedDate) mx FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId];
        return new Map<String, Object>{ 'groups' => groups, 'cities' => cities, 'connectionTypes' => conn, 'addressStatuses' => addr,
            'notChecked' => notChecked, 'quoted' => quoted, 'notQuoted' => notQuoted, 'offers' => offers,
            'firstAdded' => toIso((Datetime) span.get('mn')), 'lastAdded' => toIso((Datetime) span.get('mx')) };
    }

    /** Summary tab: root lines with search, filters (added date, root product, child product, group or location, action, monthly price) and sorting. */
    global static Map<String, Object> getSummaryLines(String quoteId, String pageS, String sizeS, String search, String filters) {
        Map<String, Object> f = parseFilters(filters);
        Integer page = String.isBlank(pageS) ? 1 : Integer.valueOf(pageS);
        Integer size = String.isBlank(sizeS) ? 10 : Math.min(200, Integer.valueOf(sizeS));
        Integer offsetRows = (page - 1) * size;
        String filterSoql = ' WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null';
        String likeText = String.isBlank(search) ? null : '%' + String.escapeSingleQuotes(search.trim()) + '%';
        Datetime fromDt = addedFrom(str(f, 'addedFrom')), toDt = addedTo(str(f, 'addedTo'));
        if (fromDt != null) filterSoql += ' AND CreatedDate >= :fromDt';
        if (toDt != null) filterSoql += ' AND CreatedDate < :toDt';
        List<String> rootProductIds = strList(f, 'rootProductIds');
        if (!rootProductIds.isEmpty()) filterSoql += ' AND Product2Id IN :rootProductIds';
        String childProductId = str(f, 'childProductId');
        Set<String> childRefs = new Set<String>();
        if (String.isNotBlank(childProductId)) {
            for (AggregateResult ar : [SELECT vlocity_cmt__RootItemId__c r FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c != null AND Product2Id = :childProductId GROUP BY vlocity_cmt__RootItemId__c LIMIT 2000])
                childRefs.add((String) ar.get('r'));
            filterSoql += ' AND vlocity_cmt__RootItemId__c IN :childRefs';
        }
        String appliedTo = str(f, 'appliedTo');
        if (appliedTo == 'group') filterSoql += ' AND vlocity_cmt__QuoteGroupId__c != null';
        else if (appliedTo == 'location') filterSoql += ' AND vlocity_cmt__QuoteGroupId__c = null';
        List<String> groupIds = strList(f, 'groupIds');
        if (!groupIds.isEmpty()) filterSoql += ' AND vlocity_cmt__QuoteGroupId__c IN :groupIds';
        List<String> actionList = strList(f, 'actions');
        Boolean addIncluded = actionList.contains('Add');
        if (!actionList.isEmpty()) filterSoql += addIncluded ? ' AND (vlocity_cmt__Action__c IN :actionList OR vlocity_cmt__Action__c = null)' : ' AND vlocity_cmt__Action__c IN :actionList';
        Decimal minMonthly = f.get('minMonthly') == null || String.valueOf(f.get('minMonthly')) == '' ? null : Decimal.valueOf(String.valueOf(f.get('minMonthly')));
        Decimal maxMonthly = f.get('maxMonthly') == null || String.valueOf(f.get('maxMonthly')) == '' ? null : Decimal.valueOf(String.valueOf(f.get('maxMonthly')));
        if (minMonthly != null) filterSoql += ' AND vlocity_cmt__EffectiveRecurringTotal__c >= :minMonthly';
        if (maxMonthly != null) filterSoql += ' AND vlocity_cmt__EffectiveRecurringTotal__c <= :maxMonthly';
        // price changes recorded on the line or inside its bundle: promotion, quote discount, manual price adjustment
        List<String> sources = new List<String>();
        for (String pc : strList(f, 'priceChanges')) sources.add(pc == 'promotion' ? 'Promotion' : pc == 'manual' ? 'Agent' : pc == 'discount' ? 'Discount' : pc);
        Set<String> priceRefs = new Set<String>();
        if (!sources.isEmpty()) {
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteItemId__r.vlocity_cmt__RootItemId__c r FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteItemId__c != null AND vlocity_cmt__Source__c IN :sources GROUP BY vlocity_cmt__QuoteItemId__r.vlocity_cmt__RootItemId__c LIMIT 5000])
                priceRefs.add((String) ar.get('r'));
            filterSoql += ' AND vlocity_cmt__RootItemId__c IN :priceRefs';
        }
        // settings: lines whose offer or items have the chosen setting values; the search also looks at setting names and values
        List<String> chosenSettings = strList(f, 'settings');
        List<String> wsAll = terms(search);
        Map<String, List<Object>> fullIdx = chosenSettings.isEmpty() && wsAll.isEmpty() ? null : settingIndex(quoteId, null);
        Set<String> settingRefs = new Set<String>();
        if (!chosenSettings.isEmpty()) {
            settingRefs = settingMatches(fullIdx, chosenSettings);
            filterSoql += ' AND vlocity_cmt__RootItemId__c IN :settingRefs';
        }
        Map<String, String> sText = fullIdx == null ? null : settingText(fullIdx);
        String sortKey = str(f, 'sort');
        String orderBy = sortKey == 'newest' ? ' ORDER BY CreatedDate DESC, vlocity_cmt__LineNumber__c'
                       : sortKey == 'oldest' ? ' ORDER BY CreatedDate ASC, vlocity_cmt__LineNumber__c'
                       : sortKey == 'product' ? ' ORDER BY Product2.Name, vlocity_cmt__LineNumber__c'
                       : sortKey == 'priceDesc' ? ' ORDER BY vlocity_cmt__EffectiveRecurringTotal__c DESC NULLS LAST, vlocity_cmt__LineNumber__c'
                       : sortKey == 'priceAsc' ? ' ORDER BY vlocity_cmt__EffectiveRecurringTotal__c ASC NULLS FIRST, vlocity_cmt__LineNumber__c'
                       : ' ORDER BY vlocity_cmt__LineNumber__c, CreatedDate';
        List<String> ws = terms(search);
        if (!ws.isEmpty()) {
            String phrase = summarySearch(quoteId, new List<String>{ search.trim() }, sText);
            filterSoql += (ws.size() == 1 || Database.countQuery('SELECT COUNT() FROM QuoteLineItem' + filterSoql + phrase) > 0) ? phrase : summarySearch(quoteId, ws, sText);
        }
        Integer total = Database.countQuery('SELECT COUNT() FROM QuoteLineItem' + filterSoql);
        Map<String, Decimal> sums = lineTotals(Database.query('SELECT ' + TOTAL_FIELDS + ' FROM QuoteLineItem' + filterSoql + ' LIMIT 20000'));
        List<QuoteLineItem> ls = Database.query('SELECT Id, Product2Id, Product2.Name, Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__Action__c, vlocity_cmt__LineNumber__c, vlocity_cmt__RootItemId__c, ' +
            'vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, ' +
            'vlocity_cmt__RecurringManualDiscount__c, vlocity_cmt__OneTimeManualDiscount__c, vlocity_cmt__PricingLogData__c, ' +
            'vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__ExpectedMemberCount__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c, ' +
            'CreatedDate, Product2.ProductCode FROM QuoteLineItem' + filterSoql + orderBy + ' LIMIT :size OFFSET :offsetRows');
        Set<String> rootRefs = new Set<String>();
        for (QuoteLineItem l : ls) if (l.vlocity_cmt__RootItemId__c != null) rootRefs.add(l.vlocity_cmt__RootItemId__c);
        Map<String, Integer> componentCount = new Map<String, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__RootItemId__c r, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :rootRefs AND vlocity_cmt__ParentItemId__c != null GROUP BY vlocity_cmt__RootItemId__c])
            componentCount.put((String) ar.get('r'), (Integer) ar.get('c'));
        Map<String, List<Object>> pageIdx = rootRefs.isEmpty() ? new Map<String, List<Object>>() : settingIndex(quoteId, rootRefs);
        Map<Id, Map<String, Object>> logs = new Map<Id, Map<String, Object>>(); Set<String> promoIds = new Set<String>();
        for (QuoteLineItem l : ls) {
            Map<String, Object> ld = new Map<String, Object>();
            try { Map<String, Object> pl = (Map<String, Object>) System.JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c); if (pl.get('LogData') != null) ld = (Map<String, Object>) pl.get('LogData'); } catch (Exception e) { }
            logs.put(l.Id, ld);
            for (String code : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                List<Object> es = (List<Object>) ld.get(code);
                if (es != null) for (Object e : es) { Object pr = ((Map<String, Object>) e).get('PromotionId'); if (pr != null) promoIds.add(String.valueOf(pr)); }
            }
        }
        Map<String, String> promoNames = new Map<String, String>();
        if (!promoIds.isEmpty()) { try { for (SObject pm : Database.query('SELECT Id, Name FROM vlocity_cmt__Promotion__c WHERE Id IN :promoIds')) promoNames.put(String.valueOf(pm.Id).left(15), (String) pm.get('Name')); } catch (Exception e) { } }
        List<Object> rows = new List<Object>();
        for (QuoteLineItem l : ls) {
            Boolean isGroup = l.vlocity_cmt__QuoteGroupId__c != null;
            Integer n = isGroup && l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c != null ? Integer.valueOf(l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c) : 1;
            Map<String, Object> ld = logs.get(l.Id);
            rows.add(new Map<String, Object>{
                'productId' => l.Product2Id, 'name' => l.Product2.Name, 'lines' => n, 'variants' => new List<Object>{ new Map<String, Object>{
                    'count' => n, 'lineId' => l.Id, 'lineNumber' => l.vlocity_cmt__LineNumber__c, 'action' => l.vlocity_cmt__Action__c, 'createdDate' => toIso(l.CreatedDate),
                    'expected' => isGroup ? l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__ExpectedMemberCount__c : null,
                    'member' => isGroup ? l.vlocity_cmt__QuoteGroupId__r.Name + ' (group)' : null,
                    'site' => siteName(l.vlocity_cmt__QuoteMemberId__r),
                    'groupId' => l.vlocity_cmt__QuoteGroupId__c, 'memberIds' => l.vlocity_cmt__QuoteMemberId__c == null ? new List<Object>() : new List<Object>{ l.vlocity_cmt__QuoteMemberId__c },
                    'quantity' => l.Quantity == null ? null : l.Quantity / groupQty(l),
                    'settings' => l.vlocity_cmt__RootItemId__c != null && pageIdx.containsKey(l.vlocity_cmt__RootItemId__c) ? pageIdx.get(l.vlocity_cmt__RootItemId__c) : new List<Object>(),
                    'components' => l.vlocity_cmt__RootItemId__c != null && componentCount.containsKey(l.vlocity_cmt__RootItemId__c) ? componentCount.get(l.vlocity_cmt__RootItemId__c) : 0,
                    'recurringNet' => l.vlocity_cmt__RecurringCalculatedPrice__c, 'oneTimeNet' => l.vlocity_cmt__OneTimeCalculatedPrice__c,
                    'bundleRecurring' => perLocation(l.vlocity_cmt__EffectiveRecurringTotal__c, l), 'bundleOneTime' => perLocation(l.vlocity_cmt__EffectiveOneTimeTotal__c, l),
                    'recurringTrail' => logTrail(ld, 'REC_MNTH_STD_PRC', l.vlocity_cmt__RecurringManualDiscount__c, l.vlocity_cmt__RecurringCalculatedPrice__c, promoNames),
                    'oneTimeTrail' => logTrail(ld, 'OT_STD_PRC', l.vlocity_cmt__OneTimeManualDiscount__c, l.vlocity_cmt__OneTimeCalculatedPrice__c, promoNames)
                } }
            });
        }
        return new Map<String, Object>{ 'total' => total, 'page' => page, 'pageSize' => size, 'rows' => rows,
            'recurringTotal' => sums.get('r'), 'oneTimeTotal' => sums.get('o'), 'recurringExpected' => sums.get('re'), 'oneTimeExpected' => sums.get('oe') };
    }

    /** Locations in each quote group: the quantity ESM gives a group line (one unit per location). */
    public static Map<String, Integer> groupSizes(String quoteId, String groupCsv) {
        Map<String, Integer> out = new Map<String, Integer>();
        List<Id> ids = idList(groupCsv);
        for (Id g : ids) out.put(String.valueOf(g), 0);
        for (AggregateResult a : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c IN :ids GROUP BY vlocity_cmt__QuoteGroupId__c])
            out.put(String.valueOf(a.get('g')), (Integer) a.get('n'));
        return out;
    }

    /**
     * Quantity of a line per location. ESM gives a root line on a quote group one unit per location in the group (quantity = group size)
     * and its totals cover the whole group; a line on a single location is per location already. Root group lines added before
     * ESM's quantity step (quantity 1) count as one location's configuration, as before.
     */
    public static Decimal groupQty(QuoteLineItem l) {
        if (l.vlocity_cmt__QuoteGroupId__c == null || l.vlocity_cmt__ParentItemId__c != null || l.Quantity == null || l.Quantity <= 0) return 1;
        return l.Quantity;
    }
    /** a root line's total for one location */
    public static Decimal perLocation(Decimal total, QuoteLineItem l) { return total == null ? null : total / groupQty(l); }

    /**
     * Totals of root lines across their locations: each line's offer total (it already includes quantity and the items inside
     * the offer) times the locations it applies to (a group line: the locations in the group; a location line: 1).
     * Also at the expected count where a group has open slots (Expected Member Count above the locations added).
     */
    @TestVisible private static Map<String, Decimal> lineTotals(List<QuoteLineItem> ls) {
        Decimal r = 0, o = 0, re = 0, oe = 0;
        for (QuoteLineItem l : ls) {
            Decimal n = l.vlocity_cmt__QuoteGroupId__c == null ? 1 : (l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c == null ? 0 : l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c);
            Decimal ex = l.vlocity_cmt__QuoteGroupId__c == null ? 1 : Math.max(n, l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__ExpectedMemberCount__c == null ? 0 : l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__ExpectedMemberCount__c);
            Decimal lr = l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : perLocation(l.vlocity_cmt__EffectiveRecurringTotal__c, l);
            Decimal lo = l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : perLocation(l.vlocity_cmt__EffectiveOneTimeTotal__c, l);
            r += lr * n; o += lo * n; re += lr * ex; oe += lo * ex;
        }
        return new Map<String, Decimal>{ 'r' => r.setScale(2), 'o' => o.setScale(2), 're' => re.setScale(2), 'oe' => oe.setScale(2) };
    }
    private static final String TOTAL_FIELDS = 'vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__ExpectedMemberCount__c, Quantity, vlocity_cmt__ParentItemId__c';

    private static Map<String, Decimal> headerTotalsCache;
    private static Map<String, Decimal> headerTotals(String quoteId) {
        if (headerTotalsCache == null) headerTotalsCache = lineTotals(Database.query('SELECT ' + TOTAL_FIELDS + ' FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null LIMIT 20000'));
        return headerTotalsCache;
    }


    /** Location ids for a configuration's target (quote groups, access technology, city) within the selected scope. */
    global static Map<String, Object> getMemberIds(String quoteId, String groupCsv, String memberCsv, String targetGroupCsv, String connectionType, String city) {
        List<Id> groupIds = idList(groupCsv); List<Id> memberIds = idList(memberCsv); List<Id> targetGroupIds = idList(targetGroupCsv);
        String w = scopeWhere(groupIds, memberIds);
        if (!targetGroupIds.isEmpty()) w += ' AND vlocity_cmt__QuoteGroupId__c IN :targetGroupIds';
        if (String.isNotBlank(connectionType)) w += ' AND vlocity_cmt__BroadbandConnectionType__c = :connectionType';
        if (String.isNotBlank(city)) w += ' AND vlocity_cmt__City__c = :city';
        List<String> ids = new List<String>();
        for (SObject m : Database.query('SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE ' + w + ' LIMIT 5000')) ids.add(m.Id);
        return new Map<String, Object>{ 'ids' => ids, 'total' => ids.size() };
    }

    /**
     * Before an edit is copied back: the exact records of the lines being edited (each offer and everything inside it), and the size
     * of their quote group. A line on a quote group carries one unit per location; ESM's edit opens it in the working cart with
     * quantity 1, so the cart quantity is set back to the group size before ESM copies it (as ESM's own apply does).
     */
    global static Map<String, Object> prepareEditSave(Map<String, Object> b) {
        Id quoteId = (Id) b.get('quoteId');
        List<Id> rootIds = new List<Id>();
        for (Object o : (List<Object>) b.get('oldRootIds')) rootIds.add((Id) String.valueOf(o));
        Set<String> refs = new Set<String>(); Set<Id> groups = new Set<Id>(); Boolean memberLine = false;
        for (QuoteLineItem r : [SELECT vlocity_cmt__RootItemId__c, vlocity_cmt__QuoteGroupId__c FROM QuoteLineItem WHERE Id IN :rootIds AND QuoteId = :quoteId]) {
            if (r.vlocity_cmt__RootItemId__c != null) refs.add(r.vlocity_cmt__RootItemId__c);
            if (r.vlocity_cmt__QuoteGroupId__c != null) groups.add(r.vlocity_cmt__QuoteGroupId__c); else memberLine = true;
        }
        List<String> lineIds = new List<String>();
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND (Id IN :rootIds OR vlocity_cmt__RootItemId__c IN :refs) LIMIT 5000]) lineIds.add(l.Id);
        Integer size = null;
        if (groups.size() == 1 && !memberLine) {
            Id g = new List<Id>(groups)[0];
            size = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :g];
        }
        // manual price adjustments in the working cart (as edited there), by line reference: ESM's copy back does not carry them in this org
        List<Object> adjustments = new List<Object>();
        String cartId = (String) b.get('cartId');
        if (String.isNotBlank(cartId))
            for (vlocity_cmt__QuotePricingAdjustment__c a : [SELECT vlocity_cmt__QuoteItemId__r.vlocity_cmt__AssetReferenceId__c, vlocity_cmt__PricingVariableCode__c, vlocity_cmt__AdjustmentValue__c
                                                           FROM vlocity_cmt__QuotePricingAdjustment__c WHERE vlocity_cmt__QuoteId__c = :cartId AND vlocity_cmt__Source__c = 'Agent' AND vlocity_cmt__QuoteItemId__c != null LIMIT 500]) {
                String code = a.vlocity_cmt__PricingVariableCode__c == null ? '' : a.vlocity_cmt__PricingVariableCode__c;
                String method = code.endsWith('_PCT') ? 'Percent' : code.endsWith('_ABS') ? 'Absolute' : null;
                if (method == null || a.vlocity_cmt__AdjustmentValue__c == null) continue;
                adjustments.add(new Map<String, Object>{ 'ref' => a.vlocity_cmt__QuoteItemId__r.vlocity_cmt__AssetReferenceId__c, 'charge' => code.startsWith('OT_') ? 'oneTime' : 'monthly',
                    'method' => method, 'value' => a.vlocity_cmt__AdjustmentValue__c });
            }
        return new Map<String, Object>{ 'oldLineIds' => lineIds, 'groupSize' => size, 'mixedGroups' => groups.size() > 1 || (groups.size() == 1 && memberLine), 'adjustments' => adjustments };
    }

    /**
     * After ESM has copied the edited lines back (CloneModifyTo_SalesQLIs): the replaced lines are removed and the working cart through
     * ESM_DeleteCart. The copy keeps the original's references, so the replaced lines are removed by their own records (captured before
     * the copy), never by reference, which would take the copy too.
     */
    global static Map<String, Object> finishEdit(Map<String, Object> b) {
        Id quoteId = (Id) b.get('quoteId');
        Id wcId = b.get('workingCartId') == null ? null : (Id) b.get('workingCartId');
        List<Id> oldIds = new List<Id>();
        for (Object o : (List<Object>) b.get('oldRootIds')) oldIds.add((Id) String.valueOf(o));
        Set<Id> oldLineIds = new Set<Id>();
        if (b.get('oldLineIds') instanceof List<Object>) for (Object o : (List<Object>) b.get('oldLineIds')) oldLineIds.add((Id) String.valueOf(o));
        List<QuoteLineItem> olds = [SELECT Id, Product2Id, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem WHERE Id IN :oldIds AND QuoteId = :quoteId];
        // an old line is replaced only when ESM's copy of it is on the quote (same offer, same group or location, another record)
        Set<Id> replaced = new Set<Id>();
        for (QuoteLineItem o : olds) {
            Integer same = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id = :o.Product2Id
                            AND vlocity_cmt__QuoteGroupId__c = :o.vlocity_cmt__QuoteGroupId__c AND vlocity_cmt__QuoteMemberId__c = :o.vlocity_cmt__QuoteMemberId__c AND Id != :o.Id AND Id NOT IN :oldLineIds];
            if (same > 0) replaced.add(o.Id);
        }
        List<Id> toDelete = new List<Id>();
        if (!replaced.isEmpty()) {
            Set<String> refs = new Set<String>();
            for (QuoteLineItem r : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :replaced]) refs.add(r.vlocity_cmt__RootItemId__c);
            for (QuoteLineItem l : [SELECT Id, vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :oldLineIds AND QuoteId = :quoteId])
                if (replaced.contains(l.Id) || refs.contains(l.vlocity_cmt__RootItemId__c)) toDelete.add(l.Id);
        }
        Integer removed = replaced.size();
        Boolean cartRemoved = false;
        List<Quote> wc = wcId == null ? new List<Quote>() : [SELECT Id FROM Quote WHERE Id = :wcId AND RecordType.DeveloperName = 'WorkingCart'];
        if (!toDelete.isEmpty()) {
            // ESM-DEVIATION D-09: ESM's CloneModifyTo_SalesQLIs deletes the replaced records itself (DeleteSalesQRootItem) but stops with an error in this org
            // before that step; the same records are deleted here, by record, with their promotion links
            delete [SELECT Id FROM vlocity_cmt__QuoteAppliedPromotionItem__c WHERE vlocity_cmt__QuoteLineItemId__c IN :toDelete];
            delete [SELECT Id FROM QuoteLineItem WHERE Id IN :toDelete];
        }
        if (!wc.isEmpty()) {
            if (!Test.isRunningTest()) vlocity_cmt.IntegrationProcedureService.runIntegrationService('ESM_DeleteCart', new Map<String, Object>{ 'cartType' => 'Quote', 'WorkingCartId' => wc[0].Id }, new Map<String, Object>());
            else delete wc;   // unit tests only: the procedure cannot run in tests
            cartRemoved = true;
        }
        // the copies now on the quote, by line reference (for the adjustments to be applied again)
        Map<String, String> newByRef = new Map<String, String>();
        if (!oldLineIds.isEmpty()) {
            Set<String> refs = new Set<String>();
            for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Id IN :oldLineIds ALL ROWS]) if (l.vlocity_cmt__RootItemId__c != null) refs.add(l.vlocity_cmt__RootItemId__c);
            for (QuoteLineItem l : [SELECT Id, vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :refs AND Id NOT IN :oldLineIds])
                if (l.vlocity_cmt__AssetReferenceId__c != null) newByRef.put(l.vlocity_cmt__AssetReferenceId__c, l.Id);
        }
        return new Map<String, Object>{ 'removedLines' => removed, 'workingCartRemoved' => cartRemoved, 'newLineByRef' => newByRef };
    }

    /** Turns one pricing-variable log into ordered steps with a running price after each step. */
    private static List<Map<String, Object>> logTrail(Map<String, Object> ld, String code, Decimal manualPct, Decimal net, Map<String, String> promoNames) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        List<Object> raw = ld == null ? null : (List<Object>) ld.get(code);
        if (raw == null || raw.isEmpty()) {
            if (net != null && net != 0) { Map<String, Object> s = step('list', 'list', 'Price', 'No pricing log on this line', net); s.put('running', net); out.add(s); }
            return out;
        }
        List<Map<String, Object>> es = new List<Map<String, Object>>();
        for (Object o : raw) es.add((Map<String, Object>) o);
        for (Integer a = 1; a < es.size(); a++) {           // order by LogSequence
            Map<String, Object> cur = es[a]; Integer b = a - 1;
            while (b >= 0 && num(es[b].get('LogSequence')) > num(cur.get('LogSequence'))) { es[b + 1] = es[b]; b--; }
            es[b + 1] = cur;
        }
        Decimal running = null; Decimal listValue = null;
        for (Map<String, Object> e : es) {
            String lt = (String) e.get('LogType');
            String text = e.get('DisplayText') == null ? '' : String.valueOf(e.get('DisplayText'));
            if (lt == 'PRICE') {
                running = num(e.get('EndValue')); listValue = running;
                Map<String, Object> s = step('list', 'list', 'List price', text.startsWith('Priced from') ? text : 'Price list', running);
                s.put('running', running); out.add(s);
            } else if (lt == 'ADJUSTMENT') {
                Decimal sv = num(e.get('StartValue')); Decimal ev = num(e.get('EndValue'));
                if (sv == null || ev == null) continue;
                // classify from the pricing log: promotion, quote discount, or manual adjustment by a sales user
                String promo = e.get('PromotionId') == null ? null : String.valueOf(e.get('PromotionId'));
                Boolean isDiscount = e.get('DiscountId') != null;
                Boolean isManual = e.get('PricingAdjustmentId') != null || e.get('Source') == 'Agent';
                String kind = promo != null ? 'promotion' : isDiscount ? 'discount' : isManual ? 'adjustment' : 'rule';
                String name = promo != null && promoNames.containsKey(promo.left(15)) ? promoNames.get(promo.left(15)) : text;
                String label = kind == 'promotion' ? 'Promotion · ' + name : kind == 'discount' ? 'Quote discount · ' + name : kind == 'rule' ? 'Pricing rule · ' + name : 'Price adjustment';
                Decimal av = num(e.get('AdjustmentValue'));
                // the base the engine used: a percentage can apply to the list price rather than the running price (several discounts on one line)
                Decimal base = sv;
                if (av != null && av != 0 && listValue != null) {
                    Decimal implied = (ev - sv).abs() * 100 / av.abs();
                    if ((implied - listValue).abs() < (implied - sv).abs()) base = listValue;
                }
                base = base.setScale(2);
                String how = (String) e.get('AdjustmentMethod') == 'Percent' && av != null ? (av.abs().stripTrailingZeros().toPlainString() + '% of ' + base.toPlainString())
                           : isManual ? ('Entered by ' + (e.get('AppliedBy') == null ? 'sales user' : String.valueOf(e.get('AppliedBy'))) + (av != null ? ' · ' + av.setScale(2).toPlainString() : ''))
                           : 'Fixed amount';
                Map<String, Object> s = step(isManual ? 'cart' : kind == 'rule' ? 'list' : 'quote', kind, label, how, ev - sv);
                s.put('running', ev);
                // ids let the UI remove a line-level promotion or manual adjustment with the standard cart calls
                if (promo != null) s.put('promotionId', promo);
                if (e.get('PricingAdjustmentId') != null) s.put('adjustmentId', String.valueOf(e.get('PricingAdjustmentId')));
                if (isDiscount) s.put('discountId', String.valueOf(e.get('DiscountId')));
                out.add(s);
                running = ev;
            }
        }
        if (running == null) return new List<Map<String, Object>>(); // no price for this charge type
        if (net != null && (net - running).abs() >= 0.01 && (net - running.setScale(2)).abs() >= 0.01) {
            Map<String, Object> s = step('cart', 'adjustment', 'Price adjustment',
                manualPct != null && manualPct != 0 ? (manualPct.stripTrailingZeros().toPlainString() + '% entered by a sales user') : 'Price changed by a sales user', net - running);
            s.put('running', net); out.add(s);
        }
        return out;
    }

    // ================= paginated members for the review drawer =================
    global static Map<String, Object> getMembers(String quoteId, String groupCsv, String memberCsv, String search,
                                                 String groupId, String pageStr, String pageSizeStr,
                                                 String targetGroupCsv, String connectionType, String city) {
        List<Id> groupIds = idList(groupCsv);
        List<Id> memberIds = idList(memberCsv);
        Integer pageSize = String.isBlank(pageSizeStr) ? 25 : Math.min(200, Integer.valueOf(pageSizeStr));
        Integer page = String.isBlank(pageStr) ? 1 : Math.max(1, Integer.valueOf(pageStr));
        String w = scopeWhere(groupIds, memberIds);
        String term = String.isBlank(search) ? null : '%' + search + '%';
        if (term != null) w += ' AND (Name LIKE :term OR vlocity_cmt__Title__c LIKE :term OR vlocity_cmt__City__c LIKE :term OR vlocity_cmt__PostalCode__c LIKE :term)';
        Id gid = String.isBlank(groupId) ? null : (Id) groupId;
        if (gid != null) w += ' AND vlocity_cmt__QuoteGroupId__c = :gid';
        // configuration target: a subset of the scope (quote groups, access technology, city)
        List<Id> targetGroupIds = idList(targetGroupCsv);
        if (!targetGroupIds.isEmpty()) w += ' AND vlocity_cmt__QuoteGroupId__c IN :targetGroupIds';
        if (String.isNotBlank(connectionType)) w += ' AND vlocity_cmt__BroadbandConnectionType__c = :connectionType';
        if (String.isNotBlank(city)) w += ' AND vlocity_cmt__City__c = :city';
        Integer total = Database.countQuery('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + w);
        Integer offsetRows = Math.min(2000, (page - 1) * pageSize);
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (vlocity_cmt__QuoteMember__c m : Database.query(
            'SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__State__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__Country__c, vlocity_cmt__MaxUploadSpeed__c, ' +
            'vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__AddressValidationResult__c, ' +
            'vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE ' + w +
            ' ORDER BY Name LIMIT :pageSize OFFSET :offsetRows')) {
            rows.add(new Map<String, Object>{
                'id' => m.Id, 'name' => siteName(m), 'street' => EsmQuoteSetup.streetLine(m), 'state' => m.vlocity_cmt__State__c, 'maxUpload' => m.vlocity_cmt__MaxUploadSpeed__c,
                'city' => m.vlocity_cmt__City__c, 'postalCode' => m.vlocity_cmt__PostalCode__c,
                'country' => m.vlocity_cmt__Country__c, 'connectionType' => m.vlocity_cmt__BroadbandConnectionType__c,
                'maxDownload' => m.vlocity_cmt__MaxDownloadSpeed__c, 'addressStatus' => m.vlocity_cmt__AddressValidationResult__c,
                'group' => m.vlocity_cmt__QuoteGroupId__r.Name
            });
        }
        return new Map<String, Object>{ 'total' => total, 'page' => page, 'pageSize' => pageSize, 'rows' => rows };
    }

    // ================= catalog: products WITH prices (today they are invisible) =================
    @TestVisible static Boolean useEsmOffers = !Test.isRunningTest();
    @TestVisible static Set<Id> offersOverride;

    /**
     * The products ESM offers for this quote: vlocity_cmt CpqCartGetOffersInvocable (getCartsProducts with ESM's visibility and context
     * rules), every page. Cached for 15 minutes per quote and price list. Returns null when ESM cannot answer.
     */
    public static Set<Id> esmOfferedProducts(Id quoteId, Id priceListId) {
        if (offersOverride != null) return offersOverride;
        if (!useEsmOffers) return null;
        String key = 'offers' + String.valueOf(quoteId) + String.valueOf(priceListId);
        Object hit = EsmCache.get(key);
        if (hit != null) return (Set<Id>) hit;
        Set<Id> out = new Set<Id>(); String last = null;
        try {
            for (Integer pageNo = 0; pageNo < 8; pageNo++) {
                Invocable.Action a = Invocable.Action.createCustomAction('apex', 'vlocity_cmt__CpqCartGetOffersInvocable');
                a.setInvocationParameter('cartId', String.valueOf(quoteId)); a.setInvocationParameter('pagesize', 50);
                if (last != null) a.setInvocationParameter('lastRecordId', last);
                Invocable.Action.Result r = a.invoke()[0];
                Map<String, Object> o = r.getOutputParameters();
                if (!r.isSuccess() || o == null || String.isNotBlank(String.valueOf(o.get('error') == null ? '' : o.get('error')))) return out.isEmpty() ? null : out;
                List<Object> offers = o.get('offers') instanceof List<Object> ? (List<Object>) o.get('offers') : new List<Object>();
                for (Object s : offers) {
                    Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(String.valueOf(s));
                    Map<String, Object> p2 = (Map<String, Object>) m.get('Product2');
                    if (p2 != null && p2.get('Id') != null) out.add((Id) String.valueOf(p2.get('Id')));
                    Map<String, Object> idm = (Map<String, Object>) m.get('Id');
                    last = idm == null ? last : String.valueOf(idm.get('value'));
                }
                if (offers.size() < 50) break;
            }
        } catch (Exception e) { return out.isEmpty() ? null : out; }
        EsmCache.put(key, out, 900);
        return out;
    }

    /**
     * Add products catalog. ESM-DEVIATION R-01 (redesigned): WHICH products appear is decided by ESM's standard offers route
     * (esmOfferedProducts); this method only adds what the screen needs on top: monthly and one-time list prices from the quote's
     * price list, catalog names and filterable attributes. If ESM cannot answer, the price-list products are shown and source says so.
     */
    @TestVisible static String searchKey(String v) { return v == null ? '' : v.toLowerCase().replaceAll('[^a-z0-9]', ''); }

    global static Map<String, Object> getCatalog(String quoteId, String search) {
        Quote q = [SELECT Id, vlocity_cmt__PriceListId__c FROM Quote WHERE Id = :quoteId LIMIT 1];
        String searchTerm = String.isBlank(search) ? null : '%' + search + '%';

        // offers that carry a base price on the quote's price list (what the cart can sell)
        Id plIdQ = q.vlocity_cmt__PriceListId__c;
        Set<Id> pids = new Set<Id>();
        for (vlocity_cmt__PriceListEntry__c e : [SELECT vlocity_cmt__ProductId__c FROM vlocity_cmt__PriceListEntry__c
                WHERE vlocity_cmt__PriceListId__c = :plIdQ AND vlocity_cmt__PromotionId__c = null AND vlocity_cmt__ProductId__c != null AND vlocity_cmt__IsActive__c = true LIMIT 2000])
            pids.add(e.vlocity_cmt__ProductId__c);
        Set<Id> offered = esmOfferedProducts(q.Id, plIdQ);
        Integer onPriceList = 0, hiddenByEsm = 0;
        for (Product2 x : [SELECT Id FROM Product2 WHERE IsActive = true AND vlocity_cmt__IsOrderable__c = true AND Id IN :pids LIMIT 2000]) {
            onPriceList++;
            if (offered != null && !offered.contains(x.Id)) hiddenByEsm++;
        }
        if (offered != null) { Set<Id> keep = new Set<Id>(); for (Id x : pids) if (offered.contains(x)) keep.add(x); pids = keep; }
        String soql = 'SELECT Id, Name, ProductCode, Family, Description, vlocity_cmt__IsOrderable__c, vlocity_cmt__JSONAttribute__c, vlocity_cmt__SpecificationType__c ' +
                      'FROM Product2 WHERE IsActive = true AND vlocity_cmt__IsOrderable__c = true AND Id IN :pids';
        // search words match the name or code, ignoring case, spaces and hyphens ("SDWAN" finds "Meraki MX SD-WAN")
        soql += ' ORDER BY Family, Name LIMIT 2000';
        List<Product2> prods = new List<Product2>();
        String key = searchTerm == null ? null : searchKey(search);
        for (Product2 x : (List<Product2>) Database.query(soql)) {
            if (key != null && !searchKey(x.Name).contains(key) && !searchKey(x.ProductCode).contains(key)) continue;
            prods.add(x);
            if (prods.size() == 300) break;
        }
        Id pbId = [SELECT Pricebook2Id FROM Quote WHERE Id = :quoteId].Pricebook2Id;
        Map<Id, Id> pbe = new Map<Id, Id>();
        for (PricebookEntry e : [SELECT Id, Product2Id FROM PricebookEntry WHERE Pricebook2Id = :pbId AND Product2Id IN :pids AND IsActive = true]) pbe.put(e.Product2Id, e.Id);

        // list prices from the quote's price list (PriceListEntry -> PricingElement -> PricingVariable)
        Map<Id, Map<String, Decimal>> priceByProduct = new Map<Id, Map<String, Decimal>>();
        Id plId = q.vlocity_cmt__PriceListId__c;
        if (plId != null) {
            for (vlocity_cmt__PriceListEntry__c e : [
                SELECT vlocity_cmt__ProductId__c, vlocity_cmt__PricingElementAmount__c,
                       vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__ChargeType__c
                FROM vlocity_cmt__PriceListEntry__c
                WHERE vlocity_cmt__PriceListId__c = :plId
                  AND vlocity_cmt__ProductId__c IN :pids
                  AND vlocity_cmt__PromotionId__c = null
                  AND vlocity_cmt__IsActive__c = true
                LIMIT 2000
            ]) {
                Id pid = e.vlocity_cmt__ProductId__c;
                if (pid == null) continue;
                Map<String, Decimal> m = priceByProduct.containsKey(pid)
                    ? priceByProduct.get(pid)
                    : new Map<String, Decimal>{ 'recurring' => 0, 'oneTime' => 0 };
                String ct = null;
                if (e.vlocity_cmt__PricingElementId__r != null
                    && e.vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r != null) {
                    ct = e.vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__ChargeType__c;
                }
                Decimal amt = e.vlocity_cmt__PricingElementAmount__c == null ? 0 : e.vlocity_cmt__PricingElementAmount__c;
                if (ct == 'Recurring') m.put('recurring', amt);
                else if (ct == 'One-time') m.put('oneTime', amt);
                priceByProduct.put(pid, m);
            }
        }

        // the catalog each offer is published in (what ESM users choose before picking a product), and its parent catalog
        Map<Id, Id> leafOf = new Map<Id, Id>();
        Map<Id, String> catName = new Map<Id, String>();
        for (vlocity_cmt__CatalogProductRelationship__c r : [SELECT vlocity_cmt__Product2Id__c, vlocity_cmt__CatalogId__c, vlocity_cmt__CatalogId__r.Name FROM vlocity_cmt__CatalogProductRelationship__c
                WHERE vlocity_cmt__Product2Id__c IN :pids AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__CatalogId__r.vlocity_cmt__IsActive__c = true ORDER BY vlocity_cmt__SequenceNumber__c LIMIT 3000]) {
            if (!leafOf.containsKey(r.vlocity_cmt__Product2Id__c)) leafOf.put(r.vlocity_cmt__Product2Id__c, r.vlocity_cmt__CatalogId__c);
            catName.put(r.vlocity_cmt__CatalogId__c, r.vlocity_cmt__CatalogId__r.Name);
        }
        Map<Id, Id> parentOf = new Map<Id, Id>(); Set<Id> roots = new Set<Id>();
        for (vlocity_cmt__CatalogRelationship__c r : [SELECT vlocity_cmt__ChildCatalogId__c, vlocity_cmt__ParentCatalogId__c, vlocity_cmt__ParentCatalogId__r.Name, vlocity_cmt__ParentCatalogId__r.vlocity_cmt__IsCatalogRoot__c FROM vlocity_cmt__CatalogRelationship__c LIMIT 2000]) {
            parentOf.put(r.vlocity_cmt__ChildCatalogId__c, r.vlocity_cmt__ParentCatalogId__c);
            catName.put(r.vlocity_cmt__ParentCatalogId__c, r.vlocity_cmt__ParentCatalogId__r.Name);
            if (r.vlocity_cmt__ParentCatalogId__r.vlocity_cmt__IsCatalogRoot__c == true) roots.add(r.vlocity_cmt__ParentCatalogId__c);
        }
        List<Map<String, Object>> items = new List<Map<String, Object>>();
        for (Product2 p : prods) {
            Id leaf = leafOf.get(p.Id); Id parent = leaf == null ? null : parentOf.get(leaf);
            Boolean nested = parent != null;
            String topCatalog = leaf == null ? null : (nested ? catName.get(parent) : catName.get(leaf));
            String subCatalog = nested ? catName.get(leaf) : null;
            Map<String, Decimal> pr = priceByProduct.get(p.Id);
            items.add(new Map<String, Object>{
                'id' => p.Id, 'name' => p.Name, 'code' => p.ProductCode, 'family' => p.Family, 'catalog' => topCatalog, 'subCatalog' => subCatalog, 'pricebookEntryId' => pbe.get(p.Id),
                'description' => p.Description,
                'attributes' => filterableAttributes(p.vlocity_cmt__JSONAttribute__c),
                'recurring' => pr == null ? null : pr.get('recurring'),
                'oneTime' => pr == null ? null : pr.get('oneTime')
            });
        }
        return new Map<String, Object>{ 'products' => items, 'source' => offered != null ? 'ESM offers' : 'Price list (ESM offers unavailable)',
            'onPriceList' => onPriceList, 'hiddenByEsm' => hiddenByEsm };
    }

    /**
     * Turns the EPC attribute JSON on a product into { label: value | [values] } for faceted filtering.
     * Every attribute with a default or a small set of allowed values becomes a filter candidate;
     * the UI only shows facets that actually vary across the products of the selected family.
     */
    private static Map<String, Object> filterableAttributes(String attrJson) {
        Map<String, Object> out = new Map<String, Object>();
        if (String.isBlank(attrJson)) return out;
        try {
            Map<String, Object> cats = (Map<String, Object>) JSON.deserializeUntyped(attrJson);
            for (Object catVal : cats.values()) {
                if (!(catVal instanceof List<Object>)) continue;
                for (Object a : (List<Object>) catVal) {
                    Map<String, Object> attr = (Map<String, Object>) a;
                    // only attributes the catalog team marks as filterable become filters
                    if (attr.get('attributefilterable__c') != true) continue;
                    String label = (String) attr.get('attributedisplayname__c');
                    if (String.isBlank(label)) label = (String) attr.get('attributeuniquecode__c');
                    if (String.isBlank(label)) continue;
                    Object rt = attr.get('attributeRunTimeInfo');
                    Object val = null;
                    if (rt instanceof Map<String, Object>) {
                        Map<String, Object> info = (Map<String, Object>) rt;
                        val = info.get('default');
                        if (val instanceof List<Object>) {
                            List<String> vals = new List<String>();
                            for (Object v : (List<Object>) val) {
                                if (v instanceof Map<String, Object>) vals.add(String.valueOf(((Map<String, Object>) v).get('displayText')));
                                else vals.add(String.valueOf(v));
                            }
                            val = vals;
                        }
                    }
                    if (val == null) val = attr.get('value__c');
                    if (val != null && String.valueOf(val) != '') out.put(label, val);
                }
            }
        } catch (Exception e) { /* attribute JSON shape differs; no facets for this product */ }
        return out;
    }

    // ================= cart: lines + attributes + PRICE TRAIL =================
    global static Map<String, Object> getCart(String cartId) {
        Quote cart = [
            SELECT Id, Name, vlocity_cmt__OneTimeTotal__c, vlocity_cmt__RecurringTotal__c,
                   vlocity_cmt__ParentQuoteId__c
            FROM Quote WHERE Id = :cartId LIMIT 1
        ];
        List<QuoteLineItem> lines = [
            SELECT Id, QuoteId, Product2Id, Product2.Name, Product2.ProductCode, Quantity,
                   vlocity_cmt__LineNumber__c, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c,
                   vlocity_cmt__Action__c, vlocity_cmt__SubAction__c, vlocity_cmt__ProductHierarchyPath__c,
                   vlocity_cmt__BaseRecurringCharge__c, vlocity_cmt__RecurringCalculatedPrice__c,
                   vlocity_cmt__RecurringManualDiscount__c, vlocity_cmt__RecurringCharge__c,
                   vlocity_cmt__EffectiveRecurringTotal__c,
                   vlocity_cmt__BaseOneTimeCharge__c, vlocity_cmt__OneTimeCalculatedPrice__c,
                   vlocity_cmt__OneTimeManualDiscount__c, vlocity_cmt__OneTimeCharge__c,
                   vlocity_cmt__EffectiveOneTimeTotal__c,
                   vlocity_cmt__PricingLogData__c, vlocity_cmt__AttributeSelectedValues__c,
                   vlocity_cmt__JSONAttribute__c
            FROM QuoteLineItem WHERE QuoteId = :cartId
            ORDER BY vlocity_cmt__LineNumber__c LIMIT 500
        ];

        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (QuoteLineItem li : lines) {
            // ---- recurring trail ----
            Decimal rList = fld(li, 'vlocity_cmt__BaseRecurringCharge__c');
            Decimal rCalc = fld(li, 'vlocity_cmt__RecurringCalculatedPrice__c');
            Decimal rManual = fld(li, 'vlocity_cmt__RecurringManualDiscount__c');
            Decimal rNet = fld(li, 'vlocity_cmt__RecurringCharge__c');
            List<Map<String, Object>> rTrail = new List<Map<String, Object>>();
            if (rList != 0 || rNet != 0) {
                rTrail.add(step('list', 'list', 'List price', 'Price list', rList));
                Decimal rulesDelta = (rCalc == 0 ? rNet : rCalc) - rList;
                if (rulesDelta != 0) rTrail.add(step('quote', 'promotion', 'Promotions and discounts from the quote', 'Applied by pricing rules on the Enterprise Quote', rulesDelta));
                if (rManual != 0) rTrail.add(step('cart', 'adjustment', 'Price adjustment', 'Entered on this line', -rManual));
                rTrail.add(step('net', 'net', 'Net monthly', '', rNet));
            }
            // ---- one-time trail ----
            Decimal oList = fld(li, 'vlocity_cmt__BaseOneTimeCharge__c');
            Decimal oCalc = fld(li, 'vlocity_cmt__OneTimeCalculatedPrice__c');
            Decimal oManual = fld(li, 'vlocity_cmt__OneTimeManualDiscount__c');
            Decimal oNet = fld(li, 'vlocity_cmt__OneTimeCharge__c');
            List<Map<String, Object>> oTrail = new List<Map<String, Object>>();
            if (oList != 0 || oNet != 0) {
                oTrail.add(step('list', 'list', 'List price', 'Price list', oList));
                Decimal oDelta = (oCalc == 0 ? oNet : oCalc) - oList;
                if (oDelta != 0) oTrail.add(step('quote', 'promotion', 'Promotions and discounts from the quote', 'Applied by pricing rules on the Enterprise Quote', oDelta));
                if (oManual != 0) oTrail.add(step('cart', 'adjustment', 'Price adjustment', 'Entered on this line', -oManual));
                oTrail.add(step('net', 'net', 'Net one-time', '', oNet));
            }

            Object attrs = null;
            if (String.isNotBlank(li.vlocity_cmt__JSONAttribute__c)) {
                try { attrs = JSON.deserializeUntyped(li.vlocity_cmt__JSONAttribute__c); } catch (Exception e) { attrs = null; }
            }
            Object pricingLog = null;
            if (String.isNotBlank(li.vlocity_cmt__PricingLogData__c)) {
                try { pricingLog = JSON.deserializeUntyped(li.vlocity_cmt__PricingLogData__c); } catch (Exception e) { pricingLog = null; }
            }

            out.add(new Map<String, Object>{
                'id' => li.Id, 'productId' => li.Product2Id, 'name' => li.Product2.Name,
                'code' => li.Product2.ProductCode, 'quantity' => li.Quantity,
                'lineNumber' => li.vlocity_cmt__LineNumber__c,
                'parentId' => li.vlocity_cmt__ParentItemId__c, 'rootId' => li.vlocity_cmt__RootItemId__c,
                'action' => li.vlocity_cmt__Action__c, 'subAction' => li.vlocity_cmt__SubAction__c,
                
                'recurringTrail' => rTrail, 'oneTimeTrail' => oTrail,
                'recurringNet' => rNet, 'oneTimeNet' => oNet,
                'attributeSummary' => li.vlocity_cmt__AttributeSelectedValues__c,
                'attributes' => attrs, 'pricingLog' => pricingLog
            });
        }
        return new Map<String, Object>{
            'cart' => new Map<String, Object>{
                'id' => cart.Id, 'name' => cart.Name,
                'oneTimeTotal' => cart.vlocity_cmt__OneTimeTotal__c,
                'recurringTotal' => cart.vlocity_cmt__RecurringTotal__c,
                'parentQuoteId' => cart.vlocity_cmt__ParentQuoteId__c
            },
            'lines' => out
        };
    }

    // ================= CPQ operations =================
    /**
     * Cart operations (add product, update attributes, price) are performed by the
     * Communications package Cart-Based REST APIs, called directly from the UI:
     *   POST /services/apexrest/vlocity_cmt/v2/cpq/carts/{cartId}/items
     *   PUT  /services/apexrest/vlocity_cmt/v2/cpq/carts/{cartId}/items
     *   GET  /services/apexrest/vlocity_cmt/v2/cpq/carts/{cartId}
     * This class deliberately avoids a compile-time dependency on vlocity_cmt classes.
     */
    global static Map<String, Object> saveToQuote(Map<String, Object> b) {
        // Working cart lines are copied back to the enterprise quote by the ESM integration procedure.
        return new Map<String, Object>{
            'status' => 'not-implemented-here',
            'message' => 'Call the ESM CloneTo_SalesQLIs integration procedure to copy the working cart back to the quote.'
        };
    }
}