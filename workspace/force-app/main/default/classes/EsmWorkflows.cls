/**
 * Workflows around a quote, the way Agentforce Operations runs them: one run of a blueprint (ESM_Workflow_Blueprint__mdt) with a task
 * per participant (the customer, the field team, reviewers, the approver, support).
 *
 *   preview   what would be sent and to whom (nothing is created); used by the Start a workflow change
 *   start     the workflow and its tasks, sent through the connector (Stand-in until the tenant is connected, API, Email or Flow)
 *   update    progress and answers coming back (the tenant's callback, or the simulated participant in the stand-in)
 *   complete  when every task is answered: Completed (or Declined when a sign-off is declined), with the result
 *   next      the harness change the result becomes (completed sites → Add sites; survey results → Record access results),
 *             prepared for the person to review and apply like any other change; the quote never changes here
 *
 * Every step is also written to the quote-to-order event log, so Apromore sees the work around the quote with the quote.
 */
public with sharing class EsmWorkflows {

    public class WorkflowException extends Exception {}

    /* ================================================================== a quote's workflows, read once per transaction */

    static Map<Id, List<ESM_Workflow__c>> byQuote = new Map<Id, List<ESM_Workflow__c>>();
    public static List<ESM_Workflow__c> of(Id quoteId) {
        if (!byQuote.containsKey(quoteId))
            byQuote.put(quoteId, [SELECT Id, Name, Quote__c, Quote__r.Name, Run__c, Blueprint__c, Title__c, Status__c, Channel__c, External_Id__c, Source__c, Facts__c, Result__c, Message__c,
                                         Due__c, Completed__c, Result_Run__c, CreatedDate, CreatedBy.Name,
                                         (SELECT Id, Title__c, Role__c, Assignee__c, Status__c, Item_Key__c, Item__c, Answer__c, Due__c, Completed__c FROM Tasks__r ORDER BY CreatedDate, Name)
                                  FROM ESM_Workflow__c WHERE Quote__c = :quoteId WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 50]);
        return byQuote.get(quoteId);
    }
    public static void forget(Id quoteId) { byQuote.remove(quoteId); }
    /** The quote's monthly total, when the caller has already read it. */
    public static void knownMonthly(Id quoteId, Decimal m) { monthlyOf.put(quoteId, m == null ? 0 : m); }
    static Boolean isOpen(ESM_Workflow__c w) { return w.Status__c != 'Completed' && w.Status__c != 'Declined' && w.Status__c != 'Cancelled' && w.Status__c != 'Failed'; }
    public static Boolean hasOpen(Id quoteId, String blueprint) { for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == blueprint && w.Status__c != 'Cancelled' && w.Status__c != 'Failed') return true; return false; }
    static Map<Id, Decimal> monthlyOf = new Map<Id, Decimal>();
    static Decimal monthly(Id quoteId) {
        if (!monthlyOf.containsKey(quoteId)) { Quote q = [SELECT vlocity_cmt__EffectiveRecurringTotal__c FROM Quote WHERE Id = :quoteId WITH USER_MODE]; monthlyOf.put(quoteId, q.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : q.vlocity_cmt__EffectiveRecurringTotal__c); }
        return monthlyOf.get(quoteId);
    }

    /* ================================================================== blueprints */

    public static List<ESM_Workflow_Blueprint__mdt> blueprints() {
        List<ESM_Workflow_Blueprint__mdt> out = new List<ESM_Workflow_Blueprint__mdt>();
        for (ESM_Workflow_Blueprint__mdt b : ESM_Workflow_Blueprint__mdt.getAll().values()) if (b.Active__c) out.add(b);
        for (Integer i = 0; i < out.size(); i++) for (Integer j = i + 1; j < out.size(); j++)
            if ((out[j].Sort__c == null ? 99 : out[j].Sort__c) < (out[i].Sort__c == null ? 99 : out[i].Sort__c)) { ESM_Workflow_Blueprint__mdt x = out[i]; out[i] = out[j]; out[j] = x; }
        return out;
    }
    /** By name, label or kind ("Site survey", "Site_Survey", "siteSurvey"). */
    public static ESM_Workflow_Blueprint__mdt blueprint(String name) {
        if (String.isBlank(name)) throw new WorkflowException('Which workflow? ' + String.join(labels(), ', ') + '.');
        String n = name.trim().toLowerCase().replace('_', ' ').replace('-', ' ');
        for (ESM_Workflow_Blueprint__mdt b : blueprints())
            if (b.DeveloperName.toLowerCase().replace('_', ' ') == n || b.MasterLabel.toLowerCase().replace('-', ' ') == n || (b.Kind__c != null && b.Kind__c.toLowerCase() == n.replace(' ', ''))) return b;
        for (ESM_Workflow_Blueprint__mdt b : blueprints()) if (b.MasterLabel.toLowerCase().contains(n) || n.contains(b.MasterLabel.toLowerCase())) return b;
        throw new WorkflowException('There is no workflow called "' + name + '". The workflows are: ' + String.join(labels(), ', ') + '.');
    }
    public static List<String> labels() { List<String> out = new List<String>(); for (ESM_Workflow_Blueprint__mdt b : blueprints()) out.add(b.MasterLabel); return out; }

    /* ================================================================== preview (nothing is created) */

    /**
     * What a workflow would do on this quote: the tasks, the facts sent and where the result goes. inputs: blueprint, and per kind
     * source (a harness change: the Add sites change that left sites out, or the change that came back as Mismatch), sites / siteIds
     * (for a survey), discount (for an escalation).
     */
    public static Map<String, Object> preview(Id quoteId, Map<String, Object> inputs) {
        ESM_Workflow_Blueprint__mdt b = blueprint(str(inputs.get('blueprint')));
        Quote q = [SELECT Id, Name, Opportunity.Account.Name, vlocity_cmt__EffectiveRecurringTotal__c FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        List<Object> items = new List<Object>(); List<String> facts = new List<String>();
        Map<String, Object> payload = new Map<String, Object>{ 'quote' => q.Name, 'quoteId' => q.Id, 'customer' => q.Opportunity?.Account?.Name };
        String source = str(inputs.get('source')), title;
        if (b.Kind__c == 'missingSiteDetails') {
            ESM_Harness_Run__c r = source != null ? [SELECT Id, Preview__c, Inputs__c FROM ESM_Harness_Run__c WHERE Id = :source WITH USER_MODE] : latestLeftOut(quoteId);
            if (r == null) throw new WorkflowException('No sites were left out of this quote for an incomplete address.');
            List<Object> rows = leftOutRows(r);
            if (rows.isEmpty()) throw new WorkflowException('No sites were left out of this quote for an incomplete address.');
            source = r.Id;
            Map<String, Object> ri = String.isBlank(r.Inputs__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(r.Inputs__c);
            payload.put('group', ri.get('group')); payload.put('rows', rows);
            for (Object o : rows) { Map<String, Object> m = (Map<String, Object>) o; items.add(new Map<String, Object>{ 'key' => siteName(m), 'title' => siteName(m), 'detail' => 'missing: ' + missing(m), 'row' => m }); }
            title = 'Missing site details for ' + plural(rows.size(), 'site');
            facts.add('Asks the customer contact for exactly what is missing: ' + summary(items));
            facts.add('When they answer, the completed sites come back as an Add sites change for you to review and apply');
        } else if (b.Kind__c == 'siteSurvey') {
            List<vlocity_cmt__QuoteMember__c> ms = surveySites(quoteId, inputs);
            if (ms.isEmpty()) throw new WorkflowException('Every site on this quote has an access check that is not copper; there is nothing to survey.');
            for (vlocity_cmt__QuoteMember__c m : ms) items.add(new Map<String, Object>{ 'key' => m.Id, 'title' => name(m), 'detail' => address(m) + ' · access ' + (m.vlocity_cmt__BroadbandConnectionType__c == null ? 'not checked' : m.vlocity_cmt__BroadbandConnectionType__c),
                'row' => new Map<String, Object>{ 'id' => m.Id, 'site' => name(m), 'address' => address(m), 'access' => m.vlocity_cmt__BroadbandConnectionType__c } });
            payload.put('sites', items);
            title = 'Site survey for ' + plural(ms.size(), 'site');
            facts.add('Asks the field team to survey ' + summary(items));
            facts.add('The access found comes back as a change that records it on the sites, for you to review and apply');
        } else if (b.Kind__c == 'bidGovernance') {
            Decimal monthly = q.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : q.vlocity_cmt__EffectiveRecurringTotal__c;
            Integer sites = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
            List<String> ds = new List<String>();
            for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 20]) ds.add(d.Name);
            payload.put('monthly', monthly); payload.put('sites', sites); payload.put('discounts', ds);
            title = 'Bid governance for ' + q.Name;
            facts.add(EsmHarnessSettings.money(monthly) + ' a month across ' + plural(sites, 'site') + (ds.isEmpty() ? '' : ', with ' + String.join(ds, ', ')));
            facts.add('Collects the solution, commercial, legal and credit sign-offs in parallel; the orders can be created once all have signed off');
        } else if (b.Kind__c == 'approvalEscalation') {
            Map<String, Object> d = waitingDiscount(quoteId, str(inputs.get('discount')));
            if (d == null) throw new WorkflowException('No discount on this quote is waiting for approval.');
            items.add(new Map<String, Object>{ 'key' => d.get('id'), 'title' => d.get('name'), 'detail' => 'waiting ' + d.get('waited') + (d.get('approver') == null ? '' : ' for ' + d.get('approver')), 'row' => d });
            payload.put('discount', d);
            title = 'Approval escalation for ' + d.get('name');
            facts.add(d.get('name') + ' has waited ' + d.get('waited') + (d.get('approver') == null ? '' : ' for ' + d.get('approver')));
            facts.add('Reminds the approver and, if it still waits, asks the deal desk manager to decide; the decision itself is made in ESM\'s approval');
        } else if (b.Kind__c == 'mismatchFollowUp') {
            ESM_Harness_Run__c r = source != null ? [SELECT Id, Name, Capability__c, Read_Back__c, Message__c, Status__c FROM ESM_Harness_Run__c WHERE Id = :source WITH USER_MODE] : latestMismatch(quoteId);
            if (r == null || r.Status__c != 'Mismatch') throw new WorkflowException('No change on this quote came back different from its preview.');
            source = r.Id;
            String label = EsmProcessLog.labelOf(r.Capability__c);
            items.add(new Map<String, Object>{ 'key' => r.Id, 'title' => label, 'detail' => 'how ESM checked it: ' + checkOf(r) });
            payload.put('change', new Map<String, Object>{ 'id' => r.Id, 'capability' => r.Capability__c, 'label' => label, 'readBack' => r.Read_Back__c });
            title = 'Mismatch follow-up: ' + label;
            facts.add(label + ' was applied, but the quote did not read back as expected: ' + checkOf(r));
            facts.add('Asks the support team to look into it, with how ESM checked it attached');
        } else if (b.Kind__c == 'specialistHandover') {
            Decimal monthly = q.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : q.vlocity_cmt__EffectiveRecurringTotal__c;
            Integer sites = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
            List<String> offers = new List<String>();
            for (AggregateResult a : [SELECT Product2.Name n FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY Product2.Name LIMIT 20]) offers.add(String.valueOf(a.get('n')));
            String reason = str(inputs.get('reason'));
            payload.put('monthly', monthly); payload.put('sites', sites); payload.put('offers', offers); payload.put('reason', reason);
            items.add(new Map<String, Object>{ 'key' => q.Id, 'title' => q.Name, 'detail' => (offers.isEmpty() ? 'no offers yet' : String.join(offers, ', ')) + ' · ' + plural(sites, 'site') });
            title = 'Specialist hand-over for ' + q.Name;
            facts.add((reason == null ? 'Handed to the specialist (L2) team' : 'Handed to the specialist (L2) team: ' + reason) + '; they configure it in the standard ESM working cart');
            facts.add(EsmHarnessSettings.money(monthly) + ' a month so far, ' + plural(sites, 'site') + (offers.isEmpty() ? '' : ', ' + String.join(offers, ', ')));
            facts.add('When they hand it back, the quote shows what they did; nothing on it changes until then except by them');
        } else throw new WorkflowException('This workflow cannot be started from here.');
        String channel = EsmHarnessSettings.get().workflowChannel;
        facts.add(channel == 'Stand-in' ? 'Runs in the stand-in until Agentforce Operations is connected: the participants\' answers are entered on the quote'
            : 'Sent to Agentforce Operations (' + channel + ', blueprint ' + b.External_Blueprint__c + ')');
        Integer due = b.Due_Days__c == null ? 3 : Integer.valueOf(b.Due_Days__c);
        facts.add('Due by ' + System.now().addDays(due).format('d MMM'));
        return new Map<String, Object>{ 'title' => title, 'facts' => facts, 'blueprint' => b.DeveloperName, 'blueprintLabel' => b.MasterLabel, 'kind' => b.Kind__c,
            'items' => items, 'payload' => payload, 'source' => source, 'dueDays' => due, 'channel' => channel, 'count' => items.size() };
    }

    /* ================================================================== start, update, complete, cancel */

    public static Map<String, Object> start(Id quoteId, Map<String, Object> pv, Id runId) {
        ESM_Workflow_Blueprint__mdt b = blueprint(str(pv.get('blueprint')));
        Integer due = pv.get('dueDays') == null ? 3 : Integer.valueOf(String.valueOf(pv.get('dueDays')));
        ESM_Workflow__c w = new ESM_Workflow__c(Quote__c = quoteId, Run__c = runId, Blueprint__c = b.DeveloperName, Title__c = str(pv.get('title')).left(255),
            Status__c = 'In progress', Channel__c = EsmHarnessSettings.get().workflowChannel, Source__c = str(pv.get('source')), Due__c = System.now().addDays(due),
            Facts__c = JSON.serialize(pv.get('payload')));
        List<ESM_Workflow_Task__c> tasks = new List<ESM_Workflow_Task__c>();
        List<Object> defs = String.isBlank(b.Tasks__c) ? new List<Object>() : (List<Object>) JSON.deserializeUntyped(b.Tasks__c);
        List<Object> items = pv.get('items') instanceof List<Object> ? (List<Object>) pv.get('items') : new List<Object>();
        for (Object o : defs) {
            Map<String, Object> d = (Map<String, Object>) o;
            String role = str(d.get('role')), t = str(d.get('title'));
            if (d.get('each') == true) {
                for (Object io : items) { Map<String, Object> it = (Map<String, Object>) io; tasks.add(task(role, t.replace('{site}', str(it.get('title'))), it, w.Due__c)); }
            } else {
                Map<String, Object> it = items.isEmpty() ? new Map<String, Object>() : (Map<String, Object>) items[0];
                String title = t.replace('{discount}', str(it.get('title')) == null ? 'the discount' : str(it.get('title'))).replace('{change}', str(it.get('title')) == null ? 'the change' : str(it.get('title')));
                ESM_Workflow_Task__c k = task(role, title, items.size() == 1 ? it : new Map<String, Object>{ 'items' => items }, w.Due__c);
                if (items.size() != 1) k.Item_Key__c = null;
                tasks.add(k);
            }
        }
        // the callout goes first (Salesforce does not allow one after saving), then the records
        Map<String, Object> sent = connector().send(b, w, tasks, (Map<String, Object>) pv.get('payload'));
        w.External_Id__c = str(sent.get('externalId'));
        w.Message__c = str(sent.get('message')) == null ? null : str(sent.get('message')).left(255);
        w.Status__c = statusOf(tasks, w);
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        insert as user w;
        for (ESM_Workflow_Task__c k : tasks) k.Workflow__c = w.Id;
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        insert as user tasks;
        forget(quoteId);
        log(w, 'Workflow started: ' + b.MasterLabel, 'start', w.CreatedDate);
        return new Map<String, Object>{ 'workflowId' => w.Id, 'tasks' => tasks.size(), 'status' => w.Status__c, 'channel' => w.Channel__c, 'message' => w.Message__c };
    }
    static ESM_Workflow_Task__c task(String role, String title, Map<String, Object> item, Datetime due) {
        return new ESM_Workflow_Task__c(Role__c = role, Title__c = title == null ? role : title.left(255), Status__c = 'Open', Due__c = due,
            Item_Key__c = item == null || item.get('key') == null ? null : String.valueOf(item.get('key')).left(80), Item__c = item == null ? null : JSON.serialize(item));
    }

    /**
     * Progress coming back: from the tenant's callback ({externalId or workflowId, tasks: [{taskId or key, status, answer}], status}) or from
     * the simulated participant in the stand-in. When every task is answered the workflow completes.
     */
    public static Map<String, Object> updateFrom(Map<String, Object> b) {
        String wid = str(b.get('workflowId')), ext = str(b.get('externalId'));
        List<ESM_Workflow__c> ws = wid != null ? [SELECT Id FROM ESM_Workflow__c WHERE Id = :wid WITH USER_MODE] : [SELECT Id FROM ESM_Workflow__c WHERE External_Id__c = :ext WITH USER_MODE LIMIT 1];
        if (ws.isEmpty()) throw new WorkflowException('That workflow is not known here.');
        ESM_Workflow__c w = load(ws[0].Id);
        if (w.Status__c == 'Cancelled' || w.Status__c == 'Completed' || w.Status__c == 'Declined') throw new WorkflowException('This workflow is ' + w.Status__c.toLowerCase() + '.');
        Map<String, ESM_Workflow_Task__c> byId = new Map<String, ESM_Workflow_Task__c>(), byKey = new Map<String, ESM_Workflow_Task__c>();
        for (ESM_Workflow_Task__c k : w.Tasks__r) { byId.put(k.Id, k); if (k.Item_Key__c != null) byKey.put(k.Item_Key__c, k); }
        List<ESM_Workflow_Task__c> changed = new List<ESM_Workflow_Task__c>();
        for (Object o : b.get('tasks') instanceof List<Object> ? (List<Object>) b.get('tasks') : new List<Object>()) {
            Map<String, Object> u = (Map<String, Object>) o;
            ESM_Workflow_Task__c k = byId.get(str(u.get('taskId')));
            if (k == null) k = byKey.get(str(u.get('key')));
            if (k == null || k.Status__c != 'Open') continue;
            String st = str(u.get('status')) == null ? 'Done' : str(u.get('status'));
            k.Status__c = st == 'Declined' ? 'Declined' : 'Done';
            k.Answer__c = u.get('answer') == null ? null : JSON.serialize(u.get('answer'));
            k.Assignee__c = str(u.get('by')) == null ? k.Assignee__c : str(u.get('by')).left(120);
            k.Completed__c = System.now();
            changed.add(k);
        }
        if (!changed.isEmpty()) {
            List<ESM_Workflow_Task__c> up = new List<ESM_Workflow_Task__c>();
            for (ESM_Workflow_Task__c k : changed) up.add(new ESM_Workflow_Task__c(Id = k.Id, Status__c = k.Status__c, Answer__c = k.Answer__c, Assignee__c = k.Assignee__c, Completed__c = k.Completed__c));
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            update as user up;
        }
        for (ESM_Workflow_Task__c k : changed) logTask(w, k);
        w = load(w.Id);
        String before = w.Status__c;
        w.Status__c = statusOf(w.Tasks__r, w);
        if (str(b.get('status')) == 'Failed') w.Status__c = 'Failed';
        if (w.Status__c == 'Completed' || w.Status__c == 'Declined') { w.Completed__c = System.now(); w.Result__c = JSON.serialize(resultOf(w)); }
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user new ESM_Workflow__c(Id = w.Id, Status__c = w.Status__c, Completed__c = w.Completed__c, Result__c = w.Result__c);
        forget(w.Quote__c);
        if (before != w.Status__c && (w.Status__c == 'Completed' || w.Status__c == 'Declined' || w.Status__c == 'Failed'))
            log(w, 'Workflow ' + w.Status__c.toLowerCase() + ': ' + blueprintLabel(w.Blueprint__c), 'complete', w.Completed__c);
        return view(load(w.Id));
    }

    public static Map<String, Object> cancel(Id workflowId) {
        ESM_Workflow__c w = load(workflowId);
        if (w.Status__c == 'Completed' || w.Status__c == 'Declined' || w.Status__c == 'Cancelled') return view(w);
        try { connector().cancel(w); } catch (Exception e) { w.Message__c = ('Cancelled here; the tenant could not be told: ' + e.getMessage()).left(255); }
        w.Status__c = 'Cancelled'; w.Completed__c = System.now();
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user new ESM_Workflow__c(Id = w.Id, Status__c = w.Status__c, Completed__c = w.Completed__c, Message__c = w.Message__c);
        forget(w.Quote__c);
        log(w, 'Workflow cancelled: ' + blueprintLabel(w.Blueprint__c), 'complete', w.Completed__c);
        return view(w);
    }

    /** Who has it now: the role of the open tasks, or the end state. */
    public static String statusOf(List<ESM_Workflow_Task__c> tasks, ESM_Workflow__c w) {
        if (w.Status__c == 'Cancelled' || w.Status__c == 'Failed') return w.Status__c;
        Set<String> open = new Set<String>(); Boolean declined = false;
        for (ESM_Workflow_Task__c k : tasks) { if (k.Status__c == 'Open') open.add(k.Role__c); if (k.Status__c == 'Declined') declined = true; }
        if (open.isEmpty()) return tasks.isEmpty() ? 'In progress' : declined ? 'Declined' : 'Completed';
        if (open.contains('Customer')) return 'Waiting on customer';
        if (open.contains('Field team')) return 'Waiting on field team';
        if (open.contains('Approver')) return 'Waiting on approver';
        if (open.contains('Support')) return 'With support';
        return 'Waiting for sign-off';
    }

    /** What the answers add up to. */
    static Map<String, Object> resultOf(ESM_Workflow__c w) {
        List<Object> answers = new List<Object>();
        for (ESM_Workflow_Task__c k : w.Tasks__r) {
            Object a = String.isBlank(k.Answer__c) ? null : JSON.deserializeUntyped(k.Answer__c);
            Object it = String.isBlank(k.Item__c) ? null : JSON.deserializeUntyped(k.Item__c);
            answers.add(new Map<String, Object>{ 'task' => k.Title__c, 'role' => k.Role__c, 'status' => k.Status__c, 'key' => k.Item_Key__c, 'answer' => a, 'item' => it, 'by' => k.Assignee__c });
        }
        return new Map<String, Object>{ 'answers' => answers };
    }

    /* ================================================================== the harness change a result becomes */

    /** For a completed workflow whose result changes the quote: the capability and inputs, or null. */
    public static Map<String, Object> nextOf(ESM_Workflow__c w) {
        if (w.Status__c != 'Completed' || String.isBlank(w.Result__c)) return null;
        ESM_Workflow_Blueprint__mdt b = blueprint(w.Blueprint__c);
        if (String.isBlank(b.Result_Capability__c)) return null;
        List<Object> answers = (List<Object>) ((Map<String, Object>) JSON.deserializeUntyped(w.Result__c)).get('answers');
        if (b.Kind__c == 'missingSiteDetails') {
            Map<String, Object> facts = (Map<String, Object>) JSON.deserializeUntyped(w.Facts__c);
            List<Object> rows = new List<Object>();
            for (Object o : answers) {
                Map<String, Object> a = (Map<String, Object>) o;
                Object ans = a.get('answer');
                if (ans instanceof Map<String, Object> && ((Map<String, Object>) ans).get('rows') instanceof List<Object>) rows.addAll((List<Object>) ((Map<String, Object>) ans).get('rows'));
            }
            if (rows.isEmpty()) return null;
            return new Map<String, Object>{ 'capability' => b.Result_Capability__c, 'label' => 'Add the ' + plural(rows.size(), 'completed site'),
                'inputs' => new Map<String, Object>{ 'rows' => rows, 'group' => facts.get('group') }, 'why' => 'The customer completed the details of ' + plural(rows.size(), 'site') + ' (' + w.Name + ').' };
        }
        if (b.Kind__c == 'siteSurvey') {
            List<Object> results = new List<Object>();
            for (Object o : answers) {
                Map<String, Object> a = (Map<String, Object>) o;
                if (!(a.get('answer') instanceof Map<String, Object>) || a.get('key') == null) continue;
                Map<String, Object> ans = (Map<String, Object>) a.get('answer');
                if (str(ans.get('access')) == null) continue;
                results.add(new Map<String, Object>{ 'id' => a.get('key'), 'access' => ans.get('access'), 'note' => ans.get('note') });
            }
            if (results.isEmpty()) return null;
            return new Map<String, Object>{ 'capability' => b.Result_Capability__c, 'label' => 'Record the access found at ' + plural(results.size(), 'site'),
                'inputs' => new Map<String, Object>{ 'results' => JSON.serialize(results), 'workflow' => w.Name }, 'why' => 'The survey found the access at ' + plural(results.size(), 'site') + ' (' + w.Name + ').' };
        }
        return null;
    }

    /* ================================================================== reading */

    public static List<Object> listFor(Id quoteId) {
        List<Object> out = new List<Object>();
        for (ESM_Workflow__c w : of(quoteId)) { if (out.size() == 20) break; out.add(view(w)); }
        return out;
    }
    public static ESM_Workflow__c load(Id id) {
        return [SELECT Id, Name, Quote__c, Quote__r.Name, Run__c, Blueprint__c, Title__c, Status__c, Channel__c, External_Id__c, Source__c, Facts__c, Result__c, Message__c,
                       Due__c, Completed__c, Result_Run__c, CreatedDate, CreatedBy.Name,
                       (SELECT Id, Title__c, Role__c, Assignee__c, Status__c, Item_Key__c, Item__c, Answer__c, Due__c, Completed__c FROM Tasks__r ORDER BY CreatedDate, Name)
                FROM ESM_Workflow__c WHERE Id = :id WITH USER_MODE];
    }
    public static Map<String, Object> view(ESM_Workflow__c w) {
        List<Object> tasks = new List<Object>();
        Integer done = 0;
        for (ESM_Workflow_Task__c k : w.Tasks__r) {
            if (k.Status__c != 'Open') done++;
            tasks.add(new Map<String, Object>{ 'id' => k.Id, 'title' => k.Title__c, 'role' => k.Role__c, 'status' => k.Status__c, 'who' => k.Assignee__c,
                'item' => String.isBlank(k.Item__c) ? null : JSON.deserializeUntyped(k.Item__c), 'answer' => String.isBlank(k.Answer__c) ? null : JSON.deserializeUntyped(k.Answer__c),
                'due' => k.Due__c, 'completed' => k.Completed__c });
        }
        ESM_Workflow_Blueprint__mdt b = null;
        try { b = blueprint(w.Blueprint__c); } catch (Exception e) { }
        Map<String, Object> next = null;
        try { next = String.isBlank(w.Result_Run__c) ? nextOf(w) : null; } catch (Exception e) { }
        Boolean overdue = w.Due__c != null && w.Due__c < System.now() && w.Completed__c == null && w.Status__c != 'Cancelled';
        return new Map<String, Object>{ 'id' => w.Id, 'name' => w.Name, 'title' => w.Title__c, 'blueprint' => w.Blueprint__c, 'blueprintLabel' => b == null ? w.Blueprint__c : b.MasterLabel,
            'kind' => b == null ? null : b.Kind__c, 'status' => w.Status__c, 'channel' => w.Channel__c, 'standIn' => w.Channel__c == 'Stand-in', 'message' => w.Message__c,
            'due' => w.Due__c, 'overdue' => overdue, 'completed' => w.Completed__c, 'started' => w.CreatedDate, 'by' => w.CreatedBy?.Name, 'quoteId' => w.Quote__c, 'quoteName' => w.Quote__r?.Name,
            'tasks' => tasks, 'done' => done, 'total' => tasks.size(), 'next' => next, 'resultRunId' => w.Result_Run__c,
            'open' => w.Status__c != 'Completed' && w.Status__c != 'Declined' && w.Status__c != 'Cancelled' && w.Status__c != 'Failed' };
    }

    /** Remembers the harness change a result was prepared as (so it is prepared once). */
    public static void linkResult(Id workflowId, Id runId) {
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user new ESM_Workflow__c(Id = workflowId, Result_Run__c = runId);
        byQuote.clear();
    }

    /* ================================================================== bid governance */

    /** Whether this quote needs bid governance before orders, and whether it has been signed off. */
    public static Map<String, Object> governance(Id quoteId) {
        Decimal over = EsmHarnessSettings.get().governanceOver, monthly = monthly(quoteId);
        Boolean required = over != null && monthly > over;
        List<ESM_Workflow__c> ws = new List<ESM_Workflow__c>();
        for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == 'Bid_Governance' && w.Status__c != 'Cancelled') { ws.add(w); break; }
        String state = ws.isEmpty() ? 'Not started' : ws[0].Status__c;
        Boolean ok = !required || state == 'Completed';
        String msg = ok ? (required ? 'Bid governance signed off (' + ws[0].Name + ')' : 'Bid governance is not needed for this quote')
            : 'Bid governance sign-off is needed first: the quote is ' + EsmHarnessSettings.money(monthly) + ' a month, above ' + EsmHarnessSettings.money(over)
              + (ws.isEmpty() ? '. Start the Bid governance workflow.' : '. ' + ws[0].Name + ' is ' + state.toLowerCase() + '.');
        return new Map<String, Object>{ 'required' => required, 'ok' => ok, 'state' => state, 'message' => msg };
    }

    /* ================================================================== finders (prepared work, previews) */

    /** The latest applied Add sites change on the quote that left sites out for an incomplete address and has not been chased yet. */
    public static ESM_Harness_Run__c latestLeftOut(Id quoteId) {
        Set<String> chased = new Set<String>();
        for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == 'Missing_Site_Details' && w.Status__c != 'Cancelled') chased.add(w.Source__c);
        for (ESM_Harness_Run__c r : [SELECT Id, Preview__c, Inputs__c FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Capability__c = 'Add_Sites' AND Status__c IN ('Verified', 'Mismatch') WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20])
            if (!chased.contains(r.Id) && !leftOutRows(r).isEmpty()) return r;
        return null;
    }
    public static List<Object> leftOutRows(ESM_Harness_Run__c r) {
        try {
            Map<String, Object> pv = (Map<String, Object>) JSON.deserializeUntyped(r.Preview__c);
            for (Object part : new List<Object>{ pv.get('summary'), ((Map<String, Object>) pv.get('vars')).get('checked') }) {
                if (part instanceof Map<String, Object> && ((Map<String, Object>) part).get('incomplete') instanceof List<Object> && !((List<Object>) ((Map<String, Object>) part).get('incomplete')).isEmpty())
                    return (List<Object>) ((Map<String, Object>) part).get('incomplete');
            }
        } catch (Exception e) { }
        return new List<Object>();
    }
    public static ESM_Harness_Run__c latestMismatch(Id quoteId) {
        Set<String> followed = new Set<String>();
        for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == 'Mismatch_Follow_Up' && w.Status__c != 'Cancelled') followed.add(w.Source__c);
        for (ESM_Harness_Run__c r : [SELECT Id, Name, Capability__c, Read_Back__c, Message__c, Status__c FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Status__c = 'Mismatch' AND CreatedDate = LAST_N_DAYS:30 WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 10])
            if (!followed.contains(r.Id)) return r;
        return null;
    }
    /** Sites to survey: the ones named, or those with no access check or copper only (at most 20). */
    public static List<vlocity_cmt__QuoteMember__c> surveySites(Id quoteId, Map<String, Object> inputs) {
        Set<Id> ids = new Set<Id>();
        if (inputs.get('siteIds') instanceof List<Object>) for (Object o : (List<Object>) inputs.get('siteIds')) ids.add((Id) String.valueOf(o));
        else if (str(inputs.get('sites')) != null) {
            EsmHarnessScope.Scope sc = EsmHarnessScope.resolve(quoteId, inputs.get('sites'), inputs.get('selection'));
            for (String m : sc.memberIds) ids.add((Id) m);
            if (!sc.groupIds.isEmpty()) for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :sc.groupIds WITH USER_MODE LIMIT 200]) ids.add(m.Id);
        }
        if (!ids.isEmpty()) return [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__BroadbandConnectionType__c
                                    FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids WITH USER_MODE ORDER BY vlocity_cmt__City__c, Name LIMIT 20];
        Set<String> surveyed = new Set<String>();
        for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == 'Site_Survey' && w.Status__c != 'Cancelled') for (ESM_Workflow_Task__c k : w.Tasks__r) surveyed.add(k.Item_Key__c);
        // a site with a survey in force is not surveyed again
        Datetime surveyedSince = Datetime.now().addDays(-EsmHarnessSettings.get().surveyValidDays);
        List<vlocity_cmt__QuoteMember__c> out = new List<vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__BroadbandConnectionType__c
                                              FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND (vlocity_cmt__BroadbandConnectionType__c = null OR vlocity_cmt__BroadbandConnectionType__c IN ('Copper', 'None'))
                                              AND (ESM_Surveyed_On__c = null OR ESM_Surveyed_On__c < :surveyedSince) WITH USER_MODE ORDER BY vlocity_cmt__City__c, Name LIMIT 60])
            if (!surveyed.contains(m.Id) && out.size() < 20) out.add(m);
        return out;
    }
    /** A discount waiting for approval: the one named, or the one waiting longest. */
    public static Map<String, Object> waitingDiscount(Id quoteId, String name) {
        Map<Id, vlocity_cmt__QuoteDiscount__c> ds = new Map<Id, vlocity_cmt__QuoteDiscount__c>([SELECT Id, Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 200]);
        if (ds.isEmpty()) return null;
        Map<String, Object> best = null; Long longest = -1;
        for (ProcessInstance p : [SELECT Id, TargetObjectId, CreatedDate, (SELECT Actor.Name FROM Workitems LIMIT 1) FROM ProcessInstance WHERE TargetObjectId IN :ds.keySet() AND Status = 'Pending' LIMIT 50]) {
            vlocity_cmt__QuoteDiscount__c d = ds.get(p.TargetObjectId);
            if (name != null && !d.Name.equalsIgnoreCase(name)) continue;
            Long waited = System.now().getTime() - p.CreatedDate.getTime();
            if (waited > longest) {
                longest = waited;
                best = new Map<String, Object>{ 'id' => d.Id, 'name' => d.Name, 'since' => p.CreatedDate, 'waited' => EsmProcessInsights.durText(Decimal.valueOf(waited) / 3600000),
                    'approver' => p.Workitems.isEmpty() ? null : p.Workitems[0].Actor.Name, 'waitedDays' => (Decimal.valueOf(waited) / 86400000).setScale(1) };
            }
        }
        return best;
    }
    /** An escalation completes by itself once the approval has been decided in ESM. */
    public static void closeDecidedEscalations(Id quoteId) {
        List<ESM_Workflow__c> open = new List<ESM_Workflow__c>();
        for (ESM_Workflow__c w : of(quoteId)) if (w.Blueprint__c == 'Approval_Escalation' && isOpen(w)) open.add(w);
        if (open.isEmpty()) return;
        for (ESM_Workflow__c w : open) {
            try {
                Map<String, Object> d = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(w.Facts__c)).get('discount');
                Id did = (Id) String.valueOf(d.get('id'));
                if ([SELECT COUNT() FROM ProcessInstance WHERE TargetObjectId = :did AND Status = 'Pending'] > 0) continue;
                List<Object> ts = new List<Object>();
                for (ESM_Workflow_Task__c k : w.Tasks__r) if (k.Status__c == 'Open') ts.add(new Map<String, Object>{ 'taskId' => k.Id, 'status' => 'Done', 'answer' => new Map<String, Object>{ 'note' => 'Decided in ESM\'s approval' }, 'by' => 'ESM approval' });
                if (!ts.isEmpty()) updateFrom(new Map<String, Object>{ 'workflowId' => w.Id, 'tasks' => ts });
            } catch (Exception e) { }
        }
    }

    /* ================================================================== event log */

    static void log(ESM_Workflow__c w, String activity, String lifecycle, Datetime at) {
        String stage = w.Blueprint__c == 'Bid_Governance' || w.Blueprint__c == 'Approval_Escalation' ? 'Approvals' : w.Blueprint__c == 'Mismatch_Follow_Up' ? null : 'Sites';
        EsmProcessLog.save(new List<ESM_Process_Event__c>{ new ESM_Process_Event__c(Key__c = ('wf:' + w.Id + ':' + lifecycle).left(120), Quote__c = w.Quote__c, Activity__c = activity.left(120),
            Stage__c = stage, Lifecycle__c = 'complete', Outcome__c = w.Status__c, Source__c = 'Workflow', Role__c = 'Seller', Resource__c = UserInfo.getUserId(),
            Started__c = at == null ? System.now() : at, Ended__c = at == null ? System.now() : at, Detail__c = w.Title__c) });
    }
    static void logTask(ESM_Workflow__c w, ESM_Workflow_Task__c k) {
        String stage = w.Blueprint__c == 'Bid_Governance' || w.Blueprint__c == 'Approval_Escalation' ? 'Approvals' : w.Blueprint__c == 'Mismatch_Follow_Up' ? null : 'Sites';
        EsmProcessLog.save(new List<ESM_Process_Event__c>{ new ESM_Process_Event__c(Key__c = ('wft:' + k.Id).left(120), Quote__c = w.Quote__c, Activity__c = (k.Title__c + (k.Status__c == 'Declined' ? ': declined' : ': done')).left(120),
            Stage__c = stage, Lifecycle__c = 'complete', Outcome__c = k.Status__c, Source__c = 'Workflow', Role__c = k.Role__c, Started__c = w.CreatedDate == null ? System.now() : w.CreatedDate,
            Ended__c = k.Completed__c, Detail__c = k.Assignee__c) });
    }

    /* ================================================================== the connector to Agentforce Operations */

    public interface Connector {
        Map<String, Object> send(ESM_Workflow_Blueprint__mdt b, ESM_Workflow__c w, List<ESM_Workflow_Task__c> tasks, Map<String, Object> payload);
        void cancel(ESM_Workflow__c w);
    }
    @TestVisible static Connector testConnector;
    public static Connector connector() {
        if (testConnector != null) return testConnector;
        String c = EsmHarnessSettings.get().workflowChannel;
        if (c == 'API') return new ApiConnector();
        if (c == 'Email') return new EmailConnector();
        if (c == 'Flow') return new FlowConnector();
        return new StandIn();
    }
    /** In the org until the tenant is connected: nothing leaves Salesforce; the participants' answers are entered on the quote. */
    public class StandIn implements Connector {
        public Map<String, Object> send(ESM_Workflow_Blueprint__mdt b, ESM_Workflow__c w, List<ESM_Workflow_Task__c> tasks, Map<String, Object> payload) {
            return new Map<String, Object>{ 'externalId' => null, 'message' => 'Running in the stand-in: enter the participants\' answers on the quote.' };
        }
        public void cancel(ESM_Workflow__c w) { }
    }
    /** The Agentforce Operations tenant through a named credential (Workflow_Endpoint__c); its callback is POST /esmharness/v1/workflowupdate. */
    public class ApiConnector implements Connector {
        public Map<String, Object> send(ESM_Workflow_Blueprint__mdt b, ESM_Workflow__c w, List<ESM_Workflow_Task__c> tasks, Map<String, Object> payload) {
            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:' + EsmHarnessSettings.get().workflowEndpoint + '/workflows');
            req.setMethod('POST'); req.setHeader('Content-Type', 'application/json'); req.setTimeout(30000);
            List<Object> ts = new List<Object>();
            for (ESM_Workflow_Task__c k : tasks) ts.add(new Map<String, Object>{ 'key' => k.Item_Key__c, 'role' => k.Role__c, 'title' => k.Title__c, 'due' => k.Due__c });
            req.setBody(JSON.serialize(new Map<String, Object>{ 'blueprint' => b.External_Blueprint__c, 'title' => w.Title__c, 'due' => w.Due__c, 'facts' => payload, 'tasks' => ts,
                'callback' => '/services/apexrest/esmharness/v1/workflowupdate' }));
            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() >= 300) throw new WorkflowException('Agentforce Operations did not accept the workflow (' + res.getStatusCode() + ').');
            Map<String, Object> m = String.isBlank(res.getBody()) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            return new Map<String, Object>{ 'externalId' => m.get('id'), 'message' => 'Sent to Agentforce Operations.' };
        }
        public void cancel(ESM_Workflow__c w) {
            if (String.isBlank(w.External_Id__c)) return;
            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:' + EsmHarnessSettings.get().workflowEndpoint + '/workflows/' + EncodingUtil.urlEncode(w.External_Id__c, 'UTF-8') + '/cancel');
            req.setMethod('POST'); req.setTimeout(30000);
            new Http().send(req);
        }
    }
    /** The blueprint's intake address (Workflow_Intake_Email__c): the facts as JSON in the body. */
    public class EmailConnector implements Connector {
        public Map<String, Object> send(ESM_Workflow_Blueprint__mdt b, ESM_Workflow__c w, List<ESM_Workflow_Task__c> tasks, Map<String, Object> payload) {
            String to = EsmHarnessSettings.get().workflowIntakeEmail;
            if (String.isBlank(to)) throw new WorkflowException('No intake address is set for workflows.');
            Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
            m.setToAddresses(new List<String>{ to }); m.setSubject(b.External_Blueprint__c + ': ' + w.Title__c);
            m.setPlainTextBody(JSON.serializePretty(new Map<String, Object>{ 'blueprint' => b.External_Blueprint__c, 'facts' => payload, 'due' => w.Due__c }));
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ m });
            return new Map<String, Object>{ 'externalId' => null, 'message' => 'Sent to the workflow intake address.' };
        }
        public void cancel(ESM_Workflow__c w) { }
    }
    /** A flow (named in Workflow_Endpoint__c) that hands the workflow on; it receives the facts as JSON. */
    public class FlowConnector implements Connector {
        public Map<String, Object> send(ESM_Workflow_Blueprint__mdt b, ESM_Workflow__c w, List<ESM_Workflow_Task__c> tasks, Map<String, Object> payload) {
            Flow.Interview f = Flow.Interview.createInterview(EsmHarnessSettings.get().workflowEndpoint, new Map<String, Object>{ 'blueprint' => b.External_Blueprint__c, 'factsJson' => JSON.serialize(payload) });
            f.start();
            return new Map<String, Object>{ 'externalId' => null, 'message' => 'Handed to the flow ' + EsmHarnessSettings.get().workflowEndpoint + '.' };
        }
        public void cancel(ESM_Workflow__c w) { }
    }

    /* ================================================================== helpers */
    static String blueprintLabel(String dev) { try { return blueprint(dev).MasterLabel; } catch (Exception e) { return dev; } }
    static String checkOf(ESM_Harness_Run__c r) {
        try { Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(r.Read_Back__c); return String.valueOf(m.get('details')); } catch (Exception e) { return r.Message__c; }
    }
    static String name(vlocity_cmt__QuoteMember__c m) { return String.isBlank(m.vlocity_cmt__Title__c) ? m.Name : m.vlocity_cmt__Title__c; }
    static String address(vlocity_cmt__QuoteMember__c m) { return String.join(new List<String>{ m.vlocity_cmt__StreetAddress__c == null ? m.Name : m.vlocity_cmt__StreetAddress__c, m.vlocity_cmt__City__c, m.vlocity_cmt__PostalCode__c }, ', ').replace(', null', ''); }
    static String siteName(Map<String, Object> r) { return str(r.get('site')) != null ? str(r.get('site')) : (str(r.get('houseNumber')) == null ? '' : str(r.get('houseNumber')) + ' ') + str(r.get('street')); }
    static String missing(Map<String, Object> r) {
        List<String> out = new List<String>();
        for (String k : new List<String>{ 'street', 'city', 'postcode' }) if (str(r.get(k)) == null) out.add(k);
        return out.isEmpty() ? 'details' : String.join(out, ', ');
    }
    static String summary(List<Object> items) {
        List<String> s = new List<String>();
        for (Object o : items) { if (s.size() == 3) break; Map<String, Object> m = (Map<String, Object>) o; s.add(m.get('title') + ' (' + m.get('detail') + ')'); }
        return String.join(s, '; ') + (items.size() > 3 ? ' and ' + (items.size() - 3) + ' more' : '');
    }
    static String plural(Integer n, String w) { return n + ' ' + w + (n == 1 ? '' : 's'); }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o).trim(); }
}
