/**
 * Harness adapter: answers that ESM works out in a scratch working cart, then discards; nothing reaches the quote.
 *   offers         (ground)  several offers by name, for Compare offers
 *   required       (ground)  required settings of an offer with no default and not given: one question with its choices
 *   price          (try)     Price an offer: ESM prices the offer with the settings given, once per value of the setting varied
 *                            ("24, 36 and 48 months"), monthly, one-time and contract value side by side
 *   whatIf         (try)     What if: the result of Change a setting's try (ESM's working cart, its rules and its price), as before and after
 *   compare        (try)     Compare offers: each offer priced with its settings and its included components, side by side, differences marked
 * The engine discards every working cart these open (EsmHarness.track), whether the answer succeeds or not.
 */
public with sharing class EsmHA_Answer implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'offers') return offers(quoteId, input);
        if (op == 'required') return required(input);
        if (op == 'price') return price(quoteId, input);
        if (op == 'whatIf') return whatIf(input);
        if (op == 'compare') return compare(quoteId, input);
        if (op == 'where') return whereFor(quoteId, str(input.get('sites')), ctx);
        if (op == 'templates') return templates(quoteId, input);
        if (op == 'compareTemplates') return compareTemplates(quoteId, input);
        if (op == 'proposal') return proposal(quoteId, str(input.get('by')));
        throw new EsmHarness.HarnessException('EsmHA_Answer has no operation ' + op);
    }

    /* ================================================================== grounding */

    /** Several offers from words ("Business Internet Pro, Business Internet Essential"): each found, or a question for the unclear one. */
    Map<String, Object> offers(String quoteId, Map<String, Object> input) {
        List<String> words = new List<String>();
        for (String w : String.valueOf(input.get('offers') == null ? '' : input.get('offers')).split('\\s*(,|;|\\band\\b|\\bvs\\.?\\b|\\bversus\\b|\\bor\\b)\\s*')) if (String.isNotBlank(w)) words.add(w.trim());
        if (words.size() < 2) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Add', 'input' => 'offers', 'prompt' => 'Which offers should be compared? Name two or three.', 'options' => new List<Object>() } } };
        List<Object> found = new List<Object>();
        for (String w : words) {
            Map<String, Object> o = EsmHA_Ground.offer(quoteId, w, 'offers', false);
            if (o.get('questions') != null) return o;
            found.add(o);
            if (found.size() == 3) break;
        }
        return new Map<String, Object>{ 'offers' => found };
    }

    /** Required settings with no default and not given: asked as one question each (the first is enough to go on). */
    Map<String, Object> required(Map<String, Object> input) {
        Map<String, Object> offer = EsmHA_Offer.mapOf(input.get('offer')), chosen = EsmHA_Offer.mapOf(EsmHA_Offer.mapOf(input.get('settings')).get('chosen'));
        if (offer.get('id') == null) return new Map<String, Object>();
        String vary = str(input.get('vary'));
        for (EsmCwSettings.Setting s : E.settingsOf((Id) String.valueOf(offer.get('id')))) {
            if (String.isNotBlank(s.defaultValue) || chosen.containsKey(s.code) || s.values.isEmpty()) continue;
            if (vary != null && s.label.toLowerCase().contains(vary.toLowerCase())) continue;
            List<Object> opts = new List<Object>();
            for (String v : s.values) opts.add(new Map<String, Object>{ 'label' => v, 'value' => (String.isBlank(str(input.get('settingsText'))) ? '' : str(input.get('settingsText')) + '; ') + s.label + ' = ' + v });
            return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'settings', 'prompt' => offer.get('name') + ' needs a ' + s.label + ' to be priced. Which one?', 'options' => opts } } };
        }
        return new Map<String, Object>{ 'ok' => true };
    }

    /* ================================================================== Price an offer */

    Map<String, Object> price(String quoteId, Map<String, Object> input) {
        Map<String, Object> offer = EsmHA_Offer.mapOf(input.get('offer')), settings = EsmHA_Offer.mapOf(input.get('settings'));
        String hostId = host(quoteId);
        Scratch s = new Scratch(hostId, offer);
        s.setAll(EsmHA_Offer.mapOf(settings.get('chosen')), EsmHA_Offer.mapOf(settings.get('owner')), false);
        String varyWords = str(input.get('vary'));
        List<String> asked = listOf(input.get('values'));
        List<Object> rows = new List<Object>();
        String varyLabel = null;
        if (varyWords != null && !asked.isEmpty()) {
            Found f = s.findSetting(varyWords);
            if (f == null) throw new EsmHarness.HarnessException(offer.get('name') + ' has no setting like "' + varyWords + '". Its settings: ' + String.join(s.labels(), ', ') + '.');
            varyLabel = f.setting.label;
            Boolean isTerm = isTerm(varyLabel);
            Found t = isTerm ? null : s.findSetting('term');
            for (String a : asked) {
                String v = match(a, f.setting.values);
                if (v == null) { rows.add(new Map<String, Object>{ 'option' => a, 'note' => 'not offered (' + String.join(f.setting.values, ', ') + ')' }); continue; }
                s.set(f, v, true);
                // contract value over the contract term: the value asked for when it is the term, else the offer's term
                rows.add(s.row(v, isTerm ? months(v) : (t == null ? null : months(s.valueOf(t)))));
            }
        } else {
            s.price();
            Found t = s.findSetting('term');
            String term = t == null ? null : s.valueOf(t);
            rows.add(s.row(term == null ? 'With its settings' : term, months(term)));
        }
        List<Object> facts = new List<Object>{ 'Priced by ESM; nothing was added to a quote' };
        if (String.isBlank(quoteId)) facts.add(onPriceList(hostId));
        if (!EsmHA_Offer.mapOf(settings.get('chosen')).isEmpty()) facts.add('Settings: ' + settings.get('label'));

        // the other settings it was priced with, as a list the card shows (not a sentence)
        List<Object> used = new List<Object>();
        Map<String, String> vNow = s.values();
        for (String k : vNow.keySet()) if (k != varyLabel && !HIDDEN.contains(k.toLowerCase())) used.add(new Map<String, Object>{ 'label' => k, 'value' => vNow.get(k) });
        return new Map<String, Object>{ 'title' => offer.get('name') + (varyLabel == null ? '' : ' by ' + varyLabel), 'offer' => offer.get('name'), 'count' => rows.size(), 'rows' => rows, 'facts' => facts, 'settingsUsed' => used,
            'next' => quoteId == null ? null : addNext(quoteId, String.valueOf(offer.get('name')), str(settings.get('label'))) };
    }

    /* ================================================================== What if */

    /** The try of Change a setting has priced the change in a working cart (the engine discards it): before and after, said as a what-if. */
    Map<String, Object> whatIf(Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart')), setting = EsmHA_Offer.mapOf(input.get('setting'));
        if (cart.get('nothingToDo') == true) return new Map<String, Object>{ 'title' => String.valueOf(cart.get('title')).replace('Nothing to change: ', 'Already so: '), 'rows' => new List<Object>(), 'facts' => new List<Object>{ 'Nothing would change.' } };
        Map<String, Object> chosen = EsmHA_Offer.mapOf(setting.get('chosen')), labels = EsmHA_Offer.mapOf(setting.get('labels'));
        String code = chosen.isEmpty() ? null : new List<String>(chosen.keySet())[0];
        String after = code == null ? null : String.valueOf(chosen.get(code)), label = code == null ? 'the setting' : String.valueOf(labels.get(code));
        // what the lines have now (the first line that changes)
        String before = null;
        if (cart.get('targets') instanceof List<Object>) for (Object o : (List<Object>) cart.get('targets')) { Object b = EsmHA_Offer.mapOf(EsmHA_Offer.mapOf(o).get('before')).get(code); if (b != null) { before = String.valueOf(b); break; } }
        Decimal mb = dec(cart.get('monthlyBefore')), ma = dec(cart.get('monthlyAfter')), ob = dec(cart.get('oneTimeBefore')), oa = dec(cart.get('oneTimeAfter'));
        // contract value only over a contract term (the setting changed when it is the term)
        Integer monB = isTerm(label) ? months(before) : null, monA = isTerm(label) ? months(after) : null;
        List<Object> rows = new List<Object>{
            new Map<String, Object>{ 'option' => 'Now' + (before == null ? '' : ': ' + before), 'monthly' => mb, 'oneTime' => ob, 'contractValue' => monB == null ? null : mb * monB + ob },
            new Map<String, Object>{ 'option' => 'If ' + after, 'monthly' => ma, 'oneTime' => oa, 'contractValue' => monA == null ? null : ma * monA + oa } };
        List<Object> facts = new List<Object>();
        facts.add('Monthly ' + EsmHA_Offer.money(mb) + ' → ' + EsmHA_Offer.money(ma) + ' (' + signed(ma - mb) + pct(ma - mb, mb) + ')');
        if (monB != null && monA != null) {
            Decimal cb = mb * monB + ob, ca = ma * monA + oa;
            facts.add('Contract value ' + EsmHA_Offer.money(cb) + ' → ' + EsmHA_Offer.money(ca) + ' (' + signed(ca - cb) + pct(ca - cb, cb) + ') over ' + monB + ' → ' + monA + ' months');
        }
        if (oa != ob) facts.add('One-time ' + EsmHA_Offer.money(ob) + ' → ' + EsmHA_Offer.money(oa));
        if (cart.get('byRule') != null && Integer.valueOf(String.valueOf(cart.get('byRule'))) > 0) facts.add('ESM\'s rules would also change ' + cart.get('byRule') + ' related setting(s)');
        facts.add('Worked out by ESM; the quote has not changed');
        return new Map<String, Object>{ 'title' => 'What if ' + label + ' were ' + after + ' on ' + cart.get('offer'), 'offer' => cart.get('offer'), 'rows' => rows, 'facts' => facts,
            'monthlyDelta' => ma - mb, 'locations' => cart.get('locations'),
            'next' => new Map<String, Object>{ 'label' => 'Apply this', 'capability' => 'Change_Setting', 'inputs' => new Map<String, Object>{ 'offer' => cart.get('offer'), 'setting' => label + ' = ' + after, 'sites' => input.get('sites') } } };
    }

    /* ================================================================== Compare offers */

    Map<String, Object> compare(String quoteId, Map<String, Object> input) {
        List<Object> offers = input.get('offers') instanceof List<Object> ? (List<Object>) input.get('offers') : new List<Object>();
        String hostId = host(quoteId);
        List<Map<String, Object>> cols = new List<Map<String, Object>>();
        for (Object o : offers) {
            Map<String, Object> offer = EsmHA_Offer.mapOf(o);
            Scratch s = new Scratch(hostId, offer);
            s.price();
            Map<String, Object> col = s.row(String.valueOf(offer.get('name')), null);
            col.put('settings', s.values());
            col.put('includes', s.components());
            cols.add(col);
        }
        // the settings of all of them, one row each; a difference is marked
        List<String> keys = new List<String>();
        for (Map<String, Object> c : cols) for (String k : ((Map<String, String>) c.get('settings')).keySet()) if (!keys.contains(k)) keys.add(k);
        // laid out as the compare screen sellers know: Pricing, Service details, Contract, Included products, Details
        List<Object> rows = new List<Object>();
        rows.add(compareRow('Monthly', cols, 'monthly')); ((Map<String, Object>) rows[0]).put('section', 'Pricing');
        rows.add(compareRow('One-time', cols, 'oneTime')); ((Map<String, Object>) rows[1]).put('section', 'Pricing');
        List<Object> contract = new List<Object>(), service = new List<Object>();
        for (String k : keys) {
            if (HIDDEN.contains(k.toLowerCase())) continue;
            Map<String, Object> r = new Map<String, Object>{ 'option' => k };
            Set<String> seen = new Set<String>();
            for (Integer i = 0; i < cols.size(); i++) { String v = ((Map<String, String>) cols[i].get('settings')).get(k); r.put('offer' + (i + 1), v == null ? '—' : v); seen.add(v); }
            r.put('differs', seen.size() > 1);
            Boolean isContract = isTerm(k) || k.toLowerCase().contains('contract') || k.toLowerCase().contains('payment') || k.toLowerCase().contains('charges') || k.toLowerCase().contains('delivery');
            r.put('section', isContract ? 'Contract and installation' : 'Service details');
            (isContract ? contract : service).add(r);
        }
        rows.addAll(service); rows.addAll(contract);
        // each component on its own row: Included in one offer, not in another
        List<String> parts = new List<String>();
        for (Map<String, Object> c : cols) for (String p : (List<String>) c.get('includes')) if (!parts.contains(p)) parts.add(p);
        for (String p : parts) {
            Map<String, Object> r = new Map<String, Object>{ 'option' => p, 'section' => 'Included products' };
            Set<Boolean> seen = new Set<Boolean>();
            for (Integer i = 0; i < cols.size(); i++) { Boolean has = ((List<String>) cols[i].get('includes')).contains(p); r.put('offer' + (i + 1), has ? 'Included' : '—'); seen.add(has); }
            r.put('differs', seen.size() > 1);
            rows.add(r);
        }
        // the catalog's details of each offer
        List<Id> ids = new List<Id>(); for (Object o : offers) ids.add((Id) String.valueOf(EsmHA_Offer.mapOf(o).get('id')));
        Map<Id, Product2> prod = new Map<Id, Product2>([SELECT Id, ProductCode, Description, vlocity_cmt__SellingStartDate__c FROM Product2 WHERE Id IN :ids WITH USER_MODE]);
        for (String d : new List<String>{ 'Product code', 'Selling start', 'Description' }) {
            Map<String, Object> r = new Map<String, Object>{ 'option' => d, 'section' => 'Details' };
            for (Integer i = 0; i < ids.size(); i++) {
                Product2 p = prod.get(ids[i]);
                Object v = p == null ? null : (d == 'Product code' ? (Object) p.ProductCode : d == 'Selling start' ? (Object) (p.vlocity_cmt__SellingStartDate__c == null ? null : p.vlocity_cmt__SellingStartDate__c.formatGmt('d MMM yyyy')) : (Object) (p.Description == null ? null : p.Description.abbreviate(160)));
                r.put('offer' + (i + 1), v == null ? '—' : String.valueOf(v));
            }
            rows.add(r);
        }
        List<String> names = new List<String>(); for (Map<String, Object> c : cols) names.add(String.valueOf(c.get('option')));
        // for the sites named: on how many each can go (ESM's eligibility; a site that has it already can take another) and what that comes to
        Map<String, Object> place = EsmHA_Offer.mapOf(input.get('sites'));
        Integer total = place.get('locations') == null ? 0 : Integer.valueOf(place.get('locations'));
        String whereLabel = place.get('label') == null ? null : String.valueOf(place.get('label'));
        String whereWords = str(input.get('siteWords'));
        List<Object> forSites = new List<Object>();
        if (total > 0 && String.isNotBlank(quoteId)) {
            Map<String, Object> canRow = new Map<String, Object>{ 'option' => 'Sites it can go on', 'section' => 'For ' + whereLabel };
            Map<String, Object> mRow = new Map<String, Object>{ 'option' => 'Monthly, those sites', 'section' => 'For ' + whereLabel };
            Map<String, Object> oRow = new Map<String, Object>{ 'option' => 'One-time, those sites', 'section' => 'For ' + whereLabel };
            Set<String> seenCan = new Set<String>(), seenM = new Set<String>();
            for (Integer i = 0; i < offers.size(); i++) {
                Map<String, Object> el = new Map<String, Object>();
                try { el = new EsmHA_Offer().run('eligible', new Map<String, Object>{ 'quoteId' => quoteId, 'offer' => offers[i], 'sites' => place }, null); } catch (Exception e) { el.put('error', e.getMessage()); }
                Integer ok = el.get('nothingToDo') == true ? 0 : (el.get('locations') == null ? 0 : Integer.valueOf(el.get('locations')));
                Integer have = el.get('already') instanceof List<Object> ? ((List<Object>) el.get('already')).size() : 0;
                String can = el.containsKey('error') ? 'Could not check' : ok + ' of ' + total + (have > 0 ? ' (' + (have == ok ? (have == 1 ? 'it has' : 'all ' + have + ' have') : have + (have == 1 ? ' has' : ' have')) + ' it already; this adds another)' : '') + (el.get('ineligible') != null && Integer.valueOf(el.get('ineligible')) > 0 ? ' · ' + el.get('reasons') : '');
                canRow.put('offer' + (i + 1), can); seenCan.add(can);
                Decimal m = dec(cols[i].get('monthly')) * ok, o = dec(cols[i].get('oneTime')) * ok;
                mRow.put('offer' + (i + 1), EsmHA_Offer.money(m)); oRow.put('offer' + (i + 1), EsmHA_Offer.money(o)); seenM.add(String.valueOf(m));
                cols[i].put('sitesOk', ok);
            }
            canRow.put('differs', seenCan.size() > 1); mRow.put('differs', seenM.size() > 1); oRow.put('differs', seenM.size() > 1);
            forSites.add(canRow); forSites.add(mRow); forSites.add(oRow);
            forSites.addAll(rows); rows = forSites;
        }
        List<Object> adds = new List<Object>();
        for (String n : names) {
            Map<String, Object> a = total > 0 && whereWords != null
                ? new Map<String, Object>{ 'label' => 'Add to ' + whereLabel, 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => n, 'sites' => whereWords } }
                : addNext(quoteId, n, null);
            a.put('offer', n); adds.add(a);
        }
        Integer differ = 0; for (Object r : rows) if (EsmHA_Offer.mapOf(r).get('differs') == true) differ++;
        return new Map<String, Object>{ 'title' => 'Compare ' + String.join(names, ' · ') + (total > 0 ? ' for ' + whereLabel : ''), 'offers' => names, 'rows' => rows, 'layout' => 'compare', 'differences' => differ,
            'adds' => quoteId == null ? null : adds,
            'facts' => new List<Object>{ 'Each priced by ESM with its standard settings' + (total > 0 ? ', a site, then for the ' + total + ' site' + (total == 1 ? '' : 's') + ' it can go on' : '') + '; nothing was added to a quote', differ + ' difference' + (differ == 1 ? '' : 's'), String.isBlank(quoteId) ? onPriceList(hostId) : null } };
    }
    /** The sites a comparison is for ("all Retail Store sites"), found on the open quote; nothing when none were named. */
    Map<String, Object> whereFor(String quoteId, String words, EsmHarness.Context ctx) {
        if (String.isBlank(words) || String.isBlank(quoteId)) return new Map<String, Object>{ 'none' => true };
        return EsmHA_Ground.sites(quoteId, words, 'sites', ctx);
    }
    static String onPriceList(String hostId) {
        for (Quote q : [SELECT Pricebook2.Name FROM Quote WHERE Id = :hostId WITH USER_MODE]) return 'Priced on the ' + (q.Pricebook2 == null ? 'standard' : q.Pricebook2.Name) + ' price list; a customer\'s own prices show when you ask on their quote';
        return null;
    }
    /** Add to this quote: straight on (quick add) when the quote has no site list or one site; with several sites, Add products opens to pick them. */
    static Map<String, Object> addNext(String quoteId, String offer, String settings) {
        if (String.isBlank(quoteId)) return new Map<String, Object>{ 'label' => 'Add to this quote', 'ask' => 'Add ' + offer + ' to the quote' };
        Integer n = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE];
        if (n <= 1) { Map<String, Object> inputs = new Map<String, Object>{ 'offer' => offer }; if (String.isNotBlank(settings)) inputs.put('settings', settings);
            return new Map<String, Object>{ 'label' => 'Add to this quote', 'capability' => 'Quick_Add_Offer', 'inputs' => inputs }; }
        // sites were not asked about: it goes on the quote itself, as in the native ESM app; sites remain a second choice
        Map<String, Object> ins = new Map<String, Object>{ 'offer' => offer, 'placement' => 'quote' }; if (String.isNotBlank(settings)) ins.put('settings', settings);
        return new Map<String, Object>{ 'label' => 'Add to the quote', 'capability' => 'Quick_Add_Offer', 'inputs' => ins,
            'alt' => new Map<String, Object>{ 'label' => 'or add to sites', 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => offer } } };
    }
    /** Settings that mean nothing to a seller, left out of a comparison. */
    static final Set<String> HIDDEN = new Set<String>{ 'tangible' };
    static Map<String, Object> compareRow(String label, List<Map<String, Object>> cols, String key) {
        Map<String, Object> r = new Map<String, Object>{ 'option' => label };
        Set<String> seen = new Set<String>();
        for (Integer i = 0; i < cols.size(); i++) { Object v = cols[i].get(key); r.put('offer' + (i + 1), v == null ? '—' : EsmHA_Offer.money(dec(v))); seen.add(String.valueOf(v)); }
        r.put('differs', seen.size() > 1);
        return r;
    }


    /* ================================================================== Compare templates */

    /** Several cart templates from words: each found among the approved templates for the quote's price list, or a question. */
    Map<String, Object> templates(String quoteId, Map<String, Object> input) {
        String hostId = host(quoteId);
        List<Map<String, Object>> all = E.templates(hostId, null);
        List<String> names = new List<String>(); for (Map<String, Object> t : all) names.add(String.valueOf(t.get('name')));
        List<String> words = new List<String>();
        // whole template names first (a name may itself contain "and" or a dash), longest first; then what is left, split
        String rest = ' ' + String.valueOf(input.get('templates') == null ? '' : input.get('templates')) + ' ';
        List<String> byLength = new List<String>(names);
        for (Integer i = 0; i < byLength.size(); i++) for (Integer j = i + 1; j < byLength.size(); j++) if (byLength[j].length() > byLength[i].length()) { String x = byLength[i]; byLength[i] = byLength[j]; byLength[j] = x; }
        for (String n : byLength) { Integer at = rest.toLowerCase().indexOf(n.toLowerCase()); if (at >= 0 && !words.contains(n)) { words.add(n); rest = rest.substring(0, at) + ' , ' + rest.substring(at + n.length()); } }
        rest = rest.replaceAll('(?i)\\b(compare|templates?|the|cart)\\b', ' ');
        // in the order the person named them
        String said = String.valueOf(input.get('templates') == null ? '' : input.get('templates')).toLowerCase();
        for (Integer i = 0; i < words.size(); i++) for (Integer j = i + 1; j < words.size(); j++) if (said.indexOf(words[j].toLowerCase()) >= 0 && said.indexOf(words[j].toLowerCase()) < said.indexOf(words[i].toLowerCase())) { String x = words[i]; words[i] = words[j]; words[j] = x; }
        if (words.size() < 2) for (String w : rest.split('\\s*(,|;|\\band\\b|\\bvs\\.?\\b|\\bversus\\b|\\bwith\\b)\\s*'))
            if (String.isNotBlank(w) && w.trim().length() > 2 && Pattern.matches('.*[A-Za-z].*', w.trim()) && !Pattern.matches('(?i)(the )?(two|2|three|3|both)?( cart)? templates?', w.trim())) words.add(w.trim());
        if (words.size() < 2) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Add', 'input' => 'templates',
            'prompt' => 'Which templates should be compared? Name two or three: ' + String.join(names, ', ') + '.', 'options' => new List<Object>() } } };
        List<Object> found = new List<Object>();
        for (String w : words) {
            Map<String, Object> hit = null; List<Map<String, Object>> near = new List<Map<String, Object>>();
            for (Map<String, Object> t : all) {
                String n = String.valueOf(t.get('name'));
                if (n.equalsIgnoreCase(w)) hit = t; else if (n.toLowerCase().contains(w.toLowerCase()) || w.toLowerCase().contains(n.toLowerCase())) near.add(t);
            }
            if (hit == null && near.size() == 1) hit = near[0];
            if (hit == null) {
                List<Object> opts = new List<Object>();
                for (Map<String, Object> t : (near.isEmpty() ? all : near)) opts.add(new Map<String, Object>{ 'label' => t.get('name'), 'value' => String.valueOf(input.get('templates')).replace(w, String.valueOf(t.get('name'))) });
                return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'templates', 'prompt' => 'Which template is "' + w + '"?', 'options' => opts } } };
            }
            found.add(new Map<String, Object>{ 'id' => hit.get('id'), 'name' => hit.get('name') });
            if (found.size() == 3) break;
        }
        return new Map<String, Object>{ 'templates' => found };
    }

    /** The templates side by side, as the compare screen: totals, what each contains with its prices, the settings, and the details. */
    Map<String, Object> compareTemplates(String quoteId, Map<String, Object> input) {
        List<Object> picked = input.get('templates') instanceof List<Object> ? (List<Object>) input.get('templates') : new List<Object>();
        Map<String, Map<String, Object>> byId = new Map<String, Map<String, Object>>();
        for (Map<String, Object> t : E.templates(host(quoteId), null)) byId.put(String.valueOf(t.get('id')), t);
        List<Map<String, Object>> cols = new List<Map<String, Object>>();
        for (Object o : picked) { Map<String, Object> t = byId.get(String.valueOf(EsmHA_Offer.mapOf(o).get('id'))); if (t != null) cols.add(t); }
        if (cols.size() < 2) throw new EsmHarness.HarnessException('Two templates are needed to compare.');
        List<Object> rows = new List<Object>();
        rows.add(tRow('Monthly total', 'Pricing', cols, 'recurring', true));
        rows.add(tRow('One-time total', 'Pricing', cols, 'oneTime', true));
        // every product in any of them: in it (with quantity and price) or not
        List<String> products = new List<String>(); Map<String, Map<String, Object>> lineOf = new Map<String, Map<String, Object>>();
        for (Integer i = 0; i < cols.size(); i++) for (Object l : listOrEmpty(cols[i].get('products'))) {
            Map<String, Object> m = EsmHA_Offer.mapOf(l); String n = String.valueOf(m.get('name'));
            if (!products.contains(n)) products.add(n);
            lineOf.put(i + '|' + n, m);
        }
        Map<String, Object> count = new Map<String, Object>{ 'option' => 'Products', 'section' => 'Pricing' }; Set<Integer> counts = new Set<Integer>();
        for (Integer i = 0; i < cols.size(); i++) { Integer n = listOrEmpty(cols[i].get('products')).size(); count.put('offer' + (i + 1), String.valueOf(n)); counts.add(n); }
        count.put('differs', counts.size() > 1); rows.add(count);
        List<String> settings = new List<String>();
        for (String n : products) {
            Map<String, Object> r = new Map<String, Object>{ 'option' => n, 'section' => 'What it contains' }; Set<String> seen = new Set<String>();
            for (Integer i = 0; i < cols.size(); i++) {
                Map<String, Object> m = lineOf.get(i + '|' + n);
                String v = m == null ? '—' : 'Included' + (dec(m.get('quantity')) > 1 ? ' ×' + dec(m.get('quantity')).stripTrailingZeros() : '') + ' · ' + EsmHA_Offer.money(dec(m.get('recurring'))) + '/mo' + (dec(m.get('oneTime')) > 0 ? ' · ' + EsmHA_Offer.money(dec(m.get('oneTime'))) + ' one-time' : '');
                r.put('offer' + (i + 1), v); seen.add(v);
                if (m != null) for (Object op : listOrEmpty(m.get('options'))) { String lab = String.valueOf(EsmHA_Offer.mapOf(op).get('label')); if (!HIDDEN.contains(lab.toLowerCase()) && !settings.contains(lab)) settings.add(lab); }
            }
            r.put('differs', seen.size() > 1); rows.add(r);
        }
        for (String lab : settings) {
            if (rows.size() > 60) break;
            // the same setting across each template's products (speed, term, calling plan...), the values it has in each
            Map<String, Object> r = new Map<String, Object>{ 'option' => lab, 'section' => 'Settings' }; Set<String> seen = new Set<String>();
            for (Integer i = 0; i < cols.size(); i++) {
                List<String> vs = new List<String>();
                for (Object l : listOrEmpty(cols[i].get('products'))) for (Object op : listOrEmpty(EsmHA_Offer.mapOf(l).get('options'))) {
                    Map<String, Object> o = EsmHA_Offer.mapOf(op);
                    if (String.valueOf(o.get('label')) == lab && o.get('value') != null && !vs.contains(String.valueOf(o.get('value')))) vs.add(String.valueOf(o.get('value')));
                }
                String v = vs.isEmpty() ? '—' : String.join(vs, ' / ');
                r.put('offer' + (i + 1), v); seen.add(v);
            }
            r.put('differs', seen.size() > 1); rows.add(r);
        }
        for (String d : new List<String>{ 'Category', 'Description', 'Promotions' }) {
            Map<String, Object> r = new Map<String, Object>{ 'option' => d, 'section' => 'Details' };
            for (Integer i = 0; i < cols.size(); i++) {
                Object v = d == 'Category' ? cols[i].get('category') : d == 'Description' ? cols[i].get('description') : null;
                if (d == 'Promotions') { List<String> ps = new List<String>(); for (Object p : listOrEmpty(cols[i].get('promotions'))) ps.add(String.valueOf(p instanceof Map<String, Object> ? EsmHA_Offer.mapOf(p).get('name') : p)); v = ps.isEmpty() ? null : String.join(ps, ', '); }
                r.put('offer' + (i + 1), v == null || String.isBlank(String.valueOf(v)) ? '—' : String.valueOf(v));
            }
            rows.add(r);
        }
        List<String> names = new List<String>(); for (Map<String, Object> c : cols) names.add(String.valueOf(c.get('name')));
        List<Object> adds = new List<Object>();
        for (String n : names) adds.add(new Map<String, Object>{ 'offer' => n, 'label' => 'Apply to this quote', 'capability' => 'Apply_Template', 'inputs' => new Map<String, Object>{ 'template' => n } });
        Integer differ = 0; for (Object r : rows) if (EsmHA_Offer.mapOf(r).get('differs') == true) differ++;
        Decimal m0 = dec(cols[0].get('recurring')), m1 = dec(cols[1].get('recurring')), o0 = dec(cols[0].get('oneTime')), o1 = dec(cols[1].get('oneTime'));
        List<Object> facts = new List<Object>{
            names[0] + ' is ' + EsmHA_Offer.money((m0 - m1).abs()) + ' a month ' + (m0 >= m1 ? 'more' : 'less') + ' than ' + names[1] + ', and ' + EsmHA_Offer.money((o0 - o1).abs()) + ' one-time ' + (o0 >= o1 ? 'more' : 'less'),
            'Template prices per location, as approved; ESM reprices them on a quote with its promotions and discounts',
            differ + ' difference' + (differ == 1 ? '' : 's') };
        return new Map<String, Object>{ 'title' => 'Compare ' + String.join(names, ' · '), 'offers' => names, 'rows' => rows, 'layout' => 'compare', 'differences' => differ,
            'adds' => String.isBlank(quoteId) ? null : adds, 'facts' => facts };
    }
    static Map<String, Object> tRow(String label, String section, List<Map<String, Object>> cols, String key, Boolean money) {
        Map<String, Object> r = new Map<String, Object>{ 'option' => label, 'section' => section }; Set<String> seen = new Set<String>();
        for (Integer i = 0; i < cols.size(); i++) { String v = EsmHA_Offer.money(dec(cols[i].get(key))); r.put('offer' + (i + 1), v); seen.add(v); }
        r.put('differs', seen.size() > 1);
        return r;
    }
    static List<Object> listOrEmpty(Object o) { return o instanceof List<Object> ? (List<Object>) o : new List<Object>(); }


    /* ================================================================== Proposal */

    /**
     * The quote's pricing for a proposal, grouped four ways (by solution, by quote group, by town, by access), each group with its sites,
     * offers, monthly and one-time totals. A group line's price is spread over its sites, so towns and access add up to the quote.
     */
    Map<String, Object> proposal(String quoteId, String groupBy) {
        if (String.isBlank(quoteId)) throw new EsmHarness.HarnessException('Open the quote to build its proposal.');
        Quote q = [SELECT Name, Opportunity.Account.Name, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        Map<Id, List<vlocity_cmt__QuoteMember__c>> byGroup = new Map<Id, List<vlocity_cmt__QuoteMember__c>>();
        Map<Id, vlocity_cmt__QuoteMember__c> members = new Map<Id, vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__City__c, vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c
                                             WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE LIMIT 10000]) {
            members.put(m.Id, m);
            if (m.vlocity_cmt__QuoteGroupId__c != null) { if (!byGroup.containsKey(m.vlocity_cmt__QuoteGroupId__c)) byGroup.put(m.vlocity_cmt__QuoteGroupId__c, new List<vlocity_cmt__QuoteMember__c>()); byGroup.get(m.vlocity_cmt__QuoteGroupId__c).add(m); }
        }
        Map<String, Map<String, Map<String, Object>>> g = new Map<String, Map<String, Map<String, Object>>>{ 'solution' => new Map<String, Map<String, Object>>(), 'group' => new Map<String, Map<String, Object>>(), 'town' => new Map<String, Map<String, Object>>(), 'access' => new Map<String, Map<String, Object>>() };
        for (QuoteLineItem l : [SELECT Product2.Name, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name
                                FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 5000]) {
            Decimal m = dec(l.vlocity_cmt__EffectiveRecurringTotal__c), o = dec(l.vlocity_cmt__EffectiveOneTimeTotal__c);
            String offer = l.Product2.Name;
            List<vlocity_cmt__QuoteMember__c> sites = l.vlocity_cmt__QuoteGroupId__c != null ? (byGroup.containsKey(l.vlocity_cmt__QuoteGroupId__c) ? byGroup.get(l.vlocity_cmt__QuoteGroupId__c) : new List<vlocity_cmt__QuoteMember__c>())
                : l.vlocity_cmt__QuoteMemberId__c != null && members.containsKey(l.vlocity_cmt__QuoteMemberId__c) ? new List<vlocity_cmt__QuoteMember__c>{ members.get(l.vlocity_cmt__QuoteMemberId__c) } : new List<vlocity_cmt__QuoteMember__c>();
            String grp = l.vlocity_cmt__QuoteGroupId__c != null ? l.vlocity_cmt__QuoteGroupId__r.Name : l.vlocity_cmt__QuoteMemberId__c != null ? 'Sites not in a group' : 'On the quote (no site)';
            add(g.get('solution'), offer, offer, sites, m, o);
            add(g.get('group'), grp, offer, sites, m, o);
            if (sites.isEmpty()) { add(g.get('town'), 'On the quote (no site)', offer, sites, m, o); add(g.get('access'), 'On the quote (no site)', offer, sites, m, o); continue; }
            // spread over its sites, so towns and access add up to the quote
            Decimal n = sites.size(), mEach = m / n, oEach = o / n;
            for (vlocity_cmt__QuoteMember__c s0 : sites) {
                List<vlocity_cmt__QuoteMember__c> one = new List<vlocity_cmt__QuoteMember__c>{ s0 };
                add(g.get('town'), s0.vlocity_cmt__City__c == null ? 'No town' : s0.vlocity_cmt__City__c, offer, one, mEach, oEach);
                add(g.get('access'), s0.vlocity_cmt__BroadbandConnectionType__c == null ? 'Not checked' : s0.vlocity_cmt__BroadbandConnectionType__c, offer, one, mEach, oEach);
            }
        }
        Map<String, Object> groupings = new Map<String, Object>();
        for (String k : g.keySet()) {
            List<Map<String, Object>> rows = new List<Map<String, Object>>();
            for (Map<String, Object> r : g.get(k).values()) {
                r.put('monthly', ((Decimal) r.get('monthly')).setScale(2)); r.put('oneTime', ((Decimal) r.get('oneTime')).setScale(2));
                r.put('offers', String.join(new List<String>((Set<String>) r.remove('offerSet')), ', '));
                // each site once, even when it has several offers
                r.put('sites', ((Set<Id>) r.remove('siteSet')).size());
                rows.add(r);
            }
            // biggest monthly first
            for (Integer i = 0; i < rows.size(); i++) for (Integer j = i + 1; j < rows.size(); j++) if ((Decimal) rows[j].get('monthly') > (Decimal) rows[i].get('monthly')) { Map<String, Object> x = rows[i]; rows[i] = rows[j]; rows[j] = x; }
            List<Object> out = new List<Object>(); out.addAll(rows);
            groupings.put(k, out);
        }
        String gb = groupBy == null ? '' : groupBy.toLowerCase();
        String key = gb.contains('group') ? 'group' : gb.contains('town') || gb.contains('city') ? 'town' : gb.contains('access') ? 'access' : 'solution';
        Decimal tm = dec(q.vlocity_cmt__EffectiveRecurringTotal__c), tot = dec(q.vlocity_cmt__EffectiveOneTimeTotal__c);
        return new Map<String, Object>{ 'title' => 'Proposal: ' + q.Name, 'layout' => 'proposal', 'by' => key, 'groupings' => groupings, 'rows' => groupings.get(key),
            'customer' => q.Opportunity?.Account?.Name, 'quote' => q.Name, 'totalMonthly' => tm, 'totalOneTime' => tot, 'sites' => members.size(),
            'facts' => new List<Object>{ 'Quote total ' + EsmHA_Offer.money(tm) + ' a month and ' + EsmHA_Offer.money(tot) + ' one-time, ' + members.size() + ' sites',
                'A group line\'s price is shared equally by its sites when grouped by town or access', 'Prices as priced by ESM on the quote, with its promotions and discounts' } };
    }
    static void add(Map<String, Map<String, Object>> m, String key, String offer, List<vlocity_cmt__QuoteMember__c> sites, Decimal monthly, Decimal oneTime) {
        if (!m.containsKey(key)) m.put(key, new Map<String, Object>{ 'option' => key, 'siteSet' => new Set<Id>(), 'monthly' => 0, 'oneTime' => 0, 'offerSet' => new Set<String>() });
        Map<String, Object> r = m.get(key);
        for (vlocity_cmt__QuoteMember__c s0 : sites) ((Set<Id>) r.get('siteSet')).add(s0.Id);
        r.put('monthly', (Decimal) r.get('monthly') + monthly); r.put('oneTime', (Decimal) r.get('oneTime') + oneTime);
        ((Set<String>) r.get('offerSet')).add(offer);
    }

    /* ================================================================== the scratch working cart */

    /** Where a scratch working cart is opened: the quote asked about, or (on My day) the person's latest quote that can still change. */
    /* on My day: the person's latest quotes that can still change, newest first; the first one ESM can open a working cart on is kept */
    @TestVisible static List<String> hostCandidates;
    @TestVisible static String goodHost;
    public static String host(String quoteId) {
        if (String.isNotBlank(quoteId)) return quoteId;
        if (goodHost != null) return goodHost;
        hostCandidates = new List<String>();
        for (Quote q : [SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote' AND OwnerId = :UserInfo.getUserId() AND Status = 'Draft'
                        AND vlocity_cmt__PriceListId__c != null AND Pricebook2Id != null
                        AND Id NOT IN (SELECT vlocity_cmt__QuoteId__c FROM Order WHERE vlocity_cmt__QuoteId__c != null) WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 5]) hostCandidates.add(q.Id);
        if (!hostCandidates.isEmpty()) return hostCandidates[0];
        throw new EsmHarness.HarnessException('Open a quote first: ESM prices on a quote\'s price list.');
    }

    /** A scratch working cart on the host; on My day, a quote ESM refuses (for example one set up outside ESM) is skipped for the next one. */
    static String scratchCart(String hostId) {
        List<String> tries = new List<String>{ hostId };
        if (hostCandidates != null && hostCandidates.contains(hostId)) for (String c : hostCandidates) if (c != hostId) tries.add(c);
        Exception first;
        for (String h : tries) {
            try { String cart = E.createWorkingCart(h); if (hostCandidates != null && hostCandidates.contains(h)) goodHost = h; return cart; }
            catch (Exception e) { if (first == null) first = e; }
        }
        throw first;
    }

    class Found { EsmCwSettings.Setting setting; String lineId; }

    /** One offer in a scratch working cart: set settings, price, read the totals, the settings and the components. */
    class Scratch {
        String cartId, rootId; Map<String, Object> offer;
        Map<String, String> lineOfProduct = new Map<String, String>();
        Scratch(String hostId, Map<String, Object> offer) {
            this.offer = offer;
            // the offer on the host quote's price list (on My day the offer was found without a quote)
            String pbe = offer.get('pricebookEntryId') == null ? null : String.valueOf(offer.get('pricebookEntryId'));
            for (Quote h : [SELECT Pricebook2Id FROM Quote WHERE Id = :hostId WITH USER_MODE])
                for (PricebookEntry e : [SELECT Id FROM PricebookEntry WHERE Product2Id = :String.valueOf(offer.get('id')) AND Pricebook2Id = :h.Pricebook2Id AND IsActive = true WITH USER_MODE LIMIT 1]) pbe = e.Id;
            if (pbe == null) throw new EsmHarness.HarnessException(offer.get('name') + ' is not on the quote\'s price list.');
            cartId = scratchCart(hostId);
            EsmHarness.track(cartId);
            E.addProduct(cartId, pbe, false);
            for (QuoteLineItem l : [SELECT Id, Product2Id, vlocity_cmt__ParentItemId__c FROM QuoteLineItem WHERE QuoteId = :cartId WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 500]) {
                if (l.vlocity_cmt__ParentItemId__c == null && rootId == null) rootId = l.Id;
                if (!lineOfProduct.containsKey(String.valueOf(l.Product2Id))) lineOfProduct.put(String.valueOf(l.Product2Id), l.Id);
            }
            if (rootId == null) throw new EsmHarness.HarnessException('ESM did not add ' + offer.get('name') + ' to a working cart.');
        }
        void setAll(Map<String, Object> chosen, Map<String, Object> owner, Boolean priceAtEnd) {
            List<String> codes = new List<String>(chosen.keySet());
            for (Integer i = 0; i < codes.size(); i++) {
                String line = lineOfProduct.get(String.valueOf(owner.get(codes[i])));
                E.setBundleAttribute(cartId, rootId, line == null ? rootId : line, codes[i], String.valueOf(chosen.get(codes[i])), priceAtEnd && i == codes.size() - 1);
            }
        }
        void price() { E.priceCart(cartId); }
        /** The setting asked about, on the offer or one of its components. */
        Found findSetting(String words) {
            String w = words.toLowerCase().replace('commitment', 'term').replace('period', 'term');
            for (String pid : lineOfProduct.keySet()) for (EsmCwSettings.Setting st : E.settingsOf((Id) pid))
                if (st.label.toLowerCase().contains(w) || w.contains(st.label.toLowerCase()) || (w.contains('term') && st.label.toLowerCase().contains('term'))) { Found f = new Found(); f.setting = st; f.lineId = lineOfProduct.get(pid); return f; }
            return null;
        }
        void set(Found f, String value, Boolean doPrice) { E.setBundleAttribute(cartId, rootId, f.lineId, f.setting.code, value, doPrice); }
        String valueOf(Found f) { return values().get(f.setting.label); }
        Map<String, Object> row(String option, Integer months) {
            Decimal m = 0, o = 0;
            for (QuoteLineItem l : [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) { m += dec(l.vlocity_cmt__EffectiveRecurringTotal__c); o += dec(l.vlocity_cmt__EffectiveOneTimeTotal__c); }
            return new Map<String, Object>{ 'option' => option, 'monthly' => m, 'oneTime' => o, 'contractValue' => months == null || months == 0 ? null : m * months + o };
        }
        /** Every visible setting with its value now, by label (the offer's and its components'). */
        Map<String, String> values() {
            Map<String, String> out = new Map<String, String>();
            Map<String, String> labelOf = new Map<String, String>();
            for (String pid : lineOfProduct.keySet()) for (EsmCwSettings.Setting st : E.settingsOf((Id) pid)) labelOf.put(st.code, st.label);
            for (QuoteLineItem l : [SELECT vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :cartId WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 500]) {
                if (String.isBlank(l.vlocity_cmt__AttributeSelectedValues__c)) continue;
                Map<String, Object> vals = (Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c);
                for (String k : vals.keySet()) if (labelOf.containsKey(k) && vals.get(k) != null && !out.containsKey(labelOf.get(k))) out.put(labelOf.get(k), String.valueOf(vals.get(k)));
            }
            return out;
        }
        List<String> labels() { return new List<String>(values().keySet()); }
        String defaultsText(String except) {
            List<String> parts = new List<String>();
            Map<String, String> v = values();
            for (String k : v.keySet()) if (k != except && !HIDDEN.contains(k.toLowerCase())) parts.add(k + ' ' + v.get(k));
            return parts.isEmpty() ? 'none' : String.join(parts, ', ');
        }
        /** The components ESM put in the bundle (included by default). */
        List<String> components() {
            List<String> out = new List<String>();
            for (QuoteLineItem l : [SELECT Product2.Name FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c != null WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 50])
                if (!out.contains(l.Product2.Name)) out.add(l.Product2.Name);
            return out;
        }
    }

    /* ================================================================== helpers */

    static Boolean isTerm(String label) { return label != null && (label.toLowerCase().contains('term') || label.toLowerCase().contains('commitment')) && !label.toLowerCase().contains('licence'); }
    /** The allowed value meant: the same words, or the same length of time ("5 years" = "60 months", "24" = "24 months"). */
    @TestVisible static String match(String asked, List<String> allowed) {
        String a = asked.trim();
        for (String v : allowed) if (v.equalsIgnoreCase(a) || v.deleteWhitespace().equalsIgnoreCase(a.deleteWhitespace())) return v;
        Integer m = months(a);
        if (m != null) for (String v : allowed) if (months(v) == m) return v;
        for (String v : allowed) if (v.toLowerCase().startsWith(a.toLowerCase())) return v;
        return null;
    }
    /** A length of time in months: "36 months" 36, "3 Years" 36, "1 year" 12, "Month-to-Month" 1, a bare number of months; else null. */
    @TestVisible public static Integer months(String v) {
        if (String.isBlank(v)) return null;
        String s = v.toLowerCase().trim();
        if (s.contains('month-to-month') || s.contains('month to month')) return 1;
        Matcher mt = Pattern.compile('(\\d+(?:\\.\\d+)?)\\s*(year|yr|y\\b|month|mo|m\\b)?').matcher(s);
        if (!mt.find()) return null;
        Decimal n = Decimal.valueOf(mt.group(1));
        String unit = mt.group(2);
        if (unit != null && (unit.startsWith('y'))) return (n * 12).intValue();
        if (unit != null) return n.intValue();
        return s.contains('year') ? (n * 12).intValue() : n.intValue();
    }
    static List<String> listOf(Object o) {
        List<String> out = new List<String>();
        if (o instanceof List<Object>) { for (Object x : (List<Object>) o) if (x != null && String.isNotBlank(String.valueOf(x))) out.add(String.valueOf(x).trim()); return out; }
        if (o == null) return out;
        for (String x : String.valueOf(o).split('\\s*(,|;|\\band\\b|\\bor\\b|\\bvs\\.?\\b|\\bversus\\b)\\s*')) if (String.isNotBlank(x)) out.add(x.trim());
        // "24, 36 and 48 months": the unit said once is meant for each
        if (out.size() > 1) {
            String last = out[out.size() - 1];
            String unit = last.replaceAll('^[\\d.\\s]+', '').trim();
            if (String.isNotBlank(unit)) for (Integer i = 0; i < out.size() - 1; i++) if (out[i].isNumeric()) out[i] = out[i] + ' ' + unit;
        }
        return out;
    }
    static Decimal dec(Object o) { return o == null ? 0 : (o instanceof Decimal ? (Decimal) o : Decimal.valueOf(String.valueOf(o))); }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
    static String signed(Decimal d) { return (d >= 0 ? '+' : '') + EsmHA_Offer.money(d); }
    static String pct(Decimal d, Decimal base) { return base == null || base == 0 ? '' : ', ' + (d >= 0 ? '+' : '') + (d * 100 / base).setScale(1) + '%'; }
}
