/**
 * Applies or undoes a document plan step by step with the standard ESM operations, one step per background job, as the user.
 *   apply: new locations → address check → one working cart per offer line, applied to its sites → done
 *   undo : remove the lines added → remove the locations created → done
 * Progress goes to the status line; what was created is recorded on the proposal for Undo.
 */
public with sharing class EsmCoworkerPlanJob implements Queueable, Database.AllowsCallouts {
    final Id requestId; final String pid; final String step; final Integer i;
    public EsmCoworkerPlanJob(Id requestId, String pid, String step, Integer i) { this.requestId = requestId; this.pid = pid; this.step = step; this.i = i; }
    public static Boolean chain = true;
    /** Eligibility and site checks while applying (off in the older tests, which run the whole plan in one transaction). */
    @TestVisible static Boolean checks = !Test.isRunningTest();
    public static Boolean inBatch = false;
    static void next(EsmCoworkerPlanJob j, Integer delay) {
        if (!chain || inBatch) return;
        if (delay > 0 && !Test.isRunningTest()) { AsyncOptions o = new AsyncOptions(); o.MinimumQueueableDelayInMinutes = delay; System.enqueueJob(j, o); } else System.enqueueJob(j);
    }

    public void execute(QueueableContext qc) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
        Map<String, Object> pl = (Map<String, Object>) p.get('payload');
        Map<String, Object> res = p.get('result') == null ? new Map<String, Object>() : (Map<String, Object>) p.get('result');
        String quoteId = r.Quote__c;
        try {
            if (step == 'members') members(r, quoteId, pl, res);
            else if (step == 'validate') validate(r, res);
            else if (step == 'line') line(r, quoteId, pl, res);
            else if (step == 'finish') finish(r, quoteId, pl, res);
            else if (step == 'undolines') undoLines(r, quoteId, res);
            else if (step == 'undowait') undoWait(r, res);
        } catch (Exception e) {
            res.put('error', e.getMessage());
            Boolean undoing = step.startsWith('undo');
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => undoing ? 'Applied' : (res.get('created') == true ? 'Applied' : 'Failed'), 'result' => res,
                'error' => (undoing ? 'Undo stopped: ' : 'Stopped at ' + step + ': ') + e.getMessage().left(300) + (res.get('created') == true && !undoing ? ' What was created can be undone.' : '') }, null);
        }
    }

    /**
     * New locations through ESM's create-members action (duplicates skipped by ESM on street and postcode), then into the quote
     * group of the same site type with ESM's AddMem_ToQG. The country is the document's, else the most common one on the quote.
     * The customer's site name is passed to ESM in Title, so nothing is written back (D-06 resolved 15 Nov).
     */
    void members(ESM_Coworker_Request__c r, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        List<Object> newSites = (List<Object>) pl.get('newSites');
        Set<Integer> needed = new Set<Integer>();
        for (Object o : (List<Object>) pl.get('lines')) { Map<String, Object> l = (Map<String, Object>) o; if (l.get('leave') != true) for (Object n : (List<Object>) l.get('newRows')) needed.add(Integer.valueOf(String.valueOf(n))); }
        List<Object> toCreate = new List<Object>();
        Map<String, Id> groupByType = new Map<String, Id>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId LIMIT 200]) groupByType.put(g.Name.toLowerCase().removeEnd('s'), g.Id);
        String quoteCountry = null;
        for (AggregateResult ar : [SELECT vlocity_cmt__Country__c c, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__Country__c != null GROUP BY vlocity_cmt__Country__c ORDER BY COUNT(Id) DESC LIMIT 1]) quoteCountry = (String) ar.get('c');
        Map<String, Id> groupOfSite = new Map<String, Id>();
        for (Object o : newSites) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (!needed.contains(Integer.valueOf(String.valueOf(s.get('n'))))) continue;
            String country = String.isNotBlank(String.valueOf(s.get('country') == null ? '' : s.get('country'))) ? String.valueOf(s.get('country')) : quoteCountry;
            // the customer's site name goes to ESM in Title: ESM keeps it and names the location after its street (D-06 resolved)
            Map<String, Object> m = new Map<String, Object>{ 'Name' => s.get('name'), 'vlocity_cmt__Title__c' => String.valueOf(s.get('name')).left(128), 'vlocity_cmt__MemberType__c' => 'Location',
                'vlocity_cmt__City__c' => s.get('town'), 'vlocity_cmt__PostalCode__c' => s.get('postcode') };
            // as ESM keeps an address: house number in Address1, street name in Street
            List<String> st = EsmQuoteSetup.splitStreet(s.get('street') == null ? null : String.valueOf(s.get('street')));
            m.put('vlocity_cmt__Address1__c', st[0]); m.put('vlocity_cmt__StreetAddress__c', st[1]);
            if (String.isNotBlank(country)) m.put('vlocity_cmt__Country__c', country);
            if (s.get('state') != null && String.isNotBlank(String.valueOf(s.get('state')))) m.put('vlocity_cmt__State__c', s.get('state'));
            String t = String.valueOf(s.get('type') == null ? '' : s.get('type')).toLowerCase().removeEnd('s');
            for (String g : groupByType.keySet()) if (String.isNotBlank(t) && (g.contains(t) || t.contains(g))) groupOfSite.put(String.valueOf(s.get('n')), groupByType.get(g));
            toCreate.add(m);
        }
        res.put('cutoff', System.now().addSeconds(-5).getTime());
        res.put('neededRows', new List<Integer>(needed));
        if (!toCreate.isEmpty()) {
            EsmCoworkerStore.status(r.Id, 'Creating ' + toCreate.size() + ' new locations…');
            EsmCwEsm.action('vlocity_cmt__B2BCmexCreateQuoteMembersInvocable', new Map<String, Object>{ 'quoteId' => quoteId, 'members' => JSON.serialize(toCreate), 'checkDuplicate' => true,
                'duplicateCheckFields' => new List<String>{ 'vlocity_cmt__Address1__c', 'vlocity_cmt__StreetAddress__c', 'vlocity_cmt__PostalCode__c' } });
            Datetime since = Datetime.newInstance((Long) res.get('cutoff'));
            Map<String, vlocity_cmt__QuoteMember__c> byAddress = new Map<String, vlocity_cmt__QuoteMember__c>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c FROM vlocity_cmt__QuoteMember__c
                                                  WHERE vlocity_cmt__QuoteId__c = :quoteId AND CreatedDate >= :since ORDER BY CreatedDate, Id LIMIT 5000]) {
                String k = (EsmQuoteSetup.streetLine(m) + '|' + m.vlocity_cmt__PostalCode__c).toLowerCase().deleteWhitespace();
                if (!byAddress.containsKey(k)) byAddress.put(k, m);
            }
            Map<String, Object> created = new Map<String, Object>();
            Map<Id, List<Object>> toGroup = new Map<Id, List<Object>>();
            for (Object o : newSites) {
                Map<String, Object> s = (Map<String, Object>) o;
                vlocity_cmt__QuoteMember__c m = byAddress.get((s.get('street') + '|' + s.get('postcode')).toLowerCase().deleteWhitespace());
                if (m == null) continue;
                created.put(String.valueOf(s.get('n')), m.Id);
                Id g = groupOfSite.get(String.valueOf(s.get('n')));
                if (g != null) { if (!toGroup.containsKey(g)) toGroup.put(g, new List<Object>()); toGroup.get(g).add(new Map<String, Object>{ 'Id' => m.Id }); }
            }
            for (Id g : toGroup.keySet()) EsmCwEsm.ip('AddMem_ToQG', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'QuoteGroupId' => g, 'Members' => toGroup.get(g) });
            res.put('createdMembers', created);
            res.put('created', !created.isEmpty());
        }
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, 'Checking the new addresses…');
        next(new EsmCoworkerPlanJob(requestId, pid, toCreate.isEmpty() ? 'finish' : 'validate', 0), 0);
    }

    /** Standard ESM address check on the new locations; failures are listed, the plan carries on. */
    void validate(ESM_Coworker_Request__c r, Map<String, Object> res) {
        Map<String, Object> created = res.get('createdMembers') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('createdMembers');
        if (!created.isEmpty()) {
            List<Object> ids = new List<Object>();
            for (Object v : created.values()) ids.add(new Map<String, Object>{ 'Id' => v });
            try { EsmCwEsm.ip('ESM_AddressValidation', new Map<String, Object>{ 'memberIds' => ids }); res.put('addressCheck', 'requested'); }
            catch (Exception e) { res.put('addressCheck', 'not available: ' + e.getMessage().left(120)); }
            res.put('siteCheck', siteCheck(r.Quote__c, EsmCoworkerStore.strs(created.values())));
        }
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
    }


    /** The org's site check (address and access) for new locations, when the org has one; eligibility needs the access it sets. */
    public static String siteCheck(String quoteId, List<String> memberIds) {
        if (!checks || memberIds.isEmpty()) return 'nothing to check';
        try {
            Invocable.Action a = Invocable.Action.createCustomAction('apex', 'ESMIntentQualifySites');
            a.setInvocationParameter('quoteId', quoteId);
            a.setInvocationParameter('memberIds', String.join(memberIds, ','));
            a.setInvocationParameter('checks', 'both');
            a.setInvocationParameter('onlyUnchecked', false);
            Invocable.Action.Result rr = a.invoke()[0];
            return rr.isSuccess() ? 'checked' : 'not available: ' + (rr.getErrors().isEmpty() ? '' : rr.getErrors()[0].getMessage()).left(120);
        } catch (Exception e) { return 'not available: ' + e.getMessage().left(120); }
    }

    /** The sites that can take an offer, by ESM's eligibility rules: asked once per access type, site by site only when a group is mixed. */
    public static List<String> eligibleSites(String quoteId, String productCode, List<String> memberIds, List<String> leftOut) {
        if (!checks || String.isBlank(productCode) || memberIds.isEmpty()) return memberIds;
        Map<String, List<String>> byAccess = new Map<String, List<String>>();
        Map<Id, vlocity_cmt__QuoteMember__c> info = new Map<Id, vlocity_cmt__QuoteMember__c>([SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__BroadbandConnectionType__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds]);
        for (String id : memberIds) {
            vlocity_cmt__QuoteMember__c m = info.get((Id) id);
            String k = m == null || m.vlocity_cmt__BroadbandConnectionType__c == null ? 'not checked' : m.vlocity_cmt__BroadbandConnectionType__c;
            if (!byAccess.containsKey(k)) byAccess.put(k, new List<String>());
            byAccess.get(k).add(id);
        }
        Set<String> ok = new Set<String>();
        for (String k : byAccess.keySet()) {
            List<String> ids = byAccess.get(k);
            Integer bad = ineligible(quoteId, productCode, ids);
            if (bad == 0) { ok.addAll(ids); continue; }
            if (bad >= ids.size()) { for (String id : ids) leftOut.add(EsmCartApi.siteName(info.get((Id) id)) + ' (' + (k == 'not checked' ? 'access not checked yet' : k + ' access') + ')'); continue; }
            for (String id : ids) { if (ineligible(quoteId, productCode, new List<String>{ id }) == 0) ok.add(id); else leftOut.add(EsmCartApi.siteName(info.get((Id) id)) + ' (' + k + ' access)'); }
        }
        List<String> out = new List<String>();
        for (String id : memberIds) if (ok.contains(id)) out.add(id);
        return out;
    }

    static Integer ineligible(String quoteId, String productCode, List<String> ids) {
        Map<String, Object> el = EsmCartApi.getEligibility(quoteId, '', String.join(ids, ','), null, null, null);
        Map<String, Object> e = (Map<String, Object>) ((Map<String, Object>) el.get('products')).get(productCode);
        return e == null ? 0 : (Integer) e.get('ineligible');
    }

    public static final Integer CHUNK = 200;

    /** Lines with the same offer and settings are applied together: leader index → the line indexes it covers. */
    public static Map<Integer, List<Integer>> groups(List<Object> lines) {
        Map<String, Integer> leaderByKey = new Map<String, Integer>();
        Map<Integer, List<Integer>> out = new Map<Integer, List<Integer>>();
        for (Integer k = 0; k < lines.size(); k++) {
            Map<String, Object> l = (Map<String, Object>) lines[k];
            if (l.get('leave') == true || l.get('productId') == null) continue;
            Map<String, Object> st = l.get('settings') == null ? new Map<String, Object>() : (Map<String, Object>) l.get('settings');
            List<String> codes = new List<String>(st.keySet()); codes.sort();
            String key = String.valueOf(l.get('productId'));
            for (String c : codes) key += '|' + c + '=' + st.get(c);
            if (!leaderByKey.containsKey(key)) { leaderByKey.put(key, k); out.put(k, new List<Integer>()); }
            out.get(leaderByKey.get(key)).add(k);
        }
        return out;
    }

    /** Sites of a group, in a fixed order: locations already on the quote, then the new locations created by the plan. */
    static List<String> targets(List<Object> lines, List<Integer> grp, Map<String, Object> created) {
        List<String> ids = new List<String>(); Set<String> seen = new Set<String>();
        for (Integer k : grp) {
            Map<String, Object> l = (Map<String, Object>) lines[k];
            for (Object m : (List<Object>) l.get('memberIds')) if (seen.add(String.valueOf(m))) ids.add(String.valueOf(m));
        }
        for (Integer k : grp) {
            Map<String, Object> l = (Map<String, Object>) lines[k];
            for (Object n : (List<Object>) l.get('newRows')) { Object id = created.get(String.valueOf(n)); if (id != null && seen.add(String.valueOf(id))) ids.add(String.valueOf(id)); }
        }
        return ids;
    }

    /** Number of chunks for each group leader (sites already on the quote + new rows), used to plan the batch steps. */
    public static Map<Integer, Integer> chunks(List<Object> lines) {
        Map<Integer, Integer> out = new Map<Integer, Integer>();
        Map<Integer, List<Integer>> g = groups(lines);
        for (Integer leader : g.keySet()) {
            Integer n = 0;
            for (Integer k : g.get(leader)) { Map<String, Object> l = (Map<String, Object>) lines[k]; n += ((List<Object>) l.get('memberIds')).size() + ((List<Object>) l.get('newRows')).size(); }
            out.put(leader, Math.max(1, (Integer) Math.ceil(n / (Decimal) CHUNK)));
        }
        return out;
    }

    /** One chunk (up to 200 sites) of one offer group: the working cart is built on the first chunk, then applied chunk by chunk, as the screens do. */
    void line(ESM_Coworker_Request__c r, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        List<Object> lines = (List<Object>) pl.get('lines');
        Integer leader = i / 1000, c = Math.mod(i, 1000);
        Map<Integer, List<Integer>> g = groups(lines);
        if (!g.containsKey(leader)) return;
        Map<String, Object> l = (Map<String, Object>) lines[leader];
        Map<String, Object> created = res.get('createdMembers') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('createdMembers');
        List<String> all = targets(lines, g.get(leader), created);
        if (c * CHUNK >= all.size()) return;
        List<String> slice = new List<String>();
        for (Integer k = c * CHUNK; k < Math.min(all.size(), (c + 1) * CHUNK); k++) slice.add(all[k]);
        // only the sites ESM's eligibility rules allow; the others are named on the card, never added silently
        List<String> notEligible = new List<String>();
        if (checks) slice = eligibleSites(quoteId, [SELECT ProductCode FROM Product2 WHERE Id = :((Id) String.valueOf(l.get('productId')))].ProductCode, slice, notEligible);
        if (!notEligible.isEmpty()) {
            Map<String, Object> lo = res.get('notEligible') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('notEligible');
            List<String> prevNames = lo.containsKey(String.valueOf(l.get('productName'))) ? EsmCoworkerStore.strs(lo.get(String.valueOf(l.get('productName')))) : new List<String>();
            prevNames.addAll(notEligible); lo.put(String.valueOf(l.get('productName')), prevNames); res.put('notEligible', lo);
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
        }
        if (slice.isEmpty()) return;
        // "Replace": the sites' existing lines of the same kind are removed (once, before the first chunk), then the offer is added
        if (c == 0) {
            List<String> replace = new List<String>();
            for (Integer k : g.get(leader)) replace.addAll(EsmCoworkerStore.strs(((Map<String, Object>) lines[k]).get('replaceRootIds')));
            Set<String> gone = new Set<String>(EsmCoworkerStore.strs(res.get('replacedIds')));
            replace = new List<String>(new Set<String>(replace)); 
            List<String> todo = new List<String>();
            for (String id : replace) if (!gone.contains(id)) todo.add(id);
            if (!todo.isEmpty()) {
                EsmCoworkerStore.status(r.Id, 'Removing ' + todo.size() + ' existing lines to replace them with ' + l.get('productName') + '…');
                EsmCwEsm.deleteLines(quoteId, todo);
                EsmCwEsm.rememberShared(res);
                gone.addAll(todo);
                res.put('replacedIds', new List<String>(gone));
                EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
            }
        }
        // ESM uses up the working cart when it applies it to the quote, so every chunk gets its own cart, priced by ESM
        String cartId = null;
        Integer groupNo = new List<Integer>(g.keySet()).indexOf(leader) + 1;
        {
            EsmCoworkerStore.status(r.Id, 'Preparing ' + l.get('productName') + ' (' + groupNo + ' of ' + g.size() + ')…');
            cartId = EsmCwEsm.createWorkingCart(quoteId);
            Map<String, Object> st = l.get('settings') == null ? new Map<String, Object>() : (Map<String, Object>) l.get('settings');
            EsmCwEsm.addProduct(cartId, String.valueOf(l.get('pricebookEntryId')), st.isEmpty());
            if (!st.isEmpty()) {
                Id productId = (Id) String.valueOf(l.get('productId'));
                QuoteLineItem root = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null ORDER BY CreatedDate DESC LIMIT 1];
                List<String> codes = new List<String>(st.keySet());
                for (Integer x = 0; x < codes.size(); x++) EsmCwEsm.setAttribute(cartId, root.Id, codes[x], String.valueOf(st.get(codes[x])), x == codes.size() - 1);
            }
            List<Object> cs = res.get('carts') == null ? new List<Object>() : (List<Object>) res.get('carts');
            cs.add(cartId); res.put('carts', cs);
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
        }
        EsmCoworkerStore.status(r.Id, 'Applying ' + l.get('productName') + ' to sites ' + (c * CHUNK + 1) + '–' + (c * CHUNK + slice.size()) + ' of ' + all.size() + ' (' + groupNo + ' of ' + g.size() + ')…');
        Integer before = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null];
        EsmCwEsm.applyToQuote(quoteId, cartId, new List<String>(), slice, false);
        Integer added = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null] - before;
        if (added <= 0) throw new EsmCwEsm.EsmCallException('ESM added no lines for ' + l.get('productName') + ' (sites ' + (c * CHUNK + 1) + '–' + (c * CHUNK + slice.size()) + ').');
        Map<String, Object> applied = res.get('applied') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('applied');
        Map<String, Object> prev = applied.get(String.valueOf(l.get('key'))) instanceof Map<String, Object> ? (Map<String, Object>) applied.get(String.valueOf(l.get('key'))) : new Map<String, Object>{ 'added' => 0 };
        applied.put(String.valueOf(l.get('key')), new Map<String, Object>{ 'productId' => l.get('productId'), 'sites' => all.size(), 'added' => (Integer) prev.get('added') + added });
        res.put('applied', applied); res.put('created', true);
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
    }

    void finishNow(ESM_Coworker_Request__c r, Map<String, Object> res) { EsmCoworkerStore.status(r.Id, 'Finishing…'); }

    /** Waits for ESM's background jobs, records the lines added (for Undo), removes the working carts. */
    void finish(ESM_Coworker_Request__c r, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        if (i < 30 && EsmCwEsm.asyncRunning(quoteId)) { EsmCoworkerStore.status(r.Id, 'ESM is applying in the background… (' + (i + 1) + ' min)'); next(new EsmCoworkerPlanJob(requestId, pid, 'finish', i + 1), 1); return; }
        if (EsmCwEsm.reapplyNext(quoteId, res)) { EsmCoworkerStore.status(r.Id, 'ESM is applying a promotion again to the other lines…'); EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null); next(new EsmCoworkerPlanJob(requestId, pid, 'finish', i), 0); return; }
        EsmCoworkerStore.status(r.Id, 'Finishing…');
        Datetime cutoff = Datetime.newInstance((Long) res.get('cutoff'));
        Set<Id> products = new Set<Id>();
        Map<String, Object> applied = res.get('applied') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('applied');
        for (Object v : applied.values()) products.add((Id) String.valueOf(((Map<String, Object>) v).get('productId')));
        List<String> roots = new List<String>();
        for (QuoteLineItem q : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id IN :products AND CreatedDate >= :cutoff LIMIT 10000]) roots.add(q.Id);
        res.put('rootIds', roots);
        for (Object c : res.get('carts') == null ? new List<Object>() : (List<Object>) res.get('carts')) { try { EsmCwEsm.discardCart(quoteId, String.valueOf(c)); } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); } }
        res.put('appliedAt', System.now().getTime());
        Map<String, Object> createdM = res.get('createdMembers') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('createdMembers');
        List<String> missing = new List<String>();
        for (Object o : (List<Object>) pl.get('newSites')) { Map<String, Object> ns = (Map<String, Object>) o; if (res.get('neededRows') instanceof List<Object> && ((List<Object>) res.get('neededRows')).contains(ns.get('n')) && !createdM.containsKey(String.valueOf(ns.get('n')))) missing.add(String.valueOf(ns.get('name'))); }
        res.put('notCreated', missing);
        Integer replaced = EsmCoworkerStore.strs(res.get('replacedIds')).size();
        res.put('summary', 'Added ' + roots.size() + ' lines' + (createdM.size() > 0 ? ' and ' + createdM.size() + ' new locations' : '')
            + (replaced > 0 ? '; replaced ' + replaced + ' existing line' + (replaced == 1 ? '' : 's') + ' (Undo does not bring them back)' : '')
            + (missing.isEmpty() ? '' : '. ESM did not create ' + String.join(missing, ', ') + ', so ' + (missing.size() == 1 ? 'it was' : 'they were') + ' left out')
            + notEligibleText(res));
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Applied', 'result' => res }, null);
    }

    static String notEligibleText(Map<String, Object> res) {
        if (!(res.get('notEligible') instanceof Map<String, Object>)) return '';
        List<String> parts = new List<String>();
        Map<String, Object> lo = (Map<String, Object>) res.get('notEligible');
        for (String prodName : lo.keySet()) { List<String> n = EsmCoworkerStore.strs(lo.get(prodName)); parts.add(prodName + ' at ' + n.size() + ' site' + (n.size() == 1 ? '' : 's') + ': ' + String.join(n, ', ')); }
        return parts.isEmpty() ? '' : '. Not added because ESM\'s eligibility rules do not allow it: ' + String.join(parts, '; ');
    }

    void undoLines(ESM_Coworker_Request__c r, String quoteId, Map<String, Object> res) {
        List<String> roots = EsmCoworkerStore.strs(res.get('rootIds'));
        if (!roots.isEmpty()) { EsmCoworkerStore.status(r.Id, 'ESM is removing ' + roots.size() + ' lines…'); EsmCwEsm.deleteLines(quoteId, roots); EsmCwEsm.rememberShared(res); EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null); }
        next(new EsmCoworkerPlanJob(requestId, pid, 'undowait', 0), roots.isEmpty() ? 0 : 1);
    }

    /** When the lines are gone, removes the locations the plan created (they hold nothing else). */
    void undoWait(ESM_Coworker_Request__c r, Map<String, Object> res) {
        List<String> roots = EsmCoworkerStore.strs(res.get('rootIds'));
        Integer still = roots.isEmpty() ? 0 : [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :roots];
        if (still > 0 && i < 15) { EsmCoworkerStore.status(r.Id, 'ESM is removing ' + still + ' lines…'); next(new EsmCoworkerPlanJob(requestId, pid, 'undowait', i + 1), 1); return; }
        if (still > 0) throw new EsmCwEsm.EsmCallException(still + ' lines are still on the quote; try Undo again.');
        // a promotion these lines shared with others goes back on the remaining lines through ESM, one per run
        if (EsmCwEsm.reapplyNext(r.Quote__c, res)) { EsmCoworkerStore.status(r.Id, 'ESM is applying the promotion again to the other lines…'); EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null); next(new EsmCoworkerPlanJob(requestId, pid, 'undowait', i), 0); return; }
        Map<String, Object> created = res.get('createdMembers') == null ? new Map<String, Object>() : (Map<String, Object>) res.get('createdMembers');
        if (!created.isEmpty()) {
            List<Id> ids = new List<Id>();
            for (Object v : created.values()) ids.add((Id) String.valueOf(v));
            EsmCoworkerStore.status(r.Id, 'Removing ' + ids.size() + ' locations…');
            // ESM's delete-members procedure, only for the plan's own locations that hold nothing (ESM-DEVIATION D-07 resolved)
            List<Object> empty = new List<Object>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND Id NOT IN (SELECT vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem WHERE vlocity_cmt__QuoteMemberId__c IN :ids)])
                empty.add(new Map<String, Object>{ 'Id' => m.Id });
            // ESM's b2bExpress_DeleteMembers deletes one location per call (its delete step takes MemberIds|1, tested 15 Nov):
            // one call per location, up to 100 per run; the next run takes the rest
            Integer n = 0;
            for (Object m : empty) { if (n++ >= 100) break; EsmCwEsm.ip('b2bExpress_DeleteMembers', new Map<String, Object>{ 'MemberIds' => new List<Object>{ m } }); }
            if (empty.size() > 100) { EsmCoworkerStore.status(r.Id, 'Removing ' + (empty.size() - 100) + ' more locations…'); next(new EsmCoworkerPlanJob(requestId, pid, 'undowait', i), 0); return; }
        }
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Undone' }, null);
    }
}
