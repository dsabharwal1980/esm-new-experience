/**
 * Harness adapter for reading an Enterprise Quote: overview, sites, breakdowns, lines, price build, discounts, eligibility, order
 * readiness, similar quotes and harness history. Everything is read with the user's own access; prices, discounts and eligibility
 * come from the ESM services the app already uses (EsmCartApi), never computed here.
 */
public with sharing class EsmHA_Quote implements EsmHarness.Adapter {

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (String.isBlank(quoteId)) throw new EsmHarness.HarnessException('No quote given.');
        if (op == 'overview') return overview(quoteId);
        if (op == 'sites') return sites(quoteId, input);
        if (op == 'breakdown') return breakdown(quoteId, str(input.get('by')), input);
        if (op == 'lines') return lines(quoteId, str(input.get('search')), intOr(input.get('size'), 25));
        if (op == 'priceBuild') return priceBuild(quoteId, str(input.get('offer')), str(input.get('places')));
        if (op == 'discounts') return discounts(quoteId);
        if (op == 'eligibility') return eligibility(quoteId, str(input.get('offer')), input.get('sites'), ctx);
        if (op == 'readiness') return readiness(quoteId);
        if (op == 'similar') return similar(quoteId, input == null || input.get('offer') == null ? null : String.valueOf(input.get('offer')));
        if (op == 'history') return history(quoteId, intOr(input.get('size'), 20));
        if (op == 'asyncCheck') { Boolean running = false; try { running = EsmHarnessEsm.svc.asyncRunning(quoteId); } catch (Exception e) { running = false; }
            return new Map<String, Object>{ 'ok' => !running, 'message' => running ? 'ESM is still processing a background job on this quote; try again in a few minutes.' : 'No ESM background job running' }; }
        if (op == 'atMost') { Decimal v = EsmHarness.toDecimal(input.get('value')), lim = EsmHarness.toDecimal(input.get('limit'));
            Boolean ok = v == null || lim == null || v.abs() <= lim;
            return new Map<String, Object>{ 'ok' => ok, 'message' => ok ? 'Within ' + lim : String.valueOf(input.get('message')) }; }
        if (op == 'countNotChecked') { Map<String, Object> o = overview(quoteId); return new Map<String, Object>{ 'count' => o.get('notChecked') }; }
        throw new EsmHarness.HarnessException('EsmHA_Quote has no operation ' + op);
    }

    /* ---------------------------------------------------------------- overview */
    public static Map<String, Object> overview(String quoteId) {
        Quote q = [SELECT Id, Name, Account.Name, Status, vlocity_cmt__PriceListId__r.Name, CreatedDate FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        Integer sites = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
        Map<String, Object> access = new Map<String, Object>();
        Integer notChecked = 0, noAccess = 0;
        for (AggregateResult ar : [SELECT vlocity_cmt__BroadbandConnectionType__c t, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE GROUP BY vlocity_cmt__BroadbandConnectionType__c]) {
            String t = (String) ar.get('t'); Integer n = (Integer) ar.get('n');
            access.put(t == null ? 'Not checked' : t, n);
            if (t == null) notChecked += n; else if (t == 'None') noAccess += n;
        }
        List<Object> groups = new List<Object>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name, vlocity_cmt__MemberCount__c, vlocity_cmt__ExpectedMemberCount__c FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE ORDER BY Name])
            groups.add(new Map<String, Object>{ 'id' => g.Id, 'name' => g.Name, 'sites' => g.vlocity_cmt__MemberCount__c, 'expected' => g.vlocity_cmt__ExpectedMemberCount__c });
        Decimal rec = 0, ot = 0; Integer roots = 0;
        for (AggregateResult ar : [SELECT COUNT(Id) n, SUM(vlocity_cmt__EffectiveRecurringTotal__c) r, SUM(vlocity_cmt__EffectiveOneTimeTotal__c) o FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) {
            roots = (Integer) ar.get('n'); rec = nz((Decimal) ar.get('r')); ot = nz((Decimal) ar.get('o'));
        }
        Integer carts = [SELECT COUNT() FROM Quote WHERE vlocity_cmt__ParentQuoteId__c = :quoteId AND RecordType.DeveloperName = 'WorkingCart' WITH USER_MODE];
        // what the seller sees: prepared changes waiting to be applied or discarded (a working cart is only where ESM priced one)
        Integer waitingChanges = [SELECT COUNT() FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Status__c = 'Previewed' AND Option_Group__c = null WITH USER_MODE];
        Integer pending = 0, discounts = 0;
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 500]) {
            discounts++;
            if (d.vlocity_cmt__ApprovalStatus__c == 'Submitted' || d.vlocity_cmt__ApprovalStatus__c == 'Pending') pending++;
        }
        Integer harnessOpen = [SELECT COUNT() FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Status__c IN ('Previewed', 'Applying') WITH USER_MODE];
        // the quote's orders, once created: the master order and its sub-orders (the last step of the path to order)
        String masterOrder = null, orderStatus = null; Integer subOrders = 0;
        for (Order o : [SELECT OrderNumber, Status, RecordType.DeveloperName FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 200]) {
            if (o.RecordType.DeveloperName == 'MasterOrder') { if (masterOrder == null) { masterOrder = o.OrderNumber; orderStatus = o.Status; } }
            else subOrders++;
        }
        return new Map<String, Object>{ 'quoteId' => q.Id, 'quoteName' => q.Name, 'account' => q.Account.Name, 'status' => q.Status, 'priceList' => q.vlocity_cmt__PriceListId__r.Name,
            'sites' => sites, 'access' => access, 'notChecked' => notChecked, 'noAccess' => noAccess, 'groups' => groups, 'rootLines' => roots,
            'recurringTotal' => rec.setScale(2), 'oneTimeTotal' => ot.setScale(2), 'openCarts' => carts, 'waitingChanges' => waitingChanges, 'discounts' => discounts, 'pendingDiscounts' => pending,
            'ruleMessages' => ruleMessages(quoteId), 'openChanges' => harnessOpen, 'masterOrder' => masterOrder, 'orderStatus' => orderStatus, 'subOrders' => subOrders };
    }

    /** Rule and validation messages ESM recorded for the quote (site check toolkit's results object, when installed). */
    public static Integer ruleMessages(String quoteId) {
        try {
            return Database.countQuery('SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId', AccessLevel.USER_MODE);
        } catch (Exception e) { return 0; }
    }

    /* ---------------------------------------------------------------- sites */
    public static Map<String, Object> sites(String quoteId, Map<String, Object> input) {
        String w = ' WHERE vlocity_cmt__QuoteId__c = :quoteId';
        Map<String, Object> b = new Map<String, Object>{ 'quoteId' => quoteId };
        String city = str(input.get('city')), grp = str(input.get('group')), acc = str(input.get('access')), search = str(input.get('search'));
        if (String.isNotBlank(city)) { w += ' AND vlocity_cmt__City__c = :city'; b.put('city', city); }
        if (grp == NO_GROUP) w += ' AND vlocity_cmt__QuoteGroupId__c = null';
        else if (String.isNotBlank(grp)) { w += ' AND vlocity_cmt__QuoteGroupId__r.Name = :grp'; b.put('grp', grp); }
        // the offers on the quote's sites: a root line is on one site or on a quote group (all its sites)
        List<QuoteLineItem> roots = rootPlaces(quoteId);
        String offer = str(input.get('offer')), line = str(input.get('line'));
        if (String.isNotBlank(offer) || String.isNotBlank(line)) {
            Set<Id> mids = new Set<Id>(), gids = new Set<Id>();
            for (QuoteLineItem q : roots) {
                if (offer == NO_OFFER || (String.isNotBlank(line) ? String.valueOf(q.Id) == line : q.Product2.Name == offer)) {
                    if (q.vlocity_cmt__QuoteMemberId__c != null) mids.add(q.vlocity_cmt__QuoteMemberId__c);
                    if (q.vlocity_cmt__QuoteGroupId__c != null) gids.add(q.vlocity_cmt__QuoteGroupId__c);
                }
            }
            b.put('mids', mids); b.put('gids', gids);
            w += offer == NO_OFFER && String.isBlank(line) ? ' AND Id NOT IN :mids AND (vlocity_cmt__QuoteGroupId__c = null OR vlocity_cmt__QuoteGroupId__c NOT IN :gids)'
                : ' AND (Id IN :mids OR vlocity_cmt__QuoteGroupId__c IN :gids)';
        }
        if (String.isNotBlank(acc)) {
            if (acc.equalsIgnoreCase('Not checked')) w += ' AND vlocity_cmt__BroadbandConnectionType__c = null';
            else { w += ' AND vlocity_cmt__BroadbandConnectionType__c = :acc'; b.put('acc', EsmHarnessSettings.accessValue(acc) == null ? acc : EsmHarnessSettings.accessValue(acc)); }
        }
        if (String.isNotBlank(search)) { w += ' AND (Name LIKE :s OR vlocity_cmt__Title__c LIKE :s OR vlocity_cmt__PostalCode__c LIKE :s OR vlocity_cmt__City__c LIKE :s)'; b.put('s', '%' + search + '%'); }
        Integer total = Database.countQueryWithBinds('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c' + w, b, AccessLevel.USER_MODE);
        Integer lim = Math.min(intOr(input.get('size'), 50), 500);
        b.put('lim', lim);
        List<Object> rows = new List<Object>();
        for (SObject s : Database.queryWithBinds('SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, ' +
                'vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c' + w + ' ORDER BY vlocity_cmt__City__c, Name LIMIT :lim', b, AccessLevel.USER_MODE)) {
            vlocity_cmt__QuoteMember__c m = (vlocity_cmt__QuoteMember__c) s;
            rows.add(new Map<String, Object>{ 'id' => m.Id, 'site' => m.vlocity_cmt__Title__c == null ? m.Name : m.vlocity_cmt__Title__c,
                'street' => String.join(new List<String>{ nzs(m.vlocity_cmt__Address1__c), nzs(m.vlocity_cmt__StreetAddress__c == null ? m.Name : m.vlocity_cmt__StreetAddress__c) }, ' ').trim(),
                'city' => m.vlocity_cmt__City__c, 'postcode' => m.vlocity_cmt__PostalCode__c, 'access' => m.vlocity_cmt__BroadbandConnectionType__c == null ? 'Not checked' : m.vlocity_cmt__BroadbandConnectionType__c,
                'speed' => m.vlocity_cmt__MaxDownloadSpeed__c, 'group' => m.vlocity_cmt__QuoteGroupId__r == null ? null : m.vlocity_cmt__QuoteGroupId__r.Name,
                'offers' => offersAt(roots, m.Id, m.vlocity_cmt__QuoteGroupId__c) });
        }
        return new Map<String, Object>{ 'total' => total, 'rows' => rows, 'shown' => rows.size() };
    }

    public static final String NO_GROUP = 'Not in a group', NO_OFFER = 'No offer yet';

    /** The quote's root lines with where they are: one site (quote member) or a quote group. */
    public static List<QuoteLineItem> rootPlaces(String quoteId) {
        return [SELECT Id, Product2.Name, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c FROM QuoteLineItem
                WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND (vlocity_cmt__QuoteMemberId__c != null OR vlocity_cmt__QuoteGroupId__c != null) WITH USER_MODE ORDER BY Product2.Name LIMIT 2000];
    }

    /** The offers a site has: those on the site itself and those on its quote group. */
    public static List<String> offersAt(List<QuoteLineItem> roots, Id memberId, Id groupId) {
        List<String> out = new List<String>();
        for (QuoteLineItem q : roots)
            if ((q.vlocity_cmt__QuoteMemberId__c != null && q.vlocity_cmt__QuoteMemberId__c == memberId) || (groupId != null && q.vlocity_cmt__QuoteGroupId__c == groupId))
                if (!out.contains(q.Product2.Name)) out.add(q.Product2.Name);
        return out;
    }

    /** What the quote's sites can be narrowed by, each choice with how many sites it leaves. */
    public static Map<String, Object> siteFilters(String quoteId, List<Object> groups) {
        Integer all = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
        Map<Id, Integer> groupSize = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE GROUP BY vlocity_cmt__QuoteGroupId__c])
            groupSize.put((Id) ar.get('g'), (Integer) ar.get('n'));
        List<Object> grp = new List<Object>();
        Integer inGroups = 0;
        for (Object o : groups == null ? new List<Object>() : groups) {
            Map<String, Object> g = (Map<String, Object>) o; Id gid = (Id) String.valueOf(g.get('id'));
            Integer n = groupSize.containsKey(gid) ? groupSize.get(gid) : 0; inGroups += n;
            grp.add(new Map<String, Object>{ 'value' => g.get('name'), 'count' => n });
        }
        if (!grp.isEmpty() && all > inGroups) grp.add(new Map<String, Object>{ 'value' => NO_GROUP, 'count' => all - inGroups });
        List<Object> towns = new List<Object>(), access = new List<Object>();
        for (Object o : (List<Object>) breakdown(quoteId, 'city', new Map<String, Object>{ 'top' => 50 }).get('rows')) { Map<String, Object> r = (Map<String, Object>) o; towns.add(new Map<String, Object>{ 'value' => r.get('label'), 'count' => r.get('value') }); }
        for (Object o : (List<Object>) breakdown(quoteId, 'access', new Map<String, Object>()).get('rows')) { Map<String, Object> r = (Map<String, Object>) o; access.add(new Map<String, Object>{ 'value' => r.get('label'), 'count' => r.get('value') }); }
        // sites per offer: the sites of its groups plus its single sites (a site counted once)
        Map<String, Set<Id>> gOf = new Map<String, Set<Id>>(), mOf = new Map<String, Set<Id>>();
        Set<Id> coveredG = new Set<Id>(), coveredM = new Set<Id>();
        List<QuoteLineItem> roots = rootPlaces(quoteId);
        for (QuoteLineItem q : roots) {
            String k = q.Product2.Name;
            if (!gOf.containsKey(k)) { gOf.put(k, new Set<Id>()); mOf.put(k, new Set<Id>()); }
            if (q.vlocity_cmt__QuoteGroupId__c != null) { gOf.get(k).add(q.vlocity_cmt__QuoteGroupId__c); coveredG.add(q.vlocity_cmt__QuoteGroupId__c); }
            if (q.vlocity_cmt__QuoteMemberId__c != null) { mOf.get(k).add(q.vlocity_cmt__QuoteMemberId__c); coveredM.add(q.vlocity_cmt__QuoteMemberId__c); }
        }
        Map<Id, Id> groupOfMember = new Map<Id, Id>();
        Set<Id> singles = new Set<Id>(coveredM);
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :singles WITH USER_MODE]) groupOfMember.put(m.Id, m.vlocity_cmt__QuoteGroupId__c);
        List<Object> offers = new List<Object>();
        for (String k : gOf.keySet()) {
            Integer n = 0;
            for (Id g : gOf.get(k)) n += groupSize.containsKey(g) ? groupSize.get(g) : 0;
            for (Id m : mOf.get(k)) if (!gOf.get(k).contains(groupOfMember.get(m))) n++;
            offers.add(new Map<String, Object>{ 'value' => k, 'count' => n });
        }
        Integer covered = 0;
        for (Id g : coveredG) covered += groupSize.containsKey(g) ? groupSize.get(g) : 0;
        for (Id m : coveredM) if (!coveredG.contains(groupOfMember.get(m))) covered++;
        if (!offers.isEmpty() && all > covered) offers.add(new Map<String, Object>{ 'value' => NO_OFFER, 'count' => all - covered });
        return new Map<String, Object>{ 'group' => grp, 'town' => towns, 'access' => access, 'offer' => offers };
    }

    public static Map<String, Object> breakdown(String quoteId, String byWhat, Map<String, Object> input) {
        String f = byWhat == 'group' ? 'vlocity_cmt__QuoteGroupId__r.Name' : byWhat == 'access' ? 'vlocity_cmt__BroadbandConnectionType__c' : 'vlocity_cmt__City__c';
        String w = ' WHERE vlocity_cmt__QuoteId__c = :quoteId';
        Map<String, Object> b = new Map<String, Object>{ 'quoteId' => quoteId };
        String acc = str(input.get('access'));
        if (String.isNotBlank(acc)) {
            if (acc.equalsIgnoreCase('Not checked')) w += ' AND vlocity_cmt__BroadbandConnectionType__c = null';
            else { w += ' AND vlocity_cmt__BroadbandConnectionType__c = :acc'; b.put('acc', EsmHarnessSettings.accessValue(acc) == null ? acc : EsmHarnessSettings.accessValue(acc)); }
        }
        List<Object> rows = new List<Object>();
        Integer top = Math.min(intOr(input.get('top'), 12), 50);
        for (AggregateResult ar : (List<AggregateResult>) Database.queryWithBinds('SELECT ' + f + ' k, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c' + w + ' GROUP BY ' + f + ' ORDER BY COUNT(Id) DESC LIMIT ' + top, b, AccessLevel.USER_MODE))
            rows.add(new Map<String, Object>{ 'label' => ar.get('k') == null ? (byWhat == 'access' ? 'Not checked' : byWhat == 'group' ? 'Not in a group' : 'No town given') : ar.get('k'), 'value' => ar.get('n') });
        return new Map<String, Object>{ 'by' => byWhat == null ? 'city' : byWhat, 'rows' => rows };
    }

    /* ---------------------------------------------------------------- lines and prices (from EsmCartApi) */
    public static Map<String, Object> lines(String quoteId, String search, Integer size) {
        Map<String, Object> s = EsmCartApi.getSummaryLines(quoteId, '1', String.valueOf(Math.min(size, 100)), search);
        List<Object> rows = new List<Object>();
        for (Object o : (List<Object>) s.get('rows')) {
            Map<String, Object> r = (Map<String, Object>) o;
            Map<String, Object> v = (Map<String, Object>) ((List<Object>) r.get('variants'))[0];
            List<String> settings = new List<String>();
            for (Object x : (List<Object>) v.get('settings')) if (x instanceof Map<String, Object>) settings.add(String.valueOf(((Map<String, Object>) x).get('label')) + ': ' + String.valueOf(((Map<String, Object>) x).get('value')));
            // what the offer costs: the whole bundle (its components too), for every location the line covers
            Integer n = v.get('count') == null ? 1 : Integer.valueOf(v.get('count'));
            Decimal perR = EsmHarness.toDecimal(v.get('bundleRecurring')), perO = EsmHarness.toDecimal(v.get('bundleOneTime'));
            if (perR == null) perR = EsmHarness.toDecimal(v.get('recurringNet'));
            if (perO == null) perO = EsmHarness.toDecimal(v.get('oneTimeNet'));
            Decimal mo = perR == null ? 0 : perR * n, ot = perO == null ? 0 : perO * n;
            String price = EsmHarnessSettings.money(mo) + ' a month' + (ot != 0 ? ' · ' + EsmHarnessSettings.money(ot) + ' one-time' : '')
                + (n > 1 ? ' (' + n + ' sites, ' + EsmHarnessSettings.money(perR == null ? 0 : perR) + ' a month each)' : '');
            rows.add(new Map<String, Object>{ 'lineId' => v.get('lineId'), 'offer' => r.get('name'), 'appliesTo' => v.get('member') != null ? v.get('member') : v.get('site'),
                'price' => price, 'sites' => n, 'monthly' => mo, 'oneTime' => ot, 'monthlyEach' => perR, 'oneTimeEach' => perO,
                // exactly where the line is, so an action on the row needs no choosing: its site or its quote group
                'memberIds' => v.get('memberIds'), 'groupId' => v.get('groupId'), 'quantity' => v.get('quantity'),
                'settings' => String.join(settings, ' · '), 'action' => v.get('action'), 'added' => v.get('createdDate'),
                // how the price per site is built (list price, promotions, discounts, manual adjustments), from ESM's own price trail
                'monthlySteps' => withIncluded((List<Object>) v.get('recurringTrail'), perR), 'oneTimeSteps' => withIncluded((List<Object>) v.get('oneTimeTrail'), perO) });
        }
        return new Map<String, Object>{ 'total' => s.get('total'), 'rows' => rows, 'recurringTotal' => s.get('recurringTotal'), 'oneTimeTotal' => s.get('oneTimeTotal') };
    }

    /**
     * How prices are built, for one offer, several (comma-separated) or every offer on the quote (empty or "all"): each line the offers
     * have (a site or a quote group), its steps per site from ESM's price trail (list price, promotions, discounts, manual adjustments)
     * and its total for every site it covers; and the whole of it added up by kind of step.
     */
    public static Map<String, Object> priceBuild(String quoteId, String offer) { return priceBuild(quoteId, offer, null); }
    /** places: the sites or quote groups asked about ("Regional office, Retail store"); only the lines there are counted */
    public static Map<String, Object> priceBuild(String quoteId, String offer, String places) {
        List<String> at = new List<String>();
        if (String.isNotBlank(places)) for (String w : places.split(',')) if (String.isNotBlank(w)) at.add(w.trim().toLowerCase().removeStart('the ').removeEnd(' sites').removeEnd(' site').trim());
        Set<String> wanted = new Set<String>();
        if (String.isNotBlank(offer) && offer.trim().toLowerCase() != 'all') for (String o : offer.split(',')) if (String.isNotBlank(o)) wanted.add(o.trim().toLowerCase());
        List<Object> rows = new List<Object>();
        Map<String, Decimal> monthlyBy = new Map<String, Decimal>(), oneTimeBy = new Map<String, Decimal>();
        Decimal monthly = 0, oneTime = 0;
        Map<String, Object> first = null;
        for (Object o : (List<Object>) lines(quoteId, null, 100).get('rows')) {
            Map<String, Object> r = (Map<String, Object>) o;
            if (!wanted.isEmpty() && !wanted.contains(String.valueOf(r.get('offer')).toLowerCase())) continue;
            if (!at.isEmpty()) {
                String placeOf = String.valueOf(r.get('appliesTo')).toLowerCase().replace(' (group)', '');
                Boolean hit = false;
                for (String w : at) if (placeOf == w || placeOf.contains(w) || w.contains(placeOf)) hit = true;
                if (!hit) continue;
            }
            Integer n = r.get('sites') == null ? 1 : Integer.valueOf(r.get('sites'));
            List<Object> ms = r.get('monthlySteps') instanceof List<Object> ? (List<Object>) r.get('monthlySteps') : new List<Object>();
            List<Object> os = r.get('oneTimeSteps') instanceof List<Object> ? (List<Object>) r.get('oneTimeSteps') : new List<Object>();
            addBy(monthlyBy, ms, n); addBy(oneTimeBy, os, n);
            monthly += EsmHarness.toDecimal(r.get('monthly')) == null ? 0 : EsmHarness.toDecimal(r.get('monthly'));
            oneTime += EsmHarness.toDecimal(r.get('oneTime')) == null ? 0 : EsmHarness.toDecimal(r.get('oneTime'));
            Decimal each = EsmHarness.toDecimal(r.get('monthlyEach'));
            rows.add(new Map<String, Object>{ 'name' => r.get('offer') + ' · ' + r.get('appliesTo'),
                'detail' => stepsText(ms),
                'amount' => (each == null ? '' : EsmHarnessSettings.money(each) + ' a site') + (n > 1 ? ' × ' + n + ' = ' : (each == null ? '' : ' · ')) + EsmHarnessSettings.money(EsmHarness.toDecimal(r.get('monthly'))) + ' a month' });
            if (first == null) first = new Map<String, Object>{ 'offer' => r.get('offer'), 'appliesTo' => r.get('appliesTo'), 'monthlySteps' => ms, 'oneTimeSteps' => os, 'monthly' => r.get('monthlyEach'), 'oneTime' => r.get('oneTimeEach'),
                'lineId' => r.get('lineId'), 'sites' => n, 'monthlyTotal' => r.get('monthly'), 'oneTimeTotal' => r.get('oneTime') };
        }
        if (rows.isEmpty()) return new Map<String, Object>{ 'found' => false, 'message' => (wanted.isEmpty() ? 'No lines' : 'No line for ' + offer) + (at.isEmpty() ? '' : ' at ' + places) + ' on this quote.' };
        // one line: the steps as before (list price, each step, the price per site)
        if (rows.size() == 1) return oneLine(quoteId, first);
        Decimal listTotal = monthlyBy.containsKey('list') ? monthlyBy.get('list') : 0, reduced = monthly - listTotal;
        // the whole of it first: every step added up for every site, then each line
        rows.add(0, new Map<String, Object>{ 'name' => at.isEmpty() ? 'All these offers together' : 'Together, at ' + places, 'detail' => byKindText(monthlyBy, oneTimeBy), 'amount' => EsmHarnessSettings.money(monthly) + ' a month' });
        return new Map<String, Object>{ 'found' => true, 'monthly' => monthly, 'oneTime' => oneTime, 'reductionsMonthly' => reduced, 'lines' => rows };
    }
    /**
     * One offer: the price a site and in total, and how the price a site is built from every product in the bundle (the offer and the
     * products it includes), each with its list price and the promotions and discounts ESM applied, from ESM's own price trail.
     */
    static Map<String, Object> oneLine(String quoteId, Map<String, Object> r) {
        Integer n = r.get('sites') == null ? 1 : Integer.valueOf(r.get('sites'));
        Decimal eachR = EsmHarness.toDecimal(r.get('monthly')), eachO = EsmHarness.toDecimal(r.get('oneTime'));
        List<Object> ms = (List<Object>) r.get('monthlySteps'), os = (List<Object>) r.get('oneTimeSteps');
        try {
            // each product's own price trail, when there is room for it in this request
            if (Limits.getQueries() > Limits.getLimitQueries() - 40) throw new EsmHarness.HarnessException('no room');
            Map<String, Object> tree = EsmCartApi.getLineTree(quoteId, String.valueOf(r.get('lineId')), null, false);
            List<Object> items = tree.get('items') instanceof List<Object> ? (List<Object>) tree.get('items') : new List<Object>();
            if (items.size() > 1) { ms = bundleSteps(items, 'recurringTrail', eachR); os = bundleSteps(items, 'oneTimeTrail', eachO); }
        } catch (Exception e) { ms = withIncluded(ms, eachR); os = withIncluded(os, eachO); }
        Map<String, Object> out = new Map<String, Object>{ 'found' => true, 'offer' => r.get('offer'), 'appliesTo' => r.get('appliesTo'), 'sites' => n,
            'monthlyASite' => eachR, 'oneTimeASite' => eachO, 'monthlySteps' => ms, 'oneTimeSteps' => os };
        if (n > 1) { out.put('monthlyInTotal', r.get('monthlyTotal')); out.put('oneTimeInTotal', r.get('oneTimeTotal')); }
        return out;
    }
    /** every product's steps, a site: "BT Net Access (included) · List price", its discounts; checked against ESM's price a site */
    static List<Object> bundleSteps(List<Object> items, String trailKey, Decimal each) {
        List<Object> out = new List<Object>();
        Decimal running = 0;
        for (Integer i = 0; i < items.size(); i++) {
            Map<String, Object> it = (Map<String, Object>) items[i];
            Decimal q = i == 0 ? 1 : (EsmHarness.toDecimal(it.get('quantity')) == null ? 1 : EsmHarness.toDecimal(it.get('quantity')));
            List<Object> trail = it.get(trailKey) instanceof List<Object> ? (List<Object>) it.get(trailKey) : new List<Object>();
            for (Object o : trail) {
                Map<String, Object> st = ((Map<String, Object>) o).clone();
                Decimal a = EsmHarness.toDecimal(st.get('amount')); if (a == null || a == 0) continue;
                a = a * q; running += a;
                // the list price names the product; its promotions and discounts follow it, with their own names
                String lbl = st.get('kind') == 'list' ? it.get('name') + (i == 0 ? '' : ' (included)') + (q > 1 ? ' ×' + q.stripTrailingZeros().toPlainString() : '') + ' · list price' : String.valueOf(st.get('label'));
                st.put('label', lbl.abbreviate(60));
                st.put('amount', a); st.put('running', running);
                out.add(st);
            }
        }
        if (each != null && (each - running).abs() >= 0.01) out.add(new Map<String, Object>{ 'kind' => 'other', 'label' => 'Other ESM pricing', 'amount' => each - running, 'running' => each });
        return out;
    }
    /** the offer's own steps, then what the products it includes add, so the steps reach ESM's price a site */
    static List<Object> withIncluded(List<Object> steps, Decimal each) {
        List<Object> out = steps == null ? new List<Object>() : new List<Object>(steps);
        Decimal running = 0;
        for (Object o : out) { Decimal a = EsmHarness.toDecimal(((Map<String, Object>) o).get('amount')); if (a != null) running += a; }
        if (each != null && (each - running).abs() >= 0.01) out.add(new Map<String, Object>{ 'kind' => 'included', 'label' => 'Products included in the offer', 'how' => 'their own prices, after the same discounts', 'amount' => each - running, 'running' => each });
        return out;
    }
    static void addBy(Map<String, Decimal> sums, List<Object> steps, Integer n) {
        for (Object o : steps) {
            Map<String, Object> st = (Map<String, Object>) o;
            String k = st.get('kind') == null ? 'other' : String.valueOf(st.get('kind'));
            Decimal a = EsmHarness.toDecimal(st.get('amount')); if (a == null) continue;
            sums.put(k, (sums.containsKey(k) ? sums.get(k) : 0) + a * n);
        }
    }
    static String stepsText(List<Object> steps) {
        List<String> out = new List<String>();
        for (Object o : steps) { Map<String, Object> st = (Map<String, Object>) o; out.add(st.get('label') + ' ' + EsmHarnessSettings.money(EsmHarness.toDecimal(st.get('amount')))); }
        return String.join(out, ' · ');
    }
    static String byKindText(Map<String, Decimal> m, Map<String, Decimal> o) {
        Map<String, String> words = new Map<String, String>{ 'list' => 'List price', 'promotion' => 'Promotions', 'discount' => 'Discounts', 'adjustment' => 'Manual adjustments' };
        List<String> out = new List<String>();
        for (String k : new List<String>{ 'list', 'promotion', 'discount', 'adjustment' }) if (m.containsKey(k)) out.add(words.get(k) + ' ' + EsmHarnessSettings.money(m.get(k)) + ' a month' + (o.containsKey(k) && o.get(k) != 0 ? ', ' + EsmHarnessSettings.money(o.get(k)) + ' one-time' : ''));
        return String.join(out, ' · ');
    }

    /** Where a discount stands, in business words (ESM's own status field stays "Not Activated" for custom discounts). */
    static String stateOf(Map<String, Object> x, Boolean noPricing) {
        String a = x.get('approvalStatus') == null ? '' : String.valueOf(x.get('approvalStatus'));
        if (a == 'Rejected') return 'Rejected';
        if (a == 'Pending' || a == 'Submitted') return 'Waiting for approval';
        if (a == 'Approved' && (x.get('held') == true || noPricing)) return 'Approved, not applied yet';
        return 'In the price' + (a == 'Approved' ? ' (approved)' : '');
    }

    public static Map<String, Object> discounts(String quoteId) {
        Map<String, Object> d = EsmCartApi.getDiscounts(quoteId);
        List<Object> rows = new List<Object>();
        for (Object o : (List<Object>) d.get('discounts')) {
            Map<String, Object> x = (Map<String, Object>) o;
            List<String> amounts = new List<String>();
            if (x.get('pricing') instanceof List<Object>) for (Object p : (List<Object>) x.get('pricing')) {
                Map<String, Object> pm = (Map<String, Object>) p;
                Decimal av = EsmHarness.toDecimal(pm.get('value')); av = av == null ? 0 : av.abs();
                amounts.add((pm.get('method') == 'percent' ? String.valueOf(av) + '%' : EsmHarnessSettings.money(av)) + (pm.get('charge') == 'oneTime' ? ' one-time' : ' monthly'));
            }
            rows.add(new Map<String, Object>{ 'id' => x.get('id'), 'name' => x.get('name'), 'amount' => String.join(amounts, ', '), 'appliesTo' => x.get('appliesToAll') == true ? 'All lines' : 'Some offers',
                'approval' => x.get('approvalStatus'), 'held' => x.get('held'), 'status' => stateOf(x, amounts.isEmpty()), 'approver' => x.get('approver') });
        }
        return new Map<String, Object>{ 'rows' => rows, 'total' => rows.size(), 'approval' => d.get('approval') };
    }

    /** Which sites cannot take an offer, and why (ESM's eligibility rules through the app's eligibility service). */
    public static Map<String, Object> eligibility(String quoteId, String offer, Object sites, EsmHarness.Context ctx) {
        if (String.isBlank(offer)) throw new EsmHarness.HarnessException('Say which offer to check.');
        List<Map<String, Object>> found = EsmCw_FindProducts.search(quoteId, offer, 5);
        if (found.isEmpty()) return new Map<String, Object>{ 'found' => false, 'message' => '"' + offer + '" is not an offer on this quote\'s price list.' };
        Map<String, Object> p = found[0];
        for (Map<String, Object> x : found) if (String.valueOf(x.get('name')).equalsIgnoreCase(offer)) p = x;
        String memberCsv = null, groupCsv = null;
        if (sites != null && String.isNotBlank(String.valueOf(sites))) {
            EsmHarnessScope.Scope sc = EsmHarnessScope.resolve(quoteId, sites, ctx == null ? null : ctx.vars.get('selection'));
            memberCsv = sc.memberIds.isEmpty() ? null : String.join(sc.memberIds, ',');
            groupCsv = sc.groupIds.isEmpty() ? null : String.join(sc.groupIds, ',');
        }
        Map<String, Object> el = EsmCartApi.getEligibility(quoteId, groupCsv, memberCsv, null, null, null);
        Map<String, Object> e = (Map<String, Object>) ((Map<String, Object>) el.get('products')).get(String.valueOf(p.get('code')));
        Integer ineligible = e == null ? 0 : (Integer) e.get('ineligible');
        List<Object> reasons = new List<Object>();
        if (e != null && e.get('reasons') instanceof List<Object>) for (Object r : (List<Object>) e.get('reasons')) {
            Map<String, Object> rr = (Map<String, Object>) r;
            reasons.add(new Map<String, Object>{ 'label' => rr.get('message') == null ? 'Without ' + rr.get('required') : rr.get('message'), 'value' => rr.get('count') });
        }
        return new Map<String, Object>{ 'found' => true, 'offer' => p.get('name'), 'code' => p.get('code'), 'checked' => el.get('total'),
            'ineligible' => ineligible, 'reasons' => reasons };
    }

    /* ---------------------------------------------------------------- order readiness */
    public static Map<String, Object> readiness(String quoteId) {
        Map<String, Object> o = overview(quoteId);
        List<Object> items = new List<Object>();
        // the orders themselves, once created (master order, sub-orders and their status)
        items.add(new Map<String, Object>{ 'label' => 'Orders', 'ok' => true, 'severity' => 'Info',
            'detail' => o.get('masterOrder') == null ? 'Not created yet' : 'Order ' + o.get('masterOrder') + ' with ' + o.get('subOrders') + ' sub-order' + ((Integer) o.get('subOrders') == 1 ? '' : 's') + (o.get('orderStatus') == null ? '' : ' (' + o.get('orderStatus') + ')') });
        items.add(item('Sites checked for access', (Integer) o.get('notChecked'), 'site not checked yet', 'sites not checked yet', 'Warn'));
        items.add(item('Sites with access', (Integer) o.get('noAccess'), 'site has no access', 'sites have no access', 'Warn'));
        items.add(item('Prepared changes applied or discarded', (Integer) o.get('waitingChanges'), 'change waiting for you to apply', 'changes waiting for you to apply', 'Warn'));
        items.add(item('Discounts decided', (Integer) o.get('pendingDiscounts'), 'discount awaiting approval', 'discounts awaiting approval', 'Warn'));
        items.add(item('Rule messages cleared', (Integer) o.get('ruleMessages'), 'rule message', 'rule messages', 'Warn'));
        items.add(item('Lines on the quote', (Integer) o.get('rootLines') == 0 ? 1 : 0, 'no lines yet', 'no lines yet', 'Block'));
        Integer open = 0;
        for (Object x : items) if (((Map<String, Object>) x).get('ok') == false) open++;
        return new Map<String, Object>{ 'items' => items, 'open' => open, 'ready' => open == 0, 'count' => open };
    }
    static Map<String, Object> item(String label, Integer n, String one, String many, String severity) {
        return new Map<String, Object>{ 'label' => label, 'ok' => n == null || n == 0, 'count' => n, 'detail' => n == null || n == 0 ? 'Done' : n + ' ' + (n == 1 ? one : many), 'severity' => severity };
    }

    /* ---------------------------------------------------------------- similar quotes */
    public static Map<String, Object> similar(String quoteId) { return similar(quoteId, null); }
    /**
     * The customer's other quotes that have offers on them: each with its monthly total, its discounts, and (when an offer is named)
     * that offer's price per site on it, so the seller sees what was sold before. Read in three queries, whatever the number of quotes.
     */
    public static Map<String, Object> similar(String quoteId, String offer) {
        Quote q = [SELECT AccountId FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        Map<Id, Quote> qs = new Map<Id, Quote>([SELECT Id, Name, CreatedDate, Status, vlocity_cmt__EffectiveRecurringTotal__c, (SELECT Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscounts__r LIMIT 5)
                        FROM Quote WHERE AccountId = :q.AccountId AND Id != :quoteId AND RecordType.DeveloperName = 'EnterpriseQuote' WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 30]);
        Map<Id, Integer> lines = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT QuoteId qid, COUNT(Id) n FROM QuoteLineItem WHERE QuoteId IN :qs.keySet() AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY QuoteId])
            lines.put((Id) ar.get('qid'), (Integer) ar.get('n'));
        Map<Id, Decimal> each = new Map<Id, Decimal>();
        if (String.isNotBlank(offer))
            for (QuoteLineItem l : [SELECT QuoteId, Quantity, vlocity_cmt__EffectiveRecurringTotal__c FROM QuoteLineItem WHERE QuoteId IN :qs.keySet() AND vlocity_cmt__ParentItemId__c = null AND Product2.Name = :offer WITH USER_MODE LIMIT 500])
                if (!each.containsKey(l.QuoteId) && l.vlocity_cmt__EffectiveRecurringTotal__c != null) each.put(l.QuoteId, l.vlocity_cmt__EffectiveRecurringTotal__c / (l.Quantity == null || l.Quantity == 0 ? 1 : l.Quantity));
        List<Object> rows = new List<Object>(), withOffer = new List<Object>();
        for (Quote o : qs.values()) {
            if (!lines.containsKey(o.Id)) continue;   // a quote with nothing on it says nothing about prices
            List<String> ds = new List<String>();
            for (vlocity_cmt__QuoteDiscount__c d : o.vlocity_cmt__QuoteDiscounts__r) ds.add(d.Name + (d.vlocity_cmt__ApprovalStatus__c == null ? '' : ' (' + d.vlocity_cmt__ApprovalStatus__c + ')'));
            Map<String, Object> r = new Map<String, Object>{ 'id' => o.Id, 'name' => o.Name, 'created' => o.CreatedDate.date(), 'status' => o.Status, 'offers' => lines.get(o.Id),
                'monthly' => EsmHarnessSettings.money(o.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : o.vlocity_cmt__EffectiveRecurringTotal__c) + ' a month', 'discounts' => ds.isEmpty() ? 'None' : String.join(ds, '; ') };
            // with an offer named, the row leads with that offer's price per site; the quote's total goes beside its status
            if (each.containsKey(o.Id)) { r.put('status', o.Status + ' · ' + r.get('monthly') + ' in total'); r.put('monthly', offer + ' ' + EsmHarnessSettings.money(each.get(o.Id).setScale(2)) + ' a site'); }
            if (each.containsKey(o.Id)) withOffer.add(r); else rows.add(r);
        }
        withOffer.addAll(rows);
        rows = new List<Object>();
        for (Object r : withOffer) { if (rows.size() == 10) break; rows.add(r); }
        return new Map<String, Object>{ 'rows' => rows, 'total' => rows.size() };
    }

    /* ---------------------------------------------------------------- harness history */
    public static Map<String, Object> history(String quoteId, Integer size) {
        List<Object> rows = new List<Object>();
        Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
        for (ESM_Harness_Run__c r : [SELECT Id, Name, Capability__c, Caller__c, Surface__c, Status__c, Message__c, Request_Text__c, CreatedBy.Name, CreatedDate, Ms__c
                                     FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId WITH USER_MODE ORDER BY CreatedDate DESC LIMIT :size]) {
            EsmHarness.Capability c = caps.get(r.Capability__c);
            rows.add(new Map<String, Object>{ 'id' => r.Id, 'name' => r.Name, 'capability' => c == null ? r.Capability__c : c.label, 'caller' => r.Caller__c, 'surface' => r.Surface__c,
                'status' => r.Status__c, 'message' => r.Message__c, 'request' => r.Request_Text__c, 'by' => r.CreatedBy.Name, 'when' => r.CreatedDate, 'ms' => r.Ms__c });
        }
        return new Map<String, Object>{ 'rows' => rows, 'total' => rows.size() };
    }

    static String str(Object o) { return o == null ? null : String.valueOf(o).trim(); }
    static String nzs(String s) { return s == null ? '' : s; }
    static Integer intOr(Object o, Integer d) { try { return o == null ? d : Integer.valueOf(String.valueOf(o)); } catch (Exception e) { return d; } }
    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
}
