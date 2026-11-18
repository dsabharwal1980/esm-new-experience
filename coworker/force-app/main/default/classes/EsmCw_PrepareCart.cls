/**
 * Coworker action: prepares a priced working cart with one offer for the eligible locations found or selected, as a proposal.
 * Nothing is added to the Enterprise Quote: the user applies the proposal from the screen. Prices come from ESM pricing.
 * When the user has a working cart open on screen (Add products), the offer is added to that cart instead of a new one: the user sees it
 * there and applies the whole cart with the screen's Apply; Discard on the card removes the offer from the cart.
 */
public with sharing class EsmCw_PrepareCart {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='Exact offer name, as returned by Find Products.') public String productName;
        @InvocableVariable(description='Settings the user asked for, as "Setting = value; Setting = value", for example "Resilience = Dual". Leave empty for the defaults.') public String settings;
        @InvocableVariable(description='The promotion the user asked for, in their words or as returned by Find Promotions. Leave empty for none.') public String promotion;
    }
    public class Output {
        @InvocableVariable(description='What was prepared: offer, settings, locations included and left out with reasons, ESM prices. Or what is missing.') public String result;
        @InvocableVariable(description='True when a proposal card was prepared.') public Boolean prepared;
    }

    @InvocableMethod(label='ESM Coworker: Prepare Working Cart' description='Prepares a priced working cart with an offer for the eligible locations, as a proposal the user applies.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) outs.add(prepare(i));
        return outs;
    }

    static Output prepare(Input i) {
        Output o = new Output();
        o.prepared = false;
        ESM_Coworker_Request__c r;
        try {
            r = EsmCoworkerStore.load(i.requestId);
            String quoteId = r.Quote__c;
            Map<String, Object> ctx = EsmCoworkerStore.context(r);
            Map<String, List<String>> sc = EsmCoworkerStore.scope(ctx);
            if (sc.get('memberIds').isEmpty() && sc.get('groupIds').isEmpty()) { o.result = 'No locations yet: find them first, or select them in the screen.'; return o; }
            String openCart = openCart(quoteId, ctx);
            if (openCart != null && ctx.get('cartMode') == 'edit') { o.result = 'Not prepared: the working cart open on screen is editing a quote line. Save or leave the edit, then ask again from Add products.'; return o; }

            // the offer
            List<Map<String, Object>> found = EsmCw_FindProducts.search(quoteId, i.productName, 5);
            Map<String, Object> p = null;
            for (Map<String, Object> x : found) if (String.valueOf(x.get('name')).equalsIgnoreCase(i.productName.trim())) p = x;
            if (p == null && found.size() == 1) p = found[0];
            if (p == null) { o.result = '"' + i.productName + '" is not an offer on this quote\'s price list' + (found.isEmpty() ? '.' : '; closest: ' + names(found) + '.'); return o; }
            Id productId = (Id) String.valueOf(p.get('id'));
            String productName = String.valueOf(p.get('name'));

            // settings, checked against the allowed values before anything is built
            Map<String, Object> st = EsmCwSettings.resolve(productId, i.settings);
            List<String> problems = (List<String>) st.get('problems');
            if (!problems.isEmpty()) { o.result = 'Not prepared. ' + String.join(problems, '; ') + '.'; return o; }
            Map<String, String> chosen = (Map<String, String>) st.get('chosen'), labels = (Map<String, String>) st.get('labels');

            // the promotion, checked against the promotions for this offer before anything is built
            Map<String, Object> promo = null;
            if (String.isNotBlank(i.promotion)) {
                Map<String, Object> m = EsmCwPromotions.match(i.promotion, productName);
                promo = (Map<String, Object>) m.get('promotion');
                if (promo == null) {
                    List<Map<String, Object>> hits = (List<Map<String, Object>>) m.get('matches'), avail = (List<Map<String, Object>>) m.get('available');
                    o.result = 'Not prepared. ' + (hits.size() > 1 ? 'Several promotions match "' + i.promotion + '": ' + EsmCwPromotions.names(hits) + '; ask which one.'
                        : '"' + i.promotion + '" is not a promotion for ' + productName + '. Promotions for it: ' + EsmCwPromotions.names(avail) + '.');
                    return o;
                }
            }
            String promoId = promo == null ? '' : String.valueOf(promo.get('id'));

            // reuse an open proposal for the same offer and locations in this request
            for (Object x : EsmCoworkerStore.proposals(r)) {
                Map<String, Object> ex = (Map<String, Object>) x;
                Map<String, Object> pl = (Map<String, Object>) ex.get('payload');
                if (ex.get('kind') == 'cart' && ex.get('state') == 'Open' && (openCart == null || String.valueOf(pl.get('cartId')) == openCart) && String.valueOf(pl.get('productId')) == String.valueOf(productId) && String.valueOf(pl.get('settings')) == JSON.serialize(chosen) && String.valueOf(pl.get('promotionId') == null ? '' : pl.get('promotionId')) == promoId) { o.result = 'Already prepared: ' + ex.get('title') + '.'; o.prepared = true; return o; }
            }

            // eligible locations (ESM eligibility rules)
            EsmCoworkerStore.status(r.Id, 'Checking eligibility…');
            Map<String, Object> elig = eligible(quoteId, sc, String.valueOf(p.get('code')));
            List<String> memberIds = (List<String>) elig.get('memberIds');
            List<String> groupIds = sc.get('groupIds');
            Integer left = (Integer) elig.get('ineligible');
            if (memberIds.isEmpty() && groupIds.isEmpty()) { o.result = 'None of the locations can take ' + productName + ': ' + elig.get('reasons') + '.'; return o; }
            Map<String, List<String>> wg = wholeGroups(quoteId, memberIds, groupIds);
            memberIds = wg.get('memberIds'); groupIds = wg.get('groupIds');
            // the open cart goes to all its locations: the card shows them all, and says which cannot take the offer
            if (openCart != null && left > 0) { memberIds = sc.get('memberIds'); groupIds = sc.get('groupIds'); }

            // working cart, offer, settings, ESM pricing
            if (openCart == null) EsmCoworkerStore.status(r.Id, 'Building a working cart…');
            String cartId = openCart != null ? openCart : EsmCwEsm.createWorkingCart(quoteId);
            EsmCoworkerStore.status(r.Id, 'Adding ' + productName + '…');
            EsmCwEsm.addProduct(cartId, String.valueOf(p.get('pricebookEntryId')), chosen.isEmpty());
            QuoteLineItem root = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null ORDER BY CreatedDate DESC LIMIT 1];
            List<String> codes = new List<String>(chosen.keySet());
            for (Integer k = 0; k < codes.size(); k++) {
                EsmCoworkerStore.status(r.Id, 'Setting ' + labels.get(codes[k]) + '…');
                EsmCwEsm.setAttribute(cartId, root.Id, codes[k], chosen.get(codes[k]), k == codes.size() - 1);
            }
            if (promo != null) {
                EsmCoworkerStore.status(r.Id, 'Applying ' + promo.get('name') + '…');
                EsmCwEsm.applyPromotion(cartId, promoId);
            }
            EsmCoworkerStore.status(r.Id, 'Reading ESM prices…');
            QuoteLineItem priced = [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringCalculatedPrice__c, vlocity_cmt__OneTimeCalculatedPrice__c, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE Id = :root.Id];
            Decimal rec = nz(priced.vlocity_cmt__EffectiveRecurringTotal__c != null ? priced.vlocity_cmt__EffectiveRecurringTotal__c : priced.vlocity_cmt__RecurringCalculatedPrice__c);
            Decimal ot = nz(priced.vlocity_cmt__EffectiveOneTimeTotal__c != null ? priced.vlocity_cmt__EffectiveOneTimeTotal__c : priced.vlocity_cmt__OneTimeCalculatedPrice__c);
            Integer n = memberIds.size() + groupMemberCount(groupIds);
            String trail = '';
            try {
                Map<String, Object> tree = EsmCartApi.getLineTree(cartId, root.Id, null, false);   // lines and price steps only
                Map<String, Object> item = (Map<String, Object>) ((List<Object>) tree.get('items'))[0];
                trail = EsmCw_ExplainPrice.trail((List<Object>) item.get('recurringTrail'));
            } catch (Exception e) { trail = ''; }

            // the proposal
            String targetsText = describeTargets(ctx, memberIds.size(), groupIds.size());
            String settingsText = settingsText(chosen, labels, priced.vlocity_cmt__AttributeSelectedValues__c);
            List<Object> facts = new List<Object>{ targetsText, productName + (settingsText == '' ? '' : ' · ' + settingsText) + (promo == null ? '' : ' · ' + promo.get('name')),
                EsmCoworkerStore.money(rec) + ' a month each · ' + EsmCoworkerStore.money(rec * n) + ' in total',
                EsmCoworkerStore.money(ot) + ' one-time each · ' + EsmCoworkerStore.money(ot * n) + ' in total' };
            if (left > 0) facts.add(openCart != null ? left + ' of them cannot take it (' + elig.get('reasons') + '); take them out with the cart\'s Locations before applying'
                : 'Not included: ' + left + ' not eligible (' + elig.get('reasons') + ')');
            if (openCart != null) facts[0] = 'Added to the working cart open on screen · goes to ' + n + ' location' + (n == 1 ? '' : 's') + ' with the cart';
            String title = openCart != null ? productName + ' added to your working cart' : productName + ' for ' + n + ' location' + (n == 1 ? '' : 's');
            Map<String, Object> payload = new Map<String, Object>{ 'cartId' => cartId, 'rootLineId' => root.Id, 'productId' => productId, 'productName' => productName,
                'settings' => JSON.serialize(chosen), 'memberIds' => memberIds, 'groupIds' => groupIds, 'locations' => n, 'ineligible' => left,
                'promotionId' => promo == null ? null : promoId, 'promotionName' => promo == null ? null : promo.get('name'), 'recurringEach' => rec, 'oneTimeEach' => ot, 'recurringTotal' => rec * n, 'oneTimeTotal' => ot * n, 'priceSteps' => trail, 'inOpenCart' => openCart != null };
            Map<String, Object> prop = new Map<String, Object>{ 'kind' => 'cart', 'title' => title, 'facts' => facts, 'payload' => payload, 'primary' => openCart != null ? null : 'Apply to ' + n + ' location' + (n == 1 ? '' : 's') };
            prop.putAll(EsmCoworkerApi.stamp(quoteId));
            r = EsmCoworkerStore.load(r.Id);
            EsmCoworkerStore.addProposal(r, prop);
            EsmCoworkerStore.status(r.Id, null);
            o.prepared = true;
            o.result = openCart != null
                ? 'Added ' + productName + ' to the working cart open on screen (it is not on the quote yet): ' + String.join(facts, '. ') + '. ESM price steps: ' + trail + '. The user sees it in the cart and applies the whole cart with Apply to ' + n + ' locations on the screen; Discard on the card takes it out of the cart again.'
                : 'Prepared a proposal card: ' + title + '. ' + String.join(facts, '. ') + '. ESM price steps: ' + trail + '. The user applies it from the card.';
        } catch (Exception e) {
            o.result = 'Could not prepare the working cart: ' + e.getMessage();
            if (r != null) EsmCoworkerStore.status(r.Id, null);
        }
        return o;
    }

    /** The user's own working cart open on screen for this quote, or null. */
    @TestVisible static String openCart(String quoteId, Map<String, Object> ctx) {
        String c = ctx == null || ctx.get('cartId') == null ? null : String.valueOf(ctx.get('cartId'));
        if (String.isBlank(c)) return null;
        try { Id.valueOf(c); } catch (Exception e) { return null; }
        List<Quote> q = [SELECT Id FROM Quote WHERE Id = :c AND vlocity_cmt__ParentQuoteId__c = :quoteId AND RecordType.DeveloperName = 'WorkingCart' LIMIT 1];
        return q.isEmpty() ? null : c;
    }

    /** Eligible location ids within the scope for one offer, using the ESM eligibility conditions (field must hold one of the required values). */
    public static Map<String, Object> eligible(String quoteId, Map<String, List<String>> sc, String productCode) {
        List<String> memberIds = sc.get('memberIds');
        if (memberIds.isEmpty()) return new Map<String, Object>{ 'memberIds' => memberIds, 'ineligible' => 0, 'reasons' => '' };
        Map<String, Object> el = EsmCartApi.getEligibility(quoteId, null, String.join(memberIds, ','), null, null, null);
        Map<String, Object> e = (Map<String, Object>) ((Map<String, Object>) el.get('products')).get(productCode);
        if (e == null || (Integer) e.get('ineligible') == 0) return new Map<String, Object>{ 'memberIds' => memberIds, 'ineligible' => 0, 'reasons' => '' };
        Map<String, Object> binds = new Map<String, Object>{ 'ids' => memberIds };
        List<String> conds = new List<String>{ 'Id IN :ids' };
        List<String> why = new List<String>();
        Integer k = 0;
        for (Object x : (List<Object>) e.get('reasons')) {
            Map<String, Object> rr = (Map<String, Object>) x;
            String field = String.valueOf(rr.get('field'));
            if (!Pattern.matches('[A-Za-z0-9_]+', field)) continue;
            binds.put('v' + k, rr.get('required'));
            conds.add(field + ' IN :v' + k++);
            why.add(rr.get('count') + ' ' + (rr.get('message') == null ? 'without ' + rr.get('required') : rr.get('message')));
        }
        List<String> ok = new List<String>();
        for (SObject m : Database.queryWithBinds('SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE ' + String.join(conds, ' AND ') + ' LIMIT 10000', binds, AccessLevel.USER_MODE)) ok.add(m.Id);
        return new Map<String, Object>{ 'memberIds' => ok, 'ineligible' => memberIds.size() - ok.size(), 'reasons' => String.join(why, '; ') };
    }


    /**
     * As in ESM: an offer for a whole quote group is applied to the group (one aggregate line), not to each location.
     * Locations that together make up complete quote groups are replaced by those groups; the rest stay as locations.
     */
    public static Map<String, List<String>> wholeGroups(String quoteId, List<String> memberIds, List<String> groupIds) {
        List<String> gOut = new List<String>(groupIds), mOut = new List<String>();
        if (memberIds.isEmpty()) return new Map<String, List<String>>{ 'groupIds' => gOut, 'memberIds' => mOut };
        Map<Id, Integer> chosen = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c])
            chosen.put((Id) ar.get('g'), (Integer) ar.get('n'));
        Set<Id> complete = new Set<Id>();
        if (!chosen.isEmpty())
            for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c IN :chosen.keySet() GROUP BY vlocity_cmt__QuoteGroupId__c])
                if ((Integer) ar.get('n') == chosen.get((Id) ar.get('g'))) complete.add((Id) ar.get('g'));
        for (Id g : complete) if (!gOut.contains(g)) gOut.add(g);
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds])
            if (m.vlocity_cmt__QuoteGroupId__c == null || !complete.contains(m.vlocity_cmt__QuoteGroupId__c)) mOut.add(m.Id);
        return new Map<String, List<String>>{ 'groupIds' => gOut, 'memberIds' => mOut };
    }

    static Integer groupMemberCount(List<String> groupIds) {
        if (groupIds.isEmpty()) return 0;
        return [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds];
    }

    static String describeTargets(Map<String, Object> ctx, Integer members, Integer groups) {
        String label = ctx.get('foundLabel') == null ? null : String.valueOf(ctx.get('foundLabel'));
        String m = members > 0 ? members + ' location' + (members == 1 ? '' : 's') : '';
        String g = groups > 0 ? groups + ' quote group' + (groups == 1 ? '' : 's') : '';
        String t = String.isNotBlank(m) && String.isNotBlank(g) ? m + ' and ' + g : m + g;
        return label != null && ctx.get('foundIds') != null ? t + ' from ' + label.substringAfter('(').substringBefore(')') : t;
    }

    static String settingsText(Map<String, String> chosen, Map<String, String> labels, String selected) {
        List<String> parts = new List<String>();
        for (String c : chosen.keySet()) parts.add(labels.get(c) + ' ' + chosen.get(c));
        return String.join(parts, ', ');
    }

    static String names(List<Map<String, Object>> ps) { List<String> n = new List<String>(); for (Map<String, Object> p : ps) n.add(String.valueOf(p.get('name'))); return String.join(n, ', '); }
    static Decimal nz(Decimal d) { return d == null ? 0 : d.setScale(2); }
}