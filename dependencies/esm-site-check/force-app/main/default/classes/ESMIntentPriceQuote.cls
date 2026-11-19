/**
 * Intent tool: price_multisite_quote
 * Blueprint intent: "Price & quote multi-site". One instruction per call:
 *   attribute  -> OOTB Update Attributes in Bulk (async)
 *   price      -> OOTB Update Prices in Bulk (async)
 *   discount   -> OOTB ESM Mass Discount V2 (CPQ_StartMassDiscountExpanded) on the whole quote: predefined (design-time)
 *                 discount template or custom percent / amount on recurring and/or one-time charges (ESM background job)
 *   promotion  -> OOTB Get Promotions of a Cart + Apply Promotion to Cart
 * Preview shows the affected lines and current recurring / one-time totals.
 */
public with sharing class ESMIntentPriceQuote {

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) shows affected lines and current totals; commit applies the change.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview; required for commit with the same inputs.')
        public String previewToken;
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Action' description='attribute, price, discount or promotion. Required.' required=true)
        public String action;
        @InvocableVariable(label='Product' description='Optional product code or name to limit which lines change (e.g. only the internet offer lines).')
        public String product;
        @InvocableVariable(label='Group Names' description='Optional comma-separated group names to limit the change to those sites.')
        public String groupNames;
        @InvocableVariable(label='Attribute Code' description='action=attribute: single attribute (code or name) set to value. For several attributes use attributes.')
        public String attributeCode;
        @InvocableVariable(label='Attributes' description='action=attribute: several attributes in one go, PRODUCT.ATTRIBUTE=value separated by semicolons (names or codes). Without PRODUCT it applies to the offer (root) lines, with PRODUCT to that child product on each site, e.g. "Download Speed=250 Mbps; Contract Term=2 Years; Installation.Contact E-Mail Address=it@acme.com".')
        public String attributes;
        @InvocableVariable(label='Line Attributes' description='action=attribute: different values per line in one go, LINEID:ATTRIBUTE=value,ATTRIBUTE2=value; LINEID2:ATTRIBUTE=value (line ids from the preview or quote summary).')
        public String lineAttributes;
        @InvocableVariable(label='Value' description='action=attribute: new attribute value. action=price: new price. action=discount: discount amount (percent or currency).')
        public String value;
        @InvocableVariable(label='Charge' description='price: recurring (default) or onetime. discount: recurring (default), onetime or both.')
        public String charge;
        @InvocableVariable(label='Discount Type' description='action=discount: percent (default) or amount.')
        public String discountType;
        @InvocableVariable(label='Promotion' description='action=promotion: promotion name or code.')
        public String promotion;
        @InvocableVariable(label='Discount Template' description='action=discount: name or code of a predefined (design-time) discount, e.g. "10% OFF". Leave empty for a custom discount (value + discountType + charge).')
        public String discountTemplate;
        @InvocableVariable(label='Discount Name' description='action=discount: optional name for a custom discount (default e.g. "10% off recurring").')
        public String discountName;
        @InvocableVariable(label='One-Time Value' description='action=price: new one-time charge, set together with the recurring value in the same update.')
        public String oneTimeValue;
        @InvocableVariable(label='Sites' description='Optional comma-separated site (quote member) names to limit the change to those sites.')
        public String sites;
        @InvocableVariable(label='Line Overrides' description='action=price: different prices per line in one go, as LINEID:recurring=4500,onetime=1500; LINEID2:recurring=5500. Line ids come from the preview (sampleLines) or get_multisite_quote_summary.')
        public String lineOverrides;
    }

    @InvocableMethod(label='price_multisite_quote' description='Change pricing on an enterprise quote: bulk attribute change (e.g. contract term), new price, quote-level discount (predefined discount or custom percent / amount on all lines) or apply a promotion, optionally limited to a product or site groups. Preview shows affected lines and current totals; commit applies (bulk changes run in the background).')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('price_multisite_quote', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String mode = String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase();
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            String action = r.action == null ? '' : r.action.toLowerCase();
            Boolean onetime = r.charge != null && r.charge.toLowerCase().startsWith('one');
            List<QuoteLineItem> lines = targetLines(q.Id, r.product, r.groupNames, action == 'attribute' || (action == 'price' && String.isNotBlank(r.product)));
            List<String> siteNames = ESMIntentConfigureOffer.splitList(r.sites);
            if (!siteNames.isEmpty()) {
                Set<String> wanted = new Set<String>();
                for (String n : siteNames) wanted.add(n.toLowerCase());
                List<QuoteLineItem> kept = new List<QuoteLineItem>();
                for (QuoteLineItem l : lines) if (l.vlocity_cmt__QuoteMemberId__r != null && wanted.contains(l.vlocity_cmt__QuoteMemberId__r.Name.toLowerCase())) kept.add(l);
                lines = kept;
            }
            Map<String, Map<String, Decimal>> overrides = parseOverrides(r.lineOverrides);
            Map<String, Map<String, String>> lineAttrs = parseLineAttributes(r.lineAttributes);
            Set<String> pickedLines = new Set<String>(overrides.keySet());
            pickedLines.addAll(lineAttrs.keySet());
            if (!pickedLines.isEmpty()) {
                List<QuoteLineItem> kept = new List<QuoteLineItem>();
                for (QuoteLineItem l : [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c,
                                               vlocity_cmt__RecurringCharge__c, vlocity_cmt__OneTimeCharge__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteGroupId__r.Name
                                        FROM QuoteLineItem WHERE QuoteId = :q.Id AND Id IN :pickedLines WITH USER_MODE]) kept.add(l);
                if (kept.size() < pickedLines.size()) throw new ESMIntentCore.ToolException('Some line ids are not on this quote. Use the line ids from the preview or the quote summary.');
                lines = kept;
            }
            Map<String, Object> totals = totals(q.Id);
            Map<String, Object> details = new Map<String, Object>{ 'action' => action, 'affectedLines' => lines.size(), 'currentTotals' => totals };
            List<Object> sample = new List<Object>();
            for (Integer i = 0; i < Math.min(10, lines.size()); i++) {
                QuoteLineItem l = lines[i];
                sample.add(new Map<String, Object>{ 'id' => l.Id, 'product' => l.Product2.Name, 'site' => l.vlocity_cmt__QuoteMemberId__r.Name,
                    'recurring' => l.vlocity_cmt__RecurringCharge__c, 'oneTime' => l.vlocity_cmt__OneTimeCharge__c, 'level' => l.vlocity_cmt__ParentItemId__c == null ? 'root' : 'child' });
            }
            details.put('sampleLines', sample);
            String payload = action + '|' + r.product + '|' + r.groupNames + '|' + r.attributeCode + '|' + r.attributes + '|' + r.lineAttributes + '|' + r.value + '|' + r.charge + '|' + r.discountType + '|' + r.promotion + '|' + r.oneTimeValue + '|' + r.sites + '|' + r.lineOverrides + '|' + lines.size();

            if (action == 'promotion' && String.isBlank(r.promotion)) {
                // no name given: list what ESM offers for this quote (read only)
                List<Object> promos = listPromotions(q.Id);
                details.put('availablePromotions', promos);
                List<String> names = new List<String>();
                for (Object o : promos) names.add(String.valueOf(((Map<String, Object>) o).get('name')));
                ESMIntentResult lr = ESMIntentResult.ok('read', q.Id, promos.isEmpty()
                    ? 'No promotions are available for this quote in ESM. Predefined discounts can be applied with action=discount and discountTemplate (available: ' + discountTemplateNames() + ').'
                    : promos.size() + ' promotion(s) available for this quote: ' + String.join(names, ', ') + '. To apply one, preview it with action=promotion and its name. Note: a promotion can also change attribute values on the lines.', details);
                lr.nextStep = promos.isEmpty() ? 'Offer a discount instead (action=discount).' : 'Ask which promotion to apply, then preview it with action=promotion and promotion=<name>.';
                return lr;
            }
            if (action == 'promotion') {
                Map<String, Object> promo = findPromotion(q.Id, r.promotion);
                details.put('promotion', promo);
                if (mode == 'preview') {
                    return preview(q, payload, 'Ready to apply promotion "' + promo.get('name') + '" to the quote. Current recurring total ' + totals.get('recurringTotal') + ', one-time total ' + totals.get('oneTimeTotal') + '. Note: a promotion can also set attribute values on the lines it applies to (e.g. contract term); removing the promotion reverts them.', details);
                }
                ESMIntentCore.verifyToken(r.previewToken, 'price_multisite_quote', q.Id, payload);
                ESMIntentCore.assertNoRunningJob(q.Id);
                ESMIntentResult deferred = ESMIntentCore.deferToBackground('price_multisite_quote', q.Id, r, 'Applying ' + action + ' change to quote ' + q.Name);
                if (deferred != null) return deferred;
                Map<String, Object> outp = ESMIntentCore.invokeAction('CpqCartAddPromotionInvocable', new Map<String, Object>{ 'cartId' => q.Id, 'promotionId' => promo.get('id'), 'price' => true, 'validate' => true });
                String err = ESMIntentCore.actionError(outp);
                if (err != null) throw new ESMIntentCore.ToolException('Apply promotion failed: ' + err);
                details.put('newTotals', totals(q.Id));
                return done(q, 'Applied promotion "' + promo.get('name') + '".', details, null);
            }

            if (lines.isEmpty()) throw new ESMIntentCore.ToolException('No matching quote lines. Add products first (configure_offer_for_sites) or check the product / group filter.');

            if (action == 'attribute' || action == 'price') {
                // ESM bulk updates on a GROUP-level offer line replace the line and drop its group link and group quantity
                // (seen 17 Oct: totals fell from 40 sites to 1). Refuse until ESM supports it (design doc L21).
                List<String> groupLines = new List<String>();
                for (QuoteLineItem l : lines) {
                    if (l.vlocity_cmt__QuoteMemberId__c == null && l.vlocity_cmt__QuoteGroupId__c != null && groupLines.size() < 5) {
                        groupLines.add(l.Product2.Name + ' on group ' + l.vlocity_cmt__QuoteGroupId__r.Name);
                    }
                }
                if (!groupLines.isEmpty() && action == 'attribute' && lineAttrs.isEmpty()) {
                    // guided replace: ESM cannot change a group line in place, so remove it and add the offer again with the same settings plus the change
                    return groupReplace(q, r, lines, mode, payload, details);
                }
                if (!groupLines.isEmpty()) {
                    throw new ESMIntentCore.ToolException('Bulk ' + action + ' changes cannot be applied to group-level offer lines (' + String.join(groupLines, '; ')
                        + '): ESM replaces the line and loses its group link and site count. Set attributes when adding the offer instead (configure_offer_for_sites with attributes, e.g. "Contract Term=2 Years"), or change them in the ESM screens.');
                }
                if (action == 'attribute' && String.isBlank(r.attributeCode) && String.isBlank(r.attributes) && lineAttrs.isEmpty()) throw new ESMIntentCore.ToolException('Give attributes (PRODUCT.ATTRIBUTE=value; ...), lineAttributes, or attributeCode + value for action=attribute.');
                if (action == 'attribute' && String.isNotBlank(r.attributeCode) && String.isBlank(r.value)) throw new ESMIntentCore.ToolException('value is required with attributeCode.');
                if (action == 'price' && String.isBlank(r.value) && overrides.isEmpty() && String.isBlank(r.oneTimeValue)) throw new ESMIntentCore.ToolException('value is required.');
                // attribute specs: [productKey or null, attributeKey, value]
                List<List<String>> specs = new List<List<String>>();
                if (action == 'attribute') {
                    if (String.isNotBlank(r.attributeCode)) specs.add(new List<String>{ String.isBlank(r.product) ? null : r.product.trim(), r.attributeCode.trim(), r.value.trim() });
                    for (String pair : (String.isBlank(r.attributes) ? new List<String>() : r.attributes.split(';'))) {
                        if (!pair.contains('=')) continue;
                        String key = pair.substringBefore('=').trim();
                        specs.add(new List<String>{ key.contains('.') ? key.substringBefore('.').trim() : null, key.contains('.') ? key.substringAfter('.').trim() : key, pair.substringAfter('=').trim() });
                    }
                    if (!specs.isEmpty() && String.isBlank(r.product)) {
                        // child-product specs need the child lines too
                        Boolean needChildren = false;
                        for (List<String> sp : specs) if (sp[0] != null) needChildren = true;
                        if (needChildren) {
                            Set<Id> roots = new Set<Id>();
                            for (QuoteLineItem l : lines) if (l.vlocity_cmt__ParentItemId__c == null) roots.add(l.Id);
                            List<QuoteLineItem> all = targetLines(q.Id, null, r.groupNames, true);
                            Map<String, Id> refs = rootIds(q.Id);
                            List<QuoteLineItem> widened = new List<QuoteLineItem>();
                            for (QuoteLineItem l : all) {
                                Id rid = l.vlocity_cmt__ParentItemId__c == null ? l.Id : refs.get(l.vlocity_cmt__RootItemId__c);
                                if (roots.contains(rid)) widened.add(l);
                            }
                            lines = widened;
                        }
                    }
                }
                Set<String> productIds = new Set<String>();
                for (QuoteLineItem l : lines) productIds.add(String.valueOf(l.Product2Id));
                Map<String, List<ESMIntentConfigureOffer.AttrInfo>> catalogue = action == 'attribute' ? ESMIntentConfigureOffer.attributeCatalogue(productIds) : new Map<String, List<ESMIntentConfigureOffer.AttrInfo>>();
                Set<Integer> usedSpecs = new Set<Integer>();
                Map<String, Id> rootByRef = rootIds(q.Id);
                List<Object> updates = new List<Object>();
                for (QuoteLineItem l : lines) {
                    // a root line is its own root (rootQuoteLineItemId = quoteLineItemId); a child line points to its root line
                    Id rootId = l.vlocity_cmt__ParentItemId__c == null ? l.Id : rootByRef.get(l.vlocity_cmt__RootItemId__c);
                    if (rootId == null) throw new ESMIntentCore.ToolException('Could not find the root line for ' + l.Product2.Name + ' (' + l.Id + ').');
                    Map<String, Object> u = new Map<String, Object>{ 'rootQuoteLineItemId' => rootId, 'quoteLineItemId' => l.Id };
                    if (action == 'attribute') {
                        List<Object> attrList = new List<Object>();
                        List<ESMIntentConfigureOffer.AttrInfo> cat = catalogue.containsKey(String.valueOf(l.Product2Id)) ? catalogue.get(String.valueOf(l.Product2Id)) : new List<ESMIntentConfigureOffer.AttrInfo>();
                        Map<String, String> perLine = lineAttrs.get(String.valueOf(l.Id));
                        List<List<String>> lineSpecs = new List<List<String>>();
                        if (perLine != null) {
                            for (String k : perLine.keySet()) lineSpecs.add(new List<String>{ null, k, perLine.get(k), 'line' });
                        } else {
                            for (Integer si = 0; si < specs.size(); si++) {
                                List<String> sp = specs[si];
                                Boolean productMatch = sp[0] == null ? l.vlocity_cmt__ParentItemId__c == null
                                    : (l.Product2.Name.equalsIgnoreCase(sp[0]) || l.Product2.ProductCode == sp[0]);
                                if (productMatch) lineSpecs.add(new List<String>{ sp[0], sp[1], sp[2], String.valueOf(si) });
                            }
                        }
                        for (List<String> sp : lineSpecs) {
                            Boolean found = false;
                            for (ESMIntentConfigureOffer.AttrInfo ai : cat) {
                                if (ai.code.equalsIgnoreCase(sp[1]) || ai.label.equalsIgnoreCase(sp[1])) {
                                    attrList.add(new Map<String, Object>{ 'attributeCode' => ai.code, 'value' => ESMIntentConfigureOffer.typed(ai, sp[2], l.Product2.Name) });
                                    found = true;
                                }
                            }
                            // never send an attribute code that is not in the catalogue for this product: ESM ignores unknown codes silently
                            if (!found && sp[3] == 'line') {
                                List<String> valid = new List<String>();
                                for (ESMIntentConfigureOffer.AttrInfo ai : cat) valid.add(ai.label + ' (' + ai.code + ')');
                                throw new ESMIntentCore.ToolException('Attribute "' + sp[1] + '" is not on ' + l.Product2.Name + ' (line ' + l.Id + ').'
                                    + (valid.isEmpty() ? ' This product has no configurable attributes.' : ' Valid attributes: ' + String.join(valid, '; ') + '.'));
                            }
                            if (found && sp[3] != 'line') usedSpecs.add(Integer.valueOf(sp[3]));
                        }
                        if (attrList.isEmpty()) continue;
                        u.put('attributes', attrList);
                    } else {
                        Map<String, Object> pd = new Map<String, Object>();
                        Map<String, Decimal> ov = overrides.get(String.valueOf(l.Id));
                        if (ov != null) {
                            if (ov.containsKey('recurring')) pd.put('vlocity_cmt__RecurringCharge__c', ov.get('recurring'));
                            if (ov.containsKey('onetime')) pd.put('vlocity_cmt__OneTimeCharge__c', ov.get('onetime'));
                        } else {
                            if (String.isNotBlank(r.value)) pd.put(onetime ? 'vlocity_cmt__OneTimeCharge__c' : 'vlocity_cmt__RecurringCharge__c', toDecimal(r.value));
                            if (String.isNotBlank(r.oneTimeValue)) pd.put('vlocity_cmt__OneTimeCharge__c', toDecimal(r.oneTimeValue));
                        }
                        if (pd.isEmpty()) continue;
                        u.put('pricingData', pd);
                    }
                    updates.add(u);
                }
                if (action == 'attribute') {
                    for (Integer si = 0; si < specs.size(); si++) {
                        if (usedSpecs.contains(si)) continue;
                        // list the valid attribute names for the products in scope, so the user can correct it
                        Set<String> valid = new Set<String>();
                        for (QuoteLineItem l : lines) {
                            Boolean productMatch = specs[si][0] == null ? l.vlocity_cmt__ParentItemId__c == null : (l.Product2.Name.equalsIgnoreCase(specs[si][0]) || l.Product2.ProductCode == specs[si][0]);
                            if (!productMatch || !catalogue.containsKey(String.valueOf(l.Product2Id))) continue;
                            for (ESMIntentConfigureOffer.AttrInfo ai : catalogue.get(String.valueOf(l.Product2Id))) valid.add(l.Product2.Name + '.' + ai.label);
                        }
                        throw new ESMIntentCore.ToolException('Attribute "' + specs[si][1] + '"' + (specs[si][0] == null ? ' is not an attribute of the offer lines' : ' is not an attribute of ' + specs[si][0]) + ' on the chosen sites, so nothing was sent (ESM would ignore it silently).'
                            + (valid.isEmpty() ? ' No configurable attributes were found for those lines.' : ' Valid: ' + String.join(new List<String>(valid), '; ').left(700) + '.'));
                    }
                    if (updates.isEmpty()) throw new ESMIntentCore.ToolException('No lines matched the attribute changes.');
                    List<Object> firstUpdates = new List<Object>();
                    for (Integer ui = 0; ui < Math.min(50, updates.size()); ui++) firstUpdates.add(updates[ui]);
                    details.put('attributeUpdates', firstUpdates);
                }
                String msg = action == 'attribute'
                    ? 'Ready to update attributes on ' + updates.size() + ' line(s) (runs in the background, then re-prices and validates).'
                    : (overrides.isEmpty()
                        ? 'Ready to override prices on ' + updates.size() + ' line(s): ' + (String.isNotBlank(r.value) ? (onetime ? 'one-time' : 'recurring') + ' = ' + r.value : '') + (String.isNotBlank(r.oneTimeValue) ? ' one-time = ' + r.oneTimeValue : '') + ' (runs in the background).'
                        : 'Ready to override prices on ' + updates.size() + ' line(s) with the per-line values given (runs in the background).');
                if (action == 'price') details.put('newPrices', updates);
                if (mode == 'preview') return preview(q, payload, msg + ' Current recurring total ' + totals.get('recurringTotal') + '.', details);
                ESMIntentCore.verifyToken(r.previewToken, 'price_multisite_quote', q.Id, payload);
                ESMIntentCore.assertNoRunningJob(q.Id);
                ESMIntentResult deferred = ESMIntentCore.deferToBackground('price_multisite_quote', q.Id, r, 'Applying ' + action + ' change to quote ' + q.Name);
                if (deferred != null) return deferred;
                Map<String, Object> outp = action == 'attribute'
                    ? ESMIntentCore.invokeAction('B2BCmexBulkAttributeUpdateInvocable', new Map<String, Object>{ 'quoteId' => q.Id, 'updates' => JSON.serialize(updates), 'validate' => true, 'price' => true, 'validateCartAfterUpdate' => true, 'checkAsyncJobStatus' => true })
                    : ESMIntentCore.invokeAction('B2BCmexBulkPriceUpdateInvocable', new Map<String, Object>{ 'quoteId' => q.Id, 'updates' => JSON.serialize(updates), 'checkAsyncJobStatus' => true });
                String err = ESMIntentCore.actionError(outp);
                if (err != null || outp.get('success') == false) throw new ESMIntentCore.ToolException('Bulk update failed: ' + (err != null ? err : String.valueOf(outp.get('message'))));
                details.put('asyncStatus', outp.get('status'));
                Set<Id> affectedRoots = new Set<Id>();
                for (Object o : updates) affectedRoots.add((Id) ((Map<String, Object>) o).get('rootQuoteLineItemId'));
                try {
                    details.put('validationJobId', ESMQuoteValidation.start(q.Id, new List<Id>(affectedRoots), null, String.valueOf(outp.get('asyncJobId'))));
                } catch (Exception ve) {
                    details.put('validationNote', 'Validation could not be queued: ' + ve.getMessage());
                }
                return done(q, 'Bulk ' + action + ' update started for ' + lines.size() + ' lines.', details, String.valueOf(outp.get('asyncJobId')));
            }

            if (action == 'discount') {
                // Quote-level discount via OOTB ESM Mass Discount V2 (CPQ_StartMassDiscountExpanded) - the same call the ESM cart
                // makes. ESM applies it to every line (sites and groups) and re-prices in batches, in its own background job.
                if (String.isNotBlank(r.product) || String.isNotBlank(r.groupNames) || String.isNotBlank(r.sites)) {
                    throw new ESMIntentCore.ToolException('Discounts apply to the whole quote (all lines). Remove the product / group / site filter.');
                }
                Map<String, Object> ipInput = new Map<String, Object>{ 'cartId' => q.Id, 'cartType' => 'Quote' };
                String msg;
                if (String.isNotBlank(r.discountTemplate)) {
                    Map<String, Object> tpl = findDiscountTemplate(r.discountTemplate);
                    details.put('discountTemplate', tpl);
                    ipInput.put('createCustomDiscount', 'no');
                    ipInput.put('discountTemplateIds', new List<Object>{ tpl.get('id') });
                    msg = 'Ready to apply the discount "' + tpl.get('name') + '" (' + tpl.get('type') + ' discount) to the whole quote.'
                        + (tpl.get('appliesToAllItems') == true ? '' : ' It only discounts the products it was designed for; lines with other products keep their price.');
                } else {
                    if (String.isBlank(r.value)) throw new ESMIntentCore.ToolException('Give value (e.g. 10 for 10%) for a custom discount, or discountTemplate for a predefined one. Available: ' + discountTemplateNames() + '.');
                    Decimal amount = toDecimal(r.value).abs();
                    if (amount == 0) throw new ESMIntentCore.ToolException('value must be more than 0.');
                    Boolean percent = r.discountType == null || r.discountType.toLowerCase().startsWith('p');
                    if (percent && amount > 100) throw new ESMIntentCore.ToolException('A percent discount cannot be more than 100.');
                    String c = r.charge == null ? 'recurring' : r.charge.toLowerCase();
                    List<String> charges = c.startsWith('both') || c.startsWith('all') ? new List<String>{ 'Recurring', 'One-time' }
                        : (c.startsWith('one') ? new List<String>{ 'One-time' } : new List<String>{ 'Recurring' });
                    String name = String.isNotBlank(r.discountName) ? r.discountName.trim().left(80)
                        : (amount.stripTrailingZeros().toPlainString() + (percent ? '%' : ' ' + currencyCode(q.Id)) + ' off ' + String.join(charges, ' + ').toLowerCase());
                    ipInput.put('createCustomDiscount', 'yes');
                    ipInput.put('onlyRoot', '.');
                    ipInput.put('xliparentfieldname', '');
                    ipInput.put('items', customDiscountItems(name, amount, percent, charges, currencySymbol(q.Id)));
                    details.put('customDiscount', new Map<String, Object>{ 'name' => name, 'amount' => amount, 'method' => percent ? 'percent' : 'amount', 'charges' => charges });
                    msg = 'Ready to apply a custom discount "' + name + '" to all lines of the quote.';
                    if (!percent) {
                        // Seen 17 Oct: ESM takes an amount off EACH charge line (every product on every site, incl. lines with no charge,
                        // which become negative). Show the real effect before the user confirms (design doc L25).
                        Integer chargeLines = 0, zeroLines = 0;
                        Decimal reduction = 0;
                        List<QuoteLineItem> all = [SELECT Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__RecurringCharge__c, vlocity_cmt__OneTimeCharge__c
                                                   FROM QuoteLineItem WHERE QuoteId = :q.Id WITH USER_MODE LIMIT 50000];
                        Map<String, Decimal> rootQty = new Map<String, Decimal>(); // a group-level offer line counts once per site in the group
                        for (QuoteLineItem l : all) if (l.vlocity_cmt__ParentItemId__c == null) rootQty.put(l.vlocity_cmt__AssetReferenceId__c, l.Quantity == null ? 1 : l.Quantity);
                        for (QuoteLineItem l : all) {
                            Decimal qty = rootQty.containsKey(l.vlocity_cmt__RootItemId__c) ? rootQty.get(l.vlocity_cmt__RootItemId__c)
                                : (l.vlocity_cmt__ParentItemId__c == null && l.Quantity != null ? l.Quantity : 1);
                            for (String ch : charges) {
                                Decimal current = ch == 'Recurring' ? l.vlocity_cmt__RecurringCharge__c : l.vlocity_cmt__OneTimeCharge__c;
                                chargeLines++;
                                if (current == null || current <= 0) zeroLines++;
                                reduction += amount * qty;
                            }
                        }
                        details.put('amountWarning', new Map<String, Object>{ 'linesAffected' => chargeLines, 'linesWithoutCharge' => zeroLines, 'estimatedReduction' => reduction });
                        msg += ' WARNING: ESM takes the amount off EACH line (every product on every site), not off the quote total: about '
                            + reduction.setScale(2) + ' in total' + (zeroLines > 0 ? ', and ' + zeroLines + ' line(s) that have no charge today would become negative' : '')
                            + '. A percent discount avoids this.';
                    }
                }
                msg += ' ESM applies it in its own background job and re-prices the quote. Current recurring total ' + totals.get('recurringTotal') + ', one-time total ' + totals.get('oneTimeTotal') + '.';
                if (mode == 'preview') return preview(q, payload + '|' + r.discountTemplate + '|' + r.discountName, msg, details);
                ESMIntentCore.verifyToken(r.previewToken, 'price_multisite_quote', q.Id, payload + '|' + r.discountTemplate + '|' + r.discountName);
                ESMIntentCore.assertNoRunningJob(q.Id);
                ESMIntentResult deferred = ESMIntentCore.deferToBackground('price_multisite_quote', q.Id, r, 'Applying a discount to quote ' + q.Name);
                if (deferred != null) return deferred;
                Map<String, Object> outp = ESMIntentCore.runIp('CPQ_StartMassDiscountExpanded', ipInput);
                String code = String.valueOf(outp.get('code'));
                if (code != '202') {
                    throw new ESMIntentCore.ToolException('ESM did not start the discount: ' + outp.get('statusMessage') + (code == '409' ? ' Wait for it to finish, then check the totals.' : ''));
                }
                String processId = String.valueOf(outp.get('asyncProcessId'));
                details.put('esmJobId', processId);
                try {
                    details.put('validationJobId', ESMQuoteValidation.start(q.Id, null, null, processId));
                } catch (Exception ve) {
                    details.put('validationNote', 'Validation could not be queued: ' + ve.getMessage());
                }
                return done(q, 'Discount started: ESM is applying it to all lines (ESM job ' + processId + '). The quote is re-validated when it finishes.', details, processId);
            }
            throw new ESMIntentCore.ToolException('Unknown action "' + r.action + '". Use attribute, price, discount or promotion.');
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, r.quoteId, e);
        }
    }

    static ESMIntentResult preview(Quote q, String payload, String msg, Map<String, Object> details) {
        ESMIntentResult res = ESMIntentResult.ok('preview', q.Id, msg, details);
        res.previewToken = ESMIntentCore.previewToken('price_multisite_quote', q.Id, payload);
        res.nextStep = 'Confirm with the user, then commit with this previewToken.';
        return res;
    }

    static ESMIntentResult done(Quote q, String msg, Map<String, Object> details, String jobId) {
        ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, msg, details);
        res.jobId = jobId;
        res.nextStep = jobId != null ? 'Use track_quote_jobs until it completes, then get_multisite_quote_summary for new totals.' : 'Use get_multisite_quote_summary to review the new totals.';
        return res;
    }

    public static List<QuoteLineItem> targetLines(Id quoteId, String product, String groupNames, Boolean allLevels) {
        List<String> groups = ESMIntentConfigureOffer.splitList(groupNames);
        String likePattern = String.isBlank(product) ? null : '%' + product.trim() + '%';
        List<QuoteLineItem> out = new List<QuoteLineItem>();
        for (QuoteLineItem l : [
            SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c,
                   vlocity_cmt__RecurringCharge__c, vlocity_cmt__OneTimeCharge__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteGroupId__r.Name
            FROM QuoteLineItem WHERE QuoteId = :quoteId WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 50000
        ]) {
            if (!allLevels && String.isBlank(product) && l.vlocity_cmt__ParentItemId__c != null) continue;
            if (likePattern != null && !(l.Product2.ProductCode == product.trim() || (l.Product2.Name != null && l.Product2.Name.toLowerCase().contains(product.trim().toLowerCase())))) continue;
            if (!groups.isEmpty() && (l.vlocity_cmt__QuoteGroupId__r == null || !groups.contains(l.vlocity_cmt__QuoteGroupId__r.Name))) continue;
            out.add(l);
        }
        return out;
    }

    /** "LINEID:recurring=4500,onetime=1500; LINEID2:recurring=5500" -> {lineId -> {recurring, onetime}} */
    public static Map<String, Map<String, Decimal>> parseOverrides(String text) {
        Map<String, Map<String, Decimal>> out = new Map<String, Map<String, Decimal>>();
        if (String.isBlank(text)) return out;
        for (String part : text.split(';')) {
            if (!part.contains(':')) continue;
            String lineText = part.substringBefore(':').trim();
            Map<String, Decimal> v = new Map<String, Decimal>();
            for (String kv : part.substringAfter(':').split(',')) {
                if (!kv.contains('=')) continue;
                String k = kv.substringBefore('=').trim().toLowerCase().replace('-', '').replace(' ', '');
                if (k.startsWith('rec')) v.put('recurring', toDecimal(kv.substringAfter('=')));
                else if (k.startsWith('one') || k.startsWith('nrc')) v.put('onetime', toDecimal(kv.substringAfter('=')));
            }
            if (v.isEmpty()) throw new ESMIntentCore.ToolException('Line override "' + part.trim() + '" needs recurring=<price> and/or onetime=<price>.');
            out.put(String.valueOf(Id.valueOf(lineText)), v);
        }
        return out;
    }

    /** "LINEID:ATTR=value,ATTR2=value; LINEID2:ATTR=value" -> {lineId -> {attr -> value}} */
    public static Map<String, Map<String, String>> parseLineAttributes(String text) {
        Map<String, Map<String, String>> out = new Map<String, Map<String, String>>();
        if (String.isBlank(text)) return out;
        for (String part : text.split(';')) {
            if (!part.contains(':')) continue;
            Map<String, String> v = new Map<String, String>();
            for (String kv : part.substringAfter(':').split(',')) if (kv.contains('=')) v.put(kv.substringBefore('=').trim(), kv.substringAfter('=').trim());
            if (v.isEmpty()) throw new ESMIntentCore.ToolException('Line attributes "' + part.trim() + '" need ATTRIBUTE=value.');
            out.put(String.valueOf(Id.valueOf(part.substringBefore(':').trim())), v);
        }
        return out;
    }

    static Decimal toDecimal(String raw) {
        try { return Decimal.valueOf(raw.trim().replace(',', '')); } catch (Exception e) { throw new ESMIntentCore.ToolException('"' + raw + '" is not a valid price.'); }
    }

    static Map<String, Id> rootIds(Id quoteId) {
        Map<String, Id> m = new Map<String, Id>();
        for (QuoteLineItem l : [SELECT Id, vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 50000]) {
            if (l.vlocity_cmt__AssetReferenceId__c != null) m.put(l.vlocity_cmt__AssetReferenceId__c, l.Id);
        }
        return m;
    }

    public static Map<String, Object> totals(Id quoteId) {
        Quote q = [SELECT vlocity_cmt__RecurringTotal__c, vlocity_cmt__OneTimeTotal__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, GrandTotal
                   FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        return new Map<String, Object>{
            'recurringTotal' => q.vlocity_cmt__EffectiveRecurringTotal__c != null ? q.vlocity_cmt__EffectiveRecurringTotal__c : q.vlocity_cmt__RecurringTotal__c,
            'oneTimeTotal' => q.vlocity_cmt__EffectiveOneTimeTotal__c != null ? q.vlocity_cmt__EffectiveOneTimeTotal__c : q.vlocity_cmt__OneTimeTotal__c,
            'grandTotal' => q.GrandTotal
        };
    }

    /** Custom discount in the shape the ESM cart sends to Mass Discount V2 (captured from the cart, 17 Oct). */
    public static Map<String, Object> customDiscountItems(String name, Decimal amount, Boolean percent, List<String> charges, String symbol) {
        List<Object> discounts = new List<Object>();
        for (String c : charges) {
            discounts.add(new Map<String, Object>{ 'value' => -amount, 'chargeType' => c,
                'selectedAdjustmentMethod' => new Map<String, Object>{ 'value' => percent ? '%' : symbol } });
        }
        Map<String, Object> rec = new Map<String, Object>{
            'Discount Name' => new Map<String, Object>{ 'value' => name },
            'Allocation' => new Map<String, Object>{ 'selectedDiscountType' => new Map<String, Object>{ 'value' => 'Order', 'name' => 'Order' } },
            'Discount' => new Map<String, Object>{ 'discounts' => discounts },
            'All items in cart' => new Map<String, Object>{ 'value' => true },
            'Duration unit' => new Map<String, Object>{ 'value' => 'Month' }
        };
        return new Map<String, Object>{ 'records' => new List<Object>{ rec } };
    }

    static String currencyCode(Id quoteId) {
        return UserInfo.getDefaultCurrency();
    }

    /** The ESM cart labels the amount method with the currency symbol. */
    static String currencySymbol(Id quoteId) {
        Map<String, String> symbols = new Map<String, String>{ 'EUR' => '€', 'USD' => '$', 'GBP' => '£', 'JPY' => '¥', 'INR' => '₹', 'AUD' => '$', 'CAD' => '$', 'CHF' => 'CHF' };
        String code = currencyCode(quoteId);
        return symbols.containsKey(code) ? symbols.get(code) : code;
    }

    /** Predefined (design-time) discounts: active Promotion records of record type Discount (read directly; works in any session). */
    static List<vlocity_cmt__Promotion__c> discountTemplates() {
        return [SELECT Id, Name, vlocity_cmt__Code__c, vlocity_cmt__DiscountType__c, vlocity_cmt__AppliesToAllItems__c
                FROM vlocity_cmt__Promotion__c WHERE RecordType.DeveloperName = 'Discount' AND vlocity_cmt__IsActive__c = true WITH USER_MODE ORDER BY Name LIMIT 200];
    }

    static String discountTemplateNames() {
        List<String> names = new List<String>();
        for (vlocity_cmt__Promotion__c p : discountTemplates()) names.add(p.Name);
        return names.isEmpty() ? 'none' : String.join(names, ', ');
    }

    public static Map<String, Object> findDiscountTemplate(String nameOrCode) {
        String wanted = nameOrCode.trim().toLowerCase();
        vlocity_cmt__Promotion__c match;
        for (vlocity_cmt__Promotion__c p : discountTemplates()) {
            Boolean exact = p.Name.toLowerCase() == wanted || (p.vlocity_cmt__Code__c != null && p.vlocity_cmt__Code__c.toLowerCase() == wanted) || String.valueOf(p.Id).left(15) == nameOrCode.trim().left(15);
            if (exact) { match = p; break; }
            if (match == null && p.Name.toLowerCase().contains(wanted)) match = p;
        }
        if (match == null) throw new ESMIntentCore.ToolException('Discount "' + nameOrCode + '" not found. Available: ' + discountTemplateNames() + '.');
        return new Map<String, Object>{ 'id' => match.Id, 'name' => match.Name, 'type' => match.vlocity_cmt__DiscountType__c, 'appliesToAllItems' => match.vlocity_cmt__AppliesToAllItems__c };
    }

    /** Promotions ESM offers for this quote (name, code, description). */
    @TestVisible
    static List<Object> listPromotions(Id quoteId) {
        Map<String, Object> outp = ESMIntentCore.invokeAction('CpqCartGetPromotionInvocable', new Map<String, Object>{ 'cartId' => quoteId, 'pagesize' => 50 });
        String err = ESMIntentCore.actionError(outp);
        if (err != null) throw new ESMIntentCore.ToolException('Could not read promotions: ' + err);
        Object recs = outp.get('records');
        List<Object> raw = recs instanceof List<Object> ? (List<Object>) recs : (List<Object>) JSON.deserializeUntyped(recs == null ? '[]' : JSON.serialize(recs));
        List<Object> out = new List<Object>();
        for (Object o : raw) {
            Map<String, Object> m = promoRecord(o);
            out.add(new Map<String, Object>{ 'name' => m.get('Name'), 'code' => m.get('vlocity_cmt__Code__c'), 'description' => m.get('vlocity_cmt__Description__c'), 'category' => m.get('category') });
        }
        return out;
    }

    /** ESM returns each promotion as a JSON string (or a map): normalise to a map. */
    @TestVisible
    static Map<String, Object> promoRecord(Object o) {
        if (o instanceof String) return (Map<String, Object>) JSON.deserializeUntyped((String) o);
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(o));
    }

    static Map<String, Object> findPromotion(Id quoteId, String name) {
        if (String.isBlank(name)) throw new ESMIntentCore.ToolException('promotion is required for action=promotion.');
        Map<String, Object> outp = ESMIntentCore.invokeAction('CpqCartGetPromotionInvocable', new Map<String, Object>{ 'cartId' => quoteId, 'pagesize' => 50 });
        Object recs = outp.get('records');
        List<Object> promos = recs instanceof List<Object> ? (List<Object>) recs : (List<Object>) JSON.deserializeUntyped(recs == null ? '[]' : JSON.serialize(recs));
        List<String> available = new List<String>();
        for (Object o : promos) {
            Map<String, Object> m = promoRecord(o);
            String n = String.valueOf(m.get('Name'));
            String code = String.valueOf(m.get('vlocity_cmt__Code__c'));
            available.add(n);
            if (n != null && (n.equalsIgnoreCase(name.trim()) || n.toLowerCase().contains(name.trim().toLowerCase()) || (code != null && code.equalsIgnoreCase(name.trim())))) {
                return new Map<String, Object>{ 'id' => m.get('Id'), 'name' => n };
            }
        }
        throw new ESMIntentCore.ToolException('Promotion "' + name + '" is not available for this quote. Available: ' + (available.isEmpty() ? 'none' : String.join(available, ', ')) + '.');
    }

    // ---------------------------------------------------------------- group lines: replace instead of bulk update (L21)
    /**
     * ESM bulk updates on a group-level offer line replace the line and drop its group link. Instead, on confirmation:
     * remove the group's offer line (ESM Delete Item) and add the same offer to the same group again (ESM Add Products)
     * with the current settings plus the requested change. ESM re-prices the new line; the group's sites are validated again.
     */
    @TestVisible
    static ESMIntentResult groupReplace(Quote q, Request r, List<QuoteLineItem> lines, String mode, String payload, Map<String, Object> details) {
        // ESM links lines to their offer (root) line by a reference id, not a record id: the root carries the same reference itself
        Set<String> rootRefs = new Set<String>();
        for (QuoteLineItem l : lines) {
            if (l.vlocity_cmt__QuoteMemberId__c != null || l.vlocity_cmt__QuoteGroupId__c == null) {
                throw new ESMIntentCore.ToolException('This change mixes site lines and group lines. Limit it to the group (groupNames) or to the sites (sites).');
            }
            if (String.isNotBlank(l.vlocity_cmt__RootItemId__c)) rootRefs.add(l.vlocity_cmt__RootItemId__c);
        }
        List<QuoteLineItem> roots = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, PricebookEntryId, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name,
                                            vlocity_cmt__AttributeSelectedValues__c, Quantity, vlocity_cmt__RootItemId__c
                                     FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null
                                       AND (vlocity_cmt__RootItemId__c IN :rootRefs OR Id IN :lines) AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE];
        Set<Id> rootIds = new Set<Id>();
        Map<String, Id> rootByRef = new Map<String, Id>();
        for (QuoteLineItem root : roots) { rootIds.add(root.Id); if (root.vlocity_cmt__RootItemId__c != null) rootByRef.put(root.vlocity_cmt__RootItemId__c, root.Id); }
        if (roots.isEmpty()) throw new ESMIntentCore.ToolException('The group offer line was not found on the quote.');
        Map<Id, List<QuoteLineItem>> childrenByRoot = new Map<Id, List<QuoteLineItem>>();
        Set<String> productIds = new Set<String>();
        for (QuoteLineItem root : roots) { productIds.add(root.Product2Id); childrenByRoot.put(root.Id, new List<QuoteLineItem>()); }
        Set<String> refs = rootByRef.keySet();
        for (QuoteLineItem c : [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, vlocity_cmt__RootItemId__c, vlocity_cmt__AttributeSelectedValues__c
                                FROM QuoteLineItem WHERE vlocity_cmt__RootItemId__c IN :refs AND vlocity_cmt__ParentItemId__c != null AND QuoteId = :q.Id WITH USER_MODE]) {
            Id rid = rootByRef.get(c.vlocity_cmt__RootItemId__c);
            if (rid != null && childrenByRoot.containsKey(rid)) childrenByRoot.get(rid).add(c);
            productIds.add(c.Product2Id);
        }
        Map<String, List<ESMIntentConfigureOffer.AttrInfo>> cat = ESMIntentConfigureOffer.attributeCatalogue(productIds);
        Set<Id> groupIds = new Set<Id>();
        for (QuoteLineItem root : roots) groupIds.add(root.vlocity_cmt__QuoteGroupId__c);
        Map<Id, Integer> groupSize = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds WITH USER_MODE GROUP BY vlocity_cmt__QuoteGroupId__c]) {
            groupSize.put((Id) ar.get('g'), (Integer) ar.get('n'));
        }
        String change = String.isNotBlank(r.attributes) ? r.attributes
            : ((String.isBlank(r.product) ? '' : r.product.trim() + '.') + r.attributeCode + '=' + r.value);
        List<Object> plans = new List<Object>();
        List<String> summary = new List<String>();
        List<Object> products = new List<Object>();
        for (QuoteLineItem root : roots) {
            List<String> pairs = new List<String>();
            pairs.addAll(existingPairs(null, root, cat));
            List<ESMIntentConfigureOffer.ProductRef> scope = new List<ESMIntentConfigureOffer.ProductRef>{
                new ESMIntentConfigureOffer.ProductRef(String.valueOf(root.Product2Id), root.Product2.ProductCode, root.Product2.Name, 'offer') };
            Set<String> seen = new Set<String>();
            for (QuoteLineItem c : childrenByRoot.get(root.Id)) {
                if (!seen.add(c.Product2Id)) continue;
                scope.add(new ESMIntentConfigureOffer.ProductRef(String.valueOf(c.Product2Id), c.Product2.ProductCode, c.Product2.Name, 'default child'));
                pairs.addAll(existingPairs(c.Product2.ProductCode, c, cat));
            }
            pairs.add(change); // the requested change comes last, so it wins
            ESMIntentConfigureOffer.AttributePlan plan = ESMIntentConfigureOffer.planAttributes(String.join(pairs, ';'), scope);
            Integer size = groupSize.containsKey(root.vlocity_cmt__QuoteGroupId__c) ? groupSize.get(root.vlocity_cmt__QuoteGroupId__c) : 0;
            plans.add(new Map<String, Object>{ 'group' => root.vlocity_cmt__QuoteGroupId__r.Name, 'offer' => root.Product2.Name, 'sites' => size, 'lineToRemove' => root.Id, 'settings' => plan.rows });
            summary.add(root.Product2.Name + ' on group ' + root.vlocity_cmt__QuoteGroupId__r.Name + ' (' + size + ' sites)');
            products.add(new Map<String, Object>{ 'root' => root.Id, 'pricebookEntryId' => root.PricebookEntryId, 'productCode' => root.Product2.ProductCode,
                'groupIds' => new List<Object>{ new Map<String, Object>{ 'Id' => root.vlocity_cmt__QuoteGroupId__c, 'GroupSize' => size } }, 'attributes' => plan.entries });
        }
        details.put('groupReplace', plans);
        details.put('change', change);
        if (mode == 'preview') {
            return preview(q, payload, 'ESM cannot change group lines in place, so this is done as a replace: ' + String.join(summary, '; ')
                + ' will be removed and added again to the same group with the same settings plus ' + change + '. ESM re-prices the new line and the group\'s sites are validated again. '
                + 'Quote-level discounts that were applied earlier may need to be applied again afterwards. Nothing changes until you confirm.', details);
        }
        ESMIntentCore.verifyToken(r.previewToken, 'price_multisite_quote', q.Id, payload);
        ESMIntentCore.assertNoRunningJob(q.Id);
        ESMIntentResult deferred = ESMIntentCore.deferToBackground('price_multisite_quote', q.Id, r, 'Changing ' + change + ' on ' + String.join(summary, '; '));
        if (deferred != null) return deferred;
        String lastJob;
        for (Object o : products) {
            Map<String, Object> p = (Map<String, Object>) o;
            Map<String, Object> del = ESMIntentCore.invokeAction('CpqCartDeleteItemInvocable', new Map<String, Object>{ 'cartId' => String.valueOf(q.Id), 'itemId' => String.valueOf(p.get('root')) });
            String derr = ESMIntentCore.actionError(del);
            if (derr != null) throw new ESMIntentCore.ToolException('Removing the group line failed: ' + derr);
            p.remove('root');
            Map<String, Object> add = ESMIntentCore.invokeAction('B2BCmexAddProductsToECInvocable', new Map<String, Object>{
                'cartId' => q.Id, 'cartType' => 'Quote', 'products' => JSON.serialize(new List<Object>{ p }), 'skipInvalidProducts' => false });
            String aerr = ESMIntentCore.actionError(add);
            if (aerr != null || add.get('success') == false) throw new ESMIntentCore.ToolException('Adding the offer again failed: ' + (aerr != null ? aerr : String.valueOf(add.get('message'))));
            lastJob = String.valueOf(add.get('batchJobId'));
        }
        List<Id> siteIds = new List<Id>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds WITH USER_MODE LIMIT 10000]) siteIds.add(m.Id);
        try { details.put('validationJobId', ESMQuoteValidation.start(q.Id, null, siteIds, lastJob)); } catch (Exception ve) { details.put('validationNote', ve.getMessage()); }
        return done(q, 'Replaced ' + String.join(summary, '; ') + ' with ' + change + '. ESM is adding the new line in the background; the group\'s sites are validated again when it finishes.', details, lastJob);
    }

    /** Current attribute values of a line as "CODE=value" (or "PRODUCTCODE.CODE=value"), only for visible catalogue attributes with valid values. */
    static List<String> existingPairs(String productCode, QuoteLineItem l, Map<String, List<ESMIntentConfigureOffer.AttrInfo>> cat) {
        List<String> out = new List<String>();
        if (String.isBlank(l.vlocity_cmt__AttributeSelectedValues__c)) return out;
        Map<String, Object> vals;
        try { vals = (Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c); } catch (Exception e) { return out; }
        for (ESMIntentConfigureOffer.AttrInfo i : cat.containsKey(l.Product2Id) ? cat.get(l.Product2Id) : new List<ESMIntentConfigureOffer.AttrInfo>()) {
            Object v = vals.get(i.code);
            if (v == null || String.isBlank(String.valueOf(v)) || String.valueOf(v) == 'null') continue;
            String sv = String.valueOf(v);
            if (!i.allowed.isEmpty() && !i.allowed.contains(sv)) continue;
            if (sv.contains(';') || sv.contains('=')) continue;
            out.add((productCode == null ? '' : productCode + '.') + i.code + '=' + sv);
        }
        return out;
    }

}