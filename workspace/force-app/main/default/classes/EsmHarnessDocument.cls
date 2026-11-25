/**
 * A new quote from a customer document (RFP, tender, site schedule, email). The document becomes a plan of ordinary harness changes:
 *   1 Start_Deal          the customer the document names (only when there is no quote yet)
 *   2 Add_Sites           one step per kind of site, each into its own quote group
 *   3 Add_Offer_To_Sites  one step per service asked for that group, with the settings the document gives
 * Nothing is created here. Each step is prepared, previewed and applied by the person like any other change, so every step keeps the
 * harness's questions, checks, money before and after, and undo. Reading reuses ESM New Experience's document reader: rows from a
 * sheet are taken as they are; text (PDF, email) is read into sites and requirements by the ESM_Parse_Site_Document prompt.
 */
public with sharing class EsmHarnessDocument {
    @TestVisible static Map<String, Object> parsedOverride;
    static final Integer MAX_SITES = 500;

    public static Map<String, Object> plan(String quoteId, Map<String, Object> body) {
        String fileName = str(body.get('fileName')), text = str(body.get('text'));
        List<Object> raw = body.get('rows') instanceof List<Object> ? (List<Object>) body.get('rows') : null;
        List<Object> reqs = new List<Object>();
        if (raw == null) {
            if (String.isBlank(text)) throw new EsmHarness.HarnessException('Attach a document or paste its text.');
            Map<String, Object> parsed = parsedOverride != null ? parsedOverride : EsmCwDocument.parseText(text);
            raw = (List<Object>) parsed.get('rows');
            if (parsed.get('requirements') instanceof List<Object>) reqs = (List<Object>) parsed.get('requirements');
        }
        List<EsmCwDocument.Row> rows = EsmCwDocument.normalise(raw, reqs);
        if (rows.isEmpty()) throw new EsmHarness.HarnessException('No sites were found in ' + (fileName == null ? 'the document' : fileName) + '. Nothing was changed.');
        if (rows.size() > MAX_SITES) throw new EsmHarness.HarnessException(rows.size() + ' sites is more than ' + MAX_SITES + ' for one plan; split the document.');

        // group the sites: by kind of site, split further when one kind asks for different services
        Map<String, List<EsmCwDocument.Row>> byGroup = new Map<String, List<EsmCwDocument.Row>>();
        Map<String, Set<String>> servicesOfType = new Map<String, Set<String>>();
        for (EsmCwDocument.Row r : rows) {
            String t = kind(r);
            if (!servicesOfType.containsKey(t)) servicesOfType.put(t, new Set<String>());
            servicesOfType.get(t).add(serviceKey(r));
        }
        for (EsmCwDocument.Row r : rows) {
            String t = kind(r);
            String g = servicesOfType.get(t).size() > 1 && String.isNotBlank(r.service) ? (t + ' – ' + r.service).left(80) : t;
            if (!byGroup.containsKey(g)) byGroup.put(g, new List<EsmCwDocument.Row>());
            byGroup.get(g).add(r);
        }

        List<Object> steps = new List<Object>();
        String customer = null;
        if (String.isBlank(quoteId)) {
            customer = str(body.get('customer'));
            if (customer == null) customer = EsmHA_Deal.customerIn(String.join(new List<String>{ text == null ? '' : text, fileName == null ? '' : fileName.replaceAll('[_\\-.]', ' ') }, ' '));
            steps.add(step('Start_Deal', 'Start the deal' + (customer == null ? '' : ' for ' + customer),
                new Map<String, Object>{ 'customer' => customer, 'quoteName' => str(body.get('quoteName')) == null ? quoteNameFrom(fileName, customer) : str(body.get('quoteName')), 'document' => customer == null ? (text == null ? '' : text.left(2000)) : null },
                customer == null ? 'The document does not name a customer I can find; you choose it.' : 'The document names ' + customer + '.'));
        }
        Integer incomplete = 0;
        for (String g : byGroup.keySet()) {
            List<Object> siteRows = new List<Object>();
            for (EsmCwDocument.Row r : byGroup.get(g)) {
                if (String.isBlank(r.street) || String.isBlank(r.postcode)) incomplete++;
                siteRows.add(new Map<String, Object>{ 'site' => r.name, 'street' => r.street, 'city' => r.town, 'postcode' => r.postcode, 'source' => r.source });
            }
            steps.add(step('Add_Sites', 'Add ' + siteRows.size() + ' ' + (g == 'Sites' ? '' : g.toLowerCase() + ' ') + 'site' + (siteRows.size() == 1 ? '' : 's'),
                new Map<String, Object>{ 'rows' => siteRows, 'group' => g, 'skipIncomplete' => false }, 'From ' + sourceOf(byGroup.get(g)) + '.'));
        }
        // one offer step per service asked for a group (and per extra requirement such as digital voice)
        for (String g : byGroup.keySet()) {
            Map<String, EsmCwDocument.Row> firstOf = new Map<String, EsmCwDocument.Row>();
            for (EsmCwDocument.Row r : byGroup.get(g)) if (String.isNotBlank(r.service) && !firstOf.containsKey(serviceKey(r))) firstOf.put(serviceKey(r), r);
            for (EsmCwDocument.Row r : firstOf.values()) {
                steps.add(step('Add_Offer_To_Sites', 'Add ' + r.service + ' to the ' + (g == 'Sites' ? '' : g.toLowerCase() + ' ') + 'sites',
                    new Map<String, Object>{ 'offer' => r.service, 'sites' => 'group:' + g, 'settings' => settingsOf(r) },
                    'Asked for ' + (String.isBlank(r.req) ? 'in ' + r.source : 'in ' + r.req) + (String.isBlank(settingsOf(r)) ? '' : ': ' + settingsOf(r)) + '.'));
                for (Map<String, String> more : r.also) if (String.isNotBlank(more.get('service')))
                    steps.add(step('Add_Offer_To_Sites', 'Add ' + more.get('service') + ' to the ' + (g == 'Sites' ? '' : g.toLowerCase() + ' ') + 'sites',
                        new Map<String, Object>{ 'offer' => more.get('service'), 'sites' => 'group:' + g, 'settings' => more.get('bandwidth') }, 'Also asked for' + (String.isBlank(more.get('req')) ? '.' : ' in ' + more.get('req') + '.')));
            }
        }
        List<Object> groups = new List<Object>();
        for (String g : byGroup.keySet()) groups.add(new Map<String, Object>{ 'name' => g, 'sites' => byGroup.get(g).size() });
        return new Map<String, Object>{ 'fileName' => fileName, 'customer' => customer, 'sites' => rows.size(), 'incomplete' => incomplete, 'groups' => groups, 'steps' => steps,
            'lead' => rows.size() + ' site' + (rows.size() == 1 ? '' : 's') + ' in ' + byGroup.size() + ' group' + (byGroup.size() == 1 ? '' : 's') + ', ' + (steps.size()) + ' steps'
                + (incomplete > 0 ? '; ' + incomplete + ' address' + (incomplete == 1 ? ' is' : 'es are') + ' incomplete and will be asked about' : '') + '.' };
    }

    static Map<String, Object> step(String capability, String label, Map<String, Object> inputs, String why) {
        Map<String, Object> clean = new Map<String, Object>();
        for (String k : inputs.keySet()) if (inputs.get(k) != null && !(inputs.get(k) instanceof String && String.isBlank((String) inputs.get(k)))) clean.put(k, inputs.get(k));
        return new Map<String, Object>{ 'capability' => capability, 'label' => label, 'inputs' => clean, 'why' => why };
    }
    static String kind(EsmCwDocument.Row r) { return String.isBlank(r.type) ? 'Sites' : r.type.trim().left(60); }
    static String serviceKey(EsmCwDocument.Row r) { return ((r.service == null ? '' : r.service) + '|' + settingsOf(r)).toLowerCase(); }
    /** the document's settings as bare values ("1 Gbps; Dual"); the offer step matches each to the setting that allows it, or asks */
    static String settingsOf(EsmCwDocument.Row r) {
        List<String> parts = new List<String>();
        for (String v : new List<String>{ r.bandwidth, r.resilience }) if (String.isNotBlank(v)) parts.add(v.trim());
        return String.join(parts, '; ');
    }
    static String sourceOf(List<EsmCwDocument.Row> rs) {
        String first = rs[0].source, last = rs[rs.size() - 1].source;
        return first == last ? first : first + ' to ' + last;
    }
    static String quoteNameFrom(String fileName, String customer) {
        String base = fileName == null ? null : fileName.substringBeforeLast('.').replaceAll('[_]+', ' ').trim();
        return (String.isNotBlank(base) ? base : (customer == null ? 'New quote' : customer + ' quote')).left(80);
    }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
