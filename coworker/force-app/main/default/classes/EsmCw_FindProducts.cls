/** Coworker action: searches the catalog of the quote's price list. Read-only; list prices come from ESM. */
public with sharing class EsmCw_FindProducts {
    @TestVisible static List<Object> catalogOverride;
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='Product words, for example "BT Net 1G" or "fibre broadband".') public String searchText;
    }
    public class Output {
        @InvocableVariable(description='Matching offers with code and list prices, best first.') public String products;
    }
    @InvocableMethod(label='ESM Coworker: Find Products' description='Searches the catalog for offers on the quote price list.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                EsmCoworkerStore.status(r.Id, 'Searching the catalog…');
                List<String> lines = new List<String>();
                for (Map<String, Object> p : search(r.Quote__c, i.searchText, 8))
                    lines.add(p.get('name') + ' [' + p.get('code') + '] · list ' + EsmCoworkerStore.money(p.get('recurring')) + ' a month, ' + EsmCoworkerStore.money(p.get('oneTime')) + ' one-time' + (p.get('catalog') == null ? '' : ' · ' + p.get('catalog')));
                List<Map<String, Object>> top = search(r.Quote__c, i.searchText, 1);
                if (!top.isEmpty() && String.valueOf(top[0].get('name')).equalsIgnoreCase(i.searchText.trim()))
                    lines.add('Settings of ' + top[0].get('name') + ':\n' + EsmCwSettings.describe((Id) String.valueOf(top[0].get('id'))));
                o.products = lines.isEmpty() ? 'No offer on this quote\'s price list matches "' + i.searchText + '".' : String.join(lines, '\n');
            } catch (Exception e) { o.products = 'Could not search the catalog: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    /** Catalog search: full text first; if nothing matches, the longest word. Exact name matches first. */
    public static List<Map<String, Object>> search(String quoteId, String text, Integer max) {
        // a product family or catalog section ("broadband", "BT Net", "digital voice") lists the whole range, BT catalog first
        if (catalogOverride == null) {
            List<Map<String, Object>> range = range(quoteId, text, Math.max(max, 20));
            if (!range.isEmpty()) return range;
        }
        List<Object> found = catalogOverride != null ? catalogOverride : (List<Object>) EsmCartApi.getCatalog(quoteId, text.trim()).get('products');
        if (found.isEmpty()) {
            String longest = '';
            for (String w : text.split('\\s+')) if (w.length() > longest.length()) longest = w;
            if (longest.length() > 2 && longest != text.trim()) found = (List<Object>) EsmCartApi.getCatalog(quoteId, longest).get('products');
        }
        return rank(found, text, max);
    }

    /** Matches names against one catalog read (used when several offers are checked at once). */
    public static Map<String, Object> byName(List<Object> catalog, String name) {
        List<Map<String, Object>> r = rank(catalog, name, 50);
        for (Map<String, Object> p : r) if (String.valueOf(p.get('name')).containsIgnoreCase(name.trim()) || name.trim().containsIgnoreCase(String.valueOf(p.get('name')))) return p;
        return null;
    }


    /** Offers whose family or catalog section matches the words ("broadband range" -> the BT Broadband family). */
    @TestVisible static List<Map<String, Object>> range(String quoteId, String text, Integer max) {
        String t = text.toLowerCase().replace(' range', '').replace(' family', '').replace(' offers', '').replace(' products', '').trim();
        if (t.length() < 3 || !families().contains(t.removeEnd('s')) && !families().contains(t)) return new List<Map<String, Object>>();
        List<Map<String, Object>> primary = new List<Map<String, Object>>(), other = new List<Map<String, Object>>();
        for (Object o : (List<Object>) EsmCartApi.getCatalog(quoteId, null).get('products')) {
            Map<String, Object> p = (Map<String, Object>) o;
            String fam = p.get('family') == null ? '' : String.valueOf(p.get('family')).toLowerCase();
            Boolean famHit = fam == t || fam == t.removeEnd('s');
            if (!famHit) continue;
            if (p.get('catalog') == 'Enterprise Catalog') primary.add(p); else other.add(p);
        }
        primary.addAll(other);
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Integer k = 0; k < primary.size() && k < max; k++) out.add(primary[k]);
        return out;
    }


    static Set<String> familyCache;
    /** Product families in the org, lower case (one cheap query, cached for the request). */
    static Set<String> families() {
        if (familyCache == null) {
            familyCache = new Set<String>();
            for (AggregateResult ar : [SELECT Family f FROM Product2 WHERE Family != null AND IsActive = true GROUP BY Family LIMIT 200]) familyCache.add(String.valueOf(ar.get('f')).toLowerCase());
        }
        return familyCache;
    }

    static List<Map<String, Object>> rank(List<Object> found, String text, Integer max) {
        List<Map<String, Object>> exact = new List<Map<String, Object>>(), rest = new List<Map<String, Object>>();
        for (Object o : found) {
            Map<String, Object> p = (Map<String, Object>) o;
            if (String.valueOf(p.get('name')).equalsIgnoreCase(text.trim())) exact.add(p); else rest.add(p);
        }
        exact.addAll(rest);
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Integer k = 0; k < exact.size() && k < max; k++) out.add(exact[k]);
        return out;
    }
}