/**
 * Harness adapter for step 2, "find or check". Each operation either returns what the words mean in real records, or returns typed
 * questions (Fix, Add, Restructure, Confirm, Clarify) with choices and a suggested answer. It never guesses and never invents a record.
 *   sites      which existing sites (Quote Members and quote groups)
 *   offer      which offer on the quote's price list
 *   setting    which setting and allowed value, on the offer or one of its components
 *   promotion  which promotion for the offer
 *   newSites   new sites to create: complete, valid, not already on the quote
 * Active learned rules are used first, and every value they give is still checked against the org.
 */
public with sharing class EsmHA_Ground implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'sites') return sites(quoteId, str(input.get('sites')), input.get('name') == null ? 'sites' : String.valueOf(input.get('name')), ctx);
        if (op == 'offer') return offer(quoteId, str(input.get('offer')), input.get('name') == null ? 'offer' : String.valueOf(input.get('name')), input.get('onQuote') == true, str(input.get('hint')));
        if (op == 'setting') return setting(input, ctx);
        if (op == 'promotion') return promotion(str(input.get('promotion')), str(input.get('offer')));
        if (op == 'newSites') return newSites(quoteId, input);
        throw new EsmHarness.HarnessException('EsmHA_Ground has no operation ' + op);
    }

    /* ---------------------------------------------------------------- sites */
    public static Map<String, Object> sites(String quoteId, String words, String inputName, EsmHarness.Context ctx) {
        Object selection = ctx == null ? null : ctx.vars.get('selection');
        String w = words;
        List<Object> used = new List<Object>();
        if (String.isNotBlank(w) && !w.contains(':')) {
            ESM_Harness_Learned_Rule__c r = EsmHarnessLearning.lookup('sites', w, null);
            if (r != null) { w = String.valueOf(JSON.deserializeUntyped(r.Means__c)); used.add(r.Id); }
        }
        EsmHarnessScope.Scope sc = EsmHarnessScope.resolve(quoteId, w, selection);
        if (sc.unmatched.isEmpty() && (!sc.memberIds.isEmpty() || !sc.groupIds.isEmpty())) {
            Map<String, Object> m = sc.toMap();
            m.put('usedRules', used);
            Integer locs = m.get('locations') == null ? 0 : Integer.valueOf(m.get('locations'));
            String lbl = String.isBlank(sc.label) ? 'Sites' : sc.label;
            m.put('label', lbl + (locs == 1 && lbl != 'Sites' ? '' : ' (' + locs + ' site' + (locs == 1 ? '' : 's') + ')') + (used.isEmpty() ? '' : ' · learned rule'));
            return m;
        }
        String phrase = sc.unmatched.isEmpty() ? (words == null ? '' : words) : sc.unmatched[0];
        return new Map<String, Object>{ 'questions' => new List<Object>{ siteQuestion(quoteId, phrase, inputName) } };
    }

    /** A phrase like "<city> stores" -> Restructure: that group in that city / all sites in the city / the whole group; most likely first. */
    @TestVisible static Map<String, Object> siteQuestion(String quoteId, String phrase, String inputName) {
        String lw = phrase == null ? '' : phrase.toLowerCase();
        List<String> cityHits = new List<String>(), groupHits = new List<String>();
        for (String c : EsmHarnessScope.cities(quoteId)) if (lw.contains(c.toLowerCase())) cityHits.add(c);
        for (String g : EsmHarnessScope.groupNames(quoteId)) {
            for (String part : g.toLowerCase().split(' ')) if (part.length() > 3 && lw.contains(part.removeEnd('s'))) { groupHits.add(g); break; }
        }
        List<Object> options = new List<Object>();
        for (String g : groupHits) for (String c : cityHits) addOption(options, quoteId, 'group:' + g + ' & city:' + c);
        for (String c : cityHits) addOption(options, quoteId, 'city:' + c);
        for (String g : groupHits) addOption(options, quoteId, 'group:' + g);
        if (options.isEmpty()) for (String g : EsmHarnessScope.groupNames(quoteId)) addOption(options, quoteId, 'group:' + g);
        options.add(new Map<String, Object>{ 'label' => 'Something else', 'value' => null, 'detail' => 'Pick sites on the Sites page' });
        Map<String, Object> first = (Map<String, Object>) options[0];
        return new Map<String, Object>{ 'kind' => 'Restructure', 'input' => inputName, 'prompt' => 'Which sites do you mean by "' + phrase + '"?',
            'options' => options, 'suggested' => first.get('value'), 'learn' => new Map<String, Object>{ 'kind' => 'sites', 'phrase' => phrase } };
    }
    static void addOption(List<Object> options, String quoteId, String expr) {
        Integer n = EsmHarnessScope.count(quoteId, expr);
        if (n == 0) return;
        for (Object o : options) if (((Map<String, Object>) o).get('value') == expr) return;
        options.add(new Map<String, Object>{ 'label' => EsmHarnessScope.describe(expr), 'value' => expr, 'count' => n, 'detail' => n + ' site' + (n == 1 ? '' : 's') });
    }

    /* ---------------------------------------------------------------- offer */
    public static Map<String, Object> offer(String quoteId, String words, String inputName, Boolean onQuote) { return offer(quoteId, words, inputName, onQuote, null); }

    /** How well an offer's name fits the settings asked for: the speed (1 Gbps → 1G) and the resilience (dual → Resilient). */
    @TestVisible static Integer fit(String name, String asked) {
        if (String.isBlank(asked)) return 0;
        String n = name.toLowerCase().replaceAll('\\s+', ''), h = asked.toLowerCase();
        Integer score = 0;
        Matcher m = Pattern.compile('(\\d+)\\s*(g|gb|gbps|m|mb|mbps)\\b').matcher(h);
        while (m.find()) { String unit = m.group(2).startsWith('g') ? 'g' : 'm'; if (n.contains(m.group(1) + unit) && !n.contains('0' + m.group(1) + unit)) score += 3; }
        Boolean dual = h.contains('dual') || h.contains('resilien');
        if (dual && n.contains('resilient')) score += 2;
        if (!dual && n.contains('resilient')) score -= 1;
        return score;
    }

    public static Map<String, Object> offer(String quoteId, String words, String inputName, Boolean onQuote, String asked) {
        if (String.isBlank(words)) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Add', 'input' => inputName, 'prompt' => 'Which offer?', 'options' => new List<Object>() } } };
        String w = words;
        List<Object> used = new List<Object>();
        ESM_Harness_Learned_Rule__c r = EsmHarnessLearning.lookup('offer', w, null);
        if (r != null) { w = String.valueOf(JSON.deserializeUntyped(r.Means__c)); used.add(r.Id); }
        // asked without a quote open (My day): the catalogue of the person's latest quote that can still change
        if (String.isBlank(quoteId) && onQuote != true) quoteId = EsmHA_Answer.host(null);
        List<Map<String, Object>> found = E.findOffers(quoteId, w, 6);
        Map<String, Object> p = null;
        for (Map<String, Object> x : found) if (String.valueOf(x.get('name')).equalsIgnoreCase(w.trim())) p = x;
        if (p == null && found.size() == 1) p = found[0];
        if (p != null) {
            Map<String, Object> out = new Map<String, Object>{ 'id' => p.get('id'), 'name' => p.get('name'), 'code' => p.get('code'), 'pricebookEntryId' => p.get('pricebookEntryId'),
                'usedRules' => used, 'label' => String.valueOf(p.get('name')) + (used.isEmpty() ? '' : ' · learned rule') };
            if (onQuote) {
                Id pid = (Id) String.valueOf(p.get('id'));
                Integer lines = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :pid AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE];
                if (lines == 0) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Fix', 'input' => inputName,
                    'prompt' => String.valueOf(p.get('name')) + ' is not on this quote yet. Did you mean to add it instead?', 'options' => new List<Object>() } } };
                out.put('linesOnQuote', lines);
            }
            return out;
        }
        List<Object> options = new List<Object>();
        // the offers that fit the settings asked for come first, so the suggestion is the likely one
        Map<Integer, List<Object>> byFit = new Map<Integer, List<Object>>();
        for (Map<String, Object> x : found) {
            Integer f = fit(String.valueOf(x.get('name')), asked);
            if (!byFit.containsKey(f)) byFit.put(f, new List<Object>());
            byFit.get(f).add(new Map<String, Object>{ 'label' => x.get('name'), 'value' => x.get('name'), 'detail' => f > 0 ? 'fits ' + asked : x.get('family') });
        }
        List<Integer> fits = new List<Integer>(byFit.keySet()); fits.sort();
        for (Integer i = fits.size() - 1; i >= 0; i--) options.addAll(byFit.get(fits[i]));
        return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{
            'kind' => found.isEmpty() ? 'Fix' : 'Clarify', 'input' => inputName,
            'prompt' => found.isEmpty() ? '"' + words + '" is not an offer on this quote\'s price list. Which offer do you mean?' : 'Which offer do you mean by "' + words + '"?',
            'options' => options, 'suggested' => options.isEmpty() ? null : ((Map<String, Object>) options[0]).get('value'),
            'learn' => new Map<String, Object>{ 'kind' => 'offer', 'phrase' => words } } } };
    }

    /* ---------------------------------------------------------------- setting (on the offer or a component) */
    public static Map<String, Object> setting(Map<String, Object> input, EsmHarness.Context ctx) {
        String text = str(input.get('setting'));
        String inputName = input.get('name') == null ? 'setting' : String.valueOf(input.get('name'));
        if (String.isBlank(text)) return new Map<String, Object>{ 'chosen' => new Map<String, Object>(), 'labels' => new Map<String, Object>(), 'label' => 'No settings' };
        List<Id> productIds = new List<Id>();
        if (input.get('productIds') instanceof List<Object>) for (Object o : (List<Object>) input.get('productIds')) productIds.add((Id) String.valueOf(o));
        else if (input.get('productId') != null) productIds.add((Id) String.valueOf(input.get('productId')));
        Map<String, Object> chosen = new Map<String, Object>(), labels = new Map<String, Object>(), owner = new Map<String, Object>();
        List<Object> questions = new List<Object>(), used = new List<Object>();
        List<String> parts = new List<String>(text.split('[;\\n]'));
        for (Integer pi = 0; pi < parts.size(); pi++) {
            String part = parts[pi];
            if (String.isBlank(part)) continue;
            String k = part.contains('=') ? part.substringBefore('=').trim() : part.substringBefore(':').trim();
            String v = part.contains('=') ? part.substringAfter('=').trim() : part.substringAfter(':').trim();
            if (!part.contains('=') && !part.contains(':')) {
                // a bare value from a document ("1 Gbps", "Dual"): the setting whose allowed values include it
                v = part.trim(); k = null;
                List<String> fits = new List<String>();
                for (Id pid : productIds) for (EsmCwSettings.Setting s0 : E.settingsOf(pid))
                    for (String allowed : s0.values) if (allowed.deleteWhitespace().equalsIgnoreCase(v.deleteWhitespace())) { fits.add(s0.label); break; }
                if (fits.size() == 1) k = fits[0];
                // the person said before which settings this value is for (with these same choices): use that
                List<String> sortedFits = new List<String>(fits); sortedFits.sort();
                ESM_Harness_Learned_Rule__c known = fits.size() > 1 ? EsmHarnessLearning.lookup('settingFor', v, String.join(sortedFits, ',')) : null;
                List<String> rememberedFor = new List<String>();
                if (known != null) for (String piece : String.valueOf(JSON.deserializeUntyped(known.Means__c)).split(';'))
                    if (piece.contains('=') && piece.substringAfter('=').trim().deleteWhitespace().equalsIgnoreCase(v.deleteWhitespace()) && fits.contains(piece.substringBefore('=').trim())) rememberedFor.add(piece.substringBefore('=').trim());
                if (fits.size() > 1 && !rememberedFor.isEmpty()) { used.add(known.Id); for (String f : rememberedFor) parts.add(f + ' = ' + v); continue; }
                if (fits.size() == 1) { }
                else {
                    // each choice keeps the rest of the settings as they were; "both" sets every setting that allows the value
                    List<Object> opts = new List<Object>();
                    for (Id pid : productIds) for (EsmCwSettings.Setting s0 : E.settingsOf(pid)) if (fits.isEmpty() || fits.contains(s0.label)) opts.add(new Map<String, Object>{ 'label' => s0.label, 'value' => text.replace(part, s0.label + ' = ' + v) });
                    if (fits.size() > 1) {
                        List<String> all = new List<String>(); for (String f : fits) all.add(f + ' = ' + v);
                        opts.add(0, new Map<String, Object>{ 'label' => String.join(fits, ' and '), 'value' => text.replace(part, String.join(all, '; ')), 'detail' => 'All of them' });
                    }
                    questions.add(new Map<String, Object>{ 'kind' => fits.isEmpty() ? 'Fix' : 'Clarify', 'input' => inputName,
                        'prompt' => fits.isEmpty() ? '"' + v + '" is not a value of any setting of this offer. Which setting is it for?' : 'Which setting is "' + v + '" for?', 'options' => opts,
                        'suggested' => opts.isEmpty() ? null : ((Map<String, Object>) opts[0]).get('value'),
                        'learn' => fits.size() > 1 ? new Map<String, Object>{ 'kind' => 'settingFor', 'phrase' => v, 'context' => String.join(sortedFits, ',') } : null });
                    continue;
                }
            }
            EsmCwSettings.Setting hit = null; Id hitProduct = null;
            for (Id pid : productIds) for (EsmCwSettings.Setting s : E.settingsOf(pid)) if (s.label.equalsIgnoreCase(k) || s.code.equalsIgnoreCase(k)) { hit = s; hitProduct = pid; }
            if (hit == null) {
                List<Object> opts = new List<Object>();
                for (Id pid : productIds) for (EsmCwSettings.Setting s : E.settingsOf(pid)) opts.add(new Map<String, Object>{ 'label' => s.label, 'value' => s.label + ' = ' + v });
                questions.add(new Map<String, Object>{ 'kind' => 'Fix', 'input' => inputName, 'prompt' => '"' + k + '" is not a setting of this offer. Which setting do you mean?', 'options' => opts });
                continue;
            }
            String val = null;
            for (String allowed : hit.values) if (allowed.equalsIgnoreCase(v) || allowed.deleteWhitespace().equalsIgnoreCase(v.deleteWhitespace())) val = allowed;
            if (val == null) {
                ESM_Harness_Learned_Rule__c r = EsmHarnessLearning.lookup('value', v, hit.label);
                if (r != null) { String m = String.valueOf(JSON.deserializeUntyped(r.Means__c)); if (hit.values.contains(m)) { val = m; used.add(r.Id); } }
            }
            // the same length of time said another way ("36 months" for "3 Years", "5 years" for "60 months")
            if (val == null && !hit.values.isEmpty() && EsmHA_Answer.months(v) != null) {
                Integer mv = EsmHA_Answer.months(v);
                for (String allowed : hit.values) if (EsmHA_Answer.months(allowed) == mv && !allowed.toLowerCase().contains('mbps') && !allowed.toLowerCase().contains('gb')) val = allowed;
            }
            if (val == null && hit.values.isEmpty()) val = v;
            if (val == null) {
                List<Object> opts = new List<Object>();
                String best = closest(v, hit.values);
                for (String allowed : hit.values) opts.add(new Map<String, Object>{ 'label' => allowed, 'value' => hit.label + ' = ' + allowed });
                questions.add(new Map<String, Object>{ 'kind' => 'Fix', 'input' => inputName, 'prompt' => hit.label + ' "' + v + '" is not offered. Which value do you mean?',
                    'options' => opts, 'suggested' => best == null ? null : hit.label + ' = ' + best,
                    'learn' => new Map<String, Object>{ 'kind' => 'value', 'phrase' => v, 'context' => hit.label } });
                continue;
            }
            chosen.put(hit.code, val); labels.put(hit.code, hit.label); owner.put(hit.code, hitProduct);
        }
        if (!questions.isEmpty()) return new Map<String, Object>{ 'questions' => questions };
        List<String> words = new List<String>();
        for (String c : chosen.keySet()) words.add(labels.get(c) + ' ' + chosen.get(c));
        return new Map<String, Object>{ 'chosen' => chosen, 'labels' => labels, 'owner' => owner, 'usedRules' => used, 'label' => String.join(words, ', ') };
    }

    /** The allowed value that looks most like what was typed ("10G" -> "10 Gbps"). */
    @TestVisible static String closest(String v, List<String> values) {
        String n = v == null ? '' : v.toLowerCase().deleteWhitespace().replace('gbps', 'g').replace('mbps', 'm');
        for (String a : values) { String an = a.toLowerCase().deleteWhitespace().replace('gbps', 'g').replace('mbps', 'm'); if (an == n || an.startsWith(n)) return a; }
        return null;
    }

    /* ---------------------------------------------------------------- promotion */
    public static Map<String, Object> promotion(String words, String offerName) {
        if (String.isBlank(words)) return new Map<String, Object>{ 'id' => null, 'label' => 'No promotion' };
        Map<String, Object> m = E.matchPromotion(words, offerName);
        Map<String, Object> promo = (Map<String, Object>) m.get('promotion');
        if (promo != null) return new Map<String, Object>{ 'id' => promo.get('id'), 'name' => promo.get('name'), 'label' => String.valueOf(promo.get('name')) };
        List<Map<String, Object>> hits = (List<Map<String, Object>>) m.get('matches');
        List<Map<String, Object>> avail = (List<Map<String, Object>>) m.get('available');
        Boolean none = (hits == null || hits.isEmpty());
        // ESM has no promotion for this offer at all: nothing to choose, so it goes ahead without one and says so (no dead-end question)
        if (none && (avail == null || avail.isEmpty()))
            return new Map<String, Object>{ 'id' => null, 'label' => 'No promotion', 'note' => '"' + words + '" does not apply to ' + offerName + ', and ESM has no promotion for it, so none is added.' };
        List<Object> opts = new List<Object>();
        for (Map<String, Object> x : (hits != null && hits.size() > 1 ? hits : avail == null ? new List<Map<String, Object>>() : avail)) opts.add(new Map<String, Object>{ 'label' => x.get('name'), 'value' => x.get('name') });
        opts.add(new Map<String, Object>{ 'label' => 'No promotion', 'value' => '' });
        return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'promotion',
            'prompt' => none ? '"' + words + '" does not apply to ' + offerName + '. Choose a promotion that does, or none.' : 'Which promotion do you mean by "' + words + '"?', 'options' => opts, 'suggested' => ((Map<String, Object>) opts[0]).get('value'),
            'learn' => new Map<String, Object>{ 'kind' => 'promotion', 'phrase' => words, 'context' => offerName } } } };
    }

    /* ---------------------------------------------------------------- new sites to create */
    /**
     * rows: [{site, houseNumber, street, city, postcode}] (street may include the house number). Splits the street as ESM keeps it,
     * checks each row is complete and its postcode matches the org's postcode format (settings), and that it is not already on the quote (house number, street, postcode).
     * Returns toCreate / skipped / incomplete; incomplete rows become one "Add" question unless skipIncomplete is true.
     */
    public static Map<String, Object> newSites(String quoteId, Map<String, Object> input) {
        List<Object> rows = input.get('rows') instanceof List<Object> ? (List<Object>) input.get('rows') : new List<Object>();
        Boolean skipIncomplete = input.get('skipIncomplete') == true || String.valueOf(input.get('skipIncomplete')) == 'true';
        Set<String> existing = new Set<String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, Name, vlocity_cmt__PostalCode__c FROM vlocity_cmt__QuoteMember__c
                                              WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c = 'Location' WITH USER_MODE LIMIT 20000])
            existing.add(key(m.vlocity_cmt__Address1__c, m.vlocity_cmt__StreetAddress__c == null ? m.Name : m.vlocity_cmt__StreetAddress__c, m.vlocity_cmt__PostalCode__c));
        List<Object> toCreate = new List<Object>(), skipped = new List<Object>(), incomplete = new List<Object>();
        Set<String> seen = new Set<String>();
        // typed fixes: one value per incomplete address that misses one part, in list order, separated by ';' (for example the missing postcode)
        List<String> fixes = String.isBlank(str(input.get('fixes'))) ? new List<String>() : str(input.get('fixes')).split(';');
        Integer fixAt = 0;
        for (Object o : rows) {
            Map<String, Object> r = (Map<String, Object>) o;
            String street = str(r.get('street')), house = str(r.get('houseNumber'));
            if (String.isBlank(house) && String.isNotBlank(street)) { List<String> sp = EsmQuoteSetup.splitStreet(street); house = sp[0]; street = sp[1]; }
            String city = str(r.get('city')), pc = str(r.get('postcode')), site = str(r.get('site'));
            List<String> missing = new List<String>();
            if (String.isBlank(street)) missing.add('street');
            if (String.isBlank(city)) missing.add('city');
            String pat = EsmHarnessSettings.get().postcodePattern;
            if (String.isBlank(pc) || (String.isNotBlank(pat) && !Pattern.matches(pat, pc.trim()))) missing.add('postcode');
            if (missing.size() == 1 && fixAt < fixes.size()) {
                String v = fixes[fixAt++].trim();
                if (String.isNotBlank(v)) {
                    if (missing[0] == 'street') { List<String> sp = EsmQuoteSetup.splitStreet(v); house = String.isBlank(house) ? sp[0] : house; street = sp[1]; }
                    else if (missing[0] == 'city') city = v; else pc = v;
                    missing.clear();
                    if (String.isBlank(street)) missing.add('street');
                    if (String.isBlank(city)) missing.add('city');
                    if (String.isBlank(pc) || (String.isNotBlank(pat) && !Pattern.matches(pat, pc.trim()))) missing.add('postcode');
                }
            }
            Map<String, Object> row = new Map<String, Object>{ 'site' => site, 'houseNumber' => house, 'street' => street, 'city' => city, 'postcode' => pc == null ? null : pc.trim().toUpperCase(), 'group' => r.get('group') };
            if (!missing.isEmpty()) { row.put('missing', String.join(missing, ', ')); incomplete.add(row); continue; }
            String k = key(house, street, pc);
            if (existing.contains(k)) { row.put('why', 'already on the quote'); skipped.add(row); continue; }
            if (seen.contains(k)) { row.put('why', 'listed twice'); skipped.add(row); continue; }
            seen.add(k); toCreate.add(row);
        }
        if (!incomplete.isEmpty() && !skipIncomplete) {
            List<String> named = new List<String>();
            Boolean typable = true;
            for (Object o : incomplete) { Map<String, Object> r = (Map<String, Object>) o;
                String place = String.join(new List<String>{ str(r.get('houseNumber')) + ' ' + str(r.get('street')), str(r.get('city')) }, ', ').replace('null', '').trim().removeStart(',').removeEnd(',').trim();
                named.add((String.isBlank(str(r.get('site'))) ? place : str(r.get('site')) + (String.isBlank(place) ? '' : ' (' + place + ')')) + ' has no ' + (str(r.get('missing')) == 'postcode' && String.isNotBlank(str(r.get('postcode'))) ? 'valid postcode (' + r.get('postcode') + ')' : str(r.get('missing'))));
                if (str(r.get('missing')).contains(',')) typable = false; }
            Boolean one = incomplete.size() == 1;
            String miss = one ? str(((Map<String, Object>) incomplete[0]).get('missing')) : 'missing parts';
            Map<String, Object> q = new Map<String, Object>{ 'kind' => 'Add', 'input' => 'skipIncomplete',
                'prompt' => (one ? named[0] + '.' : incomplete.size() + ' addresses are incomplete: ' + String.join(named, '; ') + '.')
                    + (typable ? (one ? ' Type the ' + miss + ', or leave the site out for now?' : ' Type the missing parts in that order, separated by ";", or leave them out for now?') : ' Fix ' + (one ? 'it' : 'them') + ' in the list and prepare again, or leave ' + (one ? 'it' : 'them') + ' out for now?'),
                'options' => new List<Object>{ new Map<String, Object>{ 'label' => one ? 'Leave it out' : 'Leave them out', 'value' => 'true', 'detail' => toCreate.size() + ' site' + (toCreate.size() == 1 ? '' : 's') + ' will be created' } },
                'suggested' => 'true', 'rows' => incomplete };
            if (typable) q.put('typed', new Map<String, Object>{ 'input' => 'fixes', 'placeholder' => one ? 'The ' + miss + (String.isBlank(str(((Map<String, Object>) incomplete[0]).get('site'))) ? '' : ' for ' + ((Map<String, Object>) incomplete[0]).get('site')) : 'For example: CF10 5BR; Leeds' });
            return new Map<String, Object>{ 'questions' => new List<Object>{ q } };
        }
        return new Map<String, Object>{ 'toCreate' => toCreate, 'skipped' => skipped, 'incomplete' => incomplete, 'count' => toCreate.size(),
            'label' => toCreate.size() + ' new sites · ' + skipped.size() + ' already on the quote · ' + incomplete.size() + ' left out' };
    }
    static String key(String house, String street, String pc) { return ((house == null ? '' : house) + '|' + (street == null ? '' : street) + '|' + (pc == null ? '' : pc)).toLowerCase().deleteWhitespace(); }

    static String str(Object o) { return o == null ? null : String.valueOf(o).trim(); }
}
