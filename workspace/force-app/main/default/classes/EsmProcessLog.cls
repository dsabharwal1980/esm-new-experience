/**
 * The quote-to-order event log (ESM_Process_Event__c), the shape Apromore imports: case (the Enterprise Quote), activity,
 * start and end time, resource (who) and role, plus the stage of the quote's journey and a few attributes.
 *
 *   capture   every harness change writes one event as it moves (prepared → applied, Mismatch, discarded, undone …); reads are left out
 *   backfill  ESM history (quote created, sites and offers added, discounts and their approvals, quote status, orders) and the
 *             harness runs already recorded; re-runnable: every event has a stable key, so running it again only updates
 *
 * ESM history that a harness change already explains (same quote, same kind of step, within a few minutes) is not added twice.
 * Nothing here changes a quote.
 */
public without sharing class EsmProcessLog {

    /** The stages of the usual route, in order. */
    public static final List<String> STAGES = new List<String>{ 'Deal', 'Sites', 'Offers', 'Prices', 'Approvals', 'Orders created', 'Orders submitted' };
    public static Integer stageNo(String s) { Integer i = STAGES.indexOf(s); return i < 0 ? null : i + 1; }

    /** The stage each capability belongs to. */
    public static final Map<String, String> STAGE_OF = new Map<String, String>{
        'Start_Deal' => 'Deal',
        'Add_Sites' => 'Sites', 'Remove_Sites' => 'Sites', 'Create_Group' => 'Sites',
        'Add_Offer_To_Sites' => 'Offers', 'Apply_Working_Cart' => 'Offers', 'Apply_Template' => 'Offers', 'Change_Setting' => 'Offers',
        'Save_Edited_Lines' => 'Offers', 'Change_Quantity' => 'Offers', 'Add_Component' => 'Offers', 'Remove_Lines' => 'Offers',
        'Adjust_Price' => 'Prices', 'Remove_Promotion' => 'Prices', 'Reprice_Quote' => 'Prices', 'Draft_Discount' => 'Prices',
        'Remove_Discount' => 'Prices', 'Apply_Approved_Discount' => 'Prices',
        'Decide_Discount' => 'Approvals', 'Resubmit_Discount' => 'Approvals',
        'Create_Orders' => 'Orders created', 'Submit_Orders' => 'Orders submitted' };

    /** Harness statuses and the outcome they give an event; anything not listed is still in progress. */
    static final Map<String, String> OUTCOMES = new Map<String, String>{ 'Verified' => 'Applied', 'Mismatch' => 'Mismatch', 'Discarded' => 'Discarded',
        'Undone' => 'Applied, then undone', 'Failed' => 'Failed', 'Failed, undone' => 'Failed', 'Blocked' => 'Blocked', 'No change' => 'No change' };

    /* ================================================================== capture */

    /** From the run trigger: one event per change (upserted by key as the change moves), and one more when it is undone. */
    public static void capture(List<ESM_Harness_Run__c> runs, Map<Id, ESM_Harness_Run__c> old) {
        List<ESM_Process_Event__c> evs = new List<ESM_Process_Event__c>();
        for (ESM_Harness_Run__c r : runs) {
            ESM_Harness_Run__c o = old == null ? null : old.get(r.Id);
            if (o != null && o.Status__c == r.Status__c && o.Quote__c == r.Quote__c) continue;
            evs.addAll(eventsOf(r));
        }
        save(evs);
    }

    /** The events of one harness run (none for reads). */
    public static List<ESM_Process_Event__c> eventsOf(ESM_Harness_Run__c r) {
        List<ESM_Process_Event__c> out = new List<ESM_Process_Event__c>();
        String stage = STAGE_OF.get(r.Capability__c);
        if (stage == null || r.Status__c == 'Answered') return out;
        String label = labelOf(r.Capability__c);
        Datetime started = r.CreatedDate == null ? System.now() : r.CreatedDate, ended = r.LastModifiedDate == null ? System.now() : r.LastModifiedDate;
        String outcome = OUTCOMES.containsKey(r.Status__c) ? OUTCOMES.get(r.Status__c) : (r.Status__c == 'Question' ? 'Waiting for an answer' : r.Status__c == 'Previewed' ? 'Prepared' : 'In progress');
        Boolean done = OUTCOMES.containsKey(r.Status__c);
        Map<String, Object> money = moneyOf(r);
        ESM_Process_Event__c e = new ESM_Process_Event__c(Key__c = 'run:' + r.Id, Quote__c = r.Quote__c, Run__c = r.Id, Activity__c = label.left(120), Stage__c = stage,
            Lifecycle__c = done ? 'complete' : 'start', Outcome__c = outcome.left(40), Source__c = 'Harness', Caller__c = r.Caller__c, Capability__c = r.Capability__c,
            Role__c = roleOf(r.Caller__c, r.Capability__c), Resource__c = r.CreatedById, Started__c = started, Ended__c = done ? (r.Status__c == 'Undone' ? null : ended) : null,
            Detail__c = r.Message__c == null ? null : r.Message__c.left(255),
            Sites__c = (Decimal) money.get('sites'), Monthly_Change__c = (Decimal) money.get('delta'));
        out.add(e);
        if (r.Status__c == 'Undone') {
            // the change itself was applied; undoing it is a step of its own (rework)
            e.Outcome__c = 'Applied, then undone'; e.Ended__c = started;
            out.add(new ESM_Process_Event__c(Key__c = 'run:' + r.Id + ':undo', Quote__c = r.Quote__c, Run__c = r.Id, Activity__c = ('Undo: ' + label).left(120), Stage__c = stage,
                Lifecycle__c = 'complete', Outcome__c = 'Undone', Source__c = 'Harness', Caller__c = r.Caller__c, Capability__c = r.Capability__c, Role__c = roleOf(r.Caller__c, r.Capability__c),
                Resource__c = r.LastModifiedById, Started__c = ended, Ended__c = ended));
        }
        return out;
    }

    static String roleOf(String caller, String capability) {
        if (caller == 'Agent' || caller == 'MCP') return 'Agent';
        if (caller == 'Prepare') return 'Prepared work';
        return capability == 'Decide_Discount' ? 'Approver' : 'Seller';
    }
    static Map<String, String> labels;
    public static String labelOf(String capability) {
        if (labels == null) { labels = new Map<String, String>(); for (ESM_Harness_Capability__mdt c : ESM_Harness_Capability__mdt.getAll().values()) labels.put(c.DeveloperName, c.Label); }
        return labels.containsKey(capability) ? labels.get(capability) : (capability == null ? 'Change' : capability.replace('_', ' '));
    }
    /** The money and sites a preview showed, where the run recorded them. */
    static Map<String, Object> moneyOf(ESM_Harness_Run__c r) {
        Map<String, Object> out = new Map<String, Object>();
        try {
            Map<String, Object> pv = String.isBlank(r.Preview__c) ? null : (Map<String, Object>) JSON.deserializeUntyped(r.Preview__c);
            Object s = pv == null ? null : pv.get('summary');
            if (s instanceof Map<String, Object>) {
                Map<String, Object> m = (Map<String, Object>) s;
                Decimal b = EsmHarness.toDecimal(m.get('monthlyBefore')), a = EsmHarness.toDecimal(m.get('monthlyAfter'));
                if (a != null && b != null) out.put('delta', (a - b).setScale(2));
                for (String k : new List<String>{ 'locations', 'sites', 'siteCount' }) if (m.get(k) instanceof Integer || m.get(k) instanceof Decimal) { out.put('sites', EsmHarness.toDecimal(m.get(k))); break; }
            }
        } catch (Exception e) { }
        return out;
    }

    /** Upserts by key; a failure to log never stops the work being logged. */
    public static void save(List<ESM_Process_Event__c> evs) {
        if (evs.isEmpty()) return;
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        try { Database.upsert(evs, ESM_Process_Event__c.Key__c, false); } catch (Exception e) { System.debug(LoggingLevel.WARN, 'process log: ' + e.getMessage()); }
    }

    /* ================================================================== back-fill */

    /** Builds the log for these quotes from ESM history and the harness runs already recorded. Returns how many events were written. */
    public static Integer backfill(List<Id> quoteIds) {
        List<ESM_Process_Event__c> evs = new List<ESM_Process_Event__c>();
        Set<Id> qs = new Set<Id>(quoteIds);
        // harness runs first: ESM history they explain is left out
        Map<Id, List<ESM_Harness_Run__c>> runsByQuote = new Map<Id, List<ESM_Harness_Run__c>>();
        for (ESM_Harness_Run__c r : [SELECT Id, Name, Capability__c, Status__c, Quote__c, Caller__c, Message__c, Preview__c, CreatedDate, LastModifiedDate, CreatedById, LastModifiedById
                                     FROM ESM_Harness_Run__c WHERE Quote__c IN :qs ORDER BY CreatedDate LIMIT 10000]) {
            evs.addAll(eventsOf(r));
            if (!runsByQuote.containsKey(r.Quote__c)) runsByQuote.put(r.Quote__c, new List<ESM_Harness_Run__c>());
            runsByQuote.get(r.Quote__c).add(r);
        }
        for (Quote q : [SELECT Id, Name, CreatedDate, CreatedById FROM Quote WHERE Id IN :qs])
            if (!explained(runsByQuote.get(q.Id), 'Deal', q.CreatedDate))
                evs.add(esm('esm:quote:' + q.Id, q.Id, 'Quote created', 'Deal', q.CreatedById, q.CreatedDate, q.CreatedDate, null, null));
        // sites added, by minute and person
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteId__c q, CreatedById u, DAY_ONLY(CreatedDate) d, HOUR_IN_DAY(CreatedDate) h, MIN(CreatedDate) t, COUNT(Id) n
                                   FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c IN :qs GROUP BY vlocity_cmt__QuoteId__c, CreatedById, DAY_ONLY(CreatedDate), HOUR_IN_DAY(CreatedDate)]) {
            Id q = (Id) ar.get('q'); Datetime t = (Datetime) ar.get('t');
            if (explained(runsByQuote.get(q), 'Sites', t)) continue;
            ESM_Process_Event__c e = esm('esm:sites:' + q + ':' + t.getTime(), q, 'Sites added', 'Sites', (Id) ar.get('u'), t, t, null, null);
            e.Sites__c = (Integer) ar.get('n'); evs.add(e);
        }
        // offers added (root lines), by hour, person and offer
        for (AggregateResult ar : [SELECT QuoteId q, CreatedById u, Product2.Name p, DAY_ONLY(CreatedDate) d, HOUR_IN_DAY(CreatedDate) h, MIN(CreatedDate) t, COUNT(Id) n
                                   FROM QuoteLineItem WHERE QuoteId IN :qs AND vlocity_cmt__ParentItemId__c = null
                                   GROUP BY QuoteId, CreatedById, Product2.Name, DAY_ONLY(CreatedDate), HOUR_IN_DAY(CreatedDate)]) {
            Id q = (Id) ar.get('q'); Datetime t = (Datetime) ar.get('t');
            if (explained(runsByQuote.get(q), 'Offers', t)) continue;
            evs.add(esm('esm:offer:' + q + ':' + String.valueOf(ar.get('p')).left(40) + ':' + t.getTime(), q, 'Offer added', 'Offers', (Id) ar.get('u'), t, t, String.valueOf(ar.get('p')), null));
        }
        // discounts, and their approvals
        Map<Id, vlocity_cmt__QuoteDiscount__c> discounts = new Map<Id, vlocity_cmt__QuoteDiscount__c>([SELECT Id, Name, vlocity_cmt__QuoteId__c, CreatedDate, CreatedById, vlocity_cmt__DiscountTemplateId__c
                                                                                                    FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c IN :qs]);
        for (vlocity_cmt__QuoteDiscount__c d : discounts.values())
            if (!explained(runsByQuote.get(d.vlocity_cmt__QuoteId__c), 'Prices', d.CreatedDate))
                evs.add(esm('esm:discount:' + d.Id, d.vlocity_cmt__QuoteId__c, 'Discount added', 'Prices', d.CreatedById, d.CreatedDate, d.CreatedDate, d.Name, null));
        if (!discounts.isEmpty())
            for (ProcessInstance p : [SELECT Id, TargetObjectId, Status, CreatedDate, CompletedDate, SubmittedById, LastActorId FROM ProcessInstance WHERE TargetObjectId IN :discounts.keySet()]) {
                vlocity_cmt__QuoteDiscount__c d = discounts.get(p.TargetObjectId);
                evs.add(esm('esm:approval:' + p.Id + ':submit', d.vlocity_cmt__QuoteId__c, 'Discount sent for approval', 'Approvals', p.SubmittedById, p.CreatedDate, p.CreatedDate, d.Name, null));
                if (p.CompletedDate != null && !explained(runsByQuote.get(d.vlocity_cmt__QuoteId__c), 'Approvals', p.CompletedDate)) {
                    ESM_Process_Event__c e = esm('esm:approval:' + p.Id + ':decide', d.vlocity_cmt__QuoteId__c, p.Status == 'Approved' ? 'Discount approved' : p.Status == 'Rejected' ? 'Discount rejected' : 'Approval ' + p.Status.toLowerCase(),
                        'Approvals', p.LastActorId, p.CreatedDate, p.CompletedDate, d.Name, 'Approver');
                    e.Outcome__c = p.Status; evs.add(e);
                }
            }
        // quote status changes
        for (QuoteHistory h : [SELECT Id, QuoteId, NewValue, CreatedDate, CreatedById FROM QuoteHistory WHERE QuoteId IN :qs AND Field = 'Status' LIMIT 5000])
            evs.add(esm('esm:status:' + h.Id, h.QuoteId, ('Quote status: ' + String.valueOf(h.NewValue)).left(120), null, h.CreatedById, h.CreatedDate, h.CreatedDate, null, null));
        // orders
        for (Order o : [SELECT Id, OrderNumber, Status, vlocity_cmt__QuoteId__c, CreatedDate, CreatedById, LastModifiedDate, LastModifiedById
                        FROM Order WHERE vlocity_cmt__QuoteId__c IN :qs AND RecordType.DeveloperName = 'MasterOrder']) {
            if (!explained(runsByQuote.get(o.vlocity_cmt__QuoteId__c), 'Orders created', o.CreatedDate))
                evs.add(esm('esm:order:' + o.Id, o.vlocity_cmt__QuoteId__c, 'Orders created', 'Orders created', o.CreatedById, o.CreatedDate, o.CreatedDate, o.OrderNumber, null));
            if (o.Status != 'Draft' && !explained(runsByQuote.get(o.vlocity_cmt__QuoteId__c), 'Orders submitted', o.LastModifiedDate))
                evs.add(esm('esm:order:' + o.Id + ':submit', o.vlocity_cmt__QuoteId__c, 'Orders submitted', 'Orders submitted', o.LastModifiedById, o.LastModifiedDate, o.LastModifiedDate, o.OrderNumber + ' · ' + o.Status, null));
        }
        save(evs);
        return evs.size();
    }

    /** A harness change of that stage on the quote within 15 minutes already accounts for this ESM history. */
    static Boolean explained(List<ESM_Harness_Run__c> runs, String stage, Datetime t) {
        if (runs == null || t == null) return false;
        for (ESM_Harness_Run__c r : runs)
            if (STAGE_OF.get(r.Capability__c) == stage && (r.Status__c == 'Verified' || r.Status__c == 'Mismatch' || r.Status__c == 'Undone')
                && Math.abs(r.LastModifiedDate.getTime() - t.getTime()) <= 15 * 60000L) return true;
        return false;
    }
    static ESM_Process_Event__c esm(String key, Id quoteId, String activity, String stage, Id who, Datetime started, Datetime ended, String detail, String role) {
        return new ESM_Process_Event__c(Key__c = key.left(120), Quote__c = quoteId, Activity__c = activity.left(120), Stage__c = stage, Lifecycle__c = 'complete',
            Outcome__c = 'Done', Source__c = 'ESM', Role__c = role == null ? 'Seller' : role, Resource__c = who, Started__c = started, Ended__c = ended,
            Detail__c = detail == null ? null : detail.left(255));
    }

    public static Id startBackfill(Id quoteId) { return Database.executeBatch(new EsmProcessBackfill(quoteId), 20); }
}
