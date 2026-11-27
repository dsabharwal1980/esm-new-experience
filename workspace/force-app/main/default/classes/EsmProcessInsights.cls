/**
 * What the quote-to-order event log shows (the Apromore questions, answered in the org until Apromore is connected):
 *   monitors     the definitions in ESM_Process_Monitor__mdt: approvals waiting too long, rework, discounts in the price without
 *                approval, steps out of the usual order
 *   offPath      the happy-path check: each quote's events against the usual route (deal, sites, offers, prices, approvals,
 *                orders created, orders submitted); a step of an earlier stage after the orders were created is out of order
 *   routes       the main routes quotes take (the stages they pass, in order) and how many quotes take each
 *   times        median time between the main steps, and the slowest steps
 *   autonomy     changes prepared by agents compared with those prepared by the person, and the agent-limit what-if
 *   export       the log as XES (Apromore's import format) or CSV
 * Everything is read with the person's own access. Figures are only as good as the history: esm264 holds little, so they are
 * illustrative.
 */
public with sharing class EsmProcessInsights {

    public class Ev {
        public Id quoteId; public String quoteName, activity, stage, outcome, source, role, caller, capability, who, detail; public Datetime started, ended;
        public Ev(ESM_Process_Event__c e) {
            quoteId = e.Quote__c; quoteName = e.Quote__r?.Name; activity = e.Activity__c; stage = e.Stage__c; outcome = e.Outcome__c; source = e.Source__c; role = e.Role__c;
            caller = e.Caller__c; capability = e.Capability__c; who = e.Resource__r?.Name; detail = e.Detail__c; started = e.Started__c; ended = e.Ended__c == null ? e.Started__c : e.Ended__c;
        }
        public Datetime at() { return ended == null ? started : ended; }
    }

    /** The events of one quote, or of the quotes the person owns (null), oldest first. */
    public static List<Ev> events(Id quoteId, Datetime since) {
        List<Ev> out = new List<Ev>();
        Id me = UserInfo.getUserId();
        Datetime from0 = since == null ? Datetime.newInstance(2000, 1, 1) : since;
        List<ESM_Process_Event__c> rows = quoteId != null
            ? [SELECT Quote__c, Quote__r.Name, Activity__c, Stage__c, Outcome__c, Source__c, Role__c, Caller__c, Capability__c, Resource__r.Name, Detail__c, Started__c, Ended__c
               FROM ESM_Process_Event__c WHERE Quote__c = :quoteId AND Started__c >= :from0 WITH USER_MODE ORDER BY Started__c LIMIT 5000]
            : [SELECT Quote__c, Quote__r.Name, Activity__c, Stage__c, Outcome__c, Source__c, Role__c, Caller__c, Capability__c, Resource__r.Name, Detail__c, Started__c, Ended__c
               FROM ESM_Process_Event__c WHERE Quote__r.OwnerId = :me AND Started__c >= :from0 WITH USER_MODE ORDER BY Started__c LIMIT 10000];
        for (ESM_Process_Event__c e : rows) out.add(new Ev(e));
        return out;
    }

    /* ================================================================== monitors (findings for What needs attention and My day) */

    /** Findings for one quote, in the shape of the quote checks: key, title, ask, count. */
    public static List<Object> findings(Id quoteId) { return findings(quoteId, null); }
    /** isOrdered when the caller knows it already (saves a query). */
    public static List<Object> findings(Id quoteId, Boolean isOrdered) {
        Map<Id, List<Object>> m = findingsFor(new Set<Id>{ quoteId }, isOrdered == null ? null : (isOrdered ? new Set<Id>{ quoteId } : new Set<Id>()));
        return m.containsKey(quoteId) ? m.get(quoteId) : new List<Object>();
    }

    /** Findings for several quotes at once (a fixed number of queries, whatever the number of quotes). */
    public static Map<Id, List<Object>> findingsFor(Set<Id> quoteIds) { return findingsFor(quoteIds, null); }
    public static Map<Id, List<Object>> findingsFor(Set<Id> quoteIds, Set<Id> knownOrdered) {
        Map<Id, List<Object>> out = new Map<Id, List<Object>>();
        List<ESM_Process_Monitor__mdt> ms = monitors();
        if (ms.isEmpty() || quoteIds.isEmpty()) return out;
        Map<Id, List<Ev>> evs = new Map<Id, List<Ev>>();
        for (ESM_Process_Event__c e : [SELECT Quote__c, Quote__r.Name, Activity__c, Stage__c, Outcome__c, Source__c, Role__c, Caller__c, Capability__c, Resource__r.Name, Detail__c, Started__c, Ended__c
                                       FROM ESM_Process_Event__c WHERE Quote__c IN :quoteIds WITH USER_MODE ORDER BY Started__c LIMIT 10000]) {
            if (!evs.containsKey(e.Quote__c)) evs.put(e.Quote__c, new List<Ev>());
            evs.get(e.Quote__c).add(new Ev(e));
        }
        Map<Id, List<String>> waiting = new Map<Id, List<String>>(), unapproved = new Map<Id, List<String>>();
        Map<Id, vlocity_cmt__QuoteDiscount__c> ds = new Map<Id, vlocity_cmt__QuoteDiscount__c>([SELECT Id, Name, vlocity_cmt__QuoteId__c, vlocity_cmt__ApprovalStatus__c, vlocity_cmt__Status__c, vlocity_cmt__DiscountTemplateId__c
                                                                                             FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c IN :quoteIds WITH USER_MODE LIMIT 2000]);
        for (vlocity_cmt__QuoteDiscount__c d : ds.values())
            if (d.vlocity_cmt__DiscountTemplateId__c == null && d.vlocity_cmt__Status__c == 'Activated' && d.vlocity_cmt__ApprovalStatus__c != 'Approved')
                add(unapproved, d.vlocity_cmt__QuoteId__c, d.Name + ' is in the price, approval: ' + (d.vlocity_cmt__ApprovalStatus__c == null ? 'none' : d.vlocity_cmt__ApprovalStatus__c));
        Map<String, Decimal> threshold = new Map<String, Decimal>();
        for (ESM_Process_Monitor__mdt m : ms) threshold.put(m.Op__c, m.Threshold__c == null ? 0 : m.Threshold__c);
        if (!ds.isEmpty() && threshold.containsKey('approvalWait'))
            for (ProcessInstance p : [SELECT TargetObjectId, CreatedDate FROM ProcessInstance WHERE TargetObjectId IN :ds.keySet() AND Status = 'Pending' LIMIT 2000]) {
                Decimal waited = (Decimal.valueOf(System.now().getTime() - p.CreatedDate.getTime()) / 86400000).setScale(1);
                vlocity_cmt__QuoteDiscount__c d = ds.get(p.TargetObjectId);
                if (waited > threshold.get('approvalWait')) add(waiting, d.vlocity_cmt__QuoteId__c, d.Name + ': waiting ' + waited.stripTrailingZeros().toPlainString() + ' days');
            }
        Set<Id> orderedNow = knownOrdered != null ? knownOrdered : orderedQuotes(quoteIds);
        for (Id q : quoteIds) {
            List<Object> items = new List<Object>();
            List<Ev> qe = evs.containsKey(q) ? evs.get(q) : new List<Ev>();
            for (ESM_Process_Monitor__mdt m : ms) {
                List<String> hits = m.Op__c == 'approvalWait' ? waiting.get(q) : m.Op__c == 'discountWithoutApproval' ? unapproved.get(q)
                    : m.Op__c == 'rework' ? rework(qe) : m.Op__c == 'offPath' ? offPath(qe, orderedNow.contains(q)) : null;
                if (hits == null || hits.isEmpty()) continue;
                Integer n = hits.size();
                String title = (m.Message__c == null ? m.Label : m.Message__c).replace('{n}', String.valueOf(n)).replace('{t}', m.Threshold__c == null ? '' : m.Threshold__c.stripTrailingZeros().toPlainString());
                if (n > 1) title = title.replace(' approval waiting', ' approvals waiting').replace(' change redone', ' changes redone').replace(' discount in', ' discounts in').replace(' step out', ' steps out');
                items.add(new Map<String, Object>{ 'key' => 'process:' + m.DeveloperName, 'count' => n, 'title' => title, 'ask' => 'How is this quote moving?',
                    'severity' => m.Severity__c, 'details' => hits, 'source' => 'process' });
            }
            if (!items.isEmpty()) out.put(q, items);
        }
        return out;
    }
    static void add(Map<Id, List<String>> m, Id k, String v) { if (!m.containsKey(k)) m.put(k, new List<String>()); m.get(k).add(v); }

    public static List<ESM_Process_Monitor__mdt> monitors() {
        List<ESM_Process_Monitor__mdt> out = new List<ESM_Process_Monitor__mdt>();
        for (ESM_Process_Monitor__mdt m : ESM_Process_Monitor__mdt.getAll().values()) if (m.Active__c) out.add(m);
        for (Integer i = 0; i < out.size(); i++) for (Integer j = i + 1; j < out.size(); j++)
            if ((out[j].Sort__c == null ? 99 : out[j].Sort__c) < (out[i].Sort__c == null ? 99 : out[i].Sort__c)) { ESM_Process_Monitor__mdt x = out[i]; out[i] = out[j]; out[j] = x; }
        return out;
    }

    /** An applied change that read back differently, or an offer removed after one was added (or an applied change undone). */
    @TestVisible static List<String> rework(List<Ev> evs) {
        List<String> out = new List<String>();
        Boolean offerAdded = false;
        for (Ev e : evs) {
            if (e.outcome == 'Mismatch') out.add(e.activity + ': applied, but ESM\'s result differed on ' + fmt(e.at()));
            else if (e.activity != null && e.activity.startsWith('Undo: ')) out.add(e.activity.substring(6) + ' was undone on ' + fmt(e.at()));
            else if (e.capability == 'Remove_Lines' && e.outcome == 'Applied' && offerAdded) out.add('An offer was removed after offers were added on ' + fmt(e.at()));
            if (e.stage == 'Offers' && (e.outcome == 'Applied' || e.outcome == 'Done') && e.capability != 'Remove_Lines') offerAdded = true;
        }
        return out;
    }

    /**
     * The happy-path check. After the orders are created only order steps belong; a change of an earlier stage, or an approval
     * decided after the orders, is out of order. Offers added while the quote had no sites are out of order too.
     */
    @TestVisible static List<String> offPath(List<Ev> evs) { return offPath(evs, true); }
    /** stillOrdered: whether the quote has its orders now (orders that were removed do not make later steps out of order). */
    static List<String> offPath(List<Ev> evs, Boolean stillOrdered) {
        List<String> out = new List<String>();
        Datetime ordered = null; Boolean sites = false;
        for (Ev e : evs) {
            if (e.stage == null || e.outcome == 'Discarded' || e.outcome == 'Prepared' || e.outcome == 'Waiting for an answer' || e.outcome == 'Blocked' || e.outcome == 'Failed' || e.outcome == 'No change') continue;
            Integer s = EsmProcessLog.stageNo(e.stage);
            if (e.stage == 'Sites') sites = true;
            if (e.stage == 'Offers' && !sites && e.source == 'Harness') out.add(e.activity + ' before the quote had sites on ' + fmt(e.at()));
            if (stillOrdered && ordered != null && s != null && s < 6) out.add(e.activity + (e.detail == null || e.source == 'Harness' ? '' : ' (' + e.detail + ')') + ' after the orders were created on ' + fmt(e.at()));
            if (e.stage == 'Orders created' && ordered == null) ordered = e.at();
        }
        return out;
    }

    /* ================================================================== the overview: routes, times, monitors, autonomy */

    public static Map<String, Object> overview(Id quoteId) {
        List<Ev> evs = events(quoteId, null);
        Map<Id, List<Ev>> byQuote = new Map<Id, List<Ev>>(); Map<Id, String> names = new Map<Id, String>();
        for (Ev e : evs) { if (e.quoteId == null) continue; if (!byQuote.containsKey(e.quoteId)) byQuote.put(e.quoteId, new List<Ev>()); byQuote.get(e.quoteId).add(e); names.put(e.quoteId, e.quoteName); }
        // routes: the stages each quote passed, in order, repeats collapsed
        Map<String, Integer> routes = new Map<String, Integer>();
        List<Decimal> toOrder = new List<Decimal>(), toFirstOffer = new List<Decimal>(), approvalWaits = new List<Decimal>();
        Integer ordered = 0, off = 0;
        List<Object> offRows = new List<Object>();
        Set<Id> orderedNow = orderedQuotes(byQuote.keySet());
        for (Id q : byQuote.keySet()) {
            List<String> path = new List<String>(); Datetime start = null, firstOffer = null, orders = null, submitted = null;
            for (Ev e : byQuote.get(q)) {
                if (start == null) start = e.started;
                if (e.stage == null || e.outcome == 'Discarded' || e.outcome == 'Prepared' || e.outcome == 'Waiting for an answer' || e.outcome == 'Blocked' || e.outcome == 'Failed') continue;
                if (path.isEmpty() || path[path.size() - 1] != e.stage) path.add(e.stage);
                if (e.stage == 'Offers' && firstOffer == null) firstOffer = e.at();
                if (e.stage == 'Orders created' && orders == null) orders = e.at();
                if (e.activity == 'Discount sent for approval') submitted = e.at();
                if ((e.activity == 'Discount approved' || e.activity == 'Discount rejected') && e.started != null && e.ended != null) approvalWaits.add(hours(e.started, e.ended));
            }
            String key = String.join(path, ' → ');
            if (String.isNotBlank(key)) routes.put(key, (routes.containsKey(key) ? routes.get(key) : 0) + 1);
            if (start != null && firstOffer != null) toFirstOffer.add(hours(start, firstOffer));
            if (start != null && orders != null) { toOrder.add(hours(start, orders)); ordered++; }
            List<String> o = offPath(byQuote.get(q), orderedNow.contains(q));
            if (!o.isEmpty()) { off++; if (offRows.size() < 8) offRows.add(new Map<String, Object>{ 'name' => names.get(q), 'detail' => o[0] + (o.size() > 1 ? ' · and ' + (o.size() - 1) + ' more' : ''), 'quoteId' => q }); }
        }
        List<Object> routeRows = new List<Object>();
        List<String> keys = new List<String>(routes.keySet());
        for (Integer i = 0; i < keys.size(); i++) for (Integer j = i + 1; j < keys.size(); j++) if (routes.get(keys[j]) > routes.get(keys[i])) { String x = keys[i]; keys[i] = keys[j]; keys[j] = x; }
        for (Integer i = 0; i < Math.min(5, keys.size()); i++) routeRows.add(new Map<String, Object>{ 'name' => keys[i], 'value' => routes.get(keys[i]) + (routes.get(keys[i]) == 1 ? ' quote' : ' quotes') });
        // slowest steps: harness changes from prepared to applied, by capability
        Map<String, List<Decimal>> waitByStep = new Map<String, List<Decimal>>();
        for (Ev e : evs) if (e.source == 'Harness' && e.started != null && e.ended != null && (e.outcome == 'Applied' || e.outcome == 'Mismatch')) {
            if (!waitByStep.containsKey(e.activity)) waitByStep.put(e.activity, new List<Decimal>());
            waitByStep.get(e.activity).add(hours(e.started, e.ended));
        }
        List<Object> slow = new List<Object>();
        List<String> steps = new List<String>(waitByStep.keySet());
        for (Integer i = 0; i < steps.size(); i++) for (Integer j = i + 1; j < steps.size(); j++) if (median(waitByStep.get(steps[j])) > median(waitByStep.get(steps[i]))) { String x = steps[i]; steps[i] = steps[j]; steps[j] = x; }
        for (Integer i = 0; i < Math.min(5, steps.size()); i++)
            slow.add(new Map<String, Object>{ 'name' => steps[i], 'detail' => 'prepared to applied', 'value' => dur(median(waitByStep.get(steps[i]))) + ' (median of ' + waitByStep.get(steps[i]).size() + ')' });
        Map<String, Object> out = new Map<String, Object>{
            'quotes' => byQuote.size(), 'events' => evs.size(), 'ordered' => ordered, 'offPath' => off,
            'medianToOrder' => toOrder.isEmpty() ? null : dur(median(toOrder)), 'medianToFirstOffer' => toFirstOffer.isEmpty() ? null : dur(median(toFirstOffer)),
            'medianApproval' => approvalWaits.isEmpty() ? null : dur(median(approvalWaits)),
            'routes' => routeRows, 'slowest' => slow, 'offPathQuotes' => offRows, 'autonomy' => autonomy(quoteId),
            'note' => 'Illustrative: built from the history in this org (' + byQuote.size() + ' quote' + (byQuote.size() == 1 ? '' : 's') + ', ' + evs.size() + ' events). Apromore reads the same log once connected.' };
        if (quoteId != null) out.put('findings', findings(quoteId));
        return out;
    }

    /**
     * Changes prepared by agents compared with the person's: how many were applied, discarded, came back different or were undone,
     * and the median time from prepared to applied; plus how many past changes an agent limit of 100 sites (instead of 50) would allow.
     */
    public static Map<String, Object> autonomy(Id quoteId) {
        Map<String, Map<String, Integer>> byWho = new Map<String, Map<String, Integer>>();
        Map<String, List<Decimal>> times = new Map<String, List<Decimal>>();
        Integer wouldAllow = 0, overLimit = 0;
        Id me = UserInfo.getUserId();
        List<ESM_Harness_Run__c> runs = quoteId != null
            ? [SELECT Caller__c, Capability__c, Status__c, CreatedDate, LastModifiedDate, Preview__c FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Status__c != 'Answered' WITH USER_MODE LIMIT 5000]
            : [SELECT Caller__c, Capability__c, Status__c, CreatedDate, LastModifiedDate, Preview__c FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Status__c != 'Answered' WITH USER_MODE LIMIT 5000];
        for (ESM_Harness_Run__c r : runs) {
            if (!EsmProcessLog.STAGE_OF.containsKey(r.Capability__c)) continue;
            String who = r.Caller__c == 'Agent' || r.Caller__c == 'MCP' ? 'Agents' : r.Caller__c == 'Prepare' ? 'Prepared for you' : 'You';
            if (!byWho.containsKey(who)) { byWho.put(who, new Map<String, Integer>{ 'prepared' => 0, 'applied' => 0, 'discarded' => 0, 'mismatch' => 0, 'undone' => 0 }); times.put(who, new List<Decimal>()); }
            Map<String, Integer> c = byWho.get(who);
            c.put('prepared', c.get('prepared') + 1);
            if (r.Status__c == 'Verified' || r.Status__c == 'Mismatch' || r.Status__c == 'Undone') { c.put('applied', c.get('applied') + 1); times.get(who).add(hours(r.CreatedDate, r.LastModifiedDate)); }
            if (r.Status__c == 'Discarded') c.put('discarded', c.get('discarded') + 1);
            if (r.Status__c == 'Mismatch') c.put('mismatch', c.get('mismatch') + 1);
            if (r.Status__c == 'Undone') c.put('undone', c.get('undone') + 1);
            // the what-if: changes with an agent limit of 50 sites that had 51 to 100
            if (r.Capability__c == 'Add_Offer_To_Sites' || r.Capability__c == 'Change_Setting') {
                Decimal sites = sitesOf(r.Preview__c);
                if (sites != null && sites > 50) { overLimit++; if (sites <= 100) wouldAllow++; }
            }
        }
        List<Object> rows = new List<Object>();
        for (String who : new List<String>{ 'You', 'Prepared for you', 'Agents' }) {
            if (!byWho.containsKey(who)) continue;
            Map<String, Integer> c = byWho.get(who); Integer p = c.get('prepared');
            rows.add(new Map<String, Object>{ 'name' => who, 'prepared' => p, 'appliedPct' => pct(c.get('applied'), p), 'discardedPct' => pct(c.get('discarded'), p),
                'mismatch' => c.get('mismatch'), 'undone' => c.get('undone'), 'medianToApply' => times.get(who).isEmpty() ? null : dur(median(times.get(who))),
                'detail' => p + ' prepared · ' + pct(c.get('applied'), p) + '% applied · ' + pct(c.get('discarded'), p) + '% discarded · ' + c.get('mismatch') + ' Mismatch · ' + c.get('undone') + ' undone'
                    + (times.get(who).isEmpty() ? '' : ' · ' + dur(median(times.get(who))) + ' to apply') });
        }
        return new Map<String, Object>{ 'rows' => rows, 'overAgentLimit' => overLimit, 'allowedAt100' => wouldAllow,
            'whatIf' => overLimit == 0 ? 'No past change was above the agents\' limit of 50 sites.'
                : wouldAllow + ' of ' + overLimit + ' past changes above 50 sites would have been within a limit of 100.' };
    }
    static Decimal sitesOf(String preview) {
        try {
            Map<String, Object> pv = (Map<String, Object>) JSON.deserializeUntyped(preview);
            Map<String, Object> s = (Map<String, Object>) pv.get('summary');
            for (String k : new List<String>{ 'locations', 'sites', 'siteCount' }) if (s.get(k) != null) return EsmHarness.toDecimal(s.get(k));
        } catch (Exception e) { }
        return null;
    }

    /* ================================================================== export for Apromore */

    /** The log as XES (one trace per quote; start and complete events) or CSV. */
    public static Map<String, Object> export(Id quoteId, String format, Datetime since) {
        List<Ev> evs = events(quoteId, since);
        String stamp = System.now().format('yyyy-MM-dd');
        if (format == 'csv') {
            List<String> lines = new List<String>{ 'case_id,case_name,activity,stage,start_time,end_time,resource,role,source,outcome,caller,detail' };
            for (Ev e : evs) lines.add(String.join(new List<String>{ csv(e.quoteId), csv(e.quoteName), csv(e.activity), csv(e.stage), csv(iso(e.started)), csv(iso(e.ended)), csv(e.who), csv(e.role), csv(e.source), csv(e.outcome), csv(e.caller), csv(e.detail) }, ','));
            return new Map<String, Object>{ 'fileName' => 'esm-quote-to-order-' + stamp + '.csv', 'mime' => 'text/csv', 'content' => String.join(lines, '\n'), 'events' => evs.size() };
        }
        Map<Id, List<Ev>> byQuote = new Map<Id, List<Ev>>();
        for (Ev e : evs) { if (e.quoteId == null) continue; if (!byQuote.containsKey(e.quoteId)) byQuote.put(e.quoteId, new List<Ev>()); byQuote.get(e.quoteId).add(e); }
        List<String> x = new List<String>{ '<?xml version="1.0" encoding="UTF-8"?>',
            '<log xes.version="1.0" xes.features="nested-attributes" xmlns="http://www.xes-standard.org/">',
            '<extension name="Concept" prefix="concept" uri="http://www.xes-standard.org/concept.xesext"/>',
            '<extension name="Time" prefix="time" uri="http://www.xes-standard.org/time.xesext"/>',
            '<extension name="Lifecycle" prefix="lifecycle" uri="http://www.xes-standard.org/lifecycle.xesext"/>',
            '<extension name="Organizational" prefix="org" uri="http://www.xes-standard.org/org.xesext"/>',
            '<string key="concept:name" value="ESM quote to order"/>' };
        for (Id q : byQuote.keySet()) {
            List<Ev> t = byQuote.get(q);
            x.add('<trace><string key="concept:name" value="' + xml(String.valueOf(q)) + '"/><string key="quote" value="' + xml(t[0].quoteName) + '"/>');
            for (Ev e : t) {
                Boolean two = e.started != null && e.ended != null && e.ended.getTime() - e.started.getTime() > 1000;
                if (two) x.add(xesEvent(e, 'start', e.started));
                x.add(xesEvent(e, 'complete', e.ended == null ? e.started : e.ended));
            }
            x.add('</trace>');
        }
        x.add('</log>');
        return new Map<String, Object>{ 'fileName' => 'esm-quote-to-order-' + stamp + '.xes', 'mime' => 'application/xml', 'content' => String.join(x, '\n'), 'events' => evs.size(), 'cases' => byQuote.size() };
    }
    static String xesEvent(Ev e, String lifecycle, Datetime t) {
        return '<event><string key="concept:name" value="' + xml(e.activity) + '"/><string key="lifecycle:transition" value="' + lifecycle + '"/>'
            + '<date key="time:timestamp" value="' + iso(t) + '"/>' + (e.who == null ? '' : '<string key="org:resource" value="' + xml(e.who) + '"/>')
            + (e.role == null ? '' : '<string key="org:role" value="' + xml(e.role) + '"/>') + (e.stage == null ? '' : '<string key="stage" value="' + xml(e.stage) + '"/>')
            + '<string key="source" value="' + xml(e.source) + '"/>' + (e.outcome == null ? '' : '<string key="outcome" value="' + xml(e.outcome) + '"/>') + '</event>';
    }

    /** The quotes that have their orders now. */
    static Set<Id> orderedQuotes(Set<Id> quoteIds) {
        Set<Id> out = new Set<Id>();
        if (quoteIds.isEmpty()) return out;
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteId__c q FROM Order WHERE vlocity_cmt__QuoteId__c IN :quoteIds AND RecordType.DeveloperName = 'MasterOrder' WITH USER_MODE GROUP BY vlocity_cmt__QuoteId__c]) out.add((Id) ar.get('q'));
        return out;
    }

    /* ================================================================== helpers */
    static Decimal hours(Datetime a, Datetime b) { return a == null || b == null ? 0 : Decimal.valueOf(b.getTime() - a.getTime()) / 3600000; }
    @TestVisible static Decimal median(List<Decimal> xs) {
        if (xs == null || xs.isEmpty()) return 0;
        List<Decimal> s = xs.clone(); s.sort(); Integer n = s.size();
        return Math.mod(n, 2) == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2;
    }
    public static String durText(Decimal h) { return dur(h); }
    @TestVisible static String dur(Decimal h) {
        if (h == null) return null;
        if (h < 1) return Math.max(1, (h * 60).round(System.RoundingMode.HALF_UP).intValue()) + ' min';
        if (h < 48) return h.setScale(1).stripTrailingZeros().toPlainString() + ' h';
        return (h / 24).setScale(1).stripTrailingZeros().toPlainString() + ' days';
    }
    static Integer pct(Integer a, Integer b) { return b == null || b == 0 ? 0 : Math.round(100.0 * a / b); }
    static String fmt(Datetime t) { return t == null ? '' : t.format('d MMM, HH:mm'); }
    static String iso(Datetime t) { return t == null ? '' : t.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''); }
    static String xml(String s) { return s == null ? '' : s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('"', '&quot;'); }
    static String csv(Object o) { String s = o == null ? '' : String.valueOf(o); return s.contains(',') || s.contains('"') || s.contains('\n') ? '"' + s.replace('"', '""') + '"' : s; }
}
