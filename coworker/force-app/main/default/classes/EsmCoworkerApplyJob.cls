/**
 * Runs what the user chose on a proposal card, in the background and as the user, with the standard ESM operations:
 * apply, undo, discard, recheck (and the follow-up steps finish / reprice / discardcart). Progress goes to the status line.
 */
public with sharing class EsmCoworkerApplyJob implements Queueable, Database.AllowsCallouts {
    final Id requestId; final String pid; final String op; final Integer attempt;
    public EsmCoworkerApplyJob(Id requestId, String pid, String op) { this(requestId, pid, op, 0); }
    public EsmCoworkerApplyJob(Id requestId, String pid, String op, Integer attempt) { this.requestId = requestId; this.pid = pid; this.op = op; this.attempt = attempt; }

    @TestVisible static Boolean chain = true;
    /** Set while a step runs inside EsmCoworkerStepBatch: the next step is handed back to the batch and started when it finishes. */
    public static Boolean inBatch = false;
    public static EsmCoworkerApplyJob pending; public static Integer pendingDelay = 0;
    public EsmCoworkerStepBatch asBatch() { return new EsmCoworkerStepBatch(requestId, pid, op, attempt); }
    static void next(EsmCoworkerApplyJob j, Integer delayMinutes) {
        if (inBatch) { pending = j; pendingDelay = delayMinutes; return; }
        if (!chain) return;
        // waiting on ESM is done with scheduled batch steps, so long waits do not build up a chain of background jobs
        if (delayMinutes > 0) { EsmCoworkerStepBatch.run(j.asBatch(), delayMinutes); return; }
        System.enqueueJob(j);
    }

    public void execute(QueueableContext qc) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
        String quoteId = r.Quote__c;
        String kind = (String) p.get('kind');
        Map<String, Object> pl = (Map<String, Object>) p.get('payload');
        Map<String, Object> res = p.get('result') == null ? new Map<String, Object>() : (Map<String, Object>) p.get('result');
        try {
            if (kind == 'document_plan' && (op == 'apply' || op == 'undo')) { EsmCoworkerPlanBatch.start(requestId, pid, op); return; }
            // removing lines runs as a batch step: ESM's background delete starts reliably from there
            if (kind == 'cart' && op == 'undo' && !inBatch) { if (chain) EsmCoworkerStepBatch.run(asBatch(), 0); return; }
            if (op == 'apply') apply(r, kind, quoteId, pl, res);
            else if (op == 'finish') finish(r, quoteId, pl, res);
            else if (op == 'reprice') { EsmCwEsm.reprice(quoteId, 40); EsmCoworkerStore.status(r.Id, null); }
            else if (op == 'discardcart') { if (pl.get('cartId') != null) EsmCwEsm.discardCart(quoteId, String.valueOf(pl.get('cartId'))); }
            else if (op == 'undo') undo(r, kind, quoteId, pl, res);
            else if (op == 'undocheck') undoCheck(r, res);
            else if (op == 'discard') {
                // an offer added to the user's own cart: the screen takes it out of the cart; the cart itself stays
                if (kind == 'cart' && pl.get('cartId') != null && pl.get('inOpenCart') != true) EsmCwEsm.discardCart(quoteId, String.valueOf(pl.get('cartId')));
                EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Discarded' }, null);
            } else if (op == 'recheck') recheck(r, kind, quoteId, pl);
        } catch (Exception e) {
            String back = op == 'apply' || op == 'finish' ? 'Failed' : (op == 'undo' ? 'Applied' : String.valueOf(p.get('state')));
            res.put('error', e.getMessage());
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => back, 'result' => res, 'error' => e.getMessage().left(500) }, null);
        }
    }

    void apply(ESM_Coworker_Request__c r, String kind, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        if (kind == 'cart' && pl.get('inOpenCart') == true) throw new EsmCoworkerStore.StoreException('This offer is in the working cart open on screen: apply the cart there, with Apply to ' + pl.get('locations') + ' locations.');
        if (kind == 'cart') {
            List<String> members = EsmCoworkerStore.strs(pl.get('memberIds')), groups = EsmCoworkerStore.strs(pl.get('groupIds'));
            Boolean batch = members.size() > 50;
            res.put('cutoff', System.now().addSeconds(-5).getTime());
            EsmCoworkerStore.status(r.Id, 'Applying ' + pl.get('productName') + ' to ' + pl.get('locations') + ' locations…');
            Map<String, Object> out = EsmCwEsm.applyToQuote(quoteId, String.valueOf(pl.get('cartId')), groups, members, batch);
            res.put('batch', batch);
            if (batch) res.put('jobId', out.get('AddToMemberJobId'));
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null);
            next(new EsmCoworkerApplyJob(requestId, pid, 'finish', 0), batch ? 1 : 0);
        } else if (kind == 'discount') {
            Map<String, Object> def = new Map<String, Object>((Map<String, Object>) pl.get('def'));
            def.put('cartId', quoteId);
            EsmCoworkerStore.status(r.Id, pl.get('needsApproval') == true ? 'Adding the discount and sending it for approval…' : 'Adding the discount…');
            Map<String, Object> out = EsmCartApi.addDiscount(def);
            res.put('discountId', out.get('createdId'));
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Applied', 'result' => res }, 'Repricing the quote…');
            next(new EsmCoworkerApplyJob(requestId, pid, 'reprice'), 0);
        } else if (kind == 'group') {
            String name = String.valueOf(pl.get('name'));
            List<String> members = EsmCoworkerStore.strs(pl.get('memberIds'));
            EsmCoworkerStore.status(r.Id, 'Creating quote group "' + name + '"…');
            EsmCwEsm.createGroup(quoteId, name, members);
            List<vlocity_cmt__QuoteGroup__c> gs = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name ORDER BY CreatedDate DESC LIMIT 1];
            if (gs.isEmpty()) throw new EsmCwEsm.EsmCallException('ESM did not create the group.');
            res.put('groupId', gs[0].Id);
            res.put('memberIds', members);
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Applied', 'result' => res }, null);
        }
    }

    /** After a cart apply: wait for ESM background jobs, record the new lines, then remove the working cart. */
    void finish(ESM_Coworker_Request__c r, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        if (res.get('batch') == true && attempt < 30 && EsmCwEsm.asyncRunning(quoteId)) {
            EsmCoworkerStore.status(r.Id, 'Applying in the background… (' + (attempt + 1) + ' min)');
            next(new EsmCoworkerApplyJob(requestId, pid, 'finish', attempt + 1), 1);
            return;
        }
        Datetime cutoff = Datetime.newInstance((Long) res.get('cutoff'));
        // one offer, or the root products of a template
        Set<Id> productIds = new Set<Id>();
        if (pl.get('productIds') instanceof List<Object>) for (Object o : (List<Object>) pl.get('productIds')) productIds.add((Id) String.valueOf(o));
        if (pl.get('productId') != null) productIds.add((Id) String.valueOf(pl.get('productId')));
        List<String> roots = new List<String>();
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2Id IN :productIds AND CreatedDate >= :cutoff LIMIT 10000]) roots.add(l.Id);
        res.put('rootIds', roots);
        res.put('appliedAt', System.now().getTime());
        // ESM's apply copies the cart's discounts onto the quote: copies of discounts already on the quote are removed, then the quote is repriced
        try { Integer dup = EsmCartApi.removeCopiedDuplicates(quoteId); res.put('duplicateDiscountsRemoved', dup); if (dup > 0 && !Test.isRunningTest()) EsmCartApi.startReprice(quoteId); }
        catch (Exception e) { System.debug(LoggingLevel.WARN, 'duplicate discounts: ' + e.getMessage()); }
        Map<String, Object> patch = new Map<String, Object>{ 'state' => roots.isEmpty() ? 'Failed' : 'Applied', 'result' => res,
            'error' => roots.isEmpty() ? 'ESM added no lines; nothing changed on the quote.' : null };
        if (!roots.isEmpty()) { try { patch.putAll(asApplied(r, pl, roots)); } catch (Exception e) { System.debug(LoggingLevel.WARN, 'applied prices: ' + e.getMessage()); } }
        EsmCoworkerStore.updateProposal(r.Id, pid, patch, null);
        next(new EsmCoworkerApplyJob(requestId, pid, 'discardcart'), 0);
    }

    /**
     * The card shows what the lines cost on the quote, as ESM priced them at each location on apply. The working cart is priced
     * without the sites, so a location's own access price, or a product ESM adds at the site (a backup router), can make it differ;
     * the card then says so, with the price it showed before.
     */
    @TestVisible Map<String, Object> asApplied(ESM_Coworker_Request__c r, Map<String, Object> pl, List<String> roots) {
        Decimal rec = 0, ot = 0;
        for (QuoteLineItem l : [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE Id IN :roots]) {
            rec += l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c;
            ot += l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c;
        }
        Integer n = pl.get('locations') == null ? roots.size() : Math.max(1, Integer.valueOf(String.valueOf(pl.get('locations'))));
        Decimal recEach = (rec / n).setScale(2), otEach = (ot / n).setScale(2);
        Decimal wasRec = pl.get('recurringEach') == null ? null : Decimal.valueOf(String.valueOf(pl.get('recurringEach'))).setScale(2);
        Decimal wasOt = pl.get('oneTimeEach') == null ? null : Decimal.valueOf(String.valueOf(pl.get('oneTimeEach'))).setScale(2);
        Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
        List<Object> facts = p.get('facts') instanceof List<Object> ? new List<Object>((List<Object>) p.get('facts')) : new List<Object>();
        if (facts.size() < 4 || (recEach == wasRec && otEach == wasOt)) return new Map<String, Object>();
        facts[2] = EsmCoworkerStore.money(recEach) + ' a month each · ' + EsmCoworkerStore.money(rec.setScale(2)) + ' in total';
        facts[3] = EsmCoworkerStore.money(otEach) + ' one-time each · ' + EsmCoworkerStore.money(ot.setScale(2)) + ' in total';
        facts.add('As priced by ESM at each location on the quote. Before apply, without the sites, it showed '
            + EsmCoworkerStore.money(wasRec) + ' a month and ' + EsmCoworkerStore.money(wasOt) + ' one-time each: the sites\' own access prices and products ESM adds at a site can change it.');
        Map<String, Object> np = new Map<String, Object>(pl);
        np.put('recurringEach', recEach); np.put('oneTimeEach', otEach); np.put('recurringTotal', rec.setScale(2)); np.put('oneTimeTotal', ot.setScale(2));
        np.put('preparedRecurringEach', wasRec); np.put('preparedOneTimeEach', wasOt);
        return new Map<String, Object>{ 'facts' => facts, 'payload' => np };
    }

    void undo(ESM_Coworker_Request__c r, String kind, String quoteId, Map<String, Object> pl, Map<String, Object> res) {
        if (kind == 'cart') {
            List<String> roots = EsmCoworkerStore.strs(res.get('rootIds'));
            EsmCoworkerStore.status(r.Id, 'Removing ' + roots.size() + ' lines…');
            if (!roots.isEmpty()) { EsmCwEsm.deleteLines(quoteId, roots); EsmCwEsm.rememberShared(res); EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, null); }
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => roots.isEmpty() ? 'Undone' : 'Undoing' }, roots.isEmpty() ? null : 'ESM is removing ' + roots.size() + ' lines…');
            if (!roots.isEmpty()) next(new EsmCoworkerApplyJob(requestId, pid, 'undocheck', 0), 0);
        } else if (kind == 'discount') {
            EsmCoworkerStore.status(r.Id, 'Removing the discount…');
            if (res.get('discountId') != null) EsmCartApi.removeDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'discountId' => res.get('discountId') });
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Undone' }, 'Repricing the quote…');
            next(new EsmCoworkerApplyJob(requestId, pid, 'reprice'), 0);
        } else if (kind == 'group') {
            String gid = String.valueOf(res.get('groupId'));
            if ([SELECT COUNT() FROM QuoteLineItem WHERE vlocity_cmt__QuoteGroupId__c = :gid] > 0)
                throw new EsmCwEsm.EsmCallException('The group already has products; remove them first, then undo.');
            EsmCoworkerStore.status(r.Id, 'Removing the quote group…');
            EsmCwEsm.removeGroup(quoteId, gid);
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Undone' }, null);
        }
    }


    /** Waits until ESM's background delete has removed the recorded lines. */
    void undoCheck(ESM_Coworker_Request__c r, Map<String, Object> res) {
        List<String> roots = EsmCoworkerStore.strs(res.get('rootIds'));
        Integer still = [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :roots];
        if (still == 0 && EsmCwEsm.reapplyNext(r.Quote__c, res)) {   // a shared promotion goes back on the other lines through ESM, one per run
            EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'result' => res }, 'ESM is applying the promotion again to the other lines…');
            next(new EsmCoworkerApplyJob(requestId, pid, 'undocheck', attempt), 0); return;
        }
        if (still == 0) { EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Undone' }, null); return; }
        if (attempt >= 15) { EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'state' => 'Applied', 'error' => still + ' lines are still on the quote; ESM may still be working. Try Undo again.' }, null); return; }
        next(new EsmCoworkerApplyJob(requestId, pid, 'undocheck', attempt + 1), 1);
    }

    /** The quote changed since the proposal was prepared: ESM prices it again, no AI involved. */
    void recheck(ESM_Coworker_Request__c r, String kind, String quoteId, Map<String, Object> pl) {
        Map<String, Object> patch = EsmCoworkerApi.stamp(quoteId);
        if (kind == 'cart') {
            String cartId = String.valueOf(pl.get('cartId'));
            EsmCoworkerStore.status(r.Id, 'ESM is pricing it again…');
            EsmCwEsm.reprice(cartId, 5);
            QuoteLineItem l = [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE Id = :String.valueOf(pl.get('rootLineId'))];
            Integer n = Integer.valueOf(pl.get('locations'));
            Decimal rec = l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c.setScale(2), ot = l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c.setScale(2);
            pl.put('recurringEach', rec); pl.put('oneTimeEach', ot); pl.put('recurringTotal', rec * n); pl.put('oneTimeTotal', ot * n);
            Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
            List<Object> facts = (List<Object>) p.get('facts');
            facts[2] = EsmCoworkerStore.money(rec) + ' a month each · ' + EsmCoworkerStore.money(rec * n) + ' in total';
            facts[3] = EsmCoworkerStore.money(ot) + ' one-time each · ' + EsmCoworkerStore.money(ot * n) + ' in total';
            patch.put('facts', facts); patch.put('payload', pl);
        } else if (kind == 'discount') {
            Map<String, Object> def = (Map<String, Object>) pl.get('def');
            Map<String, Object> pv = EsmCartApi.previewDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'charge' => def.get('charge'), 'method' => def.get('method'), 'value' => def.get('value'), 'productIds' => def.get('productIds') });
            pl.put('preview', pv);
            Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
            List<Object> facts = (List<Object>) p.get('facts');
            Decimal total = Decimal.valueOf(String.valueOf(pv.get('total')));
            facts[1] = 'About ' + EsmCoworkerStore.money(-total.abs()) + (def.get('charge') == 'recurring' ? ' a month' : ' one-time') + ' across ' + pv.get('locations') + ' locations (from list prices)';
            patch.put('facts', facts); patch.put('payload', pl);
        }
        patch.put('state', 'Open');
        EsmCoworkerStore.updateProposal(r.Id, pid, patch, null);
    }
}
