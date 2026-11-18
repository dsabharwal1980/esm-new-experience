/**
 * Coworker action (read only): the quote's discounts with their status and their impact on the quote.
 * Applied discounts: what they take off, read from the ESM pricing log of every line (times quantity and locations).
 * Discounts not applied yet (awaiting approval, approved but not applied) and a discount being drafted in the Discounts panel:
 * what they would take off, worked out from list prices as ESM does. Also the quote totals, manual price adjustments and promotions.
 * When a working cart is open: first what each discount takes off the cart's products (from the cart's ESM pricing, per location and
 * for the locations the cart goes to), then the quote itself.
 */
public with sharing class EsmCw_QuoteDiscounts {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Discount name or words, for example 10% or BT Net. Empty for every discount, or for the one selected in the Discounts panel.') public String discountName;
    }
    public class Output {
        @InvocableVariable(description='Quote totals, then each discount with its status and impact, one per line.') public String discounts;
    }

    @InvocableMethod(label='ESM Coworker: Quote Discounts' description='Lists the quote discounts with status and impact on the quote totals.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try { o.discounts = describe(i); } catch (Exception e) { o.discounts = 'Could not read the discounts: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    class Impact { Impact() {} Impact(Decimal r, Decimal o) { rec = r; ot = o; } Decimal rec = 0, ot = 0; Integer lines = 0; Decimal locations = 0; Set<String> roots = new Set<String>(); List<String> products = new List<String>(); Set<String> belowZero = new Set<String>(); }

    public static String describe(Input i) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
        String quoteId = r.Quote__c;
        EsmCoworkerStore.status(r.Id, 'Reading the discounts…');
        Map<String, Object> ctx = EsmCoworkerStore.context(r);
        Map<String, Object> sel = ctx.get('selection') == null ? new Map<String, Object>() : (Map<String, Object>) ctx.get('selection');
        Set<String> selIds = new Set<String>(EsmCoworkerStore.strs(sel.get('discountIds')));
        Map<String, Object> draft = sel.get('discountDraft') instanceof Map<String, Object> ? (Map<String, Object>) sel.get('discountDraft') : null;

        // lines: locations per root, totals, and what each discount, manual adjustment and promotion took off (pricing log)
        Map<String, Decimal> rootN = new Map<String, Decimal>();
        List<QuoteLineItem> ls = [SELECT Id, Product2Id, Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__RootItemId__c, vlocity_cmt__AssetReferenceId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__c,
                                         vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__PricingLogData__c
                                  FROM QuoteLineItem WHERE QuoteId = :quoteId LIMIT 10000];
        Map<Id, Integer> groupSize = new Map<Id, Integer>();
        for (AggregateResult a : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c])
            groupSize.put((Id) a.get('g'), (Integer) a.get('n'));
        Map<String, String> rootWhere = new Map<String, String>();
        for (QuoteLineItem l : ls) if (l.vlocity_cmt__ParentItemId__c == null) rootWhere.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__QuoteGroupId__c != null ? 'g' + l.vlocity_cmt__QuoteGroupId__c : 'm' + (l.vlocity_cmt__QuoteMemberId__c == null ? l.Id : l.vlocity_cmt__QuoteMemberId__c));
        for (QuoteLineItem l : ls) if (l.vlocity_cmt__ParentItemId__c == null)
            rootN.put(l.vlocity_cmt__AssetReferenceId__c, l.vlocity_cmt__QuoteGroupId__c == null ? 1 : (groupSize.containsKey(l.vlocity_cmt__QuoteGroupId__c) ? groupSize.get(l.vlocity_cmt__QuoteGroupId__c) : 0));
        // distinct locations covered by a set of products (all products when empty), as a quote group line covers its group once
        Map<String, Set<String>> placesByProduct = new Map<String, Set<String>>();
        Map<String, Decimal> placeSize = new Map<String, Decimal>();
        for (QuoteLineItem l : ls) {
            String root = l.vlocity_cmt__ParentItemId__c == null ? l.vlocity_cmt__AssetReferenceId__c : l.vlocity_cmt__RootItemId__c;
            String place = rootWhere.containsKey(root) ? rootWhere.get(root) : root;
            placeSize.put(place, rootN.containsKey(root) ? rootN.get(root) : 1);
            String pid = String.valueOf(l.Product2Id);
            if (!placesByProduct.containsKey(pid)) placesByProduct.put(pid, new Set<String>());
            placesByProduct.get(pid).add(place);
        }
        Decimal totRec = 0, totOt = 0; Integer rootLines = 0;
        Map<String, Impact> byDiscount = new Map<String, Impact>();
        // lines added through a working cart carry the id of the cart's copy of the discount, so its name is matched too
        Map<String, Impact> byName = new Map<String, Impact>();
        Impact manual = new Impact(), promo = new Impact();
        for (QuoteLineItem l : ls) {
            String root = l.vlocity_cmt__ParentItemId__c == null ? l.vlocity_cmt__AssetReferenceId__c : l.vlocity_cmt__RootItemId__c;
            Decimal n = rootN.containsKey(root) ? rootN.get(root) : 1;
            if (l.vlocity_cmt__ParentItemId__c == null) {
                rootLines++;
                totRec += (l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : EsmCartApi.perLocation(l.vlocity_cmt__EffectiveRecurringTotal__c, l)) * n;
                totOt += (l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : EsmCartApi.perLocation(l.vlocity_cmt__EffectiveOneTimeTotal__c, l)) * n;
            }
            if (String.isBlank(l.vlocity_cmt__PricingLogData__c) || !l.vlocity_cmt__PricingLogData__c.contains('ADJUSTMENT')) continue;
            Decimal q = (l.Quantity == null ? 1 : l.Quantity) / EsmCartApi.groupQty(l);   // a group line's quantity is its locations, counted by n
            try {
                Map<String, Object> log = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c)).get('LogData');
                if (log == null) continue;
                for (String key : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                    if (!(log.get(key) instanceof List<Object>)) continue;
                    for (Object eo : (List<Object>) log.get(key)) {
                        Map<String, Object> e = (Map<String, Object>) eo;
                        if (e.get('LogType') != 'ADJUSTMENT' || e.get('StartValue') == null || e.get('EndValue') == null) continue;
                        Decimal off = (Decimal.valueOf(String.valueOf(e.get('StartValue'))) - Decimal.valueOf(String.valueOf(e.get('EndValue')))) * q * n;
                        Impact t;
                        if (e.get('DiscountId') != null) {
                            String id = String.valueOf(e.get('DiscountId')).left(15); t = byDiscount.get(id); if (t == null) { t = new Impact(); byDiscount.put(id, t); }
                            if (e.get('DisplayText') != null) {
                                String nk = String.valueOf(e.get('DisplayText')).trim().toLowerCase();
                                Impact tn = byName.get(nk); if (tn == null) { tn = new Impact(); byName.put(nk, tn); }
                                if (key == 'REC_MNTH_STD_PRC') tn.rec += off; else tn.ot += off;
                                tn.lines++;
                                String placeN = rootWhere.containsKey(root) ? rootWhere.get(root) : root;
                                if (!tn.roots.contains(placeN)) { tn.roots.add(placeN); tn.locations += n; }
                            }
                        }
                        else if (e.get('PromotionId') != null || e.get('AdjustmentType') == 'Promotion') t = promo;
                        else t = manual;
                        if (key == 'REC_MNTH_STD_PRC') t.rec += off; else t.ot += off;
                        t.lines++;
                        String place = rootWhere.containsKey(root) ? rootWhere.get(root) : root;
                        if (!t.roots.contains(place)) { t.roots.add(place); t.locations += n; }
                    }
                }
            } catch (Exception ex) { /* a line without a readable log is skipped */ }
        }

        List<String> out = new List<String>{ 'Quote totals now: ' + EsmCoworkerStore.money(totRec) + ' a month and ' + EsmCoworkerStore.money(totOt) + ' one-time (' + rootLines + ' lines on the quote).' };
        Map<String, Object> dl = EsmCartApi.getDiscounts(quoteId);
        String want = String.isBlank(i.discountName) ? null : i.discountName.trim();
        Integer shown = 0; Decimal pendingRec = 0, pendingOt = 0;
        for (Object o : (List<Object>) dl.get('discounts')) {
            Map<String, Object> d = (Map<String, Object>) o;
            String id = String.valueOf(d.get('id')), name = String.valueOf(d.get('name'));
            if (want != null && !name.containsIgnoreCase(want)) continue;
            if (want == null && !selIds.isEmpty() && !selIds.contains(id)) continue;
            Boolean held = d.get('held') == true;
            String status = d.get('approvalStatus') == 'Rejected' ? 'rejected' : d.get('approvalStatus') == 'Pending' ? 'awaiting approval, not applied'
                : held ? 'approved, not applied to the quote yet' : 'applied';
            List<String> gives = new List<String>();
            for (Object p : (List<Object>) d.get('pricing')) gives.add(pricing((Map<String, Object>) p));
            String applies = d.get('appliesToAll') == true ? 'all lines' : String.join(EsmCoworkerStore.strs(d.get('productNames')), ', ');
            String line = name + ' · ' + String.join(gives, ' and ') + ' on ' + (String.isBlank(applies) ? 'the chosen products' : applies) + ' · ' + status;
            if (status == 'applied') {
                Impact t = byName.containsKey(name.trim().toLowerCase()) ? byName.get(name.trim().toLowerCase()) : byDiscount.get(id.left(15));
                line += t == null && rootLines == 0 ? ' · takes nothing off yet: there are no lines on the quote'
                    : t == null ? ' · takes nothing off the current lines (none of them are covered, or they were priced before it was added)'
                    : ' · takes off ' + EsmCoworkerStore.money(t.rec) + ' a month and ' + EsmCoworkerStore.money(t.ot) + ' one-time across ' + t.locations.setScale(0) + ' locations (' + t.lines + ' lines), from the ESM pricing';
            } else if (status != 'rejected') {
                Decimal rec = 0, ot = 0, locs = 0;
                for (Object p : (List<Object>) d.get('pricing')) {
                    Map<String, Object> pm = (Map<String, Object>) p;
                    Map<String, Object> pv = EsmCartApi.previewDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'productIds' => d.get('productIds'), 'charge' => pm.get('charge'), 'method' => pm.get('method'), 'value' => pm.get('value') });
                    if (pm.get('charge') == 'oneTime') ot += (Decimal) pv.get('total'); else rec += (Decimal) pv.get('total');
                    locs = covered(placesByProduct, placeSize, d.get('productIds'));
                }
                pendingRec += rec; pendingOt += ot;
                line += ' · changes no price now; once applied it would take off about ' + EsmCoworkerStore.money(rec) + ' a month and ' + EsmCoworkerStore.money(ot) + ' one-time across ' + locs.setScale(0) + ' locations (estimated from list prices)';
            }
            if (selIds.contains(id)) line = 'Selected in the Discounts panel: ' + line;
            out.add(line); shown++;
        }
        if (shown == 0 && want != null) out.add('No discount on this quote matches "' + want + '".');
        else if (shown == 0 && draft == null) out.add('There are no discounts on this quote.');
        if (pendingRec + pendingOt > 0 && shown > 1) out.add('If every discount not applied yet were applied: about ' + EsmCoworkerStore.money(totRec - pendingRec) + ' a month and ' + EsmCoworkerStore.money(totOt - pendingOt) + ' one-time.');

        // the discount being drafted in the panel, before it is saved
        if (draft != null && draft.get('value') != null && String.isNotBlank(String.valueOf(draft.get('value')))) {
            Map<String, Object> pv = EsmCartApi.previewDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'productIds' => draft.get('productIds'), 'charge' => draft.get('charge'), 'method' => draft.get('method'), 'value' => draft.get('value') });
            Decimal draftLocs = covered(placesByProduct, placeSize, draft.get('productIds'));
            String what = pricing(new Map<String, Object>{ 'charge' => draft.get('charge'), 'method' => draft.get('method'), 'value' => draft.get('value') });
            out.add('Being drafted in the Discounts panel (not saved): ' + (draft.get('name') == null ? '' : draft.get('name') + ' · ') + what
                + ' · would take off about ' + EsmCoworkerStore.money(pv.get('total')) + (draft.get('charge') == 'oneTime' ? ' one-time' : ' a month') + ' across ' + draftLocs.setScale(0) + ' locations, estimated from list prices'
                + (dl.get('approval') instanceof Map<String, Object> && ((Map<String, Object>) dl.get('approval')).get('active') == true ? '; a custom discount goes to approval first' : ''));
        }
        if (want == null && selIds.isEmpty()) {
            if (manual.rec + manual.ot != 0 || promo.rec + promo.ot != 0) out.add('Other price changes that are not quote discounts:');
            if (manual.rec + manual.ot != 0) out.add('Manual price adjustments take off ' + EsmCoworkerStore.money(manual.rec) + ' a month and ' + EsmCoworkerStore.money(manual.ot) + ' one-time across ' + manual.locations.setScale(0) + ' locations.');
            if (promo.rec + promo.ot != 0) out.add('Promotions take off ' + EsmCoworkerStore.money(promo.rec) + ' a month and ' + EsmCoworkerStore.money(promo.ot) + ' one-time across ' + promo.locations.setScale(0) + ' locations.');
        }
        EsmCoworkerStore.status(r.Id, null);
        String cart = cartImpact(ctx, want, (List<Object>) dl.get('discounts'));
        return cart == null ? String.join(out, '\n') : cart + '\nOn the Enterprise Quote itself (lines applied earlier, not the working cart):\n' + String.join(out, '\n');
    }

    /** What the discounts take off the products in the working cart open on screen, from the cart's ESM pricing. Null when no cart is open. */
    @TestVisible static String cartImpact(Map<String, Object> ctx, String want, List<Object> quoteDiscounts) {
        String cartId = ctx == null ? null : (String) ctx.get('cartId');
        if (String.isBlank(cartId)) return null;
        Integer locs = EsmCw_FindQuoteLines.cartLocations(ctx);
        Map<String, Impact> byName = new Map<String, Impact>();
        List<String> names = new List<String>();
        Impact manual = new Impact(), promo = new Impact();
        Decimal rec = 0, ot = 0; Integer roots = 0;
        for (QuoteLineItem l : [SELECT Product2.Name, Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__PricingLogData__c
                                FROM QuoteLineItem WHERE QuoteId = :cartId ORDER BY vlocity_cmt__LineNumber__c LIMIT 2000]) {
            if (l.vlocity_cmt__ParentItemId__c == null) {
                roots++;
                rec += l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c;
                ot += l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c;
            }
            if (String.isBlank(l.vlocity_cmt__PricingLogData__c) || !l.vlocity_cmt__PricingLogData__c.contains('ADJUSTMENT')) continue;
            Decimal q = l.Quantity == null ? 1 : l.Quantity;
            try {
                Map<String, Object> log = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__PricingLogData__c)).get('LogData');
                if (log == null) continue;
                for (String key : new List<String>{ 'REC_MNTH_STD_PRC', 'OT_STD_PRC' }) {
                    if (!(log.get(key) instanceof List<Object>)) continue;
                    for (Object eo : (List<Object>) log.get(key)) {
                        Map<String, Object> e = (Map<String, Object>) eo;
                        if (e.get('LogType') != 'ADJUSTMENT' || e.get('StartValue') == null || e.get('EndValue') == null) continue;
                        Decimal endV = Decimal.valueOf(String.valueOf(e.get('EndValue')));
                        Decimal off = (Decimal.valueOf(String.valueOf(e.get('StartValue'))) - endV) * q;
                        Impact t;
                        if (e.get('DiscountId') != null && e.get('DisplayText') != null) {
                            String nm = String.valueOf(e.get('DisplayText')).trim();
                            t = byName.get(nm.toLowerCase());
                            if (t == null) { t = new Impact(); byName.put(nm.toLowerCase(), t); names.add(nm); }
                        } else if (e.get('PromotionId') != null || e.get('AdjustmentType') == 'Promotion') t = promo;
                        else t = manual;
                        if (key == 'REC_MNTH_STD_PRC') t.rec += off; else t.ot += off;
                        t.lines++;
                        if (!t.products.contains(l.Product2.Name)) t.products.add(l.Product2.Name);
                        if (key == 'OT_STD_PRC' && endV < 0) t.belowZero.add(l.Product2.Name);
                    }
                }
            } catch (Exception ex) { /* a line without a readable log is skipped */ }
        }
        String forN = locs == null ? '' : ' for the ' + locs + ' locations';
        List<String> out = new List<String>{ 'In the working cart open on screen' + (locs == null ? '' : ' (goes to ' + locs + ' locations)') + ', not on the quote until the user applies it. '
            + (roots == 0 ? 'The cart has no products yet.' : 'Cart now, after discounts: ' + EsmCoworkerStore.money(rec) + ' a month and ' + EsmCoworkerStore.money(ot) + ' one-time per location'
            + (locs == null ? '' : ' (' + EsmCoworkerStore.money(rec * locs) + ' a month and ' + EsmCoworkerStore.money(ot * locs) + ' one-time' + forN + ')') + '.') };
        Decimal allRec = 0, allOt = 0;
        for (String nm : names) {
            if (want != null && !nm.containsIgnoreCase(want)) continue;
            Impact t = byName.get(nm.toLowerCase());
            allRec += t.rec; allOt += t.ot;
            out.add(nm + ' · applied in the cart · takes off ' + amounts(t, locs) + ' on ' + t.lines + ' lines: ' + String.join(t.products, ', ')
                + (t.belowZero.isEmpty() ? '' : ' · on ' + String.join(new List<String>(t.belowZero), ', ') + ' (no one-time charge of their own) it makes the one-time price negative'));
        }
        if (quoteDiscounts != null) for (Object o : quoteDiscounts) {
            Map<String, Object> d = (Map<String, Object>) o;
            String nm = String.valueOf(d.get('name'));
            if (byName.containsKey(nm.trim().toLowerCase()) || (want != null && !nm.containsIgnoreCase(want))) continue;
            out.add(nm + ' · ' + (d.get('approvalStatus') == 'Pending' ? 'awaiting approval, so not applied in the cart yet'
                : d.get('approvalStatus') == 'Rejected' ? 'rejected' : 'takes nothing off the products in this cart (none of them are covered)'));
        }
        if (names.size() > 1 && want == null) out.add('All quote discounts together take off ' + amounts(new Impact(allRec, allOt), locs) + ' in this cart.');
        if (want == null) {
            if (promo.rec + promo.ot != 0) out.add('Promotions (not quote discounts) take off ' + amounts(promo, locs) + ' on ' + String.join(promo.products, ', ') + '.');
            if (manual.rec + manual.ot != 0) out.add('Manual price adjustments (not quote discounts) take off ' + amounts(manual, locs) + ' on ' + String.join(manual.products, ', ') + '.');
        }
        return String.join(out, '\n');
    }

    static String amounts(Impact t, Integer locs) {
        String per = EsmCoworkerStore.money(t.rec) + ' a month and ' + EsmCoworkerStore.money(t.ot) + ' one-time per location';
        return locs == null ? per : per + ' (' + EsmCoworkerStore.money(t.rec * locs) + ' a month and ' + EsmCoworkerStore.money(t.ot * locs) + ' one-time for the ' + locs + ' locations)';
    }

    static Decimal covered(Map<String, Set<String>> placesByProduct, Map<String, Decimal> placeSize, Object productIds) {
        List<String> ids = EsmCoworkerStore.strs(productIds);
        Set<String> places = new Set<String>();
        for (String pid : placesByProduct.keySet()) if (ids.isEmpty() || ids.contains(pid) || ids.contains(pid.left(15))) places.addAll(placesByProduct.get(pid));
        Decimal n = 0;
        for (String p : places) n += placeSize.get(p);
        return n;
    }

    static String pricing(Map<String, Object> p) {
        Decimal v = p.get('value') == null ? 0 : Math.abs(Decimal.valueOf(String.valueOf(p.get('value'))));
        String amount = p.get('method') == 'amount' ? EsmCoworkerStore.money(v) : String.valueOf(v.stripTrailingZeros().toPlainString()) + '%';
        return amount + ' off ' + (p.get('charge') == 'oneTime' ? 'one-time charges' : 'monthly charges');
    }
}