/**
 * Intent tool (read-only): get_configurable_attributes
 * "What can I set on this offer, and what is it set to today?"
 *
 * For an offer (root product) it lists the configurable attributes of the offer and of its child products
 * (included and optional), from the catalogue: code, label, type, allowed values, default, required.
 * If the offer is already on the quote, it also shows the current values across the quote's lines
 * (e.g. "Contract Term: 2 Years on 1 line (40 sites)") and flags required attributes that are still empty.
 * Read-only: no ESM action, no procedure, works in any session.
 */
public with sharing class ESMIntentAttributes {

    public static final Integer MAX_ALLOWED_SHOWN = 15;

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Offer' description='Offer name or code. Optional when the quote has exactly one offer.')
        public String offer;
        @InvocableVariable(label='Product' description='Optional: only this product inside the offer (e.g. Installation).')
        public String product;
        @InvocableVariable(label='Line Id' description='Optional: show current values of this offer line only (a site or group line from the summary).')
        public String lineId;
    }

    @InvocableMethod(label='get_configurable_attributes' description='Read-only: configurable attributes of an offer and its included / optional products, with allowed values, defaults, required flags and the current values on the quote.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            // offer: given, or the single offer already on the quote
            Id rootProductId;
            String rootName;
            List<QuoteLineItem> roots = [SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, Quantity, vlocity_cmt__AssetReferenceId__c,
                                                vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteGroupId__r.Name
                                         FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 50000];
            if (String.isNotBlank(r.offer)) {
                for (QuoteLineItem l : roots) {
                    if (l.Product2.ProductCode == r.offer.trim() || l.Product2.Name.equalsIgnoreCase(r.offer.trim())) { rootProductId = l.Product2Id; rootName = l.Product2.Name; }
                }
                if (rootProductId == null) {
                    if (q.vlocity_cmt__PriceListId__c == null) throw new ESMIntentCore.ToolException('The quote has no price list.');
                    ESMIntentConfigureOffer.OfferLine o = ESMIntentConfigureOffer.resolveOffer(q.vlocity_cmt__PriceListId__c, r.offer);
                    rootProductId = o.productId;
                    rootName = o.name;
                }
            } else {
                Map<Id, String> offers = new Map<Id, String>();
                for (QuoteLineItem l : roots) offers.put(l.Product2Id, l.Product2.Name);
                if (offers.isEmpty()) throw new ESMIntentCore.ToolException('The quote has no offers yet. Give the offer name to see its attributes.');
                if (offers.size() > 1) throw new ESMIntentCore.ToolException('The quote has several offers: ' + String.join(offers.values(), ', ') + '. Say which one.');
                rootProductId = new List<Id>(offers.keySet())[0];
                rootName = offers.get(rootProductId);
            }

            // products inside the offer
            Map<Id, Map<String, Object>> products = new Map<Id, Map<String, Object>>();
            products.put(rootProductId, new Map<String, Object>{ 'product' => rootName, 'level' => 'offer' });
            for (vlocity_cmt__ProductChildItem__c c : [SELECT vlocity_cmt__ChildProductId__c, vlocity_cmt__ChildProductId__r.Name, vlocity_cmt__MinMaxDefaultQty__c
                                                       FROM vlocity_cmt__ProductChildItem__c WHERE vlocity_cmt__ParentProductId__c = :rootProductId
                                                       AND vlocity_cmt__ChildProductId__c != null AND vlocity_cmt__IsRootProductChildItem__c = false WITH USER_MODE LIMIT 200]) {
                products.put(c.vlocity_cmt__ChildProductId__c, new Map<String, Object>{ 'product' => c.vlocity_cmt__ChildProductId__r.Name,
                    'level' => ESMIntentConfigureOffer.isDefaultChild(c) ? 'included' : 'optional' });
            }
            if (String.isNotBlank(r.product)) {
                Map<Id, Map<String, Object>> kept = new Map<Id, Map<String, Object>>();
                for (Id pid : products.keySet()) if (String.valueOf(products.get(pid).get('product')).toLowerCase().contains(r.product.trim().toLowerCase())) kept.put(pid, products.get(pid));
                if (kept.isEmpty()) throw new ESMIntentCore.ToolException('"' + r.product + '" is not part of ' + rootName + '.');
                products = kept;
            }
            Set<String> productIds = new Set<String>();
            for (Id pid : products.keySet()) productIds.add(pid);
            Map<String, List<ESMIntentConfigureOffer.AttrInfo>> catalogue = ESMIntentConfigureOffer.attributeCatalogue(productIds);

            // current values on the quote: per product, attribute -> value -> number of sites
            Map<String, Decimal> sitesByRoot = new Map<String, Decimal>();
            Set<String> rootRefs = new Set<String>();
            Integer offerLines = 0;
            for (QuoteLineItem l : roots) {
                if (l.Product2Id != rootProductId) continue;
                if (String.isNotBlank(r.lineId) && String.valueOf(l.Id).left(15) != r.lineId.trim().left(15)) continue;
                offerLines++;
                rootRefs.add(l.vlocity_cmt__AssetReferenceId__c);
                sitesByRoot.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__QuoteMemberId__r == null && l.vlocity_cmt__QuoteGroupId__r != null && l.Quantity != null ? l.Quantity : 1);
            }
            if (String.isNotBlank(r.lineId) && offerLines == 0) throw new ESMIntentCore.ToolException('Line ' + r.lineId + ' is not a ' + rootName + ' offer line on this quote.');
            Map<String, Map<String, Map<String, Decimal>>> current = new Map<String, Map<String, Map<String, Decimal>>>();
            Map<String, Decimal> sitesWithProduct = new Map<String, Decimal>();
            if (!rootRefs.isEmpty()) {
                for (QuoteLineItem l : [SELECT Product2Id, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__AttributeSelectedValues__c
                                        FROM QuoteLineItem WHERE QuoteId = :q.Id AND Product2Id IN :productIds
                                        AND (vlocity_cmt__RootItemId__c IN :rootRefs OR vlocity_cmt__AssetReferenceId__c IN :rootRefs) WITH USER_MODE LIMIT 50000]) {
                    String rootRef = l.vlocity_cmt__RootItemId__c != null ? l.vlocity_cmt__RootItemId__c : l.vlocity_cmt__AssetReferenceId__c;
                    Decimal sites = sitesByRoot.containsKey(rootRef) ? sitesByRoot.get(rootRef) : 1;
                    String pid = String.valueOf(l.Product2Id);
                    sitesWithProduct.put(pid, (sitesWithProduct.containsKey(pid) ? sitesWithProduct.get(pid) : 0) + sites);
                    if (String.isBlank(l.vlocity_cmt__AttributeSelectedValues__c)) continue;
                    Map<String, Object> vals;
                    try { vals = (Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c); } catch (Exception e) { continue; }
                    if (!current.containsKey(pid)) current.put(pid, new Map<String, Map<String, Decimal>>());
                    for (String code : vals.keySet()) {
                        String v = vals.get(code) == null ? '' : String.valueOf(vals.get(code));
                        if (!current.get(pid).containsKey(code)) current.get(pid).put(code, new Map<String, Decimal>());
                        Map<String, Decimal> dist = current.get(pid).get(code);
                        dist.put(v, (dist.containsKey(v) ? dist.get(v) : 0) + sites);
                    }
                }
            }

            // assemble
            List<Object> productOut = new List<Object>();
            List<String> text = new List<String>();
            Integer missingRequired = 0, attrCount = 0;
            for (Id pid : products.keySet()) {
                Map<String, Object> p = products.get(pid);
                List<ESMIntentConfigureOffer.AttrInfo> attrs = catalogue.containsKey(String.valueOf(pid)) ? catalogue.get(String.valueOf(pid)) : new List<ESMIntentConfigureOffer.AttrInfo>();
                Decimal onSites = sitesWithProduct.get(String.valueOf(pid));
                List<Object> attrOut = new List<Object>();
                List<String> attrText = new List<String>();
                for (ESMIntentConfigureOffer.AttrInfo a : attrs) {
                    attrCount++;
                    Map<String, Decimal> dist = current.containsKey(String.valueOf(pid)) ? current.get(String.valueOf(pid)).get(a.code) : null;
                    List<String> currentText = new List<String>();
                    Boolean empty = true;
                    if (dist != null) {
                        for (String v : dist.keySet()) {
                            if (String.isNotBlank(v)) empty = false;
                            currentText.add((String.isBlank(v) ? '(empty)' : v) + ' on ' + dist.get(v).stripTrailingZeros().toPlainString() + ' site(s)');
                        }
                    }
                    Boolean missing = a.required && onSites != null && empty && String.isBlank(a.defaultValue);
                    if (missing) missingRequired++;
                    List<String> allowed = new List<String>();
                    for (Integer i = 0; i < Math.min(MAX_ALLOWED_SHOWN, a.allowed.size()); i++) allowed.add(a.allowed[i]);
                    attrOut.add(new Map<String, Object>{ 'code' => a.code, 'label' => a.label, 'type' => a.dataType, 'required' => a.required,
                        'default' => a.defaultValue, 'allowedValues' => allowed, 'moreAllowedValues' => Math.max(0, a.allowed.size() - MAX_ALLOWED_SHOWN),
                        'current' => currentText, 'missingRequired' => missing });
                    attrText.add(a.label + ' [' + a.code + (a.required ? ', required' : '') + ']'
                        + (allowed.isEmpty() ? '' : ' allowed: ' + String.join(allowed, ' | ') + (a.allowed.size() > MAX_ALLOWED_SHOWN ? ' | ...' : ''))
                        + (String.isBlank(a.defaultValue) ? '' : '; default ' + a.defaultValue)
                        + (currentText.isEmpty() ? '' : '; now ' + String.join(currentText, ', '))
                        + (missing ? ' - MISSING' : ''));
                }
                productOut.add(new Map<String, Object>{ 'product' => p.get('product'), 'productId' => pid, 'level' => p.get('level'),
                    'onQuote' => onSites == null ? 'no' : onSites.stripTrailingZeros().toPlainString() + ' site(s)', 'attributes' => attrOut });
                text.add(p.get('product') + ' (' + p.get('level') + (onSites == null ? (offerLines > 0 && p.get('level') == 'optional' ? ', not added' : '') : ', on ' + onSites.stripTrailingZeros().toPlainString() + ' site(s)') + '): '
                    + (attrText.isEmpty() ? 'no configurable attributes' : String.join(attrText, '; ')));
            }
            String msg = rootName + ': ' + attrCount + ' configurable attribute(s) across ' + products.size() + ' product(s)'
                + (offerLines > 0 ? ', on ' + offerLines + ' offer line(s) of this quote' : ' (not on the quote yet - catalogue values only)')
                + (missingRequired > 0 ? '. ' + missingRequired + ' required attribute(s) are still empty.' : '.');
            ESMIntentResult res = ESMIntentResult.ok('read', q.Id, msg, new Map<String, Object>{ 'offer' => rootName, 'products' => productOut, 'missingRequired' => missingRequired, 'text' => String.join(text, '\n').left(30000) });
            res.nextStep = 'Set values with configure_offer_for_sites (when adding) or price_multisite_quote action=attribute (on existing lines), using the codes or labels shown. Unknown codes are rejected.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('read', r.quoteId, e);
        }
    }
}