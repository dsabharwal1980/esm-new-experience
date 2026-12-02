/**
 * Harness adapter for read-only views over ESM's catalog and the customer, reusing what the app and ESM already do:
 *   offers       catalog search on the quote's price list, with list prices and where each is published
 *   promotions   promotions in date, for the offers named (or the offers already on the quote)
 *   templates    approved cart templates for the quote's price list, with their products
 *   customer     the customer: other quotes, installed products (and which sites on this quote have them), orders
 *   attention    what needs attention on the quote (the defined checks), with how many records each concerns
 */
public with sharing class EsmHA_Catalog implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'offers') return offers(quoteId, str(input.get('search')), input.get('max') == null ? 10 : Integer.valueOf(String.valueOf(input.get('max'))));
        if (op == 'promotions') return promotions(quoteId, str(input.get('offer')));
        if (op == 'templates') return templates(quoteId, str(input.get('search')));
        if (op == 'customer') return E.customer(quoteId, str(input.get('product')));
        if (op == 'attention') return attention(quoteId);
        throw new EsmHarness.HarnessException('EsmHA_Catalog has no operation ' + op);
    }

    Map<String, Object> offers(String quoteId, String words, Integer max) {
        if (String.isBlank(words)) throw new EsmHarness.HarnessException('Say what to look for, for example "fibre broadband" or "BT Net".');
        List<Map<String, Object>> found = E.catalogSearch(quoteId, words, Math.min(Math.max(max, 1), 25));
        List<Object> rows = new List<Object>();
        for (Map<String, Object> p : found) rows.add(new Map<String, Object>{ 'id' => p.get('id'), 'name' => p.get('name'), 'code' => p.get('code'), 'family' => p.get('family'),
            'catalog' => p.get('catalog'), 'monthly' => p.get('recurring'), 'oneTime' => p.get('oneTime') });
        // each offer's own list price from the catalogue: the products it includes (a router, installation, ...) are priced on top
        return new Map<String, Object>{ 'search' => words, 'count' => rows.size(), 'offers' => rows,
            'facts' => new List<Object>{ 'Each price is the offer\'s own list price; the products it includes are priced on top. Ask for its price, or compare offers, for the full figure ESM gives' } };
    }

    Map<String, Object> promotions(String quoteId, String offer) {
        Set<String> names = new Set<String>();
        if (String.isNotBlank(offer)) names.addAll(EsmHarness.splitList(offer));
        else for (AggregateResult ar : [SELECT Product2.Name n FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY Product2.Name LIMIT 100]) names.add(String.valueOf(ar.get('n')));
        List<Object> rows = new List<Object>();
        for (Map<String, Object> p : E.promotionsFor(names)) rows.add(new Map<String, Object>{ 'id' => p.get('id'), 'name' => p.get('name'), 'code' => p.get('code'), 'description' => p.get('description'), 'offers' => p.get('offers') });
        return new Map<String, Object>{ 'for' => new List<String>(names), 'count' => rows.size(), 'promotions' => rows };
    }

    Map<String, Object> templates(String quoteId, String words) {
        List<Object> rows = new List<Object>();
        for (Map<String, Object> t : E.templates(quoteId, words)) {
            List<String> products = new List<String>();
            if (t.get('products') instanceof List<Object>) for (Object p : (List<Object>) t.get('products')) products.add(String.valueOf(((Map<String, Object>) p).get('name')));
            rows.add(new Map<String, Object>{ 'id' => t.get('id'), 'name' => t.get('name'), 'category' => t.get('category'), 'description' => t.get('description'), 'products' => products,
                'monthly' => t.get('recurring'), 'oneTime' => t.get('oneTime'), 'tags' => t.get('tags') });
        }
        return new Map<String, Object>{ 'search' => words, 'count' => rows.size(), 'templates' => rows };
    }

    Map<String, Object> attention(String quoteId) {
        Map<String, Object> r = E.attention(quoteId);
        List<Object> items = r.get('items') instanceof List<Object> ? (List<Object>) r.get('items') : new List<Object>();
        return new Map<String, Object>{ 'count' => items.size(), 'items' => items, 'allClear' => items.isEmpty() };
    }

    static String str(Object o) { return o == null ? null : String.valueOf(o).trim(); }
}
