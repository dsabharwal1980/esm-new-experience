/**
 * ESM Coworker – quote from a document. Turns the rows of a site sheet, CSV or RFP into a plan:
 *   sites  → on the quote (matched by ESM data) / new / need the user's input
 *   wording → catalog offers and allowed setting values; anything uncertain becomes one question per distinct wording
 * Nothing is created here. Apply runs later in EsmCoworkerPlanJob with the standard ESM operations.
 */
public with sharing class EsmCwDocument {
    public class DocException extends Exception {}

    @TestVisible static List<Object> catalogOverride;
    static final Pattern SITE_CODE = Pattern.compile('^[A-Za-z]{2,8} ?\\d{2,5}$');
    static final Pattern UK_POSTCODE = Pattern.compile('^[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z]{2}$');

    // ---------------------------------------------------------------- reading
    /** PDF / email text → rows, through the ESM_Parse_Site_Document prompt template. */
    public static Map<String, Object> parseText(String text) {
        if (String.isBlank(text) || text.trim().length() < 40) throw new DocException('There is no readable text in this document. If it is a scanned PDF, attach the Excel or a text PDF instead.');
        String g = generate(text.left(60000));
        String js = '{' + g.substringAfter('{').substringBeforeLast('}') + '}';
        Map<String, Object> j;
        try { j = (Map<String, Object>) JSON.deserializeUntyped(js); } catch (Exception e) { throw new DocException('The document could not be read into sites. Try the Excel or CSV version.'); }
        List<Object> sites = j.get('sites') instanceof List<Object> ? (List<Object>) j.get('sites') : new List<Object>();
        List<Object> reqs = j.get('requirements') instanceof List<Object> ? (List<Object>) j.get('requirements') : new List<Object>();
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (Object o : sites) rows.add((Map<String, Object>) o);
        placeFromText(text, rows, reqs);
        return new Map<String, Object>{ 'rows' => rows, 'requirements' => reqs };
    }

    /**
     * Makes every reference exact from the document text itself (pages come from the "--- page N ---" markers, sections from
     * numbered headings such as "4. Site schedule"): a requirement gets the page of its section, a site gets the section of the
     * list it is in. A requirement listed for all sites whose wording names a kind of site ("at each regional office") is
     * narrowed to that kind.
     */
    @TestVisible static void placeFromText(String text, List<Map<String, Object>> sites, List<Object> reqs) {
        Map<Integer, String> pages = new Map<Integer, String>();
        Matcher pm = Pattern.compile('--- page (\\d+) ---').matcher(text == null ? '' : text);
        Integer lastPage = null, lastEnd = 0;
        while (pm.find()) { if (lastPage != null) pages.put(lastPage, text.substring(lastEnd, pm.start())); lastPage = Integer.valueOf(pm.group(1)); lastEnd = pm.end(); }
        if (lastPage != null) pages.put(lastPage, text.substring(lastEnd));
        if (pages.isEmpty() && String.isNotBlank(text)) pages.put(1, text);
        Pattern heading = Pattern.compile('(?m)^\\s*(\\d{1,2})\\.\\s+[A-Z][^\\n]{2,80}$');
        Map<String, Integer> sectionPage = new Map<String, Integer>();
        for (Integer pg : pages.keySet()) { Matcher h = heading.matcher(pages.get(pg)); while (h.find()) if (!sectionPage.containsKey(h.group(1))) sectionPage.put(h.group(1), pg); }
        Pattern secRx = Pattern.compile('(?i)section\\s*(\\d+)'), pageRx = Pattern.compile('(?i)page\\s*(\\d+)'), rowRx = Pattern.compile('(?i)row\\s*(\\d+)');
        // requirements: page of their section
        Set<String> kinds = new Set<String>();
        for (Map<String, Object> st : sites) if (String.isNotBlank(s(st, 'type'))) kinds.add(s(st, 'type'));
        for (Object o : reqs == null ? new List<Object>() : reqs) {
            Map<String, Object> q = (Map<String, Object>) o;
            String src = s(q, 'source');
            Matcher sm = secRx.matcher(src);
            if (sm.find() && !pageRx.matcher(src).find() && sectionPage.containsKey(sm.group(1))) q.put('source', 'page ' + sectionPage.get(sm.group(1)) + ', section ' + sm.group(1));
            String t = s(q, 'site_type').toLowerCase();
            if (t == '' || t.startsWith('all') || t == 'every site') {
                String words = (s(q, 'service') + ' ' + s(q, 'extras')).toLowerCase();
                // the document's own line for this requirement, in case the wording came back shortened
                String svc = s(q, 'service').trim();
                if (svc.length() >= 6 && text != null) {
                    Integer at = text.toLowerCase().indexOf(svc.toLowerCase().left(40));
                    if (at >= 0) { Integer e = text.indexOf('\n', at); words += ' ' + text.substring(at, e < 0 ? text.length() : e).toLowerCase(); }
                }
                for (String k : kinds) if (words.contains(k.toLowerCase().removeEnd('s'))) { q.put('site_type', k); break; }
            }
        }
        // sites: page and the section of the list they are in, keeping the row number
        for (Map<String, Object> st : sites) {
            String src = s(st, 'source'), name = s(st, 'name');
            Integer pg = null;
            Matcher pgm = pageRx.matcher(src);
            if (pgm.find()) pg = Integer.valueOf(pgm.group(1));
            else for (Integer k : pages.keySet()) if (String.isNotBlank(name) && pages.get(k).contains(name)) { pg = k; break; }
            if (pg == null || !pages.containsKey(pg)) continue;
            String sec = null;
            Matcher sm = secRx.matcher(src);
            if (sm.find()) sec = sm.group(1);
            else {
                String body = pages.get(pg);
                Integer at = String.isBlank(name) ? -1 : body.indexOf(name);
                Matcher h = heading.matcher(body);
                while (h.find() && (at < 0 || h.start() < at)) sec = h.group(1);
            }
            Matcher rm = rowRx.matcher(src);
            String row = rm.find() ? rm.group(1) : (String.isNotBlank(s(st, 'ref')) && s(st, 'ref').isNumeric() ? s(st, 'ref') : null);
            st.put('source', 'page ' + pg + (sec == null ? '' : ', section ' + sec) + (row == null ? '' : ', row ' + row));
        }
    }

    @TestVisible static String cannedGeneration;
    static String generate(String text) {
        if (Test.isRunningTest()) return cannedGeneration == null ? '{"sites":[],"requirements":[]}' : cannedGeneration;
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.isPreview = false;
        ConnectApi.WrappedValue w = new ConnectApi.WrappedValue(); w.value = text;
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ 'Input:Document_Text' => w };
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out = ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate('ESM_Parse_Site_Document', input);
        return out.generations[0].text;
    }

    // ---------------------------------------------------------------- the plan
    public class Row {
        public String ref, name, street, town, postcode, type, service, bandwidth, resilience, term, extras, source;
        /** where the requirement that gives this row its service was found (for example "page 1, section 2"); the row's own place is in source */
        public String req;
        /** further requirements for the same site, for example digital voice on top of broadband */
        public List<Map<String, String>> also = new List<Map<String, String>>();
        public Integer n;
    }

    static String s(Map<String, Object> m, String k) { Object v = m.get(k); return v == null ? '' : String.valueOf(v).trim(); }

    public static List<Row> normalise(List<Object> raw, List<Object> requirements) {
        List<Row> rows = new List<Row>();
        Integer n = 0;
        for (Object o : raw) {
            Map<String, Object> m = (Map<String, Object>) o;
            Row r = new Row();
            r.n = ++n; r.ref = s(m, 'ref'); r.name = s(m, 'name'); r.street = s(m, 'street'); r.town = s(m, 'town');
            r.postcode = s(m, 'postcode').toUpperCase(); r.type = s(m, 'type'); r.service = s(m, 'service'); r.bandwidth = s(m, 'bandwidth');
            r.resilience = s(m, 'resilience'); r.term = s(m, 'term'); r.extras = s(m, 'extras'); r.source = String.isBlank(s(m, 'source')) ? 'row ' + n : s(m, 'source');
            if (String.isBlank(r.name) && String.isBlank(r.street) && String.isBlank(r.postcode)) continue;
            // a site code split from the name ("DC 0004" + "Leeds") is joined back; notes in brackets are dropped
            if (String.isNotBlank(r.ref) && SITE_CODE.matcher(r.ref).matches() && !r.name.containsIgnoreCase(r.ref)) r.name = (r.ref + ' ' + r.name).trim();
            r.name = r.name.replaceAll('\\s*\\([^)]*\\)\\s*$', '').trim();
            rows.add(r);
        }
        // requirements given per site type (RFPs) fill rows that have no service of their own; every further requirement
        // for the same kind of site (or for all sites) is kept too, so nothing the document asks for is dropped
        if (requirements != null && !requirements.isEmpty()) {
            for (Row r : rows) {
                for (Object o : requirements) {
                    Map<String, Object> q = (Map<String, Object>) o;
                    if (!appliesTo(s(q, 'site_type'), r.type) || String.isBlank(s(q, 'service'))) continue;
                    if (String.isBlank(r.service)) {
                        r.service = s(q, 'service'); r.bandwidth = s(q, 'bandwidth'); r.resilience = s(q, 'resilience'); r.term = s(q, 'term'); r.extras = s(q, 'extras');
                        r.req = s(q, 'source');
                    } else if (!s(q, 'service').equalsIgnoreCase(r.service)) {
                        r.also.add(new Map<String, String>{ 'service' => s(q, 'service'), 'bandwidth' => s(q, 'bandwidth'), 'resilience' => s(q, 'resilience'), 'term' => s(q, 'term'), 'extras' => s(q, 'extras'), 'req' => s(q, 'source') });
                    }
                }
            }
        }
        return rows;
    }

    /** a requirement for a site type, or for every site ("All sites") */
    static Boolean appliesTo(String reqType, String rowType) {
        String t = reqType == null ? '' : reqType.trim().toLowerCase();
        return t == 'all' || t == 'all sites' || t == 'every site' || sameType(reqType, rowType);
    }
    /** where a plan line comes from: the requirement's place, the place of its sites (page and section, or sheet), their row numbers
     *  in the document and their site references, for example
     *  "requirement page 1, section 2 · sites page 2, section 4, rows 1–12, 31, 32" or "Site schedule sheet, rows 5–16, 221 · NG-0001 … NG-0217" */
    @TestVisible static String lineSource(String req, List<Integer> nums, String place, List<String> refs) {
        List<Integer> ns = new List<Integer>(new Set<Integer>(nums)); ns.sort();
        List<String> parts = new List<String>();
        Integer i = 0;
        while (i < ns.size()) {
            Integer j = i;
            while (j + 1 < ns.size() && ns[j + 1] == ns[j] + 1) j++;
            parts.add(j - i >= 2 ? ns[i] + '–' + ns[j] : (j == i ? String.valueOf(ns[i]) : ns[i] + ', ' + ns[j]));
            i = j + 1;
        }
        // long lists stay readable: the first ranges, then how many more rows (Review plan lists every site)
        Integer shownParts = parts.size() > 8 ? 6 : parts.size();
        List<String> head = new List<String>();
        for (Integer k = 0; k < shownParts; k++) head.add(parts[k]);
        if (parts.size() > shownParts) {
            Integer covered = 0;
            for (String pt : head) covered += pt.contains('–') ? Integer.valueOf(pt.substringAfter('–')) - Integer.valueOf(pt.substringBefore('–')) + 1 : pt.split(', ').size();
            head.add('… and ' + (ns.size() - covered) + ' more');
        }
        String rowsText = ns.isEmpty() ? '' : (ns.size() == 1 ? 'row ' : 'rows ') + String.join(head, ', ');
        String sites = (String.isBlank(place) ? '' : place + (rowsText == '' ? '' : ', ')) + rowsText;
        List<String> rs = new List<String>();
        for (String r : refs == null ? new List<String>() : refs) if (String.isNotBlank(r) && !r.isNumeric() && !rs.contains(r)) rs.add(r);
        if (!rs.isEmpty()) sites += ' · ' + (rs.size() <= 3 ? String.join(rs, ', ') : rs[0] + ', ' + rs[1] + ' … ' + rs[rs.size() - 1]);
        if (String.isBlank(req)) return sites;
        return 'requirement ' + req + (sites == '' ? '' : ' · sites ' + sites);
    }
    /** the part of a row's place before its row number: "page 2, section 4" or "Site schedule sheet" */
    @TestVisible static String placeOf(String source) {
        String t = source == null ? '' : source;
        Matcher m = Pattern.compile('(?i)[,\\s]*\\brow\\s*\\d+.*$').matcher(t);
        return m.find() ? t.substring(0, m.start()).trim() : '';
    }
    /** the document's own number for a row: the spreadsheet row or the "row N" the reader noted, else a numeric # column, else its position */
    @TestVisible static Integer docNumber(Row r) {
        Matcher m = Pattern.compile('(?i)row\\s*(\\d+)').matcher(r.source == null ? '' : r.source);
        if (m.find()) return Integer.valueOf(m.group(1));
        return String.isNotBlank(r.ref) && r.ref.isNumeric() ? Integer.valueOf(r.ref) : r.n;
    }

    static Boolean sameType(String a, String b) {
        String x = a.toLowerCase().removeEnd('s'), y = b.toLowerCase().removeEnd('s');
        return String.isNotBlank(x) && String.isNotBlank(y) && (x.contains(y) || y.contains(x) || x.substringBefore(' ') == y.substringBefore(' '));
    }

    /** Sorts the rows into on the quote / new / need input and maps the wording to offers. Returns the document_plan proposal. */
    public static Map<String, Object> plan(Id requestId, String quoteId, String fileName, List<Row> rows) {
        EsmCoworkerStore.status(requestId, 'Matching ' + rows.size() + ' sites to the quote…');
        // ---- 1. exact names, then name start / postcode (unique only), in chunks
        Map<String, vlocity_cmt__QuoteMember__c> byName = new Map<String, vlocity_cmt__QuoteMember__c>();
        List<String> names = new List<String>();
        for (Row r : rows) if (String.isNotBlank(r.name)) names.add(r.name);
        for (Integer i = 0; i < names.size(); i += 800) {
            List<String> chunk = new List<String>();
            for (Integer k = i; k < Math.min(names.size(), i + 800); k++) chunk.add(names[k]);
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name IN :chunk])
                byName.put(m.Name.toLowerCase(), m);
        }
        Map<Integer, String> matched = new Map<Integer, String>();
        List<Row> rest = new List<Row>();
        Set<String> seenNames = new Set<String>();
        List<Map<String, Object>> needInput = new List<Map<String, Object>>();
        for (Row r : rows) {
            String key = r.name.toLowerCase();
            if (String.isNotBlank(key) && seenNames.contains(key)) { needInput.add(issue(r, 'listed twice in the file')); continue; }
            seenNames.add(key);
            if (byName.containsKey(key)) matched.put(r.n, byName.get(key).Id); else rest.add(r);
        }
        if (!rest.isEmpty()) {
            List<String> entries = new List<String>();
            for (Row r : rest) entries.add(String.isNotBlank(r.name) ? r.name : r.postcode);
            Map<String, Object> loose = EsmCw_FindLocations.looseMatch(quoteId, entries);
            // looseMatch returns ids in entry order for the unique hits; map them back by re-running per entry result
            Set<String> ambiguous = new Set<String>();
            for (String a : (List<String>) loose.get('ambiguous')) ambiguous.add(a.substringBeforeLast(' (').toLowerCase());
            Set<String> unmatched = new Set<String>();
            for (String u : (List<String>) loose.get('unmatched')) unmatched.add(u.toLowerCase());
            List<String> ids = (List<String>) loose.get('ids');
            Integer idx = 0;
            List<Row> leftover = new List<Row>();
            for (Row r : rest) {
                String e = (String.isNotBlank(r.name) ? r.name : r.postcode).toLowerCase();
                if (ambiguous.contains(e)) { needInput.add(issue(r, 'several locations on the quote match')); continue; }
                if (unmatched.contains(e)) { leftover.add(r); continue; }
                if (idx < ids.size()) matched.put(r.n, ids[idx++]);
            }
            rest = leftover;
        }
        // ---- 2. what is left: new sites if the address is complete, otherwise the user decides
        List<Map<String, Object>> newSites = new List<Map<String, Object>>();
        for (Row r : rest) {
            String why = addressProblem(r);
            if (why != null) { needInput.add(issue(r, why)); continue; }
            newSites.add(new Map<String, Object>{ 'n' => r.n, 'ref' => r.ref, 'name' => r.name, 'street' => r.street, 'town' => r.town, 'postcode' => r.postcode, 'type' => r.type });
        }

        // ---- 3. wording → offers and settings, one entry per distinct wording
        EsmCoworkerStore.status(requestId, 'Matching the wording to the catalog…');
        List<Object> catalog = catalogOverride != null ? catalogOverride : (List<Object>) EsmCartApi.getCatalog(quoteId, null).get('products');
        Map<String, Map<String, Object>> lines = new Map<String, Map<String, Object>>();
        Set<Integer> excluded = new Set<Integer>();
        for (Map<String, Object> ni : needInput) excluded.add((Integer) ni.get('n'));
        Map<Integer, Map<String, Object>> newByRow = new Map<Integer, Map<String, Object>>();
        for (Map<String, Object> ns : newSites) newByRow.put((Integer) ns.get('n'), ns);
        Integer noService = 0;
        Map<String, List<Integer>> lineNums = new Map<String, List<Integer>>();
        Map<String, String> linePage = new Map<String, String>(), lineReq = new Map<String, String>();
        Map<String, List<String>> lineRefs = new Map<String, List<String>>();
        for (Row r : rows) {
            if (excluded.contains(r.n) || (!matched.containsKey(r.n) && !newByRow.containsKey(r.n))) continue;
            if (String.isBlank(r.service)) { noService++; continue; }
            List<Map<String, String>> wants = new List<Map<String, String>>{ new Map<String, String>{ 'service' => r.service, 'bandwidth' => r.bandwidth, 'resilience' => r.resilience, 'term' => r.term, 'extras' => r.extras, 'req' => r.req } };
            wants.addAll(r.also);
            for (Map<String, String> w : wants) {
                String key = (w.get('service') + '|' + w.get('bandwidth') + '|' + w.get('resilience') + '|' + w.get('term') + '|' + w.get('extras')).toLowerCase();
                Map<String, Object> line = lines.get(key);
                if (line == null) {
                    line = new Map<String, Object>{ 'key' => 'l' + (lines.size() + 1), 'wording' => w.get('service'), 'bandwidth' => w.get('bandwidth'), 'resilience' => w.get('resilience'), 'term' => w.get('term'), 'extras' => w.get('extras'),
                        'source' => r.source, 'memberIds' => new List<Object>(), 'newRows' => new List<Object>() };
                    lines.put(key, line); lineNums.put(key, new List<Integer>()); lineReq.put(key, w.get('req')); linePage.put(key, placeOf(r.source)); lineRefs.put(key, new List<String>());
                }
                lineNums.get(key).add(docNumber(r)); lineRefs.get(key).add(String.isNotBlank(r.ref) && r.name.containsIgnoreCase(r.ref) ? null : r.ref);
                if (matched.containsKey(r.n)) ((List<Object>) line.get('memberIds')).add(matched.get(r.n)); else ((List<Object>) line.get('newRows')).add(r.n);
            }
        }
        for (String key : lines.keySet()) {
            String src = lineSource(lineReq.get(key), lineNums.get(key), linePage.get(key), lineRefs.get(key));
            if (String.isNotBlank(src)) lines.get(key).put('source', src);
        }
        List<Object> questions = new List<Object>();
        List<Object> planLines = new List<Object>();
        for (Map<String, Object> line : lines.values()) {
            resolveOffer(line, catalog, questions);
            planLines.add(line);
        }

        Map<String, Object> draftPayload = new Map<String, Object>{ 'lines' => planLines, 'questions' => questions };
        checkExisting(quoteId, draftPayload);

        // ---- 4. the card
        Integer onQuote = matched.size();
        List<Object> facts = new List<Object>{
            rows.size() + ' rows read from ' + fileName,
            onQuote + ' on the quote · ' + newSites.size() + ' new · ' + needInput.size() + ' need your input',
            offersFact(planLines)
        };
        if (!questions.isEmpty()) facts.add(questions.size() + ' item' + (questions.size() == 1 ? ' needs' : 's need') + ' your choice');
        if (noService > 0) facts.add(noService + ' sites have no service named and are left out');
        Map<String, Object> prop = new Map<String, Object>{
            'kind' => 'document_plan', 'title' => 'Plan from ' + fileName, 'facts' => facts, 'primary' => 'Apply plan',
            'payload' => new Map<String, Object>{ 'fileName' => fileName, 'rows' => rows.size(), 'onQuote' => onQuote, 'newSites' => newSites, 'needInput' => needInput,
                'lines' => planLines, 'questions' => questions, 'quoteId' => quoteId }
        };
        prop.putAll(EsmCoworkerApi.stamp(quoteId));
        return prop;
    }

    static Map<String, Object> issue(Row r, String why) {
        return new Map<String, Object>{ 'n' => r.n, 'ref' => r.ref, 'name' => String.isBlank(r.name) ? '(no name)' : r.name, 'postcode' => r.postcode, 'why' => why, 'source' => r.source + (String.isNotBlank(r.ref) && !r.ref.isNumeric() && !r.source.contains(r.ref) && !r.name.containsIgnoreCase(r.ref) ? ' · ' + r.ref : '') };
    }

    @TestVisible static String addressProblem(Row r) {
        if (String.isBlank(r.name) || r.name.length() < 4) return 'not enough to identify the site';
        if (String.isBlank(r.street) && String.isBlank(r.town)) return 'partial address';
        if (String.isBlank(r.town) && String.isBlank(r.postcode)) return 'partial address';
        if (String.isBlank(r.postcode)) return 'postcode missing';
        if (!UK_POSTCODE.matcher(r.postcode.toUpperCase()).matches()) return 'postcode not valid';
        if (String.isBlank(r.town)) return 'town missing';
        return null;
    }

    static String offersFact(List<Object> planLines) {
        // lines that end up as the same offer are counted together
        Map<String, Integer> sites = new Map<String, Integer>(); List<String> order = new List<String>();
        for (Object o : planLines) {
            Map<String, Object> l = (Map<String, Object>) o;
            Integer n = ((List<Object>) l.get('memberIds')).size() + ((List<Object>) l.get('newRows')).size();
            String name = l.get('leave') == true ? '"' + l.get('wording') + '" left out' : l.get('productName') != null ? String.valueOf(l.get('productName')) : '"' + l.get('wording') + '" (choose)';
            if (!sites.containsKey(name)) { sites.put(name, 0); order.add(name); }
            sites.put(name, sites.get(name) + n);
        }
        List<String> parts = new List<String>();
        for (Integer k = 0; k < order.size() && k < 4; k++) parts.add(order[k] + ' · ' + sites.get(order[k]) + ' sites');
        if (order.size() > 4) parts.add('+' + (order.size() - 4) + ' more');
        return parts.isEmpty() ? 'No services named' : String.join(parts, '; ');
    }

    // ---------------------------------------------------------------- wording → catalog
    static final Map<String, String> FAMILY_WORDS = new Map<String, String>{
        'leased line' => 'BT Net', 'ethernet' => 'BT Net', 'bt net' => 'BT Net', 'private circuit' => 'BT Net',
        'full fibre' => 'Broadband', 'fibre broadband' => 'Broadband', 'broadband' => 'Broadband', 'fttp' => 'Broadband',
        'digital voice' => 'Digital Voice', 'voice' => 'Digital Voice', 'phone line' => 'Digital Voice' };

    /** Picks the offer when the wording points to exactly one; otherwise adds one question with the candidates. Then maps the settings. */
    @TestVisible static void resolveOffer(Map<String, Object> line, List<Object> catalog, List<Object> questions) {
        String w = String.valueOf(line.get('wording')).toLowerCase();
        String all = (w + ' ' + line.get('bandwidth') + ' ' + line.get('extras')).toLowerCase();
        List<Map<String, Object>> exact = new List<Map<String, Object>>();
        for (Object o : catalog) { Map<String, Object> p = (Map<String, Object>) o; if (String.valueOf(p.get('name')).equalsIgnoreCase(w.trim())) exact.add(p); }
        List<Map<String, Object>> cands = exact;
        if (cands.isEmpty()) {
            String family = null;
            for (String k : FAMILY_WORDS.keySet()) if (w.contains(k)) { family = FAMILY_WORDS.get(k); break; }
            List<String> tokens = speedTokens(all, family);
            String plan = all.contains('essential') ? 'essential' : all.contains('enhanced') ? 'enhanced' : all.contains(' pro') || all.startsWith('pro') ? 'pro' : null;
            cands = new List<Map<String, Object>>();
            for (Object o : catalog) {
                Map<String, Object> p = (Map<String, Object>) o;
                String nm = String.valueOf(p.get('name')).toLowerCase(), fam = p.get('family') == null ? '' : String.valueOf(p.get('family'));
                if (family != null && fam != family && !nm.startsWith(family.toLowerCase())) continue;
                if (family == null && !nm.contains(w.trim())) continue;
                Boolean ok = true;
                for (String t : tokens) if (!nm.contains(t)) ok = false;
                if (plan != null && !nm.contains(plan)) ok = false;
                if (ok && p.get('pricebookEntryId') != null) cands.add(p);
            }
            if (cands.size() > 4) cands = top(cands, 4);
        }
        if (cands.size() == 1) {
            setOffer(line, cands[0], questions);
        } else {
            Integer n = ((List<Object>) line.get('memberIds')).size() + ((List<Object>) line.get('newRows')).size();
            String wordKey = (line.get('wording') + '|' + line.get('bandwidth')).toLowerCase();
            for (Object o : questions) {
                Map<String, Object> q = (Map<String, Object>) o;
                if (q.get('kind') == 'offer' && q.get('wordKey') == wordKey) {
                    ((List<Object>) q.get('lines')).add(line.get('key'));
                    Integer total = (Integer) q.get('sites') + n;
                    q.put('sites', total);
                    q.put('label', String.valueOf(q.get('label')).replaceFirst(' · \\d+ sites · ', ' · ' + total + ' sites · '));
                    if (!cands.isEmpty()) settings(line, (Id) String.valueOf(cands[0].get('id')), questions, true);
                    return;
                }
            }
            List<Object> choices = new List<Object>();
            for (Map<String, Object> p : cands) choices.add(new Map<String, Object>{ 'value' => p.get('id'), 'label' => p.get('name') });
            choices.add(new Map<String, Object>{ 'value' => 'leave', 'label' => 'Leave these sites out' });
            questions.add(new Map<String, Object>{ 'id' => 'q' + (questions.size() + 1), 'kind' => 'offer', 'line' => line.get('key'), 'lines' => new List<Object>{ line.get('key') }, 'wordKey' => wordKey, 'sites' => n,
                'label' => '"' + line.get('wording') + '"' + (String.isBlank(String.valueOf(line.get('bandwidth'))) ? '' : ' ' + line.get('bandwidth')) + ' · ' + n + ' sites · ' + line.get('source'),
                'choices' => choices, 'answer' => null,
                'hint' => cands.isEmpty() ? 'No offer on this quote\'s price list matches; choose one or leave these sites out.' : 'Several offers match; choose one.' });
            // settings are checked against the first candidate so a value that is not offered is asked at the same time
            if (!cands.isEmpty()) settings(line, (Id) String.valueOf(cands[0].get('id')), questions, true);
        }
    }

    static List<String> speedTokens(String all, String family) {
        List<String> t = new List<String>();
        Matcher m = Pattern.compile('(\\d+(?:\\.\\d+)?)\\s*(g|gb|gbps|m|mb|mbps)\\b').matcher(all);
        if (m.find()) {
            String num = m.group(1), unit = m.group(2).startsWith('g') ? 'G' : 'M';
            if (family == 'BT Net') t.add(('bt net ' + num + unit).toLowerCase());
            else if (family == 'Broadband') t.add(unit == 'G' ? num + 'g' : num);
        }
        Matcher m2 = Pattern.compile('full fibre (\\d+(?:\\.\\d+)?g?)').matcher(all);
        if (t.isEmpty() && m2.find()) t.add('full fibre ' + m2.group(1));
        return t;
    }

    static List<Map<String, Object>> top(List<Map<String, Object>> l, Integer n) { List<Map<String, Object>> o = new List<Map<String, Object>>(); for (Integer i = 0; i < n && i < l.size(); i++) o.add(l[i]); return o; }

    public static void setOffer(Map<String, Object> line, Map<String, Object> p, List<Object> questions) {
        line.put('productId', p.get('id')); line.put('productName', p.get('name')); line.put('pricebookEntryId', p.get('pricebookEntryId'));
        settings(line, (Id) String.valueOf(p.get('id')), questions, false);
    }

    /** Maps resilience, term and speed wording to the offer's allowed values; asks when a value is not offered. */
    public static void settings(Map<String, Object> line, Id productId, List<Object> questions, Boolean provisional) {
        Map<String, Object> chosen = new Map<String, Object>();
        for (EsmCwSettings.Setting st : EsmCwSettings.of(productId)) {
            String label = st.label.toLowerCase();
            String want = null;
            if (label.contains('resilience')) {
                String r = String.valueOf(line.get('resilience')).toLowerCase();
                want = r.contains('dual') || r.contains('diverse') || r.contains('two') ? 'Dual' : r.contains('single') ? 'Single' : null;
            } else if (label.contains('term')) {
                Matcher m = Pattern.compile('(\\d+)\\s*(month|yr|year)').matcher(String.valueOf(line.get('term')).toLowerCase());
                if (m.find()) { Integer months = Integer.valueOf(m.group(1)) * (m.group(2).startsWith('y') ? 12 : 1); want = months + ' months'; }
            } else if (label.contains('download speed') || label.contains('access speed')) {
                String b = String.valueOf(line.get('bandwidth')).toLowerCase().deleteWhitespace();
                for (String v : st.values) if (String.isNotBlank(b) && v.toLowerCase().deleteWhitespace() == b) want = v;
            }
            if (want == null) continue;
            String hit = null;
            for (String v : st.values) if (v.equalsIgnoreCase(want)) hit = v;
            if (hit != null) chosen.put(st.code, hit);
            else {
                Boolean merged = false;
                for (Object o : questions) {
                    Map<String, Object> q = (Map<String, Object>) o;
                    if (q.get('kind') == 'setting' && q.get('code') == st.code && q.get('want') == want) { ((List<Object>) q.get('lines')).add(line.get('key')); merged = true; }
                }
                if (merged) continue;
                List<Object> choices = new List<Object>();
                for (String v : st.values) choices.add(new Map<String, Object>{ 'value' => v, 'label' => v });
                choices.add(new Map<String, Object>{ 'value' => 'unset', 'label' => 'Leave unset (default ' + st.defaultValue + ')' });
                questions.add(new Map<String, Object>{ 'id' => 'q' + (questions.size() + 1), 'kind' => 'setting', 'line' => line.get('key'), 'lines' => new List<Object>{ line.get('key') }, 'want' => want, 'code' => st.code,
                    'label' => '"' + want + '" is not offered for ' + st.label.toLowerCase() + ' · ' + line.get('source'), 'choices' => choices, 'answer' => null,
                    'hint' => 'Allowed: ' + String.join(st.values, ', ') + '.' });
            }
        }
        line.put('settings', chosen);
    }

    /** Applies the user's answers to the plan; an offer answer re-maps that line's settings. Returns the updated payload. */
    public static Map<String, Object> answer(Map<String, Object> payload, Map<String, Object> answers) {
        List<Object> questions = (List<Object>) payload.get('questions');
        Map<String, Map<String, Object>> lineByKey = new Map<String, Map<String, Object>>();
        for (Object o : (List<Object>) payload.get('lines')) { Map<String, Object> l = (Map<String, Object>) o; lineByKey.put(String.valueOf(l.get('key')), l); }
        for (Object o : questions) {
            Map<String, Object> q = (Map<String, Object>) o;
            if (!answers.containsKey(String.valueOf(q.get('id')))) continue;
            String a = String.valueOf(answers.get(String.valueOf(q.get('id'))));
            Boolean valid = false;
            for (Object c : (List<Object>) q.get('choices')) if (String.valueOf(((Map<String, Object>) c).get('value')) == a) valid = true;
            if (!valid) throw new DocException('That is not one of the choices.');
            q.put('answer', a);
            List<Object> keys = q.get('lines') instanceof List<Object> ? (List<Object>) q.get('lines') : new List<Object>{ q.get('line') };
            for (Object lk : keys) {
            Map<String, Object> line = lineByKey.get(String.valueOf(lk));
            if (line == null) continue;
            if (q.get('kind') == 'offer') {
                if (a == 'leave') { line.put('leave', true); continue; }   // this line only; other lines of the question too (loop)
                Product2 p = [SELECT Id, Name FROM Product2 WHERE Id = :a];
                PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p.Id AND IsActive = true ORDER BY CreatedDate LIMIT 1];
                Map<String, Object> keep = line.get('settings') == null ? new Map<String, Object>() : (Map<String, Object>) line.get('settings');
                line.put('productId', p.Id); line.put('productName', p.Name); line.put('pricebookEntryId', pbe.Id);
                List<Object> extra = new List<Object>();
                settings(line, p.Id, extra, false);
                // settings answered already stay; values the new offer does not allow are dropped
                Map<String, Object> now = (Map<String, Object>) line.get('settings');
                for (String k : keep.keySet()) if (!now.containsKey(k)) now.put(k, keep.get(k));
            } else if (q.get('kind') == 'existing') {
                line.put('existingMode', a);
            } else if (q.get('kind') == 'setting' && a != 'unset') {
                Map<String, Object> st = line.get('settings') == null ? new Map<String, Object>() : (Map<String, Object>) line.get('settings');
                st.put(String.valueOf(q.get('code')), a); line.put('settings', st);
            }
            }
        }
        if (payload.get('quoteId') != null) checkExisting(String.valueOf(payload.get('quoteId')), payload);
        payload.put('open', openQuestions(payload));
        return payload;
    }

    /**
     * Sites that already have a product of the same kind (same product family) as the offer they would get: their own line,
     * or their quote group's line. One question per offer: add alongside, skip those sites, or replace their own lines.
     * The choice is applied to the line's sites here; the plan job removes replaced lines before adding the offer.
     */
    public static void checkExisting(String quoteId, Map<String, Object> payload) {
        List<Object> lines = (List<Object>) payload.get('lines');
        List<Object> questions = (List<Object>) payload.get('questions');
        Set<Id> productIds = new Set<Id>(); Set<Id> members = new Set<Id>();
        for (Object o : lines) {
            Map<String, Object> l = (Map<String, Object>) o;
            if (l.get('allMemberIds') == null) l.put('allMemberIds', new List<Object>((List<Object>) l.get('memberIds')));
            if (l.get('productId') != null) productIds.add((Id) String.valueOf(l.get('productId')));
            for (Object m : (List<Object>) l.get('allMemberIds')) members.add((Id) String.valueOf(m));
        }
        Map<Id, Product2> offers = new Map<Id, Product2>([SELECT Id, Name, Family FROM Product2 WHERE Id IN :productIds]);
        // own lines and the quote group of each site
        Map<Id, List<QuoteLineItem>> own = new Map<Id, List<QuoteLineItem>>();
        Map<Id, Id> groupOf = new Map<Id, Id>();
        if (!members.isEmpty()) {
            for (QuoteLineItem q : [SELECT Id, Product2Id, Product2.Name, Product2.Family, vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem
                                    WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c IN :members LIMIT 20000]) {
                if (!own.containsKey(q.vlocity_cmt__QuoteMemberId__c)) own.put(q.vlocity_cmt__QuoteMemberId__c, new List<QuoteLineItem>());
                own.get(q.vlocity_cmt__QuoteMemberId__c).add(q);
            }
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :members AND vlocity_cmt__QuoteGroupId__c != null]) groupOf.put(m.Id, m.vlocity_cmt__QuoteGroupId__c);
        }
        Map<Id, List<QuoteLineItem>> groupLines = new Map<Id, List<QuoteLineItem>>();
        Set<Id> groups = new Set<Id>(groupOf.values());
        if (!groups.isEmpty()) for (QuoteLineItem q : [SELECT Id, Product2Id, Product2.Name, Product2.Family, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name FROM QuoteLineItem
                                                       WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :groups]) {
            if (!groupLines.containsKey(q.vlocity_cmt__QuoteGroupId__c)) groupLines.put(q.vlocity_cmt__QuoteGroupId__c, new List<QuoteLineItem>());
            groupLines.get(q.vlocity_cmt__QuoteGroupId__c).add(q);
        }

        // per offer: which of its sites already have something of the same kind
        Map<String, Map<String, Object>> byOffer = new Map<String, Map<String, Object>>();
        for (Object o : lines) {
            Map<String, Object> l = (Map<String, Object>) o;
            l.remove('existing');
            if (l.get('leave') == true || l.get('productId') == null) continue;
            Product2 offer = offers.get((Id) String.valueOf(l.get('productId')));
            if (offer == null) continue;
            List<Object> ownIds = new List<Object>(), ownRoots = new List<Object>(), viaGroup = new List<Object>();
            Map<String, Integer> what = new Map<String, Integer>();
            for (Object mo : (List<Object>) l.get('allMemberIds')) {
                Id m = (Id) String.valueOf(mo);
                Boolean hit = false;
                for (QuoteLineItem q : own.containsKey(m) ? own.get(m) : new List<QuoteLineItem>()) if (sameKind(q, offer)) {
                    ownRoots.add(q.Id); hit = true; what.put(q.Product2.Name, (what.containsKey(q.Product2.Name) ? what.get(q.Product2.Name) : 0) + 1);
                }
                if (hit) { ownIds.add(m); continue; }
                for (QuoteLineItem q : groupOf.containsKey(m) && groupLines.containsKey(groupOf.get(m)) ? groupLines.get(groupOf.get(m)) : new List<QuoteLineItem>()) if (sameKind(q, offer)) {
                    String k = q.Product2.Name + ' (quote group line, ' + q.vlocity_cmt__QuoteGroupId__r.Name + ')';
                    what.put(k, (what.containsKey(k) ? what.get(k) : 0) + 1); hit = true;
                }
                if (hit) viaGroup.add(m);
            }
            if (ownIds.isEmpty() && viaGroup.isEmpty()) continue;
            l.put('existing', new Map<String, Object>{ 'own' => ownIds, 'ownRootIds' => ownRoots, 'viaGroup' => viaGroup });
            String key = String.valueOf(offer.Id);
            Map<String, Object> agg = byOffer.get(key);
            if (agg == null) { agg = new Map<String, Object>{ 'offer' => offer.Name, 'lines' => new List<Object>(), 'own' => 0, 'viaGroup' => 0, 'sites' => 0, 'what' => new Map<String, Integer>(), 'sources' => new List<String>() }; byOffer.put(key, agg); }
            ((List<Object>) agg.get('lines')).add(l.get('key'));
            agg.put('own', (Integer) agg.get('own') + ownIds.size()); agg.put('viaGroup', (Integer) agg.get('viaGroup') + viaGroup.size());
            agg.put('sites', (Integer) agg.get('sites') + ((List<Object>) l.get('allMemberIds')).size());
            Map<String, Integer> w = (Map<String, Integer>) agg.get('what');
            for (String k : what.keySet()) w.put(k, (w.containsKey(k) ? w.get(k) : 0) + what.get(k));
            ((List<String>) agg.get('sources')).add(String.valueOf(l.get('source')));
        }

        // questions: keep answers already given, drop questions that no longer apply
        Map<String, Map<String, Object>> oldQ = new Map<String, Map<String, Object>>();
        for (Integer k = questions.size() - 1; k >= 0; k--) {
            Map<String, Object> q = (Map<String, Object>) questions[k];
            if (q.get('kind') == 'existing') { oldQ.put(String.valueOf(q.get('offerId')), q); questions.remove(k); }
        }
        for (String offerId : byOffer.keySet()) {
            Map<String, Object> agg = byOffer.get(offerId);
            Integer ownN = (Integer) agg.get('own'), grpN = (Integer) agg.get('viaGroup'), n = ownN + grpN;
            List<String> whatTxt = new List<String>();
            Map<String, Integer> w = (Map<String, Integer>) agg.get('what');
            for (String k : w.keySet()) whatTxt.add(k + (n > 1 ? ' (' + w.get(k) + ')' : ''));
            List<Object> choices = new List<Object>{
                new Map<String, Object>{ 'value' => 'add', 'label' => 'Add alongside: they keep what they have and also get ' + agg.get('offer') },
                new Map<String, Object>{ 'value' => 'skip', 'label' => (n == 1 ? 'Skip this site' : 'Skip these ' + n + ' sites') + ': only the others get ' + agg.get('offer') } };
            if (ownN > 0) choices.add(new Map<String, Object>{ 'value' => 'replace', 'label' => 'Replace: remove their own ' + (ownN == 1 ? 'line' : 'lines') + ' and add ' + agg.get('offer')
                + (grpN > 0 ? ' (the ' + grpN + ' covered by a quote group line are skipped)' : '') + '. Undo removes what the plan added but does not bring the removed lines back' });
            Map<String, Object> prev = oldQ.get(offerId);
            String answer = prev == null ? null : (String) prev.get('answer');
            if (answer == 'replace' && ownN == 0) answer = null;
            questions.add(new Map<String, Object>{ 'id' => 'x' + String.valueOf(offerId).right(6), 'kind' => 'existing', 'offerId' => offerId, 'lines' => agg.get('lines'),
                'label' => n + ' of the ' + agg.get('sites') + ' sites for ' + agg.get('offer') + ' already ' + (n == 1 ? 'has ' : 'have ') + String.join(whatTxt, ', ') + ' · ' + String.join((List<String>) agg.get('sources'), ', '),
                'choices' => choices, 'answer' => answer, 'hint' => 'Choose what happens to the sites that already have this kind of product.' });
        }

        // apply each line's choice to its sites
        for (Object o : lines) {
            Map<String, Object> l = (Map<String, Object>) o;
            List<Object> base = (List<Object>) l.get('allMemberIds');
            Map<String, Object> ex = (Map<String, Object>) l.get('existing');
            String mode = null;
            if (ex != null) for (Object qo : questions) { Map<String, Object> q = (Map<String, Object>) qo; if (q.get('kind') == 'existing' && ((List<Object>) q.get('lines')).contains(l.get('key'))) mode = (String) q.get('answer'); }
            l.put('existingMode', mode);
            l.remove('replaceRootIds');
            if (ex == null || mode == null || mode == 'add') { l.put('memberIds', new List<Object>(base)); continue; }
            Set<Object> drop = new Set<Object>((List<Object>) ex.get('viaGroup'));
            if (mode == 'skip') drop.addAll((List<Object>) ex.get('own'));
            List<Object> keep = new List<Object>();
            for (Object m : base) if (!drop.contains(m)) keep.add(m);
            l.put('memberIds', keep);
            if (mode == 'replace') l.put('replaceRootIds', ex.get('ownRootIds'));
        }
    }

    static Boolean sameKind(QuoteLineItem q, Product2 offer) {
        if (q.Product2Id == offer.Id) return true;
        return String.isNotBlank(offer.Family) && offer.Family != 'None' && q.Product2.Family == offer.Family;
    }

    public static Integer openQuestions(Map<String, Object> payload) {
        Integer n = 0;
        for (Object o : (List<Object>) payload.get('questions')) if (((Map<String, Object>) o).get('answer') == null) n++;
        return n;
    }

    /** "15 new", or "15 new (14 to create)" when some new sites only asked for services that are left out. */
    static String newSitesText(Map<String, Object> payload) {
        Integer all = ((List<Object>) payload.get('newSites')).size();
        Set<String> needed = new Set<String>();
        for (Object o : (List<Object>) payload.get('lines')) {
            Map<String, Object> l = (Map<String, Object>) o;
            if (l.get('leave') != true) for (Object n : (List<Object>) l.get('newRows')) needed.add(String.valueOf(n));
        }
        Integer make = 0;
        for (Object o : (List<Object>) payload.get('newSites')) if (needed.contains(String.valueOf(((Map<String, Object>) o).get('n')))) make++;
        return all + ' new' + (make < all ? ' (' + make + ' to create)' : '');
    }

    /** The card facts after answers. */
    public static List<Object> facts(Map<String, Object> payload) {
        List<Object> facts = new List<Object>{
            payload.get('rows') + ' rows read from ' + payload.get('fileName'),
            payload.get('onQuote') + ' on the quote · ' + newSitesText(payload) + ' · ' + ((List<Object>) payload.get('needInput')).size() + ' need your input',
            offersFact((List<Object>) payload.get('lines')) };
        Integer open = openQuestions(payload);
        facts.add(open == 0 ? 'All choices made' : open + ' item' + (open == 1 ? ' needs' : 's need') + ' your choice');
        return facts;
    }
}
