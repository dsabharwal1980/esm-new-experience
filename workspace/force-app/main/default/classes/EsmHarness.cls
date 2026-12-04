/**
 * ESM harness engine. Every caller (the workspace screens, the workspace agent, an external model over MCP) reads or changes a quote
 * only through here, and every capability runs the same pipeline:
 *
 *   1 understand (typed inputs)      intent judge
 *   2 find or check (ground)         grounding judge: existing things resolved to real records, new things checked; unsure -> questions
 *   3 checks before                  guardrails (block) and scorers (advise)
 *   4 try (working cart, by ESM)     execution judge: checks after the try
 *   5 risk and decision              Low / Medium / High / Critical -> Allow / Confirm / Block
 *   6 apply (through ESM)            each step has a paired undo, run in reverse if a later step fails
 *   7 read back (round trip)         verification judge
 *   8 learn                          confirmed answers become learned rules
 *   9 record                         every stage with its time, on the run record
 *
 * Capabilities, checks and widgets are definitions (custom metadata); this class knows no capability. Prices, rules, eligibility,
 * record creation and apply always come from ESM (the CME managed package and ESM's integration procedures and actions).
 */
public with sharing class EsmHarness {
    public class HarnessException extends Exception {}
    /** An apply step working through a list stopped after its share for this job; the next background job carries on. */
    public class ContinueLaterException extends Exception {}
    /** Working carts built during the current try; if the try fails they are removed through ESM, so a failed preview leaves nothing behind. */
    public static List<String> builtCarts = new List<String>();
    public static void track(String cartId) { if (cartId != null) builtCarts.add(cartId); }

    /** An adapter: Apex written once for a kind of step a single procedure call cannot express. */
    public interface Adapter { Map<String, Object> run(String op, Map<String, Object> input, Context ctx); }

    /** ESM calls (procedures and managed invocable actions); replaced in unit tests, where ESM cannot run. */
    public interface Esm {
        Map<String, Object> ip(String key, Map<String, Object> input);
        Map<String, Object> action(String name, Map<String, Object> params);
    }
    @TestVisible public static Esm esm = new LiveEsm();
    @TestVisible static Map<String, Adapter> adapterOverrides = new Map<String, Adapter>();

    public static final Set<String> CALLERS = new Set<String>{ 'IDE', 'Agent', 'MCP', 'Test', 'Prepare' };
    /** The caller for the agent actions: an agent or MCP client can name itself, but can never claim to be the person's workspace screen. */
    public static String agentCaller(String requested) { return requested == 'MCP' ? 'MCP' : 'Agent'; }
    /** A run's status in business words, for people (screens, cards, replies). */
    public static String statusWords(String status) {
        Map<String, String> w = new Map<String, String>{ 'Question' => 'needs your answer', 'Preparing' => 'being prepared by ESM', 'Previewed' => 'ready to review',
            'Blocked' => 'stopped by a safety check', 'Failed' => 'could not be prepared', 'No change' => 'nothing to change', 'Applying' => 'being applied',
            'Verified' => 'applied and checked', 'Mismatch' => 'applied, but the check found a difference', 'Failed, undone' => 'failed and was undone',
            'Failed, undo incomplete' => 'failed; some steps could not be undone', 'Discarded' => 'discarded', 'Undoing' => 'being undone', 'Undone' => 'undone',
            'Undo incomplete' => 'partly undone', 'Answered' => 'answered' };
        return w.containsKey(status) ? w.get(status) : (status == null ? '' : status.toLowerCase());
    }

    public class Context {
        public String quoteId;
        public String caller = 'IDE';
        public String surface;
        public String request;
        public Map<String, Object> vars = new Map<String, Object>();
        public List<Object> trace = new List<Object>();
        public Context() {}
        public Context(String quoteId, String caller, String surface) {
            this.quoteId = quoteId; this.surface = surface;
            this.caller = CALLERS.contains(caller) ? caller : 'Agent';   // anything unknown has an agent's rights, never the person's
        }
        public void log(String stage, String step, Boolean ok, Long started, String detail) {
            trace.add(new Map<String, Object>{ 'stage' => stage, 'step' => step, 'ok' => ok, 'ms' => System.currentTimeMillis() - started,
                'detail' => detail == null ? null : detail.left(300), 'at' => System.now() });
        }
    }

    /* ================================================================== definitions */

    public class Capability {
        public String name, label, description, kind, policy, widget, limitMetric;
        public Decimal limitValue, sortOrder;
        public List<Object> inputs = new List<Object>(), steps = new List<Object>();
        public List<String> checks = new List<String>();
    }

    @TestVisible static Map<String, Capability> capabilityCache;
    @TestVisible static Map<String, ESM_Harness_Check__mdt> checkOverrides;
    static Map<String, ESM_Harness_Check__mdt> checkCache;

    public static Map<String, Capability> capabilities() {
        if (capabilityCache != null) return capabilityCache;
        capabilityCache = new Map<String, Capability>();
        // queried, not getAll(): getAll() cuts long text fields (the steps) short
        for (ESM_Harness_Capability__mdt r : [SELECT DeveloperName, MasterLabel, Description__c, Kind__c, Inputs__c, Steps__c, Checks__c, Policy__c, Limit__c, Limit_Metric__c, Widget__c, Active__c, Sort__c
                                              FROM ESM_Harness_Capability__mdt WHERE Active__c = true ORDER BY Sort__c]) capabilityCache.put(r.DeveloperName, fromRecord(r));
        return capabilityCache;
    }

    public static Capability fromRecord(ESM_Harness_Capability__mdt r) {
        Capability c = new Capability();
        c.name = r.DeveloperName; c.label = r.MasterLabel; c.description = r.Description__c;
        c.kind = String.isBlank(r.Kind__c) ? 'Read' : r.Kind__c;
        c.policy = String.isBlank(r.Policy__c) ? (c.kind == 'Read' ? 'Read' : 'Person') : r.Policy__c;
        c.widget = r.Widget__c; c.limitMetric = r.Limit_Metric__c; c.limitValue = r.Limit__c; c.sortOrder = r.Sort__c;
        c.inputs = jsonList(r.Inputs__c); c.steps = jsonList(r.Steps__c);
        if (String.isNotBlank(r.Checks__c)) for (String s : r.Checks__c.split(',')) if (String.isNotBlank(s)) c.checks.add(s.trim());
        return c;
    }

    public static Capability capability(String name) {
        Capability c = capabilities().get(name);
        if (c == null) throw new HarnessException('No active capability named "' + name + '". Use the capability list.');
        return c;
    }

    /** The closed list every surface reads: what can be done, with which inputs, under which policy. */
    public static List<Map<String, Object>> catalog(String kind) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Capability c : capabilities().values()) {
            if (String.isNotBlank(kind) && c.kind != kind) continue;
            List<Object> steps = new List<Object>();
            for (Object o : c.steps) {
                Map<String, Object> s = (Map<String, Object>) o;
                steps.add(new Map<String, Object>{ 'stage' => s.get('stage'), 'kind' => s.get('kind'), 'target' => s.get('target'), 'op' => s.get('op'), 'undo' => s.get('undo') != null });
            }
            out.add(new Map<String, Object>{ 'name' => c.name, 'label' => c.label, 'description' => c.description, 'kind' => c.kind, 'inputs' => c.inputs,
                'policy' => c.policy, 'limit' => c.limitValue, 'limitMetric' => c.limitMetric, 'widget' => c.widget, 'checks' => c.checks, 'steps' => steps, 'sort' => c.sortOrder });
        }
        return out;
    }

    /* ================================================================== read */

    public static Map<String, Object> read(String name, Map<String, Object> inputs, Context ctx) {
        Long t0 = System.currentTimeMillis();
        Capability c = capability(name);
        if (c.kind == 'Change' || c.kind == 'Create' || c.kind == 'Start') throw new HarnessException(c.label + ' changes the quote; prepare it instead.');
        Map<String, Object> vars = baseVars(c, inputs, ctx);
        ctx.log('understand', c.name, true, t0, null);
        Map<String, Object> grounded = runGround(c, vars, ctx);
        if (grounded != null) return new Map<String, Object>{ 'capability' => c.name, 'label' => c.label, 'status' => 'Question', 'questions' => grounded.get('questions'), 'trace' => ctx.trace, 'quoteId' => ctx.quoteId };
        // an answer ESM works out in a scratch working cart (pricing, what-if): in the background job, with ESM's larger limits; it ends Answered
        Boolean background = false;
        for (Object o : c.steps) if (String.valueOf(((Map<String, Object>) o).get('stage')) == 'try') background = true;
        if (background) {
            ESM_Harness_Run__c run = record(c, ctx, vars, 'Preparing', new List<Object>(), null, null, null, 'ESM is working it out', t0);
            run.Risk__c = null; run.Decision__c = null; run.Policy__c = null;
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            insert as user run;
            if (Test.isRunningTest()) tryNow(run.Id, ctx.caller, ctx.surface);
            else System.enqueueJob(new TryJob(run.Id, ctx.caller, ctx.surface));
            return answerOf(load(run.Id), c);
        }
        Long t1 = System.currentTimeMillis();
        Object last = runStages(c, new Set<String>{ 'read' }, vars, ctx);
        ctx.log('read', c.name, true, t1, null);
        return new Map<String, Object>{ 'capability' => c.name, 'label' => c.label, 'widget' => c.widget, 'data' => last, 'inputs' => vars.get('inputs'), 'trace' => ctx.trace, 'quoteId' => ctx.quoteId };
    }

    /** A worked-out answer as a read's result: the data it found (the run's summary), or that ESM is still working on it, or why not. */
    public static Map<String, Object> answerOf(ESM_Harness_Run__c run, Capability c) {
        Map<String, Object> pv = String.isBlank(run.Preview__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
        return new Map<String, Object>{ 'capability' => c.name, 'label' => c.label, 'widget' => c.widget, 'status' => run.Status__c, 'runId' => run.Id, 'background' => true,
            'data' => pv.get('summary'), 'message' => run.Message__c, 'inputs' => String.isBlank(run.Inputs__c) ? null : JSON.deserializeUntyped(run.Inputs__c), 'quoteId' => run.Quote__c };
    }

    /* ================================================================== prepare (understand, ground, checks, try, risk, record) */

    /**
     * Prepares a change: nothing is on the quote afterwards except, where the capability tries it, a working cart built by ESM.
     * answers: replies to earlier questions (input name -> value); remember: answers the person asked the harness to learn.
     */
    public static Map<String, Object> prepare(String name, Map<String, Object> inputs, Context ctx) {
        Long started = System.currentTimeMillis();
        Capability c = capability(name);
        if (c.kind != 'Change' && c.kind != 'Create' && c.kind != 'Start') throw new HarnessException(c.label + ' only reads; use read.');
        // only a "Start" capability (a new deal) runs before there is a quote
        if (String.isBlank(ctx.quoteId) && c.kind != 'Start') throw new HarnessException('No quote given.');
        Long t0 = System.currentTimeMillis();
        Map<String, Object> vars = baseVars(c, inputs, ctx);
        ctx.log('understand', 'intent judge: inputs typed and allowed', true, t0, null);

        List<Object> checkResults = new List<Object>();
        String status = 'Previewed', message = null;
        Object tried = null;
        List<Object> questions = null;

        // the same rules the screen follows: once the orders exist, the quote is not changed (only the order steps go on)
        if (c.kind != 'Start' && !ORDER_STEPS.contains(c.name) && isOrdered(ctx.quoteId)) { status = 'Blocked'; message = 'The orders have been created, so the quote can no longer be changed.'; }
        Map<String, Object> grounded = status == 'Previewed' ? runGround(c, vars, ctx) : null;
        if (grounded != null) { status = 'Question'; questions = (List<Object>) grounded.get('questions'); message = 'Needs ' + questions.size() + ' answer' + (questions.size() == 1 ? '' : 's') + ' before preparing';
            // a "question" with nothing to choose (for example: that offer is not on those sites) cannot be answered: it is not prepared, and says why
            Boolean answerable = false;
            for (Object o : questions) { Map<String, Object> q = (Map<String, Object>) o; if (!(String.valueOf(q.get('kind')) == 'Fix' && (!(q.get('options') instanceof List<Object>) || ((List<Object>) q.get('options')).isEmpty()))) answerable = true; }
            if (!answerable) { status = 'Blocked'; message = left(String.valueOf(((Map<String, Object>) questions[0]).get('prompt')), 255); questions = null; }
        }
        if (status == 'Previewed') {
            checkResults.addAll(runChecks(c, 'before', vars, ctx));
            if (blocked(checkResults)) { status = 'Blocked'; message = firstBlock(checkResults); }
        }
        Boolean tries = false;
        for (Object o : c.steps) if (String.valueOf(((Map<String, Object>) o).get('stage')) == 'try') tries = true;
        if (status == 'Previewed' && tries) {
            // ESM builds and prices the working cart in its own background transaction, with the larger limits ESM's cart engine needs.
            ESM_Harness_Run__c run = record(c, ctx, vars, 'Preparing', checkResults, null, null, null, 'ESM is building and pricing it', started);
            run.Risk__c = null; run.Decision__c = null; run.Policy__c = null;
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            insert as user run;
            if (Test.isRunningTest()) tryNow(run.Id, ctx.caller, ctx.surface);
            else System.enqueueJob(new TryJob(run.Id, ctx.caller, ctx.surface));
            return view(load(run.Id), c);
        }
        if (status == 'Previewed' && String.isNotBlank(ctx.quoteId)) vars.put('_quoteStamp', quoteStamp(ctx.quoteId));
        ESM_Harness_Run__c run = record(c, ctx, vars, status, checkResults, questions, null, null, message, started);
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        insert as user run;
        return view(run, c);
    }

    /**
     * What the quote's lines look like now: how many, the newest, their quantities and totals. A prepared change keeps it; if another
     * working cart, a person in ESM or another change has added, removed, re-quantified, repriced or re-set lines since, it is not applied over them.
     */
    @TestVisible static String quoteStamp(Id quoteId) {
        if (quoteId == null) return null;
        // what matters, not when a line was last touched (opening lines in a working cart touches them without changing them):
        // how many lines, the newest, quantities, totals and every line's settings, read in one pass
        Integer n = 0; Datetime newest = null; Decimal q = 0, r = 0, o = 0; Long settings = 0;
        for (List<QuoteLineItem> chunk : [SELECT Id, CreatedDate, Quantity, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__AttributeSelectedValues__c
                                          FROM QuoteLineItem WHERE QuoteId = :quoteId WITH USER_MODE LIMIT 20000]) {
            for (QuoteLineItem l : chunk) {
                n++;
                if (newest == null || l.CreatedDate > newest) newest = l.CreatedDate;
                q += l.Quantity == null ? 0 : l.Quantity;
                r += l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c;
                o += l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c;
                settings += (String.valueOf(l.Id) + '=' + (l.vlocity_cmt__AttributeSelectedValues__c == null ? '' : l.vlocity_cmt__AttributeSelectedValues__c)).hashCode();
            }
        }
        return String.join(new List<String>{ String.valueOf(n), String.valueOf(newest), String.valueOf(q), String.valueOf(r.setScale(2)), String.valueOf(o.setScale(2)), String.valueOf(settings) }, '|');
    }
    /**
     * Why a prepared change can no longer be applied as it is, in words; null when it can. The change's record still holds what was
     * asked for, so it can always be prepared again: expired, the quote changed since, or its working cart is gone.
     */
    /** Once a quote has its orders, only the order steps go on: a change to the quote can no longer be applied or prepared again. */
    public static final String ORDERED = 'The orders have been created, so the quote can no longer be changed. Discard this change.';
    public static final Set<String> ORDER_STEPS = new Set<String>{ 'Create_Orders', 'Submit_Orders' };
    /** Capabilities that start a new quote (kind Start): the quote that was open when asked is not changed, so its orders do not matter. */
    public static Boolean startsNewQuote(String capability) {
        Capability c = capability == null ? null : capabilities().get(capability);
        return c != null && c.kind == 'Start';
    }
    /** Whether a run's quote being ordered stops it: not for the order steps, nor for a change that starts a new quote. */
    static Boolean lockedByOrders(ESM_Harness_Run__c run) {
        return run.Quote__c != null && !ORDER_STEPS.contains(run.Capability__c) && !startsNewQuote(run.Capability__c) && isOrdered(run.Quote__c);
    }
    public static Boolean isOrdered(Id quoteId) {
        return [SELECT COUNT() FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' WITH USER_MODE] > 0;
    }
    public static String staleReason(ESM_Harness_Run__c run) {
        // a question left on a quote that has since been ordered cannot be answered into a change any more
        if (run.Status__c == 'Question' && lockedByOrders(run)) return ORDERED;
        if (run.Status__c != 'Previewed') return null;
        Integer hours = EsmHarnessSettings.get().previewHours;
        if (lockedByOrders(run)) return ORDERED;
        if (run.CreatedDate != null && run.CreatedDate < System.now().addHours(-hours)) return 'This was prepared more than ' + hours + ' hours ago, so its prices may no longer be right.';
        Map<String, Object> vars = String.isBlank(run.Preview__c) ? new Map<String, Object>() : (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(run.Preview__c)).get('vars');
        if (vars == null) vars = new Map<String, Object>();
        Set<String> carts = cartsOf(run, vars);
        if (!carts.isEmpty() && [SELECT COUNT() FROM Quote WHERE Id IN :carts WITH USER_MODE] < carts.size()) return 'The working cart ESM built for this change is no longer there.';
        Object stamp = vars.get('_quoteStamp');
        if (stamp != null && run.Quote__c != null && String.valueOf(stamp) != quoteStamp(run.Quote__c)) return 'The quote has changed since this was prepared (lines added, removed or changed elsewhere).';
        return null;
    }
    /** The working carts a prepared change holds: its own, and the carts of a whole working cart (Add products). */
    static Set<String> cartsOf(ESM_Harness_Run__c run, Map<String, Object> vars) {
        Set<String> ids = new Set<String>();
        if (String.isNotBlank(run.Working_Cart__c)) ids.add(run.Working_Cart__c);
        for (Object v : vars.values()) {
            if (!(v instanceof Map<String, Object>)) continue;
            Map<String, Object> m = (Map<String, Object>) v;
            if (m.get('cartId') != null) ids.add(String.valueOf(m.get('cartId')));
            if (m.get('configs') instanceof List<Object>) for (Object o : (List<Object>) m.get('configs'))
                if (o instanceof Map<String, Object> && ((Map<String, Object>) o).get('cartId') != null) ids.add(String.valueOf(((Map<String, Object>) o).get('cartId')));
        }
        Set<String> valid = new Set<String>();
        for (String i : ids) if ((i.length() == 15 || i.length() == 18) && i.startsWith('0Q0')) valid.add(i);
        return valid;
    }

    /** Changes built by the person in the working cart screen: they are prepared again there (Add products, Edit in working cart). */
    public static final Set<String> BUILT_IN_CART = new Set<String>{ 'Apply_Working_Cart', 'Save_Edited_Lines' };

    /**
     * Prepares a change again from its record: the same request (offer, sites, settings, answers), on the quote as it is now, with
     * ESM building and pricing a new working cart. Changed values (for example another setting) replace the recorded ones. The old
     * change is discarded first, so only one version ever waits. A change built in the working cart screen is prepared again there.
     */
    public static Map<String, Object> prepareAgain(Id runId, Map<String, Object> changes, Context ctx) {
        ESM_Harness_Run__c run = load(runId);
        if (run.CreatedById != UserInfo.getUserId()) throw new HarnessException('Only the person who prepared this change can prepare it again.');
        if (BUILT_IN_CART.contains(run.Capability__c)) throw new HarnessException('This change was built in the working cart; open it again from Add products or Edit in working cart.');
        if (lockedByOrders(run)) throw new HarnessException(ORDERED);
        if (!new Set<String>{ 'Previewed', 'Blocked', 'Failed', 'No change', 'Discarded', 'Expired' }.contains(run.Status__c)) throw new HarnessException('This change is ' + run.Status__c.toLowerCase() + '; only a change that is not on the quote can be prepared again.');
        Map<String, Object> inputs = String.isBlank(run.Inputs__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(run.Inputs__c);
        Object recordedSites = inputs.get('sites');
        if (changes != null) for (String k : changes.keySet()) if (changes.get(k) != null && String.isNotBlank(String.valueOf(changes.get(k)))) inputs.put(k, changes.get(k));
        inputs.remove('workingCart');   // a new cart is built; the old one is not reused
        // the same sites as before, exactly: the record keeps the sites and groups the words were resolved to (words such as
        // "selected" or "Leeds stores" may mean something else now); only sites the person changed are understood again
        Map<String, Object> pv = String.isBlank(run.Preview__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
        Map<String, Object> vars = pv.get('vars') instanceof Map<String, Object> ? (Map<String, Object>) pv.get('vars') : new Map<String, Object>();
        if (vars.get('sites') instanceof Map<String, Object> && String.valueOf(inputs.get('sites')) == String.valueOf(recordedSites)) {
            Map<String, Object> was = (Map<String, Object>) vars.get('sites');
            List<Object> ids = new List<Object>();
            for (String k : new List<String>{ 'memberIds', 'groupIds' }) if (was.get(k) instanceof List<Object>) ids.addAll((List<Object>) was.get(k));
            if (!ids.isEmpty()) { ctx.vars.put('selection', ids); inputs.put('sites', 'selected'); }
        }
        if (new Set<String>{ 'Previewed', 'Blocked', 'Failed', 'No change' }.contains(run.Status__c)) discard(runId, ctx);
        if (ctx.request == null) ctx.request = run.Request_Text__c;
        return prepare(run.Capability__c, inputs, ctx);
    }

    /**
     * Hands a prepared change over to the working cart screen, to change it there: the change is set aside (its cart is kept, now the
     * person's working cart) and what they build there replaces it. Cancelling there removes the cart and prepares the change again
     * from its record, so a set-aside change never shows prices that its cart no longer has.
     */
    public static Map<String, Object> handOver(Id runId) {
        ESM_Harness_Run__c run = load(runId);
        if (run.CreatedById != UserInfo.getUserId()) throw new HarnessException('Only the person who prepared this change can change it.');
        if (run.Status__c != 'Previewed') throw new HarnessException('This change is ' + run.Status__c.toLowerCase() + '; only a prepared change can be changed in the working cart.');
        String stale = staleReason(run);
        if (stale != null) throw new HarnessException(stale + ' Prepare it again first.');
        run.Status__c = 'Discarded';
        run.Message__c = 'Moved to the working cart to change it';
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
        return view(load(runId), capability(run.Capability__c));
    }

    public static final String QUOTE_CHANGED = 'The quote has changed since this was prepared (lines were added, removed or changed elsewhere). Discard it and prepare it again, so ESM builds it on the quote as it is now.';

    /** The run record for a prepared change, with the risk and decision for its status. */
    static ESM_Harness_Run__c record(Capability c, Context ctx, Map<String, Object> vars, String status, List<Object> checkResults, List<Object> questions, Object tried, Object unused, String message, Long started) {
        Map<String, Object> risk = riskFor(c, vars, checkResults, ctx, status);
        if (status != 'Preparing') ctx.log('decide', 'risk ' + risk.get('risk') + ' -> ' + risk.get('decision'), status != 'Failed', System.currentTimeMillis(), String.valueOf(risk.get('reason')));
        return new ESM_Harness_Run__c(Quote__c = startsNewQuote(c.name) ? null : ctx.quoteId, Capability__c = c.name, Caller__c = ctx.caller, Surface__c = left(ctx.surface, 80),
            Status__c = status, Request_Text__c = left(ctx.request, 255), Inputs__c = JSON.serialize(vars.get('inputs')),
            Preview__c = JSON.serialize(new Map<String, Object>{ 'vars' => strip(vars), 'summary' => tried }), Checks__c = JSON.serialize(checkResults),
            Questions__c = questions == null ? null : JSON.serialize(questions), Risk__c = (String) risk.get('risk'), Decision__c = (String) risk.get('decision'),
            Policy__c = left(String.valueOf(risk.get('reason')), 255), Working_Cart__c = cartOf(vars), Message__c = left(message, 255),
            Trace__c = JSON.serialize(ctx.trace), Ms__c = System.currentTimeMillis() - started);
    }

    public class TryJob implements Queueable, Database.AllowsCallouts {
        Id runId; String caller, surface;
        public TryJob(Id runId, String caller, String surface) { this.runId = runId; this.caller = caller; this.surface = surface; }
        public void execute(QueueableContext qc) { tryNow(runId, caller, surface); }
    }

    /** The try stage of a prepared change: ESM builds and prices it in a working cart, then the after-try checks, risk and decision. */
    public static void tryNow(Id runId, String caller, String surface) {
        Long started = System.currentTimeMillis();
        ESM_Harness_Run__c run = load(runId);
        if (run.Status__c != 'Preparing') return;
        Capability c = capability(run.Capability__c);
        Context ctx = new Context(run.Quote__c, caller, surface);
        ctx.request = run.Request_Text__c;
        if (String.isNotBlank(run.Trace__c)) ctx.trace = (List<Object>) JSON.deserializeUntyped(run.Trace__c);
        Map<String, Object> vars = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(run.Preview__c)).get('vars');
        vars.put('quoteId', run.Quote__c); vars.put('userId', UserInfo.getUserId()); vars.put('caller', caller);
        List<Object> checkResults = String.isBlank(run.Checks__c) ? new List<Object>() : (List<Object>) JSON.deserializeUntyped(run.Checks__c);
        String status = 'Previewed', message = null;
        Object tried = null;
        Long t1 = System.currentTimeMillis();
        try {
            tried = runStages(c, new Set<String>{ 'try' }, vars, ctx);
            if (c.kind == 'Read') {
                // an answer: worked out and recorded; its scratch working carts go
                status = 'Answered'; message = tried instanceof Map<String, Object> ? left(String.valueOf(((Map<String, Object>) tried).get('title')), 255) : 'Answered';
                ctx.log('try', 'worked out by ESM', true, t1, null);
                for (String cartId : builtCarts) {
                    Long tc = System.currentTimeMillis();
                    String parentId = run.Quote__c;
                    for (Quote wc : [SELECT vlocity_cmt__ParentQuoteId__c FROM Quote WHERE Id = :cartId WITH USER_MODE]) if (wc.vlocity_cmt__ParentQuoteId__c != null) parentId = wc.vlocity_cmt__ParentQuoteId__c;
                    try { EsmHarnessEsm.svc.discardCart(parentId, cartId); ctx.log('clean up', 'removed the scratch working cart', true, tc, cartId); }
                    catch (Exception ce) { ctx.log('clean up', 'could not remove a working cart', false, tc, cartId + ': ' + ce.getMessage()); }
                }
            } else if (tried instanceof Map<String, Object> && ((Map<String, Object>) tried).get('nothingToDo') == true) {
                status = 'No change'; message = left(String.valueOf(((Map<String, Object>) tried).get('title')), 255);
                ctx.log('try', 'nothing to change', true, t1, message);
            } else {
                ctx.log('try', 'built and priced by ESM', true, t1, null);
                checkResults.addAll(runChecks(c, 'after_try', vars, ctx));
                if (blocked(checkResults)) { status = 'Blocked'; message = firstBlock(checkResults); }
            }
        } catch (Exception e) {
            ctx.log('try', 'ESM could not build it', false, t1, e.getMessage());
            status = 'Failed'; message = e.getMessage().left(255);
            for (String cartId : builtCarts) {
                Long tc = System.currentTimeMillis();
                try { EsmHarnessEsm.svc.discardCart(run.Quote__c, cartId); ctx.log('clean up', 'removed the working cart ESM had started', true, tc, cartId); }
                catch (Exception ce) { ctx.log('clean up', 'could not remove a working cart', false, tc, cartId + ': ' + ce.getMessage()); }
            }
        }
        builtCarts.clear();
        if (status == 'Previewed') vars.put('_quoteStamp', quoteStamp(run.Quote__c));
        ESM_Harness_Run__c r = record(c, ctx, vars, status, checkResults, null, tried, null, message, started);
        r.Id = run.Id;
        r.Ms__c = (run.Ms__c == null ? 0 : run.Ms__c) + r.Ms__c;
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user r;
    }

    /* ================================================================== apply (decision, apply with undo, read back, record) */

    /** Applies a prepared run. The person applies from the screens; an agent only when the decision allows it. Runs in the background. */
    public static Map<String, Object> apply(Id runId, Context ctx) {
        ESM_Harness_Run__c run = load(runId);
        Capability c = capability(run.Capability__c);
        if (run.Status__c != 'Previewed') throw new HarnessException('This change is ' + run.Status__c.toLowerCase() + '; only a prepared change can be applied.');
        if (run.CreatedById != UserInfo.getUserId()) throw new HarnessException('Only the person who prepared this change can apply it.');
        if (run.Decision__c == 'Block') throw new HarnessException('Blocked: ' + run.Policy__c);
        String stale = staleReason(run);
        if (stale != null) throw new HarnessException(stale + ' Prepare it again.');
        if (ctx.caller != 'IDE') {
            Boolean perm = FeatureManagement.checkPermission('ESM_Harness_Agent_Apply');
            if (run.Decision__c != 'Allow' || !perm)
                throw new HarnessException('Needs the person to apply it in the workspace: ' + (perm ? run.Policy__c : 'agents may not apply changes for this user') + '.');
        }
        run.Status__c = 'Applying';
        run.Message__c = 'Applying through ESM' + (ctx.caller == 'IDE' ? '' : ' (' + ctx.caller + ')');
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
        if (Test.isRunningTest() && runInline) applyNow(run.Id, ctx.caller, ctx.surface);
        else System.enqueueJob(new ApplyJob(run.Id, ctx.caller, ctx.surface));
        return view(load(run.Id), c);
    }
    @TestVisible static Boolean runInline = false;

    public class ApplyJob implements Queueable, Database.AllowsCallouts {
        Id runId; String caller, surface;
        public ApplyJob(Id runId, String caller, String surface) { this.runId = runId; this.caller = caller; this.surface = surface; }
        public void execute(QueueableContext qc) { applyNow(runId, caller, surface); }
    }

    public static void applyNow(Id runId, String caller, String surface) {
        Long started = System.currentTimeMillis();
        ESM_Harness_Run__c run = load(runId);
        Capability c = capability(run.Capability__c);
        Context ctx = new Context(run.Quote__c, caller, surface);
        if (String.isNotBlank(run.Trace__c)) ctx.trace = (List<Object>) JSON.deserializeUntyped(run.Trace__c);
        Map<String, Object> vars = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(run.Preview__c)).get('vars');
        vars.put('quoteId', run.Quote__c); vars.put('runId', run.Id);
        List<Object> checkResults = (List<Object>) JSON.deserializeUntyped(run.Checks__c);
        List<Map<String, Object>> done = new List<Map<String, Object>>();
        if (vars.get('_done') instanceof List<Object>) for (Object o : (List<Object>) vars.get('_done')) done.add((Map<String, Object>) o);
        List<Object> undoLog = new List<Object>();
        try {
            Object applied;
            try { applied = runApply(c, vars, ctx, done); }
            catch (ContinueLaterException cl) {
                // this job did its share; keep what is done (for undo) and where to carry on, and queue the next job
                vars.put('_done', done);
                Map<String, Object> pv = (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
                pv.put('vars', strip(vars));
                run.Preview__c = JSON.serialize(pv);
                run.Message__c = left(cl.getMessage(), 255);
                run.Trace__c = JSON.serialize(ctx.trace);
                run.Ms__c = (run.Ms__c == null ? 0 : run.Ms__c) + (System.currentTimeMillis() - started);
                // ESM-DEVIATION N-06: the workspace's own records, not ESM data
                update as user run;
                if (Test.isRunningTest()) applyNow(run.Id, caller, surface); else System.enqueueJob(new ApplyJob(run.Id, caller, surface));
                return;
            }
            Long tv = System.currentTimeMillis();
            Object verified = runStages(c, new Set<String>{ 'verify' }, vars, ctx);
            Boolean ok = !(verified instanceof Map<String, Object>) || ((Map<String, Object>) verified).get('ok') != false;
            ctx.log('verify', 'verification judge: read back against the preview', ok, tv, verified instanceof Map<String, Object> ? String.valueOf(((Map<String, Object>) verified).get('details')) : null);
            List<Object> after = runChecks(c, 'after_apply', vars, ctx);
            checkResults.addAll(after);
            run.Status__c = ok && !blocked(after) ? 'Verified' : 'Mismatch';
            vars.put('_done', done);   // kept so the person can undo the change later
            Map<String, Object> pvDone = (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
            pvDone.put('vars', strip(vars));
            run.Preview__c = JSON.serialize(pvDone);
            run.Result__c = JSON.serialize(applied);
            run.Read_Back__c = JSON.serialize(verified);
            // a new deal: the run belongs to the quote ESM just created
            if (run.Quote__c == null && applied instanceof Map<String, Object> && ((Map<String, Object>) applied).get('quoteId') != null)
                run.Quote__c = (Id) String.valueOf(((Map<String, Object>) applied).get('quoteId'));
            run.Message__c = left(ok ? 'Applied and read back' : 'Applied, but the read-back differs from the preview', 255);
            EsmHarnessLearning.recordOutcome(run, c, ok);
        } catch (Exception e) {
            ctx.log('apply', 'stopped', false, started, e.getMessage());
            Boolean clean = undo(c, done, vars, ctx, undoLog);
            run.Status__c = done.isEmpty() ? 'Failed' : (clean ? 'Failed, undone' : 'Failed, undo incomplete');
            run.Message__c = left(e.getMessage(), 255);
            run.Undo__c = JSON.serialize(undoLog);
        }
        run.Checks__c = JSON.serialize(checkResults);
        run.Trace__c = JSON.serialize(ctx.trace);
        run.Ms__c = (run.Ms__c == null ? 0 : run.Ms__c) + (System.currentTimeMillis() - started);
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
    }

    /** Runs the apply steps in order, remembering each completed step so it can be undone. */
    @TestVisible static Object runApply(Capability c, Map<String, Object> vars, Context ctx, List<Map<String, Object>> done) {
        Object last = null;
        Map<String, Object> prog = vars.get('_apply') instanceof Map<String, Object> ? (Map<String, Object>) vars.get('_apply') : new Map<String, Object>();
        vars.put('_apply', prog);
        Integer stepsDone = prog.get('steps') == null ? 0 : Integer.valueOf(String.valueOf(prog.get('steps')));
        Integer idx = -1;
        for (Object o : c.steps) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (String.valueOf(s.get('stage')) != 'apply') continue;
            idx++;
            if (idx < stepsDone) continue;
            if (s.get('when') != null && !truthy(resolve(s.get('when'), vars))) { prog.put('steps', idx + 1); continue; }
            if (s.get('each') != null) { last = runEach(s, vars, ctx, done, prog); prog.put('steps', idx + 1); continue; }
            Long t = System.currentTimeMillis();
            Object input = resolve(s.get('input'), vars);
            last = runStep(String.valueOf(s.get('kind')), String.valueOf(s.get('target')), s.get('op') == null ? null : String.valueOf(s.get('op')),
                           input instanceof Map<String, Object> ? (Map<String, Object>) input : new Map<String, Object>(), ctx, vars);
            if (s.get('output') != null) vars.put(String.valueOf(s.get('output')), last);
            ctx.log('apply', stepLabel(s), true, t, null);
            done.add(s);
            prog.put('steps', idx + 1);
        }
        return last;
    }

    /**
     * An apply step declared with "each": runs once per item of a list (the item is ${item}), "perJob" items in each background job.
     * Where the org limits how many background jobs may follow each other, the remaining items are shared out over the jobs left.
     * Each item done is remembered with its result, so undo can reverse item by item. Outputs are collected into a list.
     */
    static Object runEach(Map<String, Object> s, Map<String, Object> vars, Context ctx, List<Map<String, Object>> done, Map<String, Object> prog) {
        Object items = resolve(s.get('each'), vars);
        List<Object> items2 = items instanceof List<Object> ? (List<Object>) items : new List<Object>();
        Integer next = prog.get('next') == null ? 0 : Integer.valueOf(String.valueOf(prog.get('next')));
        Integer per = s.get('perJob') == null ? 1 : Math.max(1, Integer.valueOf(String.valueOf(s.get('perJob'))));
        if (System.isQueueable() && AsyncInfo.hasMaxStackDepth()) {
            Integer jobsLeft = Math.max(1, AsyncInfo.getMaximumQueueableStackDepth() - AsyncInfo.getCurrentQueueableStackDepth() + 1);
            per = Math.max(per, (Integer) Math.ceil(Decimal.valueOf(items2.size() - next) / jobsLeft));
        }
        String outName = s.get('output') == null ? null : String.valueOf(s.get('output'));
        List<Object> outs = outName != null && next > 0 && vars.get(outName) instanceof List<Object> ? (List<Object>) vars.get(outName) : new List<Object>();
        Object last = null;
        Integer n = 0;
        while (next < items2.size()) {
            if (n == per) { prog.put('next', next); throw new ContinueLaterException('Applying through ESM: ' + next + ' of ' + items2.size() + ' done'); }
            vars.put('item', items2[next]);
            Long t = System.currentTimeMillis();
            Object input = resolve(s.get('input'), vars);
            last = runStep(String.valueOf(s.get('kind')), String.valueOf(s.get('target')), s.get('op') == null ? null : String.valueOf(s.get('op')),
                           input instanceof Map<String, Object> ? (Map<String, Object>) input : new Map<String, Object>(), ctx, vars);
            outs.add(last);
            if (outName != null) vars.put(outName, outs);
            ctx.log('apply', stepLabel(s) + ' (' + (next + 1) + ' of ' + items2.size() + ')', true, t, null);
            Map<String, Object> d = new Map<String, Object>(s);
            d.put('_item', items2[next]); d.put('_result', last);
            done.add(d);
            next++; n++;
        }
        prog.remove('next');
        vars.remove('item');
        return outs;
    }

    /** Undoes completed apply steps in reverse order, each with its paired undo step through ESM. True when every undo succeeded. */
    @TestVisible static Boolean undo(Capability c, List<Map<String, Object>> done, Map<String, Object> vars, Context ctx, List<Object> undoLog) {
        Boolean clean = true;
        for (Integer i = done.size() - 1; i >= 0; i--) if (!undoOne(done[i], vars, ctx, undoLog)) clean = false;
        return clean;
    }

    /** Undoes one completed step (or one item of a "for each" step) with its paired undo step through ESM. */
    static Boolean undoOne(Map<String, Object> s, Map<String, Object> vars, Context ctx, List<Object> undoLog) {
        String label = stepLabel(s) + (s.containsKey('_item') ? ' (one item)' : '');
        if (!(s.get('undo') instanceof Map<String, Object>)) { undoLog.add(new Map<String, Object>{ 'step' => label, 'ok' => false, 'detail' => 'No undo defined' }); return false; }
        Map<String, Object> u = (Map<String, Object>) s.get('undo');
        Long t = System.currentTimeMillis();
        try {
            if (s.containsKey('_item')) { vars.put('item', s.get('_item')); vars.put('itemResult', s.get('_result')); }
            Object input = resolve(u.get('input'), vars);
            runStep(String.valueOf(u.get('kind')), String.valueOf(u.get('target')), u.get('op') == null ? null : String.valueOf(u.get('op')),
                    input instanceof Map<String, Object> ? (Map<String, Object>) input : new Map<String, Object>(), ctx, vars);
            undoLog.add(new Map<String, Object>{ 'step' => label, 'ok' => true });
            ctx.log('undo', label, true, t, null);
            return true;
        } catch (Exception e) {
            undoLog.add(new Map<String, Object>{ 'step' => label, 'ok' => false, 'detail' => e.getMessage().left(200) });
            ctx.log('undo', label, false, t, e.getMessage());
            return false;
        }
    }

    /* ================================================================== undo an applied change */

    /**
     * The person undoes a change that was applied: every completed step (each item of a "for each" step) is reversed in reverse order
     * with its undo step through ESM, a few per background job. An agent may ask only with the agent permission.
     */
    /**
     * Undo goes back one step at a time: a change applied after this one would be overwritten by putting the older state back,
     * so only the latest applied change on the quote can be undone. Says which change to undo first, or null.
     */
    public static String laterApplied(ESM_Harness_Run__c run) { return laterApplied(run, true); }
    /** fresh = false (showing a change): the quote's applied changes are read once per request */
    public static String laterApplied(ESM_Harness_Run__c run, Boolean fresh) {
        if (run.Quote__c == null || (run.Status__c != 'Verified' && run.Status__c != 'Mismatch')) return null;
        // once the orders exist, nothing on the quote is put back
        if (!ORDER_STEPS.contains(run.Capability__c) && !startsNewQuote(run.Capability__c)) {
            if (fresh || !orderedQuote.containsKey(run.Quote__c)) orderedQuote.put(run.Quote__c, isOrdered(run.Quote__c));
            if (orderedQuote.get(run.Quote__c)) return 'The orders have been created, so this can no longer be undone.';
        }
        if (fresh || !appliedByQuote.containsKey(run.Quote__c)) {
            Set<String> starts = new Set<String>();
            for (Capability c : capabilities().values()) if (c.kind == 'Start') starts.add(c.name);
            appliedByQuote.put(run.Quote__c, [SELECT Id, Name, Capability__c, LastModifiedDate FROM ESM_Harness_Run__c WHERE Quote__c = :run.Quote__c AND Status__c IN ('Verified', 'Mismatch')
                                              AND Capability__c NOT IN :starts WITH USER_MODE ORDER BY LastModifiedDate DESC, Name DESC LIMIT 50]);
        }
        for (ESM_Harness_Run__c r : appliedByQuote.get(run.Quote__c)) {
            if (r.Id == run.Id) return null;   // newest first: reached this one, nothing later
            if (!canUndo(capabilities().get(r.Capability__c))) continue;   // a later change that cannot be undone (a reprice, say) is the new baseline; it does not block
            // the run number settles changes applied in the same second
            if (r.LastModifiedDate > run.LastModifiedDate || (r.LastModifiedDate == run.LastModifiedDate && r.Name > run.Name)) {
                Capability c = capabilities().get(r.Capability__c);
                return 'Undo goes back one step at a time: undo the later change first (' + (c == null ? r.Capability__c : c.label) + ').';
            }
        }
        return null;
    }
    static Map<Id, List<ESM_Harness_Run__c>> appliedByQuote = new Map<Id, List<ESM_Harness_Run__c>>();
    static Map<Id, Boolean> orderedQuote = new Map<Id, Boolean>();

    public static Map<String, Object> undoApplied(Id runId, Context ctx) {
        ESM_Harness_Run__c run = load(runId);
        Capability c = capability(run.Capability__c);
        if (run.Status__c != 'Verified' && run.Status__c != 'Mismatch') throw new HarnessException('Only an applied change can be undone; this one is ' + run.Status__c.toLowerCase() + '.');
        if (!canUndo(c)) throw new HarnessException(c.label + ' cannot be undone.');
        if (run.CreatedById != UserInfo.getUserId()) throw new HarnessException('Only the person who made this change can undo it.');
        String later = laterApplied(run);
        if (later != null) throw new HarnessException(later);
        if (ctx.caller != 'IDE' && !FeatureManagement.checkPermission('ESM_Harness_Agent_Apply')) throw new HarnessException('Needs the person to undo it in the workspace.');
        run.Status__c = 'Undoing';
        run.Message__c = 'Undoing through ESM';
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
        if (Test.isRunningTest() && runInline) undoNow(run.Id, ctx.caller, ctx.surface);
        else System.enqueueJob(new UndoJob(run.Id, ctx.caller, ctx.surface));
        return view(load(run.Id), c);
    }

    public class UndoJob implements Queueable, Database.AllowsCallouts {
        Id runId; String caller, surface;
        public UndoJob(Id runId, String caller, String surface) { this.runId = runId; this.caller = caller; this.surface = surface; }
        public void execute(QueueableContext qc) { undoNow(runId, caller, surface); }
    }

    public static void undoNow(Id runId, String caller, String surface) {
        Long started = System.currentTimeMillis();
        ESM_Harness_Run__c run = load(runId);
        if (run.Status__c != 'Undoing') return;
        Capability c = capability(run.Capability__c);
        Context ctx = new Context(run.Quote__c, caller, surface);
        if (String.isNotBlank(run.Trace__c)) ctx.trace = (List<Object>) JSON.deserializeUntyped(run.Trace__c);
        Map<String, Object> pv = (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
        Map<String, Object> vars = (Map<String, Object>) pv.get('vars');
        vars.put('quoteId', run.Quote__c); vars.put('runId', run.Id);
        List<Map<String, Object>> done = doneOf(c, vars, run);
        Integer left = vars.get('_undoLeft') == null ? done.size() : Integer.valueOf(String.valueOf(vars.get('_undoLeft')));
        List<Object> undoLog = String.isBlank(run.Undo__c) ? new List<Object>() : (List<Object>) JSON.deserializeUntyped(run.Undo__c);
        Integer per = 1;
        if (System.isQueueable() && AsyncInfo.hasMaxStackDepth()) per = Math.max(1, (Integer) Math.ceil(Decimal.valueOf(left) / Math.max(1, AsyncInfo.getMaximumQueueableStackDepth() - AsyncInfo.getCurrentQueueableStackDepth() + 1)));
        Integer n = 0;
        while (left > 0 && (n < per || Test.isRunningTest())) { undoOne(done[left - 1], vars, ctx, undoLog); left--; n++; }
        run.Undo__c = JSON.serialize(undoLog);
        run.Trace__c = JSON.serialize(ctx.trace);
        run.Ms__c = (run.Ms__c == null ? 0 : run.Ms__c) + (System.currentTimeMillis() - started);
        if (left > 0) {
            vars.put('_undoLeft', left); pv.put('vars', vars); run.Preview__c = JSON.serialize(pv);
            run.Message__c = 'Undoing through ESM: ' + (done.size() - left) + ' of ' + done.size() + ' done';
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            update as user run;
            System.enqueueJob(new UndoJob(run.Id, caller, surface));
            return;
        }
        Boolean clean = true;
        for (Object o : undoLog) if (((Map<String, Object>) o).get('ok') == false) clean = false;
        run.Status__c = clean ? 'Undone' : 'Undo incomplete';
        run.Message__c = clean ? 'Undone through ESM' : 'Some steps could not be undone; see the undo log';
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
    }

    /** The completed steps of an applied run: as recorded, or rebuilt from the definition and the result (for runs applied before it was recorded). */
    static List<Map<String, Object>> doneOf(Capability c, Map<String, Object> vars, ESM_Harness_Run__c run) {
        List<Map<String, Object>> done = new List<Map<String, Object>>();
        if (vars.get('_done') instanceof List<Object>) { for (Object o : (List<Object>) vars.get('_done')) done.add((Map<String, Object>) o); return done; }
        for (Object o : c.steps) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (String.valueOf(s.get('stage')) != 'apply') continue;
            if (s.get('each') == null) { if (s.get('output') != null && String.isNotBlank(run.Result__c)) vars.put(String.valueOf(s.get('output')), JSON.deserializeUntyped(run.Result__c)); done.add(s); continue; }
            Object items = resolve(s.get('each'), vars);
            List<Object> results = String.isBlank(run.Result__c) ? new List<Object>() : (JSON.deserializeUntyped(run.Result__c) instanceof List<Object> ? (List<Object>) JSON.deserializeUntyped(run.Result__c) : new List<Object>());
            if (items instanceof List<Object>) for (Integer i = 0; i < ((List<Object>) items).size(); i++) {
                Map<String, Object> d = new Map<String, Object>(s);
                d.put('_item', ((List<Object>) items)[i]); d.put('_result', i < results.size() ? results[i] : null);
                done.add(d);
            }
        }
        return done;
    }

    /** A question that was answered: the answer made a new prepared change, so this one no longer waits for the person. */
    public static void supersede(Id runId, Id byRunId) {
        ESM_Harness_Run__c run = load(runId);
        if (run.Status__c != 'Question' || run.CreatedById != UserInfo.getUserId()) return;
        run.Status__c = 'Answered';
        run.Message__c = 'Answered; continued in a new prepared change';
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
    }

    /** Throws the preview away: whatever the try stage built (a working cart) is removed through ESM. */
    public static Map<String, Object> discard(Id runId, Context ctx) {
        ESM_Harness_Run__c run = load(runId);
        Capability c = capability(run.Capability__c);
        if (!new Set<String>{ 'Previewed', 'Blocked', 'Failed', 'Question', 'No change' }.contains(run.Status__c)) throw new HarnessException('This change is ' + run.Status__c.toLowerCase() + ' and can no longer be discarded.');
        Map<String, Object> vars = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(run.Preview__c)).get('vars');
        vars.put('quoteId', run.Quote__c);
        try { runStages(c, new Set<String>{ 'discard' }, vars, ctx); } catch (Exception e) { run.Message__c = left('Discarded; clean-up: ' + e.getMessage(), 255); }
        run.Status__c = 'Discarded';
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user run;
        EsmHarnessLearning.recordOutcome(run, c, false);
        return view(run, c);
    }

    public static ESM_Harness_Run__c load(Id runId) {
        List<ESM_Harness_Run__c> rs = [SELECT Id, Name, Quote__c, Capability__c, Caller__c, Surface__c, Status__c, Request_Text__c, Inputs__c, Preview__c, Checks__c, Policy__c,
                                       Result__c, Read_Back__c, Working_Cart__c, Message__c, Ms__c, Trace__c, Questions__c, Risk__c, Decision__c, Undo__c,
                                       CreatedById, CreatedBy.Name, CreatedDate, LastModifiedDate
                                       FROM ESM_Harness_Run__c WHERE Id = :runId WITH USER_MODE];
        if (rs.isEmpty()) throw new HarnessException('Run not found.');
        return rs[0];
    }

    /** A run as every surface shows it. */
    public static Map<String, Object> view(ESM_Harness_Run__c run, Capability c) {
        String stale = staleReason(run);
        Map<String, Object> pv = String.isBlank(run.Preview__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
        return new Map<String, Object>{ 'runId' => run.Id, 'name' => run.Name, 'quoteId' => run.Quote__c, 'capability' => run.Capability__c, 'label' => c == null ? run.Capability__c : c.label,
            'status' => run.Status__c, 'message' => run.Message__c, 'risk' => run.Risk__c, 'decision' => run.Decision__c, 'reason' => run.Policy__c,
            'caller' => run.Caller__c, 'surface' => run.Surface__c, 'request' => run.Request_Text__c, 'summary' => pv.get('summary'),
            'inputs' => parse(run.Inputs__c), 'questions' => parse(run.Questions__c), 'checks' => parse(run.Checks__c), 'result' => parse(run.Result__c),
            'readBack' => parse(run.Read_Back__c), 'trace' => parse(run.Trace__c), 'undo' => parse(run.Undo__c),
            'widget' => c == null ? null : c.widget, 'createdDate' => run.CreatedDate, 'ms' => run.Ms__c, 'canUndo' => canUndo(c),
            'undoAfter' => (run.Status__c == 'Verified' || run.Status__c == 'Mismatch') && run.getPopulatedFieldsAsMap().containsKey('LastModifiedDate') ? laterApplied(run, false) : null,
            'stale' => stale, 'canPrepareAgain' => !BUILT_IN_CART.contains(run.Capability__c) && stale != ORDERED };
    }
    /** A change can be undone when every apply step has its paired undo step. Removing sites or lines, for example, cannot. */
    public static Boolean canUndo(Capability c) {
        if (c == null) return false;
        Boolean hasApply = false;
        for (Object o : c.steps) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (s.get('stage') != 'apply') continue;
            hasApply = true;
            if (!(s.get('undo') instanceof Map<String, Object>)) return false;
        }
        return hasApply;
    }
    static Object parse(String s) { return String.isBlank(s) ? null : JSON.deserializeUntyped(s); }

    /* ================================================================== 1 understand: typed inputs */

    static Map<String, Object> baseVars(Capability c, Map<String, Object> inputs, Context ctx) {
        Map<String, Object> raw = inputs == null ? new Map<String, Object>() : new Map<String, Object>(inputs);
        Map<String, Object> answers = raw.get('answers') instanceof Map<String, Object> ? (Map<String, Object>) raw.remove('answers') : new Map<String, Object>();
        List<Object> remember = raw.get('remember') instanceof List<Object> ? (List<Object>) raw.remove('remember') : new List<Object>();
        raw.putAll(answers);
        Map<String, Object> clean = validate(c, raw);
        Map<String, Object> vars = new Map<String, Object>(ctx.vars);
        vars.put('inputs', clean); vars.put('quoteId', ctx.quoteId); vars.put('userId', UserInfo.getUserId()); vars.put('caller', ctx.caller);
        vars.put('answers', answers); vars.put('remember', remember);
        return vars;
    }

    /** Intent judge: the inputs against the capability's declared inputs (required, type, allowed values); defaults filled in. */
    @TestVisible static Map<String, Object> validate(Capability c, Map<String, Object> inputs) {
        Map<String, Object> out = new Map<String, Object>();
        List<String> problems = new List<String>();
        Map<String, Object> lower = new Map<String, Object>();
        for (String k : inputs.keySet()) lower.put(k.toLowerCase(), inputs.get(k));
        for (Object o : c.inputs) {
            Map<String, Object> d = (Map<String, Object>) o;
            String n = String.valueOf(d.get('name'));
            Object v = lower.get(n.toLowerCase());
            if (isBlank(v) && d.containsKey('default')) v = d.get('default');
            if (isBlank(v)) { if (d.get('required') == true) problems.add(n + ' is required'); continue; }
            String t = d.get('type') == null ? 'text' : String.valueOf(d.get('type'));
            try {
                if (t == 'number') {
                    Decimal x = Decimal.valueOf(String.valueOf(v));
                    if (d.get('min') != null && x < toDecimal(d.get('min'))) { problems.add(n + ' must be at least ' + d.get('min')); continue; }
                    if (d.get('max') != null && x > toDecimal(d.get('max'))) { problems.add(n + ' must be at most ' + d.get('max')); continue; }
                    v = x;
                }
                else if (t == 'boolean') v = v instanceof Boolean ? v : String.valueOf(v).toLowerCase() == 'true';
                else if (t == 'list') v = v instanceof List<Object> ? v : (Object) splitList(String.valueOf(v));
                else if (t == 'date') v = String.valueOf(Date.valueOf(String.valueOf(v)));
                else if (t == 'rows') v = v instanceof List<Object> ? v : JSON.deserializeUntyped(String.valueOf(v));
                else if (t == 'object') v = v instanceof Map<String, Object> ? v : JSON.deserializeUntyped(String.valueOf(v));
                else v = String.valueOf(v).trim();
            } catch (Exception e) { problems.add(n + ' must be a ' + t); continue; }
            if (d.get('options') instanceof List<Object> && !((List<Object>) d.get('options')).isEmpty()) {
                Boolean found = false;
                for (Object opt : (List<Object>) d.get('options')) if (String.valueOf(opt).equalsIgnoreCase(String.valueOf(v))) { v = opt; found = true; }
                if (!found) problems.add(n + ' must be one of ' + String.join((List<Object>) d.get('options'), ', '));
            }
            out.put(n, v);
        }
        if (!problems.isEmpty()) throw new HarnessException('Not run: ' + String.join(problems, '; ') + '.');
        return out;
    }

    /* ================================================================== 2 find or check: grounding and questions */

    /**
     * Runs the capability's ground steps. Each returns resolved values (kept under its output name) or questions. Returns null when
     * everything is resolved, or a map with the questions to ask (the interview): nothing is guessed.
     */
    @TestVisible static Map<String, Object> runGround(Capability c, Map<String, Object> vars, Context ctx) {
        List<Object> questions = new List<Object>();
        for (Object o : c.steps) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (String.valueOf(s.get('stage')) != 'ground') continue;
            if (s.get('when') != null && !truthy(resolve(s.get('when'), vars))) continue;
            Long t = System.currentTimeMillis();
            Object input = resolve(s.get('input'), vars);
            Map<String, Object> inp = input instanceof Map<String, Object> ? (Map<String, Object>) input : new Map<String, Object>();
            Object out = runStep(String.valueOf(s.get('kind')), String.valueOf(s.get('target')), s.get('op') == null ? null : String.valueOf(s.get('op')), inp, ctx, vars);
            Map<String, Object> m = out instanceof Map<String, Object> ? (Map<String, Object>) out : new Map<String, Object>{ 'value' => out };
            if (m.get('questions') instanceof List<Object> && !((List<Object>) m.get('questions')).isEmpty()) {
                questions.addAll((List<Object>) m.get('questions'));
                ctx.log('find', stepLabel(s), false, t, 'grounding judge: ' + ((List<Object>) m.get('questions')).size() + ' question(s)');
            } else {
                if (s.get('output') != null) vars.put(String.valueOf(s.get('output')), m);
                ctx.log('find', stepLabel(s), true, t, m.get('label') == null ? null : String.valueOf(m.get('label')));
            }
        }
        if (!questions.isEmpty()) return new Map<String, Object>{ 'questions' => questions };
        EsmHarnessLearning.rememberAnswers(vars);
        return null;
    }

    /* ================================================================== steps */

    /** Runs the steps of the given stages in order; each step's output is kept under its "output" name. Returns the last output. */
    @TestVisible static Object runStages(Capability c, Set<String> stages, Map<String, Object> vars, Context ctx) {
        Object last = null;
        for (Object o : c.steps) {
            Map<String, Object> s = (Map<String, Object>) o;
            if (!stages.contains(String.valueOf(s.get('stage')))) continue;
            if (s.get('when') != null && !truthy(resolve(s.get('when'), vars))) continue;
            Object input = resolve(s.get('input'), vars);
            last = runStep(String.valueOf(s.get('kind')), String.valueOf(s.get('target')), s.get('op') == null ? null : String.valueOf(s.get('op')),
                           input instanceof Map<String, Object> ? (Map<String, Object>) input : new Map<String, Object>(), ctx, vars);
            if (s.get('output') != null) vars.put(String.valueOf(s.get('output')), last);
        }
        return last;
    }

    /** The kinds of step, written once. */
    public static Object runStep(String kind, String target, String op, Map<String, Object> input, Context ctx, Map<String, Object> vars) {
        if (kind == 'IP') return esm.ip(target, input);
        if (kind == 'ACTION') return esm.action(target, input);
        if (kind == 'QUERY') return query(target, input);
        if (kind == 'ADAPTER') { ctx.vars = vars; return adapter(target).run(op, input, ctx); }
        if (kind == 'VALUE') return input;
        throw new HarnessException('Unknown step kind ' + kind);
    }

    public static Adapter adapter(String cls) {
        if (adapterOverrides.containsKey(cls)) return adapterOverrides.get(cls);
        Type t = Type.forName(cls);
        if (t == null) throw new HarnessException('No adapter class ' + cls);
        Object a = t.newInstance();
        if (!(a instanceof Adapter)) throw new HarnessException(cls + ' is not a harness adapter');
        return (Adapter) a;
    }

    /**
     * A read-only query with named binds, run with the user's own access (USER_MODE). Only SELECT is allowed.
     * Returns rows (relationship fields flattened as a.b), plus count, ids and idObjects ([{Id}], the shape ESM procedures take).
     */
    public static Map<String, Object> query(String soql, Map<String, Object> binds) {
        String s = soql == null ? '' : soql.trim();
        if (!s.toUpperCase().startsWith('SELECT ') || s.contains(';')) throw new HarnessException('Only SELECT queries can be harness steps.');
        Map<String, Object> b = new Map<String, Object>();
        for (String k : binds.keySet()) b.put(k, bindValue(binds.get(k)));
        if (s.toUpperCase().startsWith('SELECT COUNT()')) return new Map<String, Object>{ 'count' => Database.countQueryWithBinds(s, b, AccessLevel.USER_MODE) };
        List<SObject> rows = Database.queryWithBinds(s, b, AccessLevel.USER_MODE);
        List<Object> out = new List<Object>(), ids = new List<Object>(), idObjs = new List<Object>();
        for (SObject r : rows) {
            Map<String, Object> m = flatten(r.getPopulatedFieldsAsMap(), '');
            out.add(m);
            if (m.get('Id') != null) { ids.add(m.get('Id')); idObjs.add(new Map<String, Object>{ 'Id' => m.get('Id') }); }
        }
        return new Map<String, Object>{ 'rows' => out, 'count' => rows.size(), 'ids' => ids, 'idObjects' => idObjs };
    }

    static Object bindValue(Object v) {
        if (v instanceof List<Object>) { List<String> l = new List<String>(); for (Object o : (List<Object>) v) l.add(String.valueOf(o)); return l; }
        if (v == null) return null;
        if (v instanceof String && String.isBlank((String) v)) return null;
        return v;
    }

    static Map<String, Object> flatten(Map<String, Object> f, String prefix) {
        Map<String, Object> out = new Map<String, Object>();
        for (String k : f.keySet()) {
            Object v = f.get(k);
            if (v instanceof SObject) out.putAll(flatten(((SObject) v).getPopulatedFieldsAsMap(), prefix + k + '.'));
            else if (v instanceof List<SObject>) out.put(prefix + k + '.count', ((List<SObject>) v).size());
            else out.put(prefix + k, v);
        }
        return out;
    }

    static String stepLabel(Map<String, Object> s) {
        return s.get('label') != null ? String.valueOf(s.get('label')) : String.valueOf(s.get('kind')) + ' ' + String.valueOf(s.get('target')) + (s.get('op') == null ? '' : '.' + s.get('op'));
    }

    /* ================================================================== 3 and 4: checks (guardrails block, scorers advise) */

    @TestVisible static List<Object> runChecks(Capability c, String stage, Map<String, Object> vars, Context ctx) {
        List<Object> out = new List<Object>();
        for (String name : c.checks) {
            ESM_Harness_Check__mdt k = checkDef(name);
            if (k == null || k.Stage__c != stage) continue;
            Long t = System.currentTimeMillis();
            String sev = k.Severity__c == null ? 'Warn' : k.Severity__c;
            Map<String, Object> r = new Map<String, Object>{ 'check' => name, 'label' => k.MasterLabel, 'stage' => stage, 'severity' => sev, 'kind' => sev == 'Block' ? 'guardrail' : 'scorer' };
            try {
                Object inp = resolve(String.isBlank(k.Input__c) ? new Map<String, Object>() : JSON.deserializeUntyped(k.Input__c), vars);
                Map<String, Object> input = inp instanceof Map<String, Object> ? (Map<String, Object>) inp : new Map<String, Object>();
                Object res = runStep(k.Kind__c, k.Target__c, k.Op__c, input, ctx, vars);
                Map<String, Object> m = res instanceof Map<String, Object> ? (Map<String, Object>) res : new Map<String, Object>();
                Integer count = m.get('count') == null ? 0 : Integer.valueOf(String.valueOf(m.get('count')));
                Boolean ok = m.containsKey('ok') ? m.get('ok') == true : count == 0;   // a query check passes when it finds nothing
                r.put('ok', ok); r.put('count', count);
                String msg = m.get('message') != null ? String.valueOf(m.get('message')) : (k.Message__c == null ? '' : k.Message__c.replace('{count}', String.valueOf(count)));
                r.put('message', ok && m.get('message') == null ? 'Passed' : msg);
            } catch (Exception e) {
                r.put('ok', false); r.put('message', 'Could not run the check: ' + e.getMessage().left(200));
            }
            ctx.log(stage == 'before' ? 'check' : stage == 'after_try' ? 'check after try' : 'check after apply', String.valueOf(r.get('label')), r.get('ok') == true, t, String.valueOf(r.get('message')));
            out.add(r);
        }
        return out;
    }

    static ESM_Harness_Check__mdt checkDef(String name) {
        if (checkOverrides != null && checkOverrides.containsKey(name)) return checkOverrides.get(name);
        if (checkCache == null) {
            checkCache = new Map<String, ESM_Harness_Check__mdt>();
            for (ESM_Harness_Check__mdt k : [SELECT DeveloperName, MasterLabel, Description__c, Stage__c, Kind__c, Target__c, Op__c, Input__c, Severity__c, Message__c FROM ESM_Harness_Check__mdt]) checkCache.put(k.DeveloperName, k);
        }
        return checkCache.get(name);
    }

    static Boolean blocked(List<Object> checks) {
        for (Object o : checks) { Map<String, Object> m = (Map<String, Object>) o; if (m.get('ok') == false && m.get('severity') == 'Block') return true; }
        return false;
    }
    static String firstBlock(List<Object> checks) {
        for (Object o : checks) { Map<String, Object> m = (Map<String, Object>) o; if (m.get('ok') == false && m.get('severity') == 'Block') return left(String.valueOf(m.get('message')), 255); }
        return null;
    }

    /* ================================================================== 5 risk and decision */

    /**
     * Typed risk and decision:
     *   Critical -> Block    a guardrail failed, or the preview failed
     *   High     -> Confirm  a step says it needs approval (for example a discount above the person's authority)
     *   Medium   -> Confirm  above the capability's limit for agents, a scorer warned, or the policy is "Person"
     *   Low      -> Allow    within limits; an agent may apply it if the user allows agents to apply
     */
    public static Map<String, Object> riskFor(Capability c, Map<String, Object> vars, List<Object> checks, Context ctx, String status) {
        if (status == 'Blocked' || status == 'Failed') return decision('Critical', 'Block', status == 'Blocked' ? 'A safety check failed.' : 'ESM could not prepare it.');
        if (status == 'Question') return decision('Low', 'Confirm', 'Waiting for answers.');
        if (status == 'No change') return decision('Low', 'Block', 'Nothing to change.');
        for (Object v : vars.values()) if (v instanceof Map<String, Object> && ((Map<String, Object>) v).get('needsApproval') == true)
            return decision('High', 'Confirm', 'Needs approval: ' + String.valueOf(((Map<String, Object>) v).get('approvalReason') == null ? 'above your authority' : ((Map<String, Object>) v).get('approvalReason')));
        Boolean warned = false;
        for (Object o : checks) if (((Map<String, Object>) o).get('ok') == false) warned = true;
        Decimal metric = String.isBlank(c.limitMetric) ? null : toDecimal(resolve('${' + c.limitMetric + '}', vars));
        Boolean over = c.limitValue != null && metric != null && metric > c.limitValue;
        if (over) return decision('Medium', 'Confirm', 'Above the limit for agents: ' + metric.stripTrailingZeros().toPlainString() + ' (' + c.limitMetric + '), limit ' + c.limitValue.stripTrailingZeros().toPlainString() + '.');
        if (warned) return decision('Medium', 'Confirm', 'A check raised a point to review.');
        if (c.policy == 'Person' || c.policy == 'Create') return decision('Medium', 'Confirm', 'Always applied by the person.');
        return decision('Low', 'Allow', 'Within limits' + (c.limitValue == null ? '' : ' (up to ' + c.limitValue.stripTrailingZeros().toPlainString() + ')') + '.');
    }
    static Map<String, Object> decision(String risk, String dec, String reason) { return new Map<String, Object>{ 'risk' => risk, 'decision' => dec, 'reason' => reason }; }

    /* ================================================================== ${...} references */

    /** Replaces ${path} references with values from vars. A whole-string reference keeps the value's type. "a ?? b" falls back. */
    public static Object resolve(Object v, Map<String, Object> vars) {
        if (v instanceof String) {
            String s = (String) v;
            if (s.startsWith('${') && s.endsWith('}') && s.countMatches('${') == 1) return path(vars, s.substring(2, s.length() - 1));
            Matcher m = Pattern.compile('\\$\\{([^}]+)\\}').matcher(s);
            String out = s;
            while (m.find()) { Object x = path(vars, m.group(1)); out = out.replace(m.group(0), x == null ? '' : String.valueOf(x)); }
            return out;
        }
        if (v instanceof Map<String, Object>) {
            Map<String, Object> out = new Map<String, Object>();
            Map<String, Object> src = (Map<String, Object>) v;
            for (String k : src.keySet()) out.put(k, resolve(src.get(k), vars));
            return out;
        }
        if (v instanceof List<Object>) { List<Object> out = new List<Object>(); for (Object o : (List<Object>) v) out.add(resolve(o, vars)); return out; }
        return v;
    }

    public static Object path(Map<String, Object> vars, String p) {
        String expr = p.trim();
        String fallback = null;
        if (expr.contains('??')) { fallback = expr.substringAfter('??').trim(); expr = expr.substringBefore('??').trim(); }
        Object cur = vars;
        for (String part : expr.split('\\.')) {
            if (cur instanceof Map<String, Object>) cur = ((Map<String, Object>) cur).get(part);
            else if (cur instanceof List<Object> && part.isNumeric()) { List<Object> l = (List<Object>) cur; Integer i = Integer.valueOf(part); cur = i < l.size() ? l[i] : null; }
            else { cur = null; break; }
        }
        if (isBlank(cur) && fallback != null) return fallback.removeStart('\'').removeEnd('\'');
        return cur;
    }

    /* ================================================================== helpers */

    static Map<String, Object> strip(Map<String, Object> vars) {
        Map<String, Object> out = new Map<String, Object>();
        for (String k : vars.keySet()) if (k != 'caller' && k != 'userId') out.put(k, vars.get(k));
        return out;
    }
    static String cartOf(Map<String, Object> vars) {
        for (Object v : vars.values()) if (v instanceof Map<String, Object> && ((Map<String, Object>) v).get('cartId') != null) return String.valueOf(((Map<String, Object>) v).get('cartId')).left(18);
        return null;
    }
    public static List<Object> jsonList(String s) { return String.isBlank(s) ? new List<Object>() : (List<Object>) JSON.deserializeUntyped(s); }
    public static Boolean isBlank(Object v) { return v == null || (v instanceof String && String.isBlank((String) v)) || (v instanceof List<Object> && ((List<Object>) v).isEmpty()); }
    @TestVisible static Boolean truthy(Object v) { return !(v == null || v == false || (v instanceof String && (String.isBlank((String) v) || v == 'false' || v == '0')) || (v instanceof List<Object> && ((List<Object>) v).isEmpty()) || (v instanceof Decimal && (Decimal) v == 0) || (v instanceof Integer && (Integer) v == 0)); }
    public static List<String> splitList(String s) { List<String> out = new List<String>(); for (String x : s.split('[,;\\n]')) if (String.isNotBlank(x)) out.add(x.trim()); return out; }
    public static Decimal toDecimal(Object o) { try { return o == null ? null : Decimal.valueOf(String.valueOf(o)); } catch (Exception e) { return null; } }
    public static String left(String s, Integer n) { return s == null ? null : s.left(n); }

    class LiveEsm implements Esm {
        public Map<String, Object> ip(String key, Map<String, Object> input) {
            Object out = vlocity_cmt.IntegrationProcedureService.runIntegrationService(key, input, new Map<String, Object>());
            if (out instanceof Map<String, Object>) { failed(key, (Map<String, Object>) out); return (Map<String, Object>) out; }
            return new Map<String, Object>{ 'result' => out };
        }
        /** A procedure that answers success false with an error did not run: say so instead of carrying on. */
        void failed(String key, Map<String, Object> out) {
            if (out.get('success') != false) return;
            Object r = out.get('result');
            Object err = r instanceof Map<String, Object> ? ((Map<String, Object>) r).get('error') : out.get('error');
            if (err != null && String.isNotBlank(String.valueOf(err))) throw new HarnessException(key + ': ' + String.valueOf(err).replaceAll('^Error Code : \\S+ Error Message: ', ''));
        }
        public Map<String, Object> action(String name, Map<String, Object> params) {
            Invocable.Action a = Invocable.Action.createCustomAction('apex', name);
            for (String k : params.keySet()) a.setInvocationParameter(k, params.get(k));
            Invocable.Action.Result r = a.invoke()[0];
            Map<String, Object> out = r.getOutputParameters();
            List<String> errs = new List<String>();
            if (!r.isSuccess()) for (Invocable.Action.Error e : r.getErrors()) errs.add(e.getMessage());
            Object err = out == null ? null : out.get('error');
            if (err != null && String.isNotBlank(String.valueOf(err))) errs.add(String.valueOf(err));
            if (!errs.isEmpty()) throw new HarnessException(name + ': ' + String.join(errs, '; '));
            return out == null ? new Map<String, Object>() : out;
        }
    }
}
