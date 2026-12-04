/**
 * Harness adapter: workflows around the quote (EsmWorkflows) and the changes their results become.
 *   preview / start / cancel / verifyStarted    Start a workflow (prepared, applied by the person, undone by cancelling it)
 *   status                                      the quote's workflows, read
 *   governanceCheck                             the check on Create orders: a large quote needs bid governance signed off first
 *   suggest*  /  results*                       prepared work: workflows worth starting, and results ready to become a change
 *   accessPreview / recordAccess / restoreAccess / verifyAccess   Record access results (from a site survey): kept as the sites' survey,
 *                                               applied by the same rule as the step in ESM's site check (EsmSiteSurvey)
 */
public with sharing class EsmHA_Workflow implements EsmHarness.Adapter {

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        Id quoteId = (Id) (input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId);
        if (op == 'preview') return EsmWorkflows.preview(quoteId, input);
        if (op == 'start') {
            Map<String, Object> pv = (Map<String, Object>) input.get('preview');
            Object rid = input.get('runId');
            return EsmWorkflows.start(quoteId, pv, rid == null || String.isBlank(String.valueOf(rid)) ? null : (Id) String.valueOf(rid));
        }
        if (op == 'cancel') return EsmWorkflows.cancel((Id) String.valueOf(input.get('workflowId')));
        if (op == 'find') {
            String n = input.get('workflow') == null ? '' : String.valueOf(input.get('workflow')).trim();
            for (ESM_Workflow__c w : [SELECT Id, Name, Title__c, Status__c FROM ESM_Workflow__c WHERE Quote__c = :quoteId AND Status__c NOT IN ('Completed', 'Declined', 'Cancelled', 'Failed') WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20])
                if (n == '' || w.Name.equalsIgnoreCase(n) || (w.Title__c != null && w.Title__c.toLowerCase().contains(n.toLowerCase()))) return new Map<String, Object>{ 'id' => w.Id, 'name' => w.Name, 'title' => w.Title__c };
            throw new EsmHarness.HarnessException('No open workflow on this quote matches "' + n + '".');
        }
        if (op == 'verifyStarted') {
            List<ESM_Workflow__c> ws = [SELECT Name, Status__c, Channel__c FROM ESM_Workflow__c WHERE Id = :String.valueOf(input.get('workflowId')) WITH USER_MODE];
            Boolean ok = !ws.isEmpty() && ws[0].Status__c != 'Failed';
            return new Map<String, Object>{ 'ok' => ok, 'details' => ok ? ws[0].Name + ' started (' + ws[0].Status__c.toLowerCase() + ', ' + ws[0].Channel__c + ')' : 'the workflow did not start' };
        }
        if (op == 'status') return status(quoteId);
        if (op == 'governanceCheck') return EsmWorkflows.governance(quoteId);
        if (op == 'suggestMissingDetails') return suggestMissingDetails(quoteId);
        if (op == 'suggestSurvey') return suggestSurvey(quoteId);
        if (op == 'suggestGovernance') return suggestGovernance(quoteId);
        if (op == 'suggestEscalation') return suggestEscalation(quoteId);
        if (op == 'suggestMismatch') return suggestMismatch(quoteId);
        if (op == 'resultsSites') return results(quoteId, 'Missing_Site_Details');
        if (op == 'resultsSurvey') return results(quoteId, 'Site_Survey');
        if (op == 'accessPreview') return accessPreview(quoteId, input);
        if (op == 'recordAccess') return recordAccess(input);
        if (op == 'restoreAccess') return restoreAccess(input);
        if (op == 'verifyAccess') return verifyAccess(input);
        throw new EsmHarness.HarnessException('EsmHA_Workflow has no operation ' + op);
    }

    Map<String, Object> status(Id quoteId) {
        EsmWorkflows.closeDecidedEscalations(quoteId);
        List<Object> rows = new List<Object>();
        for (Object o : EsmWorkflows.listFor(quoteId)) {
            Map<String, Object> w = (Map<String, Object>) o;
            rows.add(new Map<String, Object>{ 'name' => w.get('title'), 'status' => w.get('status') + ' · ' + w.get('done') + ' of ' + w.get('total') + ' done'
                + (w.get('due') == null || w.get('open') != true ? '' : ' · due ' + ((Datetime) w.get('due')).format('d MMM')) + (w.get('overdue') == true ? ' (overdue)' : ''),
                'value' => w.get('name') });
        }
        return new Map<String, Object>{ 'count' => rows.size(), 'rows' => rows, 'allClear' => rows.isEmpty() };
    }

    /* ================================================================== prepared work */

    static Map<Id, Boolean> orderedOf = new Map<Id, Boolean>();
    static Boolean ordered(Id quoteId) { if (!orderedOf.containsKey(quoteId)) orderedOf.put(quoteId, EsmHarness.isOrdered(quoteId)); return orderedOf.get(quoteId); }
    static Boolean hasOpen(Id quoteId, String blueprint) { return EsmWorkflows.hasOpen(quoteId, blueprint); }
    static Map<String, Object> one(Map<String, Object> inputs, String why) {
        return new Map<String, Object>{ 'suggestions' => new List<Object>{ new Map<String, Object>{ 'inputs' => inputs, 'why' => why } } };
    }
    static Map<String, Object> none() { return new Map<String, Object>{ 'suggestions' => new List<Object>() }; }

    Map<String, Object> suggestMissingDetails(Id quoteId) {
        if (ordered(quoteId)) return none();
        ESM_Harness_Run__c r = EsmWorkflows.latestLeftOut(quoteId);
        if (r == null) return none();
        Integer n = EsmWorkflows.leftOutRows(r).size();
        return one(new Map<String, Object>{ 'blueprint' => 'Missing site details', 'source' => r.Id },
            n + ' site' + (n == 1 ? ' was' : 's were') + ' left out for an incomplete address: ask the customer for the missing details.');
    }
    Map<String, Object> suggestSurvey(Id quoteId) {
        if (ordered(quoteId) || hasOpen(quoteId, 'Site_Survey')) return none();
        Integer n = EsmWorkflows.surveySites(quoteId, new Map<String, Object>()).size();
        // a survey is for a handful of sites; a quote with many unchecked sites is a site check, not a survey
        if (n == 0 || n > 10) return none();
        return one(new Map<String, Object>{ 'blueprint' => 'Site survey' }, n + ' site' + (n == 1 ? ' has' : 's have') + ' no access check or copper only: request a site survey.');
    }
    Map<String, Object> suggestGovernance(Id quoteId) {
        if (ordered(quoteId) || hasOpen(quoteId, 'Bid_Governance')) return none();
        Map<String, Object> g = EsmWorkflows.governance(quoteId);
        if (g.get('required') != true || g.get('ok') == true) return none();
        return one(new Map<String, Object>{ 'blueprint' => 'Bid governance' }, 'The quote is above the bid governance threshold: start the sign-offs before ordering.');
    }
    Map<String, Object> suggestEscalation(Id quoteId) {
        if (hasOpen(quoteId, 'Approval_Escalation')) return none();
        Map<String, Object> d = EsmWorkflows.waitingDiscount(quoteId, null);
        Decimal limitDays = 2;
        for (ESM_Process_Monitor__mdt m : EsmProcessInsights.monitors()) if (m.Op__c == 'approvalWait' && m.Threshold__c != null) limitDays = m.Threshold__c;
        if (d == null || (Decimal) d.get('waitedDays') <= limitDays) return none();
        return one(new Map<String, Object>{ 'blueprint' => 'Approval escalation', 'discount' => d.get('name') }, d.get('name') + ' has waited ' + d.get('waited') + ' for approval: escalate it.');
    }
    Map<String, Object> suggestMismatch(Id quoteId) {
        ESM_Harness_Run__c r = EsmWorkflows.latestMismatch(quoteId);
        if (r == null) return none();
        return one(new Map<String, Object>{ 'blueprint' => 'Mismatch follow-up', 'source' => r.Id }, EsmProcessLog.labelOf(r.Capability__c) + ' did not read back as expected: ask support to look into it.');
    }
    /** Completed workflows whose result has not become a change yet. */
    Map<String, Object> results(Id quoteId, String blueprint) {
        List<Object> out = new List<Object>();
        for (ESM_Workflow__c w0 : EsmWorkflows.of(quoteId)) {
            if (w0.Blueprint__c != blueprint || w0.Status__c != 'Completed' || w0.Result_Run__c != null) continue;
            String like0 = '%' + w0.Name + '%';
            if ([SELECT COUNT() FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Request_Text__c LIKE :like0 AND Status__c != 'Discarded' WITH USER_MODE] > 0) continue;
            Map<String, Object> next = EsmWorkflows.nextOf(w0);
            if (next != null) out.add(new Map<String, Object>{ 'inputs' => next.get('inputs'), 'why' => next.get('why') });
        }
        return new Map<String, Object>{ 'suggestions' => out };
    }

    /* ================================================================== record access results (from a survey) */

    static List<Object> resultsOf(Map<String, Object> input) {
        Object r = input.get('results');
        if (r instanceof List<Object>) return (List<Object>) r;
        if (r == null || String.isBlank(String.valueOf(r))) throw new EsmHarness.HarnessException('Which sites, and what access was found?');
        return (List<Object>) JSON.deserializeUntyped(String.valueOf(r));
    }
    static final Set<String> ACCESS = new Set<String>{ 'Fiber', 'Copper', 'None' };

    Map<String, Object> accessPreview(Id quoteId, Map<String, Object> input) {
        List<Object> results = resultsOf(input);
        Map<String, String> want = new Map<String, String>();
        for (Object o : results) {
            Map<String, Object> m = (Map<String, Object>) o;
            String a = String.valueOf(m.get('access'));
            String v = a == null ? null : (a.equalsIgnoreCase('fibre') ? 'Fiber' : a.substring(0, 1).toUpperCase() + a.substring(1).toLowerCase());
            if (!ACCESS.contains(v)) throw new EsmHarness.HarnessException('Access must be Fiber, Copper or None, not "' + a + '".');
            want.put(String.valueOf(m.get('id')), v);
        }
        String wf = input.get('workflow') == null ? '' : String.valueOf(input.get('workflow'));
        List<String> facts = new List<String>(); List<Object> rows = new List<Object>();
        for (vlocity_cmt__QuoteMember__c s : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__BroadbandConnectionType__c, ESM_Survey_Access__c, ESM_Surveyed_On__c, ESM_Survey_Ref__c
                                              FROM vlocity_cmt__QuoteMember__c WHERE Id IN :want.keySet() AND vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE]) {
            String nm = String.isBlank(s.vlocity_cmt__Title__c) ? s.Name : s.vlocity_cmt__Title__c, before = s.vlocity_cmt__BroadbandConnectionType__c == null ? 'not checked' : s.vlocity_cmt__BroadbandConnectionType__c;
            facts.add(nm + ': ' + before + ' → ' + want.get(s.Id));
            rows.add(new Map<String, Object>{ 'id' => s.Id, 'site' => nm, 'before' => s.vlocity_cmt__BroadbandConnectionType__c, 'after' => want.get(s.Id),
                'surveyBefore' => s.ESM_Survey_Access__c, 'surveyedOnBefore' => s.ESM_Surveyed_On__c, 'refBefore' => s.ESM_Survey_Ref__c });
        }
        if (rows.isEmpty()) throw new EsmHarness.HarnessException('None of those sites is on this quote.');
        facts.add('Kept as the sites\' survey result: ESM\'s site check keeps it over the supplier\'s answer for ' + EsmHarnessSettings.get().surveyValidDays + ' days');
        facts.add('Offers can then be prepared for these sites (prices do not change)');
        return new Map<String, Object>{ 'title' => 'Record the access found at ' + rows.size() + ' site' + (rows.size() == 1 ? '' : 's') + (wf == '' ? '' : ' from ' + wf), 'facts' => facts, 'rows' => rows, 'count' => rows.size(), 'workflow' => wf };
    }
    /**
     * The survey is kept on the sites, then the same rule ESM's site check runs (EsmSiteSurvey.keep) puts it into their access.
     * Undo puts the previous survey and access back.
     */
    Map<String, Object> recordAccess(Map<String, Object> input) {
        Map<String, Object> pv = (Map<String, Object>) input.get('preview');
        List<Object> rows = (List<Object>) pv.get('rows');
        String ref = (pv.get('workflow') == null || String.valueOf(pv.get('workflow')) == '' ? 'Site survey' : String.valueOf(pv.get('workflow'))) + ' · ' + UserInfo.getName();
        List<vlocity_cmt__QuoteMember__c> up = new List<vlocity_cmt__QuoteMember__c>();
        Datetime now0 = Datetime.now();
        for (Object o : rows) { Map<String, Object> m = (Map<String, Object>) o; up.add(new vlocity_cmt__QuoteMember__c(Id = (Id) String.valueOf(m.get('id')), ESM_Survey_Access__c = String.valueOf(m.get('after')), ESM_Surveyed_On__c = now0, ESM_Survey_Ref__c = ref.left(120))); }
        // ESM-DEVIATION D-11: the site survey result recorded on the location (Undo restores it)
        update as user up;
        Set<Id> ids = new Set<Id>(); for (vlocity_cmt__QuoteMember__c m : up) ids.add(m.Id);
        Integer kept = EsmSiteSurvey.keep(ids).size();
        return new Map<String, Object>{ 'rows' => rows, 'updated' => up.size(), 'accessChanged' => kept };
    }
    Map<String, Object> restoreAccess(Map<String, Object> input) {
        List<Object> rows = (List<Object>) ((Map<String, Object>) input.get('recorded')).get('rows');
        List<vlocity_cmt__QuoteMember__c> up = new List<vlocity_cmt__QuoteMember__c>();
        for (Object o : rows) {
            Map<String, Object> m = (Map<String, Object>) o;
            Object on0 = m.get('surveyedOnBefore');
            up.add(new vlocity_cmt__QuoteMember__c(Id = (Id) String.valueOf(m.get('id')), vlocity_cmt__BroadbandConnectionType__c = m.get('before') == null ? null : String.valueOf(m.get('before')),
                ESM_Survey_Access__c = m.get('surveyBefore') == null ? null : String.valueOf(m.get('surveyBefore')),
                ESM_Surveyed_On__c = on0 == null ? null : (on0 instanceof Datetime ? (Datetime) on0 : (Datetime) JSON.deserialize('"' + String.valueOf(on0) + '"', Datetime.class)),
                ESM_Survey_Ref__c = m.get('refBefore') == null ? null : String.valueOf(m.get('refBefore'))));
        }
        // ESM-DEVIATION D-11: the site survey result recorded on the location (Undo restores it)
        update as user up;
        return new Map<String, Object>{ 'restored' => up.size() };
    }
    Map<String, Object> verifyAccess(Map<String, Object> input) {
        List<Object> rows = (List<Object>) ((Map<String, Object>) input.get('recorded')).get('rows');
        Map<Id, String> want = new Map<Id, String>();
        for (Object o : rows) { Map<String, Object> m = (Map<String, Object>) o; want.put((Id) String.valueOf(m.get('id')), String.valueOf(m.get('after'))); }
        Integer ok = 0;
        for (vlocity_cmt__QuoteMember__c s : [SELECT Id, vlocity_cmt__BroadbandConnectionType__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :want.keySet() WITH USER_MODE])
            if (s.vlocity_cmt__BroadbandConnectionType__c == want.get(s.Id)) ok++;
        return new Map<String, Object>{ 'ok' => ok == want.size(), 'details' => ok + ' of ' + want.size() + ' sites have the access found' };
    }
}
