/**
 * Promotions the coworker can offer: active promotions (record type Promotion, not discounts) that are in date and name the offer
 * as a promotion item. Read only; applying one uses the standard cart promotion action.
 */
public with sharing class EsmCwPromotions {
    @TestVisible static List<Map<String, Object>> promotionsOverride;
    static final Set<String> NOISE = new Set<String>{ 'the', 'with', 'promotion', 'promo', 'offer', 'off', 'and', 'for' };

    /** Promotions in date; each with id, name, code, description and the offers it applies to. Only those naming one of the offers when given. */
    public static List<Map<String, Object>> available(Set<String> offerNames) {
        List<Map<String, Object>> all = promotionsOverride;
        if (all == null) {
            Datetime now = Datetime.now();
            Map<Id, Map<String, Object>> byId = new Map<Id, Map<String, Object>>();
            for (vlocity_cmt__PromotionItem__c it : [SELECT vlocity_cmt__PromotionId__c, vlocity_cmt__PromotionId__r.Name, vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c,
                                                            vlocity_cmt__PromotionId__r.vlocity_cmt__Description__c, vlocity_cmt__ProductId__r.Name
                                                     FROM vlocity_cmt__PromotionItem__c
                                                     WHERE vlocity_cmt__PromotionId__r.RecordType.DeveloperName = 'Promotion'
                                                       AND vlocity_cmt__PromotionId__r.vlocity_cmt__IsActive__c = true
                                                       AND (vlocity_cmt__PromotionId__r.vlocity_cmt__EffectiveStartDate__c = null OR vlocity_cmt__PromotionId__r.vlocity_cmt__EffectiveStartDate__c <= :now)
                                                       AND (vlocity_cmt__PromotionId__r.vlocity_cmt__EffectiveEndDate__c = null OR vlocity_cmt__PromotionId__r.vlocity_cmt__EffectiveEndDate__c >= :now)
                                                     WITH USER_MODE ORDER BY vlocity_cmt__PromotionId__r.Name LIMIT 2000]) {
                Map<String, Object> p = byId.get(it.vlocity_cmt__PromotionId__c);
                if (p == null) {
                    p = new Map<String, Object>{ 'id' => it.vlocity_cmt__PromotionId__c, 'name' => it.vlocity_cmt__PromotionId__r.Name, 'code' => it.vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c,
                        'description' => it.vlocity_cmt__PromotionId__r.vlocity_cmt__Description__c, 'offers' => new List<String>() };
                    byId.put(it.vlocity_cmt__PromotionId__c, p);
                }
                if (it.vlocity_cmt__ProductId__r != null) ((List<String>) p.get('offers')).add(it.vlocity_cmt__ProductId__r.Name);
            }
            all = byId.values();
        }
        if (offerNames == null || offerNames.isEmpty()) return all;
        Set<String> want = new Set<String>();
        for (String n : offerNames) if (String.isNotBlank(n)) want.add(n.trim().toLowerCase());
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Map<String, Object> p : all) {
            for (String o : (List<String>) p.get('offers')) if (want.contains(o.toLowerCase())) { out.add(p); break; }
        }
        return out;
    }

    /** The promotion the user's words point to, among those for the offer: exact name or code, then every meaningful word in its name, code or description. */
    public static Map<String, Object> match(String words, String offerName) {
        List<Map<String, Object>> cands = available(new Set<String>{ offerName });
        String w = words == null ? '' : words.trim().toLowerCase();
        List<Map<String, Object>> hits = new List<Map<String, Object>>();
        for (Map<String, Object> p : cands) if (String.valueOf(p.get('name')).toLowerCase() == w || String.valueOf(p.get('code')).toLowerCase() == w) hits.add(p);
        if (hits.isEmpty()) {
            List<String> tokens = new List<String>();
            for (String t : w.split('[^a-z0-9%]+')) if (t.length() >= 2 && !NOISE.contains(t)) tokens.add(t);
            for (Map<String, Object> p : cands) {
                String hay = (p.get('name') + ' ' + p.get('code') + ' ' + p.get('description')).toLowerCase();
                Boolean ok = !tokens.isEmpty();
                for (String t : tokens) if (!hay.contains(t)) ok = false;
                if (ok) hits.add(p);
            }
        }
        return new Map<String, Object>{ 'promotion' => hits.size() == 1 ? hits[0] : null, 'matches' => hits, 'available' => cands };
    }

    public static String describe(Map<String, Object> p) {
        String d = p.get('description') == null ? '' : String.valueOf(p.get('description'));
        return p.get('name') + (String.isBlank(d) || d == p.get('name') ? '' : ' (' + d + ')');
    }

    public static String names(List<Map<String, Object>> ps) {
        List<String> n = new List<String>();
        for (Map<String, Object> p : ps) n.add(String.valueOf(p.get('name')));
        return n.isEmpty() ? 'none' : String.join(n, '; ');
    }
}
