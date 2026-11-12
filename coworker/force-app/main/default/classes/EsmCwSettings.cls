/** Product settings (attributes) and their allowed values, read from the product's ESM attribute definition. */
public with sharing class EsmCwSettings {
    public class Setting { public String code; public String label; public List<String> values = new List<String>(); public String defaultValue; }

    public static List<Setting> of(Id productId) {
        List<Setting> out = new List<Setting>();
        Product2 p = [SELECT vlocity_cmt__JSONAttribute__c FROM Product2 WHERE Id = :productId];
        if (String.isBlank(p.vlocity_cmt__JSONAttribute__c)) return out;
        Map<String, Object> cats = (Map<String, Object>) JSON.deserializeUntyped(p.vlocity_cmt__JSONAttribute__c);
        for (String c : cats.keySet()) {
            if (!(cats.get(c) instanceof List<Object>)) continue;
            for (Object o : (List<Object>) cats.get(c)) {
                Map<String, Object> a = (Map<String, Object>) o;
                if (a.get('ishidden__c') == true || a.get('isreadonly__c') == true) continue;
                Setting s = new Setting();
                s.code = (String) a.get('attributeuniquecode__c');
                s.label = (String) a.get('attributedisplayname__c');
                Map<String, Object> rt = (Map<String, Object>) a.get('attributeRunTimeInfo');
                if (rt != null && rt.get('values') instanceof List<Object>) for (Object v : (List<Object>) rt.get('values')) s.values.add(String.valueOf(((Map<String, Object>) v).get('value')));
                if (rt != null && rt.get('default') instanceof List<Object> && !((List<Object>) rt.get('default')).isEmpty()) s.defaultValue = String.valueOf(((Map<String, Object>) ((List<Object>) rt.get('default'))[0]).get('value'));
                if (s.code != null) out.add(s);
            }
        }
        return out;
    }

    /** "Resilience=Dual; Port speed=10 Gbps" → matched code/value pairs, or problems naming the allowed values. */
    public static Map<String, Object> resolve(Id productId, String text) {
        Map<String, String> chosen = new Map<String, String>();
        Map<String, String> labels = new Map<String, String>();
        List<String> problems = new List<String>();
        if (String.isBlank(text)) return new Map<String, Object>{ 'chosen' => chosen, 'labels' => labels, 'problems' => problems };
        List<Setting> all = of(productId);
        for (String part : text.split('[;\\n]')) {
            if (!part.contains('=') && !part.contains(':')) { if (String.isNotBlank(part)) problems.add('"' + part.trim() + '" is not in the form setting = value'); continue; }
            String k = part.substringBefore(part.contains('=') ? '=' : ':').trim(), v = part.substringAfter(part.contains('=') ? '=' : ':').trim();
            Setting hit = null;
            for (Setting s : all) if (s.label.equalsIgnoreCase(k) || s.code.equalsIgnoreCase(k)) hit = s;
            if (hit == null) { problems.add(k + ' is not a setting of this offer (settings: ' + names(all) + ')'); continue; }
            String val = null;
            for (String allowed : hit.values) if (allowed.equalsIgnoreCase(v) || allowed.deleteWhitespace().equalsIgnoreCase(v.deleteWhitespace())) val = allowed;
            if (val == null && hit.values.isEmpty()) val = v;
            if (val == null) { problems.add(hit.label + ' "' + v + '" is not offered; choose ' + String.join(hit.values, ', ')); continue; }
            chosen.put(hit.code, val); labels.put(hit.code, hit.label);
        }
        return new Map<String, Object>{ 'chosen' => chosen, 'labels' => labels, 'problems' => problems };
    }

    static String names(List<Setting> all) { List<String> n = new List<String>(); for (Setting s : all) n.add(s.label); return String.join(n, ', '); }

    /** "Access speed: 100 Mbps, 1 Gbps, 10 Gbps (default 1 Gbps)" lines. */
    public static String describe(Id productId) {
        List<String> lines = new List<String>();
        for (Setting s : of(productId)) lines.add(s.label + ': ' + String.join(s.values, ', ') + (s.defaultValue == null ? '' : ' (default ' + s.defaultValue + ')'));
        return lines.isEmpty() ? 'This offer has no settings to choose.' : String.join(lines, '\n');
    }
}
