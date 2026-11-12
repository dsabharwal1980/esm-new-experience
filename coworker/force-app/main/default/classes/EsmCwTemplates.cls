/** Cart templates the coworker can use: the approved templates for the quote's price list (same list as the Cart Templates tab). */
public with sharing class EsmCwTemplates {
    @TestVisible static List<Object> templatesOverride;
    static final Set<String> NOISE = new Set<String>{ 'the', 'template', 'templates', 'cart', 'with', 'for', 'and', 'a', 'an' };

    public static List<Map<String, Object>> all(String quoteId) {
        List<Object> raw = templatesOverride != null ? templatesOverride : (List<Object>) EsmCartApi.getTemplates(quoteId).get('templates');
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Object o : raw) out.add((Map<String, Object>) o);
        return out;
    }

    static String hay(Map<String, Object> t) {
        List<String> parts = new List<String>{ String.valueOf(t.get('name')), String.valueOf(t.get('category')), String.valueOf(t.get('description')) };
        for (String p : productNames(t)) parts.add(p);
        return String.join(parts, ' ').toLowerCase();
    }

    public static List<String> productNames(Map<String, Object> t) {
        List<String> n = new List<String>();
        for (Object p : (List<Object>) t.get('products')) n.add(String.valueOf(((Map<String, Object>) p).get('name')));
        return n;
    }

    /** Templates whose name, category, description or products contain every meaningful word (all of them when no words). */
    public static List<Map<String, Object>> search(String quoteId, String words) {
        List<String> tokens = new List<String>();
        for (String t : (words == null ? '' : words.toLowerCase()).split('[^a-z0-9]+')) if (t.length() >= 2 && !NOISE.contains(t)) tokens.add(t.removeEnd('s'));
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Map<String, Object> t : all(quoteId)) {
            String h = hay(t);
            Boolean ok = true;
            for (String k : tokens) if (!h.contains(k)) ok = false;
            if (ok) out.add(t);
        }
        return out;
    }

    /** The one template the words point to: exact name first, then a unique search hit. */
    public static Map<String, Object> match(String quoteId, String words) {
        String w = words == null ? '' : words.trim().toLowerCase();
        List<Map<String, Object>> exact = new List<Map<String, Object>>();
        for (Map<String, Object> t : all(quoteId)) if (String.valueOf(t.get('name')).toLowerCase() == w) exact.add(t);
        List<Map<String, Object>> hits = exact.isEmpty() ? search(quoteId, words) : exact;
        return new Map<String, Object>{ 'template' => hits.size() == 1 ? hits[0] : null, 'matches' => hits };
    }

    public static String describe(Map<String, Object> t) {
        List<Object> promos = t.get('promotions') == null ? new List<Object>() : (List<Object>) t.get('promotions');
        return t.get('name') + ' · ' + String.join(productNames(t), ', ') + ' · ' + EsmCoworkerStore.money((Decimal) t.get('recurring')) + ' a month per location (template prices)'
            + (promos.isEmpty() ? '' : ' · with ' + String.join(EsmCoworkerStore.strs(promos), ', '));
    }

    public static String names(List<Map<String, Object>> ts) {
        List<String> n = new List<String>();
        for (Map<String, Object> t : ts) n.add(String.valueOf(t.get('name')));
        return n.isEmpty() ? 'none' : String.join(n, '; ');
    }
}
