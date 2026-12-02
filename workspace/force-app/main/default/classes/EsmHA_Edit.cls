/**
 * Harness adapter: change a setting on offers already on the quote, using ESM's own edit:
 *   lines (ground)    which root lines of the offer are on those sites. A quote-group line is shared by every site in the group, so if only
 *                     some of a group's sites are meant, this asks (whole group, or only the sites with their own lines)
 *                     ESM edits one target at a time (one site, or one quote group): the lines are grouped by target
 *   prepare (try)     lines that already have the value are left out. For each distinct configuration (up to SAMPLES) ESM opens one target's
 *                     lines in a working cart (CloneSalesQToWC_Discounts) and sets the value; ESM's product rules run and may change other
 *                     settings, which are all listed with before and after; ESM prices the cart, and the change is counted for every target like it
 *   applyTarget       per target (the engine runs it for each, in background jobs): the tried cart, or a fresh one with the same value, is
 *                     copied back by ESM (CloneModifyTo_SalesQLIs); the replaced lines and the cart are removed
 *   revertTarget      undo for one target: ESM's edit again, back to the values it had before
 *   verify            the lines on those targets now carry the new value
 *   discard           the tried working carts are removed through ESM (the quote was never changed)
 */
public with sharing class EsmHA_Edit implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }
    static Integer MAX_LINES { get { return EsmHarnessSettings.get().maxEditLines; } }
    /** How many distinct configurations ESM tries in one preview; targets with other configurations are priced by ESM as they are applied. */
    static final Integer SAMPLES = 3;

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'lines') return lines(quoteId, input);
        if (op == 'components') return components(quoteId, input);
        if (op == 'prepare') return prepare(quoteId, input);
        if (op == 'applyTarget') return applyTarget(quoteId, input);
        if (op == 'revertTarget') return revertTarget(quoteId, input);
        if (op == 'verify') return verify(quoteId, input);
        if (op == 'discard') return discard(quoteId, input);
        throw new EsmHarness.HarnessException('EsmHA_Edit has no operation ' + op);
    }

    /** Root lines of the offer on the sites; asks when a shared group line would change more sites than meant. */
    Map<String, Object> lines(String quoteId, Map<String, Object> input) {
        Map<String, Object> offer = EsmHA_Offer.mapOf(input.get('offer')), sites = EsmHA_Offer.mapOf(input.get('sites'));
        Id productId = (Id) String.valueOf(offer.get('id'));
        Boolean wholeGroups = input.get('wholeGroups') == true || String.valueOf(input.get('wholeGroups')) == 'true';
        List<String> memberIds = EsmHA_Offer.strs(sites.get('memberIds')), groupIds = EsmHA_Offer.strs(sites.get('groupIds'));
        Boolean allSites = memberIds.isEmpty() && groupIds.isEmpty();
        List<QuoteLineItem> ls = allSites
            ? [SELECT Id, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 2000]
            : [SELECT Id, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null
               AND (vlocity_cmt__QuoteMemberId__c IN :memberIds OR vlocity_cmt__QuoteGroupId__c IN :groupIds) WITH USER_MODE LIMIT 2000];
        List<String> roots = new List<String>();
        Map<String, Map<String, Object>> targets = new Map<String, Map<String, Object>>();
        for (QuoteLineItem l : ls) { roots.add(l.Id); addTarget(targets, l); }
        // sites meant whose offer is on their quote group's shared line
        Map<Id, Integer> partial = new Map<Id, Integer>();
        if (!memberIds.isEmpty()) {
            Set<Id> withOwn = new Set<Id>();
            for (QuoteLineItem l : ls) if (l.vlocity_cmt__QuoteMemberId__c != null) withOwn.add(l.vlocity_cmt__QuoteMemberId__c);
            Map<Id, Integer> meantPerGroup = new Map<Id, Integer>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE])
                if (!withOwn.contains(m.Id)) meantPerGroup.put(m.vlocity_cmt__QuoteGroupId__c, (meantPerGroup.containsKey(m.vlocity_cmt__QuoteGroupId__c) ? meantPerGroup.get(m.vlocity_cmt__QuoteGroupId__c) : 0) + 1);
            if (!meantPerGroup.isEmpty())
                for (QuoteLineItem gl : [SELECT Id, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c FROM QuoteLineItem
                                         WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :meantPerGroup.keySet() WITH USER_MODE]) {
                    if (wholeGroups) { roots.add(gl.Id); addTarget(targets, gl); continue; }
                    partial.put(gl.vlocity_cmt__QuoteGroupId__c, meantPerGroup.get(gl.vlocity_cmt__QuoteGroupId__c));
                    if (!partial.isEmpty()) {
                        Integer total = gl.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c == null ? 0 : Integer.valueOf(gl.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c);
                        return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Confirm', 'input' => 'wholeGroups',
                            'prompt' => partial.get(gl.vlocity_cmt__QuoteGroupId__c) + ' of these sites share one ' + offer.get('name') + ' line with the whole ' + gl.vlocity_cmt__QuoteGroupId__r.Name + ' group (' + total + ' sites). Change it for the whole group?',
                            'options' => new List<Object>{ new Map<String, Object>{ 'label' => 'Yes, the whole ' + gl.vlocity_cmt__QuoteGroupId__r.Name + ' group', 'value' => 'true', 'count' => total, 'detail' => total + ' sites' },
                                                           new Map<String, Object>{ 'label' => 'No, only sites with their own line', 'value' => 'false', 'detail' => roots.size() + ' lines' } },
                            'suggested' => 'false' } } };
                    }
                }
        }
        if (roots.isEmpty()) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Fix', 'input' => 'offer',
            'prompt' => 'None of these sites has ' + offer.get('name') + ' on the quote yet. Did you mean to add it?', 'options' => new List<Object>() } } };
        if (roots.size() > MAX_LINES) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Restructure', 'input' => 'sites',
            'prompt' => roots.size() + ' lines would change at once; the most in one change is ' + MAX_LINES + '. Narrow the sites (for example one city or one group).', 'options' => new List<Object>() } } };
        return new Map<String, Object>{ 'rootIds' => roots, 'count' => roots.size(), 'targets' => targets.values(),
            'label' => roots.size() + ' ' + offer.get('name') + ' line' + (roots.size() == 1 ? '' : 's') + ' on ' + targets.size() + ' target' + (targets.size() == 1 ? '' : 's') };
    }
    /** ESM edits per target: a quote group's shared line, or one site's own lines. */
    static void addTarget(Map<String, Map<String, Object>> targets, QuoteLineItem l) {
        String key = l.vlocity_cmt__QuoteGroupId__c != null ? 'group:' + l.vlocity_cmt__QuoteGroupId__c : 'site:' + l.vlocity_cmt__QuoteMemberId__c;
        if (!targets.containsKey(key)) targets.put(key, new Map<String, Object>{ 'key' => key, 'groupId' => l.vlocity_cmt__QuoteGroupId__c, 'memberId' => l.vlocity_cmt__QuoteGroupId__c != null ? null : l.vlocity_cmt__QuoteMemberId__c, 'rootIds' => new List<Object>() });
        ((List<Object>) targets.get(key).get('rootIds')).add(l.Id);
    }

    /** The offer and its component products (for finding which component owns a setting). */
    Map<String, Object> components(String quoteId, Map<String, Object> input) {
        Map<String, Object> lns = EsmHA_Offer.mapOf(input.get('lines'));
        List<String> roots = EsmHA_Offer.strs(lns.get('rootIds'));
        Set<String> refs = new Set<String>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :roots WITH USER_MODE]) refs.add(l.vlocity_cmt__RootItemId__c);
        Set<String> pids = new Set<String>();
        if (input.get('offerId') != null) pids.add(String.valueOf(input.get('offerId')));
        for (AggregateResult ar : [SELECT Product2Id p FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :refs WITH USER_MODE GROUP BY Product2Id LIMIT 50]) pids.add(String.valueOf(ar.get('p')));
        return new Map<String, Object>{ 'productIds' => new List<String>(pids), 'label' => pids.size() + ' products in the bundle' };
    }

    Map<String, Object> prepare(String quoteId, Map<String, Object> input) {
        Map<String, Object> lns = EsmHA_Offer.mapOf(input.get('lines')), setting = EsmHA_Offer.mapOf(input.get('setting')), offer = EsmHA_Offer.mapOf(input.get('offer'));
        Map<String, Object> chosen = EsmHA_Offer.mapOf(setting.get('chosen')), labels = EsmHA_Offer.mapOf(setting.get('labels')), owner = EsmHA_Offer.mapOf(setting.get('owner'));
        if (chosen.isEmpty()) throw new EsmHarness.HarnessException('Say which setting to change and to what.');
        List<String> codes = new List<String>(chosen.keySet());
        List<String> asked = new List<String>();
        for (String c : codes) asked.add(labels.get(c) + ' ' + chosen.get(c));
        Map<String, String> ownerName = new Map<String, String>();
        Set<String> ownerIds = new Set<String>(); for (Object o : owner.values()) ownerIds.add(String.valueOf(o));
        for (Product2 p : [SELECT Id, Name FROM Product2 WHERE Id IN :ownerIds WITH USER_MODE]) ownerName.put(String.valueOf(p.Id), p.Name);

        // every target's current configuration and price, in two reads
        List<Object> targets = lns.get('targets') instanceof List<Object> ? (List<Object>) lns.get('targets') : new List<Object>();
        List<String> allRoots = new List<String>();
        for (Object o : targets) allRoots.addAll(EsmHA_Offer.strs(((Map<String, Object>) o).get('rootIds')));
        Map<String, String> refOf = new Map<String, String>();
        Map<String, Decimal> recOf = new Map<String, Decimal>(), otOf = new Map<String, Decimal>();
        for (QuoteLineItem l : [SELECT Id, vlocity_cmt__RootItemId__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE Id IN :allRoots WITH USER_MODE]) {
            refOf.put(l.Id, l.vlocity_cmt__RootItemId__c); recOf.put(l.Id, nz(l.vlocity_cmt__EffectiveRecurringTotal__c)); otOf.put(l.Id, nz(l.vlocity_cmt__EffectiveOneTimeTotal__c));
        }
        Map<String, Map<String, Map<String, String>>> cfgByRef = new Map<String, Map<String, Map<String, String>>>();
        for (QuoteLineItem l : [SELECT Product2.Name, vlocity_cmt__RootItemId__c, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :refOf.values() WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 10000]) {
            if (!cfgByRef.containsKey(l.vlocity_cmt__RootItemId__c)) cfgByRef.put(l.vlocity_cmt__RootItemId__c, new Map<String, Map<String, String>>());
            Map<String, Map<String, String>> cfg = cfgByRef.get(l.vlocity_cmt__RootItemId__c);
            if (cfg.containsKey(l.Product2.Name)) continue;
            Map<String, String> m = new Map<String, String>();
            Map<String, Object> vals = parse(l.vlocity_cmt__AttributeSelectedValues__c);
            for (String k : vals.keySet()) m.put(k, vals.get(k) == null ? null : String.valueOf(vals.get(k)));
            cfg.put(l.Product2.Name, m);
        }

        // leave out targets that already have the value; group the rest by configuration
        Map<String, List<Map<String, Object>>> bySig = new Map<String, List<Map<String, Object>>>();
        Map<String, Map<String, Map<String, String>>> cfgOfSig = new Map<String, Map<String, Map<String, String>>>();
        Integer already = 0, lineCount = 0;
        Decimal recBefore = 0, otBefore = 0;
        for (Object o : targets) {
            Map<String, Object> t = (Map<String, Object>) o;
            Map<String, Map<String, String>> cfg = new Map<String, Map<String, String>>();
            Decimal rec = 0, ot = 0;
            for (String r : EsmHA_Offer.strs(t.get('rootIds'))) { if (cfgByRef.containsKey(refOf.get(r))) cfg.putAll(cfgByRef.get(refOf.get(r))); rec += recOf.containsKey(r) ? recOf.get(r) : 0; ot += otOf.containsKey(r) ? otOf.get(r) : 0; }
            Boolean has = true;
            Map<String, Object> before = new Map<String, Object>();
            for (String code : codes) {
                Map<String, String> comp = cfg.get(ownerName.get(String.valueOf(owner.get(code))));
                String v = comp == null ? null : comp.get(code);
                before.put(code, v);
                if (v != String.valueOf(chosen.get(code))) has = false;
            }
            if (has) { already++; continue; }
            t.put('before', before); t.put('monthlyBefore', rec); t.put('oneTimeBefore', ot);
            recBefore += rec; otBefore += ot; lineCount += EsmHA_Offer.strs(t.get('rootIds')).size();
            String sig = JSON.serialize(cfg);
            if (!bySig.containsKey(sig)) { bySig.put(sig, new List<Map<String, Object>>()); cfgOfSig.put(sig, cfg); }
            bySig.get(sig).add(t);
        }
        if (bySig.isEmpty()) return new Map<String, Object>{ 'nothingToDo' => true, 'title' => 'Nothing to change: ' + already + ' target' + (already == 1 ? ' already has ' : 's already have ') + String.join(asked, ', ') };

        // ESM tries one target per configuration
        List<Object> changes = new List<Object>(), carts = new List<Object>(), changing = new List<Object>();
        Set<String> seenChange = new Set<String>();
        Map<String, Object> ownerAll = new Map<String, Object>(owner);   // the settings asked for, plus those ESM's rules changed (for undo)
        Decimal recAfter = 0, otAfter = 0;
        Integer tried = 0, untriedTargets = 0;
        for (String sig : bySig.keySet()) {
            List<Map<String, Object>> grp = bySig.get(sig);
            changing.addAll(grp);
            if (tried >= SAMPLES) { untriedTargets += grp.size(); for (Map<String, Object> t : grp) { recAfter += (Decimal) t.get('monthlyBefore'); otAfter += (Decimal) t.get('oneTimeBefore'); } continue; }
            tried++;
            Map<String, Object> sample = grp[0];
            String backupId = E.openForEdit(quoteId, EsmHA_Offer.strs(sample.get('rootIds')));   // untouched copy first (ESM saves from the latest copy), for undo
            EsmHarness.track(backupId); sample.put('backupCartId', backupId); carts.add(backupId);
            String cartId = E.openForEdit(quoteId, EsmHA_Offer.strs(sample.get('rootIds')));
        EsmHarness.track(cartId);
            sample.put('cartId', cartId); carts.add(cartId);
            // ESM prices the cart as it is first, then with the change: the difference is the change alone (a quote-group line opens for one unit)
            Decimal rb = 0, ob = 0;
            // "before" priced the way "after" is: the current values set again with ESM's attribute action (a plain cart reprice can differ)
            String priceErr = null;
            Map<String, Object> current = new Map<String, Object>();
            for (String code : codes) { Object v0 = EsmHA_Offer.mapOf(sample.get('before')).get(code); if (v0 != null) current.put(code, v0); }
            try { if (current.size() == codes.size()) setAll(cartId, current, owner); else E.priceCart(cartId); } catch (Exception pe) { priceErr = pe.getMessage(); }
            for (QuoteLineItem l : [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) { rb += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); ob += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c); }
            setAll(cartId, chosen, owner);
            Map<String, Map<String, String>> after = values(cartId, null, false);
            // ESM's rules may refuse the value (the line keeps its old one): say so now, rather than preview a change that will not happen
            List<String> refused = new List<String>();
            for (String code : codes) {
                Map<String, String> comp = after.get(ownerName.get(String.valueOf(owner.get(code))));
                if (comp == null || comp.get(code) != String.valueOf(chosen.get(code))) refused.add(labels.get(code) + ' ' + chosen.get(code) + (comp == null || comp.get(code) == null ? '' : ' (it stays ' + comp.get(code) + ')'));
            }
            if (!refused.isEmpty()) throw new EsmHarness.HarnessException('ESM did not accept ' + String.join(refused, ', ') + ' on ' + offer.get('name') + '. Open the line with Edit in working cart to see the options ESM allows there.');
            Decimal ra = 0, oa = 0;
            for (QuoteLineItem l : [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) { ra += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); oa += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c); }
            // the ratio between the cart with and without the change, applied to what the line costs on the quote (the whole group)
            Decimal monthQ = (Decimal) sample.get('monthlyBefore'), oneQ = (Decimal) sample.get('oneTimeBefore');
            Decimal dRec = rb > 0 ? (monthQ * ra / rb - monthQ).setScale(2) : ra - monthQ, dOt = ob > 0 ? (oneQ * oa / ob - oneQ).setScale(2) : oa - oneQ;
            for (Map<String, Object> t : grp) { recAfter += (Decimal) t.get('monthlyBefore') + dRec; otAfter += (Decimal) t.get('oneTimeBefore') + dOt; t.put('monthlyDelta', dRec); }
            Map<String, Map<String, String>> b0 = cfgOfSig.get(sig);
            Map<String, String> labelOf = settingLabels(after.keySet());
            for (String comp : after.keySet()) {
                Map<String, String> a = after.get(comp), b = b0.containsKey(comp) ? b0.get(comp) : new Map<String, String>();
                if (!b0.containsKey(comp) && seenChange.add(comp + '|+')) { changes.add(new Map<String, Object>{ 'component' => comp, 'setting' => 'Component', 'before' => null, 'after' => 'added', 'byRule' => true, 'targets' => grp.size() }); continue; }
                for (String code : a.keySet()) {
                    String bv = b.get(code), av = a.get(code);
                    if (bv == av || !seenChange.add(comp + '|' + code + '|' + bv + '|' + av)) continue;
                    changes.add(new Map<String, Object>{ 'component' => comp, 'code' => code, 'setting' => labelOf.containsKey(comp + '|' + code) ? labelOf.get(comp + '|' + code) : code,
                        'before' => bv, 'after' => av, 'byRule' => !chosen.containsKey(code), 'targets' => grp.size() });
                    if (!chosen.containsKey(code) && bv != null) {
                        if (!ownerAll.containsKey(code)) for (QuoteLineItem cl : [SELECT Product2Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2.Name = :comp WITH USER_MODE LIMIT 1]) ownerAll.put(code, String.valueOf(cl.Product2Id));
                        for (Map<String, Object> t : grp) { Map<String, Object> bf = EsmHA_Offer.mapOf(t.get('before')); if (!bf.containsKey(code)) bf.put(code, bv); t.put('before', bf); }
                    }
                }
            }
        }
        Integer byRule = 0;
        for (Object o : changes) if (((Map<String, Object>) o).get('byRule') == true) byRule++;
        Integer n = changing.size();
        List<Object> facts = new List<Object>{ lineCount + ' line' + (lineCount == 1 ? '' : 's') + ' of ' + offer.get('name') + ' on ' + n + ' target' + (n == 1 ? '' : 's') + ' (a site or a quote group)',
            'You asked: ' + String.join(asked, ', '),
            byRule == 0 ? 'ESM\'s rules changed nothing else' : 'ESM\'s rules also changed ' + byRule + ' related setting' + (byRule == 1 ? '' : 's'),
            'Monthly ' + EsmHA_Offer.money(recBefore) + ' → ' + EsmHA_Offer.money(recAfter) + ' (' + (recAfter >= recBefore ? '+' : '') + EsmHA_Offer.money(recAfter - recBefore) + ')' };
        if (already > 0) facts.add('Left out: ' + already + ' already ' + (already == 1 ? 'has' : 'have') + ' ' + String.join(asked, ', '));
        if (untriedTargets > 0) facts.add(untriedTargets + ' target' + (untriedTargets == 1 ? ' has' : 's have') + ' another configuration; ESM prices ' + (untriedTargets == 1 ? 'it' : 'them') + ' as the change is applied (not in the total above)');
        return new Map<String, Object>{ 'kind' => 'edit', 'targets' => changing, 'carts' => carts, 'productId' => offer.get('id'), 'offer' => offer.get('name'), 'chosen' => chosen, 'owner' => owner, 'ownerAll' => ownerAll,
            'changes' => changes, 'byRule' => byRule, 'monthlyBefore' => recBefore, 'monthlyAfter' => recAfter, 'oneTimeBefore' => otBefore, 'oneTimeAfter' => otAfter,
            'monthlyDelta' => recAfter - recBefore, 'lines' => lineCount, 'locations' => n, 'leftOut' => already, 'untried' => untriedTargets,
            'title' => 'Change ' + String.join(asked, ', ') + ' on ' + n + ' target' + (n == 1 ? '' : 's'), 'facts' => facts };
    }

    /** Sets the values on every line of the owning component in the cart; ESM runs its rules on each and prices once at the end. */
    static void setAll(String cartId, Map<String, Object> values, Map<String, Object> owner) {
        // every value at once: the bundle as ESM holds it, the values set on the products that have them, saved and priced in one update
        // (ESM's rules run on the whole bundle); one at a time only if that is refused
        try { if (setAllOnce(cartId, values)) return; } catch (Exception e) { }
        setEach(cartId, values, owner);
    }
    /** The whole bundle in one ESM update; false when a value has nowhere to go (then they are set one by one). */
    public static Boolean setAllOnce(String cartId, Map<String, Object> values) {
        Set<String> placed = new Set<String>();
        for (QuoteLineItem r : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 20]) {
            Map<String, Object> out = new Map<String, Object>();
            new vlocity_cmt.CpqAppHandler().invokeMethod('getCartsItems', new Map<String, Object>{ 'cartId' => String.valueOf(cartId), 'id' => String.valueOf(r.Id), 'hierarchy' => -1, 'includeAttachment' => false, 'validate' => false, 'price' => false }, out, new Map<String, Object>());
            Map<String, Object> j = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(out));
            Map<String, Object> res = j.get('result') instanceof Map<String, Object> ? (Map<String, Object>) j.get('result') : j;
            List<Object> recs = res.get('records') instanceof List<Object> ? (List<Object>) res.get('records') : new List<Object>();
            if (recs.isEmpty()) continue;
            Map<String, Object> rec = (Map<String, Object>) recs[0];
            placeValues(rec, values, placed);
            E.cart('putCartsItems', new Map<String, Object>{ 'cartId' => cartId, 'items' => new Map<String, Object>{ 'records' => new List<Object>{ rec } }, 'price' => true, 'validate' => false });
        }
        for (String code : values.keySet()) if (values.get(code) != null && !placed.contains(code)) return false;
        return true;
    }
    static void placeValues(Object node, Map<String, Object> values, Set<String> placed) {
        if (node instanceof List<Object>) { for (Object o : (List<Object>) node) placeValues(o, values, placed); return; }
        if (!(node instanceof Map<String, Object>)) return;
        Map<String, Object> m = (Map<String, Object>) node;
        if (m.containsKey('code') && m.containsKey('userValues') && values.containsKey(String.valueOf(m.get('code'))) && values.get(String.valueOf(m.get('code'))) != null) {
            m.put('userValues', values.get(String.valueOf(m.get('code')))); placed.add(String.valueOf(m.get('code')));
        }
        for (String k : m.keySet()) { Object v = m.get(k); if (v instanceof Map<String, Object> || v instanceof List<Object>) placeValues(v, values, placed); }
    }
    static void setEach(String cartId, Map<String, Object> values, Map<String, Object> owner) {
        // the offer's own settings first: its rules may rebuild the products inside it, so each component's line is read again just before it is set
        List<String> codes = new List<String>();
        Set<String> rootProducts = new Set<String>();
        for (QuoteLineItem r : [SELECT Product2Id FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) rootProducts.add(String.valueOf(r.Product2Id));
        for (String code : values.keySet()) if (values.get(code) != null && rootProducts.contains(String.valueOf(owner.get(code)))) codes.add(code);
        for (String code : values.keySet()) if (values.get(code) != null && !codes.contains(code)) codes.add(code);
        Integer total = codes.size(), calls = 0;
        for (String code : codes) {
            calls++;
            String pid = String.valueOf(owner.get(code));
            for (Integer attempt = 0; attempt < 2; attempt++) {
                Map<String, String> rootByRef = new Map<String, String>();
                for (QuoteLineItem l : [SELECT Id, vlocity_cmt__AssetReferenceId__c FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) rootByRef.put(l.vlocity_cmt__AssetReferenceId__c, l.Id);
                List<QuoteLineItem> ls = [SELECT Id, vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2Id = :pid WITH USER_MODE LIMIT 500];
                try {
                    for (Integer i = 0; i < ls.size(); i++) {
                        QuoteLineItem l = ls[i];
                        String rootId = rootByRef.containsKey(l.vlocity_cmt__RootItemId__c) ? rootByRef.get(l.vlocity_cmt__RootItemId__c) : l.Id;
                        E.setBundleAttribute(cartId, rootId, l.Id, code, String.valueOf(values.get(code)), calls == total && i == ls.size() - 1);
                    }
                    break;
                } catch (Exception e) {
                    Boolean stale = String.valueOf(e.getMessage()).contains('does not exist in the item') || String.valueOf(e.getMessage()).contains('Unable to fetch details');
                    if (stale && attempt == 0) continue;   // ESM rebuilt the component: read its line again and set once more
                    if (stale) throw new EsmHarness.HarnessException('ESM could not set ' + code + ' on this offer here. Open the line with Edit in working cart and change it there.');
                    throw e;
                }
            }
        }
    }

    /** One target: the cart ESM tried for it, or a fresh ESM edit with the same values; ESM copies it back. */
    Map<String, Object> applyTarget(String quoteId, Map<String, Object> input) {
        Map<String, Object> t = EsmHA_Offer.mapOf(input.get('item')), cart = EsmHA_Offer.mapOf(input.get('cart'));
        List<String> roots = EsmHA_Offer.strs(t.get('rootIds'));
        String cartId = t.get('cartId') == null ? null : String.valueOf(t.get('cartId'));
        String backup = t.get('backupCartId') == null ? null : String.valueOf(t.get('backupCartId'));
        if (cartId == null) {   // not tried in the preview: the untouched copy first, then the cart that is edited
            backup = E.openForEdit(quoteId, roots);
            cartId = E.openForEdit(quoteId, roots); setAll(cartId, EsmHA_Offer.mapOf(cart.get('chosen')), EsmHA_Offer.mapOf(cart.get('owner')));
        }
        Map<String, Object> out = E.saveEdit(quoteId, cartId, roots);
        return new Map<String, Object>{ 'target' => t.get('key'), 'replaced' => out.get('removedLines'), 'warning' => out.get('warning'), 'backupCartId' => backup };
    }

    /** Undo for one target: the offer's current lines there are edited back to the values they had before, through ESM. */
    Map<String, Object> revertTarget(String quoteId, Map<String, Object> input) {
        Map<String, Object> t = EsmHA_Offer.mapOf(input.get('item')), cart = EsmHA_Offer.mapOf(input.get('cart'));
        Id productId = (Id) String.valueOf(cart.get('productId'));
        String gid = t.get('groupId') == null ? null : String.valueOf(t.get('groupId')), mid = t.get('memberId') == null ? null : String.valueOf(t.get('memberId'));
        List<String> roots = new List<String>();
        for (QuoteLineItem l : gid != null
                ? [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c = :gid WITH USER_MODE]
                : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c = :mid AND vlocity_cmt__QuoteGroupId__c = null WITH USER_MODE]) roots.add(l.Id);
        if (roots.isEmpty()) return new Map<String, Object>{ 'reverted' => false };
        Map<String, Object> res = EsmHA_Offer.mapOf(input.get('result'));
        // the untouched copy goes back: the target is exactly as before (if the clean-up has removed an old copy, the earlier values are set again)
        if (res.get('backupCartId') != null && ![SELECT Id FROM Quote WHERE Id = :String.valueOf(res.get('backupCartId')) WITH USER_MODE].isEmpty()) {
            E.saveEdit(quoteId, String.valueOf(res.get('backupCartId')), roots);
            return new Map<String, Object>{ 'reverted' => true, 'from' => 'copy' };
        }
        String cartId = E.openForEdit(quoteId, roots);
        Map<String, Object> owners = EsmHA_Offer.mapOf(cart.get(cart.containsKey('ownerAll') ? 'ownerAll' : 'owner'));
        setAll(cartId, EsmHA_Offer.mapOf(t.get('before')), owners);
        E.saveEdit(quoteId, cartId, roots);
        return new Map<String, Object>{ 'reverted' => true };
    }

    Map<String, Object> verify(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart'));
        Map<String, Object> chosen = EsmHA_Offer.mapOf(cart.get('chosen')), owner = EsmHA_Offer.mapOf(cart.get('owner'));
        List<String> groups = new List<String>(), members = new List<String>();
        List<Object> ts = cart.get('targets') instanceof List<Object> ? (List<Object>) cart.get('targets') : new List<Object>();
        // lines on the quote itself (no site, no group, as the native ESM app adds them) are read back too
        Boolean onQuote = false;
        for (Object o : ts) { Map<String, Object> t = (Map<String, Object>) o; if (t.get('groupId') != null) groups.add(String.valueOf(t.get('groupId'))); else if (t.get('memberId') != null) members.add(String.valueOf(t.get('memberId'))); else onQuote = true; }
        Set<String> owners = new Set<String>();
        for (Object o : owner.values()) owners.add(String.valueOf(o));
        // the bundles of this offer on the quote itself: their root references (the setting may sit on a component)
        Set<String> quoteRefs = new Set<String>();
        if (onQuote && cart.get('productId') != null) {
            Id productId = (Id) String.valueOf(cart.get('productId'));
            for (QuoteLineItem r : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null
                                    AND vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c = null WITH USER_MODE LIMIT 500]) if (r.vlocity_cmt__RootItemId__c != null) quoteRefs.add(r.vlocity_cmt__RootItemId__c);
        }
        Integer ok = 0, wrong = 0;
        for (QuoteLineItem l : [SELECT Product2Id, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :owners
                                AND (vlocity_cmt__QuoteGroupId__c IN :groups OR (vlocity_cmt__QuoteMemberId__c IN :members AND vlocity_cmt__QuoteGroupId__c = null) OR vlocity_cmt__RootItemId__c IN :quoteRefs) WITH USER_MODE LIMIT 5000]) {
            Map<String, Object> vals = parse(l.vlocity_cmt__AttributeSelectedValues__c);
            Boolean good = true;
            for (String code : chosen.keySet()) if (String.valueOf(owner.get(code)) == String.valueOf(l.Product2Id) && String.valueOf(vals.get(code)) != String.valueOf(chosen.get(code))) good = false;
            if (good) ok++; else wrong++;
        }
        Boolean pass = wrong == 0 && ok >= ts.size();
        return new Map<String, Object>{ 'ok' => pass, 'expected' => ts.size(), 'withNewValue' => ok, 'withOldValue' => wrong,
            'details' => ok + ' line' + (ok == 1 ? '' : 's') + ' on ' + ts.size() + ' target' + (ts.size() == 1 ? '' : 's') + ' read back with the new value' + (wrong > 0 ? '; ' + wrong + ' still differ' : '') };
    }

    Map<String, Object> discard(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart'));
        List<String> carts = EsmHA_Offer.strs(cart.get('carts'));
        for (String c : carts) E.discardCart(quoteId, c);
        return new Map<String, Object>{ 'discarded' => carts.size() };
    }

    /** Setting values per component name (first line of each component), from the quote lines of these roots or from a whole cart. */
    static Map<String, Map<String, String>> values(String quoteOrCartId, List<String> roots, Boolean byRoots) {
        Map<String, Map<String, String>> out = new Map<String, Map<String, String>>();
        List<QuoteLineItem> ls;
        if (byRoots) {
            Set<String> refs = new Set<String>();
            for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :roots WITH USER_MODE]) refs.add(l.vlocity_cmt__RootItemId__c);
            ls = [SELECT Product2.Name, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :quoteOrCartId AND vlocity_cmt__RootItemId__c IN :refs WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 5000];
        } else ls = [SELECT Product2.Name, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :quoteOrCartId WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 5000];
        for (QuoteLineItem l : ls) {
            if (out.containsKey(l.Product2.Name)) continue;
            Map<String, String> m = new Map<String, String>();
            Map<String, Object> vals = parse(l.vlocity_cmt__AttributeSelectedValues__c);
            for (String k : vals.keySet()) m.put(k, vals.get(k) == null ? null : String.valueOf(vals.get(k)));
            out.put(l.Product2.Name, m);
        }
        return out;
    }

    static Map<String, String> settingLabels(Set<String> productNames) {
        Map<String, String> out = new Map<String, String>();
        for (Product2 p : [SELECT Id, Name FROM Product2 WHERE Name IN :productNames WITH USER_MODE LIMIT 60])
            for (EsmCwSettings.Setting s : E.settingsOf(p.Id)) out.put(p.Name + '|' + s.code, s.label);
        return out;
    }

    static Map<String, Object> parse(String s) {
        if (String.isBlank(s)) return new Map<String, Object>();
        try { Object o = JSON.deserializeUntyped(s); return o instanceof Map<String, Object> ? (Map<String, Object>) o : new Map<String, Object>(); } catch (Exception e) { return new Map<String, Object>(); }
    }
    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
}
