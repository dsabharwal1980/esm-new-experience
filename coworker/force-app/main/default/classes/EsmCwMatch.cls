/**
 * Generic matching of a customer's wording (RFPs, site sheets, chat) to the quote's catalog and to a product's setting values.
 * Nothing about a customer, an industry or a product range is coded here:
 *  - offers come from the catalog the quote can sell (EsmCartApi.getCatalog: ESM's offers for the quote);
 *  - words are compared with each offer's name, family and catalog; speeds are compared as numbers (500 Mbps = 500M, 1 Gbps = 1G);
 *  - customer or industry phrases ("leased line", "diverse") are configuration: ESM_Coworker_Wording__mdt records.
 */
public with sharing class EsmCwMatch {
    @TestVisible static List<ESM_Coworker_Wording__mdt> wordingOverride;
    /** set by rank(): true when the single best offer covers every word of the wording (then it may be picked without asking) */
    public static Boolean lastConfident = false;
    static List<ESM_Coworker_Wording__mdt> wordingCache;

    static final Set<String> STOP = new Set<String>{ 'a', 'an', 'the', 'and', 'or', 'for', 'with', 'at', 'to', 'of', 'on', 'in', 'per', 'each', 'every',
        'site', 'sites', 'service', 'services', 'new', 'all', 'required', 'requirement', 'requirements', 'provide', 'supply', 'please', 'our', 'we', 'is', 'be', 'by' };
    static final Pattern SPEED = Pattern.compile('(?i)(\\d+(?:\\.\\d+)?)\\s*(gbps|gbit/s|gbit|gig|gb|g|mbps|mbit/s|mbit|meg|mb|m)(?![a-z])');
    static final Set<String> UNITS = new Set<String>{ 'gbps', 'mbps', 'gbit', 'mbit', 'gb', 'mb', 'gig', 'meg', 'g', 'm', 'kbps' };
    static final Pattern BARE_NUMBER = Pattern.compile('(?<![\\d.])(\\d{2,5})(?![\\d.])');

    public static List<ESM_Coworker_Wording__mdt> wordings() {
        if (wordingOverride != null) return wordingOverride;
        if (wordingCache == null) wordingCache = [SELECT Phrase__c, Means__c, Kind__c FROM ESM_Coworker_Wording__mdt WHERE Active__c = true LIMIT 2000];
        return wordingCache;
    }

    /** Lower-case words without punctuation and filler words; speeds are left to mbps(). */
    public static List<String> tokens(String s) {
        List<String> out = new List<String>();
        if (String.isBlank(s)) return out;
        for (String w : s.toLowerCase().replaceAll('[^a-z0-9.]+', ' ').split(' ')) {
            w = w.removeEnd('.');
            // numbers and speed units are compared as speeds (mbps), not as words
            if (String.isBlank(w) || STOP.contains(w) || SPEED.matcher(w).matches() || UNITS.contains(w) || w.replace('.', '').isNumeric()) continue;
            if (w.length() < 2) continue;
            out.add(w);
        }
        return out;
    }

    /** The first speed in the text, in Mbps (500 Mbps, 1 Gbps, 1.6G, 10G); null when there is none. */
    public static Decimal mbps(String s) {
        if (String.isBlank(s)) return null;
        Matcher m = SPEED.matcher(s);
        if (!m.find()) return null;
        Decimal n = Decimal.valueOf(m.group(1));
        return m.group(2).toLowerCase().startsWith('g') ? n * 1000 : n;
    }

    /** Speeds an offer is sold at: from its name (with a unit, or a bare 2–5 digit number taken as Mbps) and its attribute values. */
    public static Set<Decimal> offerSpeeds(Map<String, Object> p) {
        Set<Decimal> out = new Set<Decimal>();
        String name = String.valueOf(p.get('name'));
        Matcher m = SPEED.matcher(name);
        while (m.find()) out.add(m.group(2).toLowerCase().startsWith('g') ? Decimal.valueOf(m.group(1)) * 1000 : Decimal.valueOf(m.group(1)));
        if (out.isEmpty()) { Matcher b = BARE_NUMBER.matcher(name); while (b.find()) out.add(Decimal.valueOf(b.group(1))); }
        Object attrs = p.get('attributes');
        if (attrs instanceof Map<String, Object>) for (Object v : ((Map<String, Object>) attrs).values()) {
            for (Object x : v instanceof List<Object> ? (List<Object>) v : new List<Object>{ v }) { Decimal sp = mbps(String.valueOf(x)); if (sp != null) out.add(sp); }
        }
        return out;
    }

    /** the phrase occurs in the text as whole words (case-insensitive) */
    static Boolean says(String text, String phrase) {
        if (String.isBlank(phrase) || String.isBlank(text)) return false;
        return Pattern.compile('(?i)(^|[^a-z0-9])' + Pattern.quote(phrase.toLowerCase()) + '($|[^a-z0-9])').matcher(text.toLowerCase()).find();
    }

    /** Catalog terms a text points to through the configured phrases (Kind = Catalog). */
    public static List<String> catalogTerms(String text) {
        List<String> out = new List<String>();
        String t = text == null ? '' : text.toLowerCase();
        for (ESM_Coworker_Wording__mdt w : wordings()) if (w.Kind__c == 'Catalog' && says(t, w.Phrase__c) && !out.contains(w.Means__c)) out.add(w.Means__c);
        return out;
    }

    /**
     * The offers that best match the wording, best first. Exact name wins. Otherwise each offer scores the words it shares with
     * the wording (name, family, catalog), plus the catalog terms of configured phrases, plus a matching speed; an offer sold at a
     * different speed is dropped. All offers with the best score are returned: one is picked, several become a question.
     */
    public static List<Map<String, Object>> rank(String wording, String extra, List<Object> catalog) {
        String w = wording == null ? '' : wording.trim();
        List<Map<String, Object>> exact = new List<Map<String, Object>>();
        for (Object o : catalog) { Map<String, Object> p = (Map<String, Object>) o; if (String.valueOf(p.get('name')).equalsIgnoreCase(w) && p.get('pricebookEntryId') != null) exact.add(p); }
        if (!exact.isEmpty()) { lastConfident = exact.size() == 1; return exact; }
        String text = (w + ' ' + (extra == null ? '' : extra));
        List<String> terms = catalogTerms(text);
        // the service wording decides; words from the other columns (speed, notes) only add weight to offers that match it
        Set<String> q = new Set<String>(tokens(w));
        for (String t : terms) q.addAll(tokens(t));
        Set<String> side = new Set<String>(tokens(extra));
        side.removeAll(q);
        Decimal want = mbps(text);
        // a bare number in the wording ("full fibre 500") is a speed when the catalog sells that speed
        if (want == null) {
            Set<Decimal> sold = new Set<Decimal>();
            for (Object o : catalog) sold.addAll(offerSpeeds((Map<String, Object>) o));
            Matcher bn = BARE_NUMBER.matcher(w);
            while (want == null && bn.find()) if (sold.contains(Decimal.valueOf(bn.group(1)))) want = Decimal.valueOf(bn.group(1));
        }
        // words of the wording that a configured phrase already explains
        Set<String> explained = new Set<String>();
        for (ESM_Coworker_Wording__mdt cw : wordings()) if (cw.Kind__c == 'Catalog' && says(text, cw.Phrase__c)) explained.addAll(tokens(cw.Phrase__c));
        List<String> wordingTokens = tokens(w);
        Integer best = 0, fewest = 999;
        lastConfident = false;
        List<Map<String, Object>> scored = new List<Map<String, Object>>();
        Map<Integer, Integer> scoreOf = new Map<Integer, Integer>(), extraOf = new Map<Integer, Integer>();
        for (Object o : catalog) {
            Map<String, Object> p = (Map<String, Object>) o;
            if (p.get('pricebookEntryId') == null) continue;
            String fam = p.get('family') == null ? '' : String.valueOf(p.get('family'));
            List<String> nameTokens = tokens(String.valueOf(p.get('name')));
            Set<String> hay = new Set<String>(nameTokens);
            hay.addAll(tokens(fam)); hay.addAll(tokens(String.valueOf(p.get('catalog') == null ? '' : p.get('catalog')))); hay.addAll(tokens(String.valueOf(p.get('subCatalog') == null ? '' : p.get('subCatalog'))));
            Integer score = 0;
            for (String t : q) if (hay.contains(t)) score++;
            for (String t : terms) if (fam.equalsIgnoreCase(t) || String.valueOf(p.get('name')).toLowerCase().startsWith(t.toLowerCase())) score += 2;
            if (score == 0) continue;
            for (String t : side) if (hay.contains(t)) score++;
            if (want != null) {
                Set<Decimal> sp = offerSpeeds(p);
                if (sp.contains(want)) score += 3; else if (!sp.isEmpty()) continue;
            }
            Integer unasked = 0;
            for (String t : nameTokens) if (!q.contains(t) && !t.isNumeric()) unasked++;
            scored.add(p); scoreOf.put(scored.size() - 1, score); extraOf.put(scored.size() - 1, unasked);
            best = Math.max(best, score);
        }
        // equally good offers (for example BT Net 1G and BT Net 1G Resilient for "1G leased line") stay a choice for the user
        List<Map<String, Object>> top = new List<Map<String, Object>>();
        for (Integer i = 0; i < scored.size(); i++) if (scoreOf.get(i) == best) top.add(scored[i]);
        if (top.size() == 1) {
            Map<String, Object> p = top[0];
            Set<String> hay = new Set<String>(tokens(String.valueOf(p.get('name'))));
            hay.addAll(tokens(String.valueOf(p.get('family') == null ? '' : p.get('family'))));
            Boolean covered = true;
            for (String t : wordingTokens) if (!hay.contains(t) && !explained.contains(t)) covered = false;
            lastConfident = covered;
        }
        return top;
    }

    /**
     * The allowed value of a setting that the requirement text asks for, or null. Generic: a term in months for term / contract /
     * duration settings, a speed for values that are speeds, otherwise an allowed value (or a configured phrase for it) written in
     * the text. Called with the document's text for this setting (its resilience, term or speed column): "asked" then means the
     * document asks for something this setting has no value for, which becomes a question.
     */
    public class Pick { public String value; public String want; public Boolean asked = false; }
    public static Pick settingValue(String label, List<String> values, String text) {
        Pick pk = new Pick();
        String t = text == null ? '' : text.toLowerCase();
        String l = label == null ? '' : label.toLowerCase();
        if (values == null || values.isEmpty() || String.isBlank(t)) return pk;
        if (l.contains('term') || l.contains('contract') || l.contains('duration') || l.contains('commitment')) {
            Matcher m = Pattern.compile('(\\d+)\\s*(months?|mths?|yrs?|years?)').matcher(t);
            if (!m.find()) return pk;
            Integer months = Integer.valueOf(m.group(1)) * (m.group(2).startsWith('y') ? 12 : 1);
            pk.asked = true; pk.want = months + ' months';
            for (String v : values) { Matcher vm = Pattern.compile('(\\d+)').matcher(v); if (vm.find() && Integer.valueOf(vm.group(1)) * (v.toLowerCase().contains('year') ? 12 : 1) == months) pk.value = v; }
            return pk;
        }
        Integer speedValues = 0;
        for (String v : values) if (mbps(v) != null) speedValues++;
        if (speedValues > 0 && speedValues >= values.size() / 2) {
            Decimal want = mbps(t);
            if (want == null) return pk;
            pk.asked = true; pk.want = String.valueOf(want.stripTrailingZeros().toPlainString()) + ' Mbps';
            for (String v : values) if (mbps(v) == want) pk.value = v;
            return pk;
        }
        // a value written in the text (longest first), or a configured phrase that means one of the values
        String hit = null;
        for (String v : values) if (String.isNotBlank(v) && Pattern.compile('(?i)(^|[^a-z0-9])' + Pattern.quote(v.toLowerCase()) + '($|[^a-z0-9])').matcher(t).find() && (hit == null || v.length() > hit.length())) hit = v;
        if (hit == null) for (ESM_Coworker_Wording__mdt w : wordings()) {
            if (w.Kind__c != 'Setting' || !says(t, w.Phrase__c)) continue;
            for (String v : values) if (v.equalsIgnoreCase(w.Means__c)) hit = v;
            if (hit == null) { pk.asked = true; pk.want = w.Means__c; }   // the text asks for a value this setting does not have
        }
        if (hit == null && !pk.asked) { pk.asked = true; pk.want = text.trim(); }
        if (hit != null) { pk.value = hit; pk.asked = true; pk.want = hit; }
        return pk;
    }

    // ---------------------------------------------------------------- addresses
    static final Map<String, Pattern> POSTCODES = new Map<String, Pattern>{
        'gb' => Pattern.compile('(?i)^[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z]{2}$'),
        'us' => Pattern.compile('^\\d{5}(-\\d{4})?$'),
        'ca' => Pattern.compile('(?i)^[A-Z]\\d[A-Z] ?\\d[A-Z]\\d$'),
        'ie' => Pattern.compile('(?i)^[A-Z]\\d[0-9W] ?[A-Z0-9]{4}$'),
        'in' => Pattern.compile('^\\d{3} ?\\d{3}$'),
        'au' => Pattern.compile('^\\d{4}$'),
        'de' => Pattern.compile('^\\d{5}$'), 'fr' => Pattern.compile('^\\d{5}$'), 'es' => Pattern.compile('^\\d{5}$'), 'it' => Pattern.compile('^\\d{5}$'),
        'nl' => Pattern.compile('(?i)^\\d{4} ?[A-Z]{2}$') };
    static final Map<String, String> COUNTRY_ISO = new Map<String, String>{
        'united kingdom' => 'gb', 'uk' => 'gb', 'great britain' => 'gb', 'gb' => 'gb', 'england' => 'gb', 'scotland' => 'gb', 'wales' => 'gb', 'northern ireland' => 'gb',
        'united states' => 'us', 'usa' => 'us', 'us' => 'us', 'united states of america' => 'us', 'canada' => 'ca', 'ca' => 'ca', 'ireland' => 'ie', 'ie' => 'ie',
        'india' => 'in', 'in' => 'in', 'australia' => 'au', 'au' => 'au', 'germany' => 'de', 'de' => 'de', 'france' => 'fr', 'fr' => 'fr', 'spain' => 'es', 'es' => 'es',
        'italy' => 'it', 'it' => 'it', 'netherlands' => 'nl', 'nl' => 'nl' };
    /** Countries where addresses usually have no postcode: a missing postcode is not a problem there. */
    static final Set<String> NO_POSTCODE = new Set<String>{ 'united arab emirates', 'uae', 'qatar', 'hong kong', 'bahamas', 'panama' };

    /** null when the postcode fits the country (or the country is not known: then any 2–10 letters and digits); otherwise why not. */
    public static String postcodeProblem(String postcode, String country) {
        String c = country == null ? '' : country.trim().toLowerCase();
        if (String.isBlank(postcode)) return NO_POSTCODE.contains(c) ? null : 'postcode missing';
        String iso = COUNTRY_ISO.get(c);
        Pattern p = iso == null ? null : POSTCODES.get(iso);
        if (p != null) return p.matcher(postcode.trim()).matches() ? null : 'postcode not valid for ' + country;
        return Pattern.matches('(?i)^[A-Z0-9][A-Z0-9 \\-]{1,9}$', postcode.trim()) ? null : 'postcode not valid';
    }
}
