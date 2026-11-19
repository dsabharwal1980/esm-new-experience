/**
 * Intent tool: configure_offer_for_sites
 * Blueprint intent: "Configure large bundles". Resolves the offer and price list entry, validates the
 * targets (groups / sites), reads the commercial attributes from the catalogue (root, default children, selected
 * optional children), asks for required values that have no default, previews customer prices, then adds everything
 * in one OOTB "Add Products to Enterprise Cart" call (asynchronous batch). Optional child products are selected by
 * attribute entries carrying the child's productCode, so ESM adds them under the root offer on every site.
 */
public with sharing class ESMIntentConfigureOffer {

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) shows offer, targets, line estimate and list price; commit adds the products.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview; required for commit with the same inputs.')
        public String previewToken;
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Offer' description='Offer product code or name (e.g. "Business Internet Pro"). Required.' required=true)
        public String offer;
        @InvocableVariable(label='Add-ons' description='Optional comma-separated add-on offer codes or names to add to the same targets.')
        public String addOns;
        @InvocableVariable(label='Group Names' description='Comma-separated quote group names to configure (recommended for many sites).')
        public String groupNames;
        @InvocableVariable(label='Member Ids' description='Comma-separated quote member Ids to configure (instead of groups).')
        public String memberIds;
        @InvocableVariable(label='All Serviceable Sites' description='True = configure every serviceable site that is not in a group.')
        public Boolean allServiceable;
        @InvocableVariable(label='Attributes' description='Attribute values separated by semicolons. Use PRODUCT.ATTRIBUTE=value for child products (product name or code, attribute name or code), e.g. "Contract Term=3 Years; Installation.Contact E-Mail Address=it@acme.com; Static IP.Number of Static IP Addresses=5". ATTRIBUTE=value alone applies to the offer.')
        public String attributes;
    }

    public class OfferLine {
        public String productId;
        public String productCode;
        public String name;
        public String pricebookEntryId;
        public Decimal listPrice;     // recurring + one-time customer price per site (price list, excludes cost entries)
        public Decimal recurring = 0; // monthly customer price from the price list
        public Decimal oneTime = 0;   // one-time customer price from the price list
    }

    /** Price-list customer prices (pricing variable type Price; cost entries ignored), split by charge type. */
    public static Map<Id, Decimal[]> customerPrices(Id priceListId, Set<Id> productIds, Id offerId) {
        Map<Id, Decimal[]> out = new Map<Id, Decimal[]>();
        Map<Id, Decimal[]> offerScoped = new Map<Id, Decimal[]>();
        for (vlocity_cmt__PriceListEntry__c p : [
            SELECT vlocity_cmt__ProductId__c, vlocity_cmt__OfferId__c, vlocity_cmt__PricingElementAmount__c,
                   vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__ChargeType__c,
                   vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r.vlocity_cmt__Type__c
            FROM vlocity_cmt__PriceListEntry__c
            WHERE vlocity_cmt__PriceListId__c = :priceListId AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__ProductId__c IN :productIds
              AND (vlocity_cmt__OfferId__c = null OR vlocity_cmt__OfferId__c = :offerId)
            WITH USER_MODE LIMIT 500
        ]) {
            vlocity_cmt__PricingVariable__c pv = p.vlocity_cmt__PricingElementId__r == null ? null : p.vlocity_cmt__PricingElementId__r.vlocity_cmt__PricingVariableId__r;
            if (pv == null || pv.vlocity_cmt__Type__c != 'Price' || p.vlocity_cmt__PricingElementAmount__c == null) continue;
            Map<Id, Decimal[]> target = p.vlocity_cmt__OfferId__c == null ? out : offerScoped;
            if (!target.containsKey(p.vlocity_cmt__ProductId__c)) target.put(p.vlocity_cmt__ProductId__c, new Decimal[]{ 0, 0 });
            Integer idx = pv.vlocity_cmt__ChargeType__c == 'Recurring' ? 0 : 1;
            target.get(p.vlocity_cmt__ProductId__c)[idx] += p.vlocity_cmt__PricingElementAmount__c;
        }
        out.putAll(offerScoped); // prices defined for the product inside this offer win
        return out;
    }

    public static final String ATTRIBUTE_PRICING_MATRIX = 'AttributePricingMatrix';

    /**
     * Attribute-based customer prices, read from ESM's own Attribute Pricing Matrix (active version), for the attribute
     * values that will be on the lines (user values, else catalogue defaults). Example: Internet Security Software with
     * 5 licences is 46/month, not the 6/month price-list entry. Returns productCode -> {recurring, one-time}; a product
     * with matching rows uses these instead of its price-list price, as ESM does.
     */
    public static Map<String, Decimal[]> attributePrices(List<ProductRef> scope, AttributePlan plan) {
        Map<String, Decimal[]> out = new Map<String, Decimal[]>();
        Set<String> ids = new Set<String>();
        for (ProductRef p : scope) ids.add(p.id);
        Map<String, List<AttrInfo>> cat = attributeCatalogue(ids, true);
        Map<String, Map<String, String>> values = new Map<String, Map<String, String>>(); // productCode -> label -> value
        for (ProductRef p : scope) {
            if (String.isBlank(p.code)) continue;
            Map<String, String> v = new Map<String, String>();
            Map<String, String> labelByCode = new Map<String, String>();
            for (AttrInfo i : cat.containsKey(p.id) ? cat.get(p.id) : new List<AttrInfo>()) {
                labelByCode.put(i.code, i.label.toLowerCase());
                if (String.isNotBlank(i.defaultValue)) v.put(i.label.toLowerCase(), i.defaultValue);
            }
            for (Map<String, Object> e : plan.entries) {
                if (p.code == String.valueOf(e.get('productCode')) && labelByCode.containsKey(String.valueOf(e.get('attributeCode'))) && e.get('value') != null) {
                    v.put(labelByCode.get(String.valueOf(e.get('attributeCode'))), String.valueOf(e.get('value')));
                }
            }
            values.put(p.code, v);
        }
        if (values.isEmpty()) return out;
        List<vlocity_cmt__CalculationMatrixVersion__c> versions = [
            SELECT Id FROM vlocity_cmt__CalculationMatrixVersion__c
            WHERE vlocity_cmt__CalculationMatrixId__r.Name = :ATTRIBUTE_PRICING_MATRIX AND vlocity_cmt__IsEnabled__c = true
            WITH USER_MODE ORDER BY vlocity_cmt__Priority__c DESC NULLS LAST, vlocity_cmt__VersionNumber__c DESC LIMIT 1];
        if (versions.isEmpty()) return out;
        for (vlocity_cmt__CalculationMatrixRow__c row : [
            SELECT vlocity_cmt__InputData__c, vlocity_cmt__OutputData__c FROM vlocity_cmt__CalculationMatrixRow__c
            WHERE vlocity_cmt__CalculationMatrixVersionId__c = :versions[0].Id WITH USER_MODE LIMIT 5000]) {
            try {
                Map<String, Object> input = (Map<String, Object>) JSON.deserializeUntyped(row.vlocity_cmt__InputData__c);
                String code = String.valueOf(input.get('Source Product Code'));
                if (!values.containsKey(code) || input.get('Characteristic Name') == null) continue;
                String chosen = values.get(code).get(String.valueOf(input.get('Characteristic Name')).toLowerCase());
                if (chosen == null || !chosen.equalsIgnoreCase(String.valueOf(input.get('Characteristic Value')))) continue;
                Map<String, Object> output = (Map<String, Object>) JSON.deserializeUntyped(row.vlocity_cmt__OutputData__c);
                if (!out.containsKey(code)) out.put(code, new Decimal[]{ 0, 0 });
                out.get(code)[0] += output.get('MRC') == null ? 0 : Decimal.valueOf(String.valueOf(output.get('MRC')));
                out.get(code)[1] += output.get('NRC') == null ? 0 : Decimal.valueOf(String.valueOf(output.get('NRC')));
            } catch (Exception e) { /* row in another shape: ignore */ }
        }
        return out;
    }

    public class AttrInfo {
        public String productId;
        public String code;
        public String label;
        public String dataType;
        public String defaultValue;
        public Boolean required = false;
        public List<String> allowed = new List<String>();
    }

    /** Configurable attributes per product from the catalogue (hidden / read-only attributes are skipped). */
    public static Map<String, List<AttrInfo>> attributeCatalogue(Set<String> productIds) {
        return attributeCatalogue(productIds, false);
    }

    /** includeHidden: also hidden / read-only attributes (they still drive ESM attribute pricing, e.g. number of licences). */
    public static Map<String, List<AttrInfo>> attributeCatalogue(Set<String> productIds, Boolean includeHidden) {
        Map<String, List<AttrInfo>> out = new Map<String, List<AttrInfo>>();
        for (vlocity_cmt__AttributeAssignment__c a : [
            SELECT vlocity_cmt__ObjectId__c, vlocity_cmt__AttributeUniqueCode__c, vlocity_cmt__AttributeDisplayName__c, vlocity_cmt__ValueDataType__c,
                   vlocity_cmt__Value__c, vlocity_cmt__IsRequired__c, vlocity_cmt__IsReadOnly__c, vlocity_cmt__IsHidden__c, vlocity_cmt__ValidValuesData__c
            FROM vlocity_cmt__AttributeAssignment__c WHERE vlocity_cmt__ObjectId__c IN :productIds
            WITH USER_MODE ORDER BY vlocity_cmt__AttributeDisplaySequence__c LIMIT 2000
        ]) {
            if (String.isBlank(a.vlocity_cmt__AttributeUniqueCode__c)) continue;
            if (includeHidden != true && (a.vlocity_cmt__IsHidden__c == true || a.vlocity_cmt__IsReadOnly__c == true)) continue;
            AttrInfo i = new AttrInfo();
            i.productId = a.vlocity_cmt__ObjectId__c;
            i.code = a.vlocity_cmt__AttributeUniqueCode__c;
            i.label = String.isBlank(a.vlocity_cmt__AttributeDisplayName__c) ? i.code : a.vlocity_cmt__AttributeDisplayName__c;
            i.dataType = a.vlocity_cmt__ValueDataType__c;
            i.defaultValue = a.vlocity_cmt__Value__c;
            i.required = a.vlocity_cmt__IsRequired__c == true;
            if (String.isNotBlank(a.vlocity_cmt__ValidValuesData__c)) {
                try {
                    for (Object v : (List<Object>) JSON.deserializeUntyped(a.vlocity_cmt__ValidValuesData__c)) {
                        Object val = v instanceof Map<String, Object> ? ((Map<String, Object>) v).get('value') : v;
                        if (val != null && !i.allowed.contains(String.valueOf(val))) i.allowed.add(String.valueOf(val));
                    }
                } catch (Exception e) { /* free-text attribute */ }
            }
            if (!out.containsKey(i.productId)) out.put(i.productId, new List<AttrInfo>());
            out.get(i.productId).add(i);
        }
        return out;
    }

    public class ProductRef {
        public String id;
        public String code;
        public String name;
        public String level; // offer | default child | optional child
        public ProductRef(String id, String code, String name, String level) { this.id = id; this.code = code; this.name = name; this.level = level; }
    }

    public class AttributePlan {
        public List<Map<String, Object>> entries = new List<Map<String, Object>>(); // payload: {productCode, attributeCode, value}
        public List<Object> rows = new List<Object>();                              // what the user sees
        public List<Object> needsInput = new List<Object>();                        // required, no default, not provided
    }

    /** Resolves user input + catalogue defaults into the Add Products attribute entries. Throws on unknown / invalid values. */
    public static AttributePlan planAttributes(String text, List<ProductRef> scope) {
        Set<String> ids = new Set<String>();
        for (ProductRef p : scope) ids.add(p.id);
        Map<String, List<AttrInfo>> cat = attributeCatalogue(ids);
        Map<String, Object> chosen = new Map<String, Object>();   // productId|code -> typed value
        Map<String, String> source = new Map<String, String>();
        for (String pair : (String.isBlank(text) ? new List<String>() : text.split(';'))) {
            if (!pair.contains('=')) continue;
            String key = pair.substringBefore('=').trim();
            String raw = pair.substringAfter('=').trim();
            List<ProductRef> targets = new List<ProductRef>();
            String attrKey = key;
            if (key.contains('.')) {
                String prodKey = key.substringBefore('.').trim();
                attrKey = key.substringAfter('.').trim();
                for (ProductRef p : scope) if (p.name.equalsIgnoreCase(prodKey) || p.code.equalsIgnoreCase(prodKey)) targets.add(p);
                if (targets.isEmpty()) throw new ESMIntentCore.ToolException('"' + prodKey + '" is not the offer or one of its selected child products.');
            } else {
                targets.addAll(scope); // offer first, then children
            }
            Boolean matched = false;
            for (ProductRef p : targets) {
                if (matched) break;
                for (AttrInfo i : cat.containsKey(p.id) ? cat.get(p.id) : new List<AttrInfo>()) {
                    if (i.code.equalsIgnoreCase(attrKey) || i.label.equalsIgnoreCase(attrKey)) {
                        chosen.put(p.id + '|' + i.code, typed(i, raw, p.name));
                        source.put(p.id + '|' + i.code, 'you');
                        matched = true; // same label may exist under several codes (e.g. two e-mail fields): fill all of them
                    }
                }
            }
            if (!matched) throw new ESMIntentCore.ToolException('Attribute "' + attrKey + '" was not found on ' + (key.contains('.') ? key.substringBefore('.') : 'the offer or its child products') + '. Use the attribute name shown in the preview.');
        }
        AttributePlan plan = new AttributePlan();
        Set<String> asked = new Set<String>();
        for (ProductRef p : scope) {
            List<AttrInfo> attrs = cat.containsKey(p.id) ? cat.get(p.id) : new List<AttrInfo>();
            Boolean hasEntry = false;
            for (AttrInfo i : attrs) if (chosen.containsKey(p.id + '|' + i.code)) hasEntry = true;
            for (AttrInfo i : attrs) {
                String k = p.id + '|' + i.code;
                if (!chosen.containsKey(k) && i.required && String.isNotBlank(i.defaultValue) && (p.level == 'optional child' || p.level == 'offer')) {
                    chosen.put(k, typed(i, i.defaultValue, p.name));
                    source.put(k, 'default');
                    hasEntry = true;
                }
                if (!chosen.containsKey(k) && i.required && String.isBlank(i.defaultValue)) {
                    if (asked.add(p.id + '|' + i.label.toLowerCase())) {
                        plan.needsInput.add(new Map<String, Object>{ 'product' => p.name, 'level' => p.level, 'attribute' => i.label,
                            'provideAs' => p.name + '.' + i.label + '=<value>', 'allowedValues' => i.allowed });
                    }
                }
            }
            // an optional child is selected by sending at least one of its attributes with its productCode
            if (p.level == 'optional child' && !hasEntry) {
                AttrInfo pick;
                for (AttrInfo i : attrs) if (pick == null && String.isNotBlank(i.defaultValue)) pick = i;
                if (pick == null && !attrs.isEmpty()) pick = attrs[0];
                if (pick == null) throw new ESMIntentCore.ToolException(p.name + ' has no configurable attributes, so it cannot be selected through Add Products. Add it in the ESM cart instead.');
                String k = p.id + '|' + pick.code;
                chosen.put(k, String.isNotBlank(pick.defaultValue) ? typed(pick, pick.defaultValue, p.name) : (Object) (pick.dataType == 'Checkbox' ? (Object) false : (Object) ''));
                source.put(k, 'default (selects the product)');
            }
            for (AttrInfo i : attrs) {
                String k = p.id + '|' + i.code;
                if (!chosen.containsKey(k)) continue;
                plan.entries.add(new Map<String, Object>{ 'productCode' => p.code, 'attributeCode' => i.code, 'value' => chosen.get(k) });
                plan.rows.add(new Map<String, Object>{ 'product' => p.name, 'level' => p.level, 'attribute' => i.label, 'value' => chosen.get(k), 'source' => source.get(k) });
            }
        }
        return plan;
    }

    public static Object typed(AttrInfo i, String raw, String productName) {
        if (!i.allowed.isEmpty()) {
            String match;
            for (String v : i.allowed) if (v.equalsIgnoreCase(raw)) match = v;
            if (match == null) throw new ESMIntentCore.ToolException('"' + raw + '" is not a valid value for ' + productName + ' ' + i.label + '. Allowed: ' + String.join(i.allowed, ', ') + '.');
            raw = match;
        }
        if (i.dataType == 'Checkbox') return raw.equalsIgnoreCase('true') || raw.equalsIgnoreCase('yes');
        if (i.dataType == 'Number' || i.dataType == 'Currency' || i.dataType == 'Percent') {
            try { return Decimal.valueOf(raw); } catch (Exception e) { throw new ESMIntentCore.ToolException(productName + ' ' + i.label + ' must be a number.'); }
        }
        return raw;
    }

    @InvocableMethod(label='configure_offer_for_sites' description='Add an offer (and optional add-ons, with attribute values) to quote groups or sites on an enterprise quote. Preview shows the resolved offer, target sites, estimated lines and list price; commit starts the background add and returns a jobId.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('configure_offer_for_sites', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String mode = String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase();
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            if (q.vlocity_cmt__PriceListId__c == null) throw new ESMIntentCore.ToolException('The quote has no price list.');
            List<OfferLine> offers = new List<OfferLine>{ resolveOffer(q.vlocity_cmt__PriceListId__c, r.offer) };
            Id rootProduct = offers[0].productId;
            // add-ons that are child products of the offer are configured inside it, not added as separate offers
            Map<Id, vlocity_cmt__ProductChildItem__c> childItems = new Map<Id, vlocity_cmt__ProductChildItem__c>();
            for (vlocity_cmt__ProductChildItem__c c : [SELECT vlocity_cmt__ChildProductId__c, vlocity_cmt__ChildProductId__r.Name, vlocity_cmt__ChildProductId__r.ProductCode, vlocity_cmt__MinMaxDefaultQty__c
                                                       FROM vlocity_cmt__ProductChildItem__c WHERE vlocity_cmt__ParentProductId__c = :rootProduct
                                                       AND vlocity_cmt__ChildProductId__c != null AND vlocity_cmt__IsRootProductChildItem__c = false WITH USER_MODE]) {
                childItems.put(c.vlocity_cmt__ChildProductId__c, c);
            }
            List<vlocity_cmt__ProductChildItem__c> optionalChildren = new List<vlocity_cmt__ProductChildItem__c>();
            List<String> alreadyIncluded = new List<String>();
            for (String a : splitList(r.addOns)) {
                vlocity_cmt__ProductChildItem__c match;
                for (vlocity_cmt__ProductChildItem__c c : childItems.values()) {
                    if (c.vlocity_cmt__ChildProductId__r.Name.equalsIgnoreCase(a) || c.vlocity_cmt__ChildProductId__r.ProductCode == a) match = c;
                }
                if (match == null) { offers.add(resolveOffer(q.vlocity_cmt__PriceListId__c, a)); continue; }
                if (isDefaultChild(match)) alreadyIncluded.add(match.vlocity_cmt__ChildProductId__r.Name);
                else optionalChildren.add(match);
            }

            // targets
            List<Map<String, Object>> groupTargets = new List<Map<String, Object>>();
            List<Map<String, Object>> memberTargets = new List<Map<String, Object>>();
            Integer siteCount = 0;
            List<String> names = splitList(r.groupNames);
            if (!names.isEmpty()) {
                Map<Id, Integer> sizes = new Map<Id, Integer>();
                for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c
                                           WHERE vlocity_cmt__QuoteId__c = :q.Id AND vlocity_cmt__QuoteGroupId__r.Name IN :names WITH USER_MODE GROUP BY vlocity_cmt__QuoteGroupId__c]) {
                    sizes.put((Id) ar.get('g'), (Integer) ar.get('c'));
                }
                Set<String> found = new Set<String>();
                for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND Name IN :names WITH USER_MODE]) {
                    Integer size = sizes.containsKey(g.Id) ? sizes.get(g.Id) : 0;
                    groupTargets.add(new Map<String, Object>{ 'Id' => g.Id, 'GroupSize' => size });
                    siteCount += size;
                    found.add(g.Name);
                }
                for (String n : names) if (!found.contains(n)) throw new ESMIntentCore.ToolException('Group "' + n + '" not found on the quote. Use get_multisite_quote_summary to list groups.');
            }
            List<String> ids = ESMIntentCore.splitIds(r.memberIds);
            if (!ids.isEmpty() || r.allServiceable == true) {
                for (vlocity_cmt__QuoteMember__c m : [
                    SELECT Id, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__ServiceabilityData__c, vlocity_cmt__AddressValidationResult__c, vlocity_cmt__MaxDownloadSpeed__c
                    FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE LIMIT 10000
                ]) {
                    Boolean picked = ids.contains(String.valueOf(m.Id)) || ids.contains(String.valueOf(m.Id).left(15))
                        || (r.allServiceable == true && m.vlocity_cmt__QuoteGroupId__c == null && ESMQualifier.isServiceable(m) == true);
                    if (picked) memberTargets.add(new Map<String, Object>{ 'Id' => m.Id });
                }
                siteCount += memberTargets.size();
            }
            if (groupTargets.isEmpty() && memberTargets.isEmpty()) {
                throw new ESMIntentCore.ToolException('No target sites. Provide group names, member Ids or allServiceable=true.');
            }

            List<ProductRef> scope = new List<ProductRef>{ new ProductRef(String.valueOf(rootProduct), offers[0].productCode, offers[0].name, 'offer') };
            for (vlocity_cmt__ProductChildItem__c c : childItems.values()) {
                if (isDefaultChild(c)) scope.add(new ProductRef(String.valueOf(c.vlocity_cmt__ChildProductId__c), c.vlocity_cmt__ChildProductId__r.ProductCode, c.vlocity_cmt__ChildProductId__r.Name, 'default child'));
            }
            // Optional children (e.g. Static IP) are NOT sent: ESM Add Products ignores them silently and there is no
            // supported headless route yet to add an optional child to existing lines (design doc E4). Reported instead.
            List<String> notSupported = new List<String>();
            for (vlocity_cmt__ProductChildItem__c c : optionalChildren) notSupported.add(c.vlocity_cmt__ChildProductId__r.Name);
            AttributePlan plan = planAttributes(r.attributes, scope);
            List<Map<String, Object>> attrs = plan.entries;
            List<Object> products = new List<Object>();
            List<Object> lines = new List<Object>();
            Decimal recPerSite = 0, otPerSite = 0;
            // price-list customer prices: offers, the offer's default children, and the selected optional children
            Set<Id> priced = new Set<Id>();
            for (OfferLine o : offers) priced.add(o.productId);
            for (vlocity_cmt__ProductChildItem__c c : childItems.values()) priced.add(c.vlocity_cmt__ChildProductId__c);
            Map<Id, Decimal[]> prices = customerPrices(q.vlocity_cmt__PriceListId__c, priced, rootProduct);
            Map<String, Decimal[]> attrPrices = attributePrices(scope, plan);
            for (OfferLine o : offers) {
                Map<String, Object> p = new Map<String, Object>{ 'pricebookEntryId' => o.pricebookEntryId, 'productCode' => o.productCode };
                if (!groupTargets.isEmpty()) p.put('groupIds', groupTargets);
                if (!memberTargets.isEmpty()) p.put('memberIds', memberTargets);
                if (o === offers[0] && !attrs.isEmpty()) p.put('attributes', attrs);
                products.add(p);
                Boolean byAttr = o === offers[0] && attrPrices.containsKey(o.productCode);
                Decimal[] pr = byAttr ? attrPrices.get(o.productCode) : prices.containsKey(o.productId) ? prices.get(o.productId) : new Decimal[]{ 0, 0 };
                recPerSite += pr[0]; otPerSite += pr[1];
                lines.add(new Map<String, Object>{ 'item' => o.name, 'level' => (o === offers[0] ? 'offer' : 'separate offer') + (byAttr ? ', attribute price' : ''), 'recurringMonthly' => pr[0], 'oneTime' => pr[1] });
            }
            List<Id> childIds = new List<Id>();
            for (vlocity_cmt__ProductChildItem__c c : childItems.values()) {
                Boolean selected = false; // optional children are not added headlessly (see notSupported)
                if (!isDefaultChild(c)) continue;
                String childCode = c.vlocity_cmt__ChildProductId__r.ProductCode;
                Boolean byAttr = childCode != null && attrPrices.containsKey(childCode);
                Decimal[] pr = byAttr ? attrPrices.get(childCode) : prices.containsKey(c.vlocity_cmt__ChildProductId__c) ? prices.get(c.vlocity_cmt__ChildProductId__c) : new Decimal[]{ 0, 0 };
                recPerSite += pr[0]; otPerSite += pr[1];
                lines.add(new Map<String, Object>{ 'item' => c.vlocity_cmt__ChildProductId__r.Name, 'level' => (selected ? 'optional child (added)' : 'default child (included)') + (byAttr ? ', attribute price' : ''),
                    'recurringMonthly' => pr[0], 'oneTime' => pr[1] });
                if (selected) childIds.add(c.vlocity_cmt__ChildProductId__c);
            }
            Map<String, Object> details = new Map<String, Object>{
                'priceBreakdownPerSite' => lines,
                'priceListEstimatePerSite' => new Map<String, Object>{ 'recurringMonthly' => recPerSite, 'oneTime' => otPerSite },
                'priceListEstimateTotal' => new Map<String, Object>{ 'recurringMonthly' => recPerSite * siteCount, 'oneTime' => otPerSite * siteCount },
                'optionalChildrenNotAdded' => notSupported,
                'alreadyIncludedByDefault' => alreadyIncluded,
                'attributes' => plan.rows,
                'needsInput' => plan.needsInput,
                'groups' => groupTargets,
                'individualSites' => memberTargets.size(),
                'targetSites' => siteCount,
                'note' => 'Customer prices only (cost entries excluded): price list, with attribute-based prices from ESM\'s Attribute Pricing Matrix where they apply (e.g. number of licences). ESM calculates the final prices (bundle rules, discounts) after the add - check get_multisite_quote_summary.'
            };
            String payload = JSON.serialize(products);
            if (mode == 'preview') {
                List<String> childNames = new List<String>();
                for (vlocity_cmt__ProductChildItem__c c : optionalChildren) childNames.add(c.vlocity_cmt__ChildProductId__r.Name);
                String msg = 'Ready to add ' + offers[0].name + (offers.size() > 1 ? ' + ' + (offers.size() - 1) + ' separate offer(s)' : '')
                    + ' to ' + siteCount + ' sites.'
                    + (childNames.isEmpty() ? '' : ' NOTE: ' + String.join(childNames, ', ') + ' cannot be added from here yet (optional child products have no supported headless route in ESM); they are NOT included below. Add them in the ESM screens after this step.')
                    + (alreadyIncluded.isEmpty() ? '' : ' ' + String.join(alreadyIncluded, ', ') + ' is already included in the offer by default.')
                    + ' Estimated price per site (show ALL lines): ' + priceLines(lines)
                    + ' = ' + recPerSite.setScale(2) + '/month recurring and ' + otPerSite.setScale(2) + ' one-time per site; total for ' + siteCount + ' sites ' + (recPerSite * siteCount).setScale(2) + '/month and ' + (otPerSite * siteCount).setScale(2) + ' one-time.'
                    + ' These are estimates from the price list and ESM attribute pricing (customer prices); ESM calculates the final prices after the add. Confirm to start (runs in the background).';
                if (!plan.needsInput.isEmpty()) {
                    List<String> need = new List<String>();
                    for (Object o : plan.needsInput) { Map<String, Object> n = (Map<String, Object>) o; need.add(n.get('product') + ' - ' + n.get('attribute')); }
                    ESMIntentResult ask = ESMIntentResult.ok('preview', q.Id, msg.substringBefore(' Confirm to start') + ' Before this can be added, these required values are needed: ' + String.join(need, '; ') + '.', details);
                    ask.nextStep = 'Ask the user for these values, then run the preview again with them in attributes (PRODUCT.ATTRIBUTE=value).';
                    return ask;
                }
                ESMIntentResult res = ESMIntentResult.ok('preview', q.Id, msg, details);
                res.previewToken = ESMIntentCore.previewToken('configure_offer_for_sites', q.Id, payload);
                res.nextStep = 'Show the attribute values (defaults can be changed) and prices, confirm with the user, then commit with this previewToken.';
                return res;
            }
            ESMIntentCore.verifyToken(r.previewToken, 'configure_offer_for_sites', q.Id, payload);
            ESMIntentCore.assertNoRunningJob(q.Id);
            ESMIntentResult deferred = ESMIntentCore.deferToBackground('configure_offer_for_sites', q.Id, r, 'Adding ' + offers[0].name + ' to ' + siteCount + ' sites');
            if (deferred != null) return deferred;
            Map<String, Object> outp = ESMIntentCore.invokeAction('B2BCmexAddProductsToECInvocable', new Map<String, Object>{
                'cartId' => q.Id, 'cartType' => 'Quote', 'products' => payload, 'skipInvalidProducts' => false
            });
            String err = ESMIntentCore.actionError(outp);
            if (err != null || outp.get('success') == false) {
                throw new ESMIntentCore.ToolException('Add Products failed: ' + (err != null ? err : String.valueOf(outp.get('message'))));
            }
            details.put('batchJobId', outp.get('batchJobId'));
            // validate the new lines on these sites once ESM's add job has finished (site by site, stored per line)
            List<Id> siteIds = new List<Id>();
            Set<Id> groupIdSet = new Set<Id>();
            for (Map<String, Object> g : groupTargets) groupIdSet.add((Id) g.get('Id'));
            for (Map<String, Object> m : memberTargets) siteIds.add((Id) m.get('Id'));
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIdSet WITH USER_MODE LIMIT 10000]) siteIds.add(m.Id);
            try {
                details.put('validationJobId', ESMQuoteValidation.start(q.Id, null, siteIds, String.valueOf(outp.get('batchJobId'))));
            } catch (Exception ve) {
                details.put('validationNote', 'Validation could not be queued: ' + ve.getMessage());
            }
            String followUp = (notSupported.isEmpty() ? '' : ' Not added (no headless route yet): ' + String.join(notSupported, ', ') + '.') + ' The new lines are validated automatically when the add finishes.';
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Adding ' + offers[0].name + ' to ' + siteCount + ' sites in the background. This can take a few minutes for large quotes.' + followUp, details);
            res.jobId = String.valueOf(outp.get('batchJobId'));
            res.nextStep = 'Use track_quote_jobs until it completes (you will also get a notification), then get_multisite_quote_summary or price_multisite_quote.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, r.quoteId, e);
        }
    }

    public static OfferLine resolveOffer(Id priceListId, String value) {
        if (String.isBlank(value)) throw new ESMIntentCore.ToolException('Offer is required.');
        String likePattern = '%' + value.trim() + '%';
        List<vlocity_cmt__PriceListEntry__c> ples = [
            SELECT Id, vlocity_cmt__ProductId__c, vlocity_cmt__ProductId__r.Name, vlocity_cmt__ProductId__r.ProductCode,
                   vlocity_cmt__PriceBookEntryId__c, vlocity_cmt__PricingElementAmount__c
            FROM vlocity_cmt__PriceListEntry__c
            WHERE vlocity_cmt__PriceListId__c = :priceListId AND vlocity_cmt__IsActive__c = true AND vlocity_cmt__OfferId__c = null
              AND (vlocity_cmt__ProductId__r.ProductCode = :value.trim() OR vlocity_cmt__ProductId__r.Name = :value.trim() OR vlocity_cmt__ProductId__r.Name LIKE :likePattern)
            WITH USER_MODE ORDER BY vlocity_cmt__ProductId__r.Name LIMIT 50
        ];
        if (ples.isEmpty()) throw new ESMIntentCore.ToolException('Offer "' + value + '" is not in the quote\'s price list. Ask the user for the exact offer name or code.');
        Map<Id, List<vlocity_cmt__PriceListEntry__c>> byProduct = new Map<Id, List<vlocity_cmt__PriceListEntry__c>>();
        for (vlocity_cmt__PriceListEntry__c p : ples) {
            if (!byProduct.containsKey(p.vlocity_cmt__ProductId__c)) byProduct.put(p.vlocity_cmt__ProductId__c, new List<vlocity_cmt__PriceListEntry__c>());
            byProduct.get(p.vlocity_cmt__ProductId__c).add(p);
        }
        Id chosen;
        for (Id pid : byProduct.keySet()) {
            vlocity_cmt__PriceListEntry__c p = byProduct.get(pid)[0];
            if (p.vlocity_cmt__ProductId__r.ProductCode == value.trim() || p.vlocity_cmt__ProductId__r.Name == value.trim()) chosen = pid;
        }
        if (chosen == null) {
            if (byProduct.size() > 1) {
                List<String> opts = new List<String>();
                for (Id pid : byProduct.keySet()) opts.add(byProduct.get(pid)[0].vlocity_cmt__ProductId__r.Name + ' (' + byProduct.get(pid)[0].vlocity_cmt__ProductId__r.ProductCode + ')');
                throw new ESMIntentCore.ToolException('Several offers match "' + value + '": ' + String.join(opts, '; ') + '. Ask the user which one.');
            }
            chosen = new List<Id>(byProduct.keySet())[0];
        }
        OfferLine o = new OfferLine();
        o.listPrice = 0;
        for (vlocity_cmt__PriceListEntry__c p : byProduct.get(chosen)) {
            o.productId = p.vlocity_cmt__ProductId__c;
            o.productCode = p.vlocity_cmt__ProductId__r.ProductCode;
            o.name = p.vlocity_cmt__ProductId__r.Name;
            if (String.isNotBlank(p.vlocity_cmt__PriceBookEntryId__c) && o.pricebookEntryId == null) o.pricebookEntryId = p.vlocity_cmt__PriceBookEntryId__c;
        }
        Decimal[] cp = customerPrices(priceListId, new Set<Id>{ (Id) o.productId }, null).get(o.productId);
        if (cp != null) { o.recurring = cp[0]; o.oneTime = cp[1]; o.listPrice = cp[0] + cp[1]; }
        if (o.pricebookEntryId == null) {
            List<PricebookEntry> pbes = [SELECT Id FROM PricebookEntry WHERE Product2Id = :o.productId AND IsActive = true WITH USER_MODE ORDER BY Pricebook2.IsStandard DESC LIMIT 1];
            if (pbes.isEmpty()) throw new ESMIntentCore.ToolException('Offer "' + o.name + '" has no active PricebookEntry.');
            o.pricebookEntryId = pbes[0].Id;
        }
        return o;
    }

    /** "Business Internet Essential (offer) 30.00/month; Installation (included) 500.00 one-time; ..." */
    static String priceLines(List<Object> lines) {
        List<String> parts = new List<String>();
        for (Object o : lines) {
            Map<String, Object> l = (Map<String, Object>) o;
            Decimal rec = (Decimal) l.get('recurringMonthly'), ot = (Decimal) l.get('oneTime');
            String level = String.valueOf(l.get('level'));
            String tag = level.startsWith('offer') ? 'offer' : (level.startsWith('default') ? 'included' : (level.startsWith('optional') ? 'added' : 'separate offer'));
            if (level.endsWith('attribute price')) tag += ', attribute price';
            List<String> money = new List<String>();
            if (rec != null && rec != 0) money.add(rec.setScale(2) + '/month');
            if (ot != null && ot != 0) money.add(ot.setScale(2) + ' one-time');
            parts.add(l.get('item') + ' (' + tag + ') ' + (money.isEmpty() ? '0.00' : String.join(money, ' + ')));
        }
        return String.join(parts, '; ');
    }

    public static Boolean isDefaultChild(vlocity_cmt__ProductChildItem__c c) {
        // MinMaxDefaultQty is "min, max, default"
        String mmd = c.vlocity_cmt__MinMaxDefaultQty__c;
        if (String.isBlank(mmd)) return false;
        List<String> parts = mmd.split(',');
        return parts.size() >= 3 && parts[2].trim() != '0' && parts[2].trim() != '';
    }

    public static List<String> splitList(String csv) {
        List<String> out = new List<String>();
        if (String.isBlank(csv)) return out;
        for (String s : csv.split('[,;]')) if (String.isNotBlank(s)) out.add(s.trim());
        return out;
    }

    /** "CODE=value; CODE2=10; CODE3=true" -> [{productCode, attributeCode, value}] keeping numbers/booleans typed. */
    public static List<Map<String, Object>> parseAttributes(String text, String productCode) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        if (String.isBlank(text)) return out;
        for (String pair : text.split(';')) {
            if (!pair.contains('=')) continue;
            String code = pair.substringBefore('=').trim();
            String raw = pair.substringAfter('=').trim();
            Object value = raw;
            if (raw.equalsIgnoreCase('true') || raw.equalsIgnoreCase('false')) value = Boolean.valueOf(raw);
            else if (raw.isNumeric()) value = Integer.valueOf(raw);
            else {
                try { value = Decimal.valueOf(raw); } catch (Exception e) { value = raw; }
            }
            out.add(new Map<String, Object>{ 'productCode' => productCode, 'attributeCode' => code, 'value' => value });
        }
        return out;
    }
}