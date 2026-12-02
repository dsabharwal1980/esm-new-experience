/**
 * The ESM Agentic Workspace talks to the harness here. The workspace is the person's own screen, so it calls as "IDE": the person
 * applies what they prepared. Every answer carries the harness result and the same card every other surface gets (EsmHarnessView).
 *   GET  /esmharness/v1/quotes?search=       Enterprise Quotes the person can see
 *   GET  /esmharness/v1/catalog              what can be read and changed (the definitions)
 *   GET  /esmharness/v1/briefing?quoteId=    the answer first: the quote, what needs attention, recent changes
 *   GET  /esmharness/v1/runs?quoteId=        recent changes on the quote
 *   GET  /esmharness/v1/run?id=              one change, with its card (for following background work)
 *   GET  /esmharness/v1/sites?quoteId=&search=  the quote's groups and sites, to choose the selection
 *   POST /esmharness/v1/ask                  {quoteId, text, selection}: understood by the AI model, then read or prepared
 *   POST /esmharness/v1/read                 {quoteId, capability, inputs, selection}
 *   POST /esmharness/v1/prepare              {quoteId, capability, inputs, answers, remember, request, selection}
 *   POST /esmharness/v1/apply|discard|undo   {runId}
 *   POST /esmharness/v1/plan                 {quoteId?, fileName, text | rows, customer?}: a customer document as a plan of changes
 */
@RestResource(urlMapping='/esmharness/v1/*')
global with sharing class EsmHarnessApi {
    static final String SURFACE = 'Workspace';

    @HttpGet
    global static void doGet() {
        respond(handle('GET', action(), RestContext.request.params, null));
    }
    @HttpPost
    global static void doPost() {
        Blob b = RestContext.request.requestBody;
        Map<String, Object> body = b == null || String.isBlank(b.toString()) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(b.toString());
        respond(handle('POST', action(), RestContext.request.params, body));
    }

    public static Map<String, Object> handle(String method, String a, Map<String, String> params, Map<String, Object> body) {
        // the workspace has the room for longer lists than the other assistants' cards
        EsmHarnessView.listLimit = 25; EsmHarnessView.inWorkspace = true;
        try {
            if (method == 'GET') {
                if (a == 'quotes') return quotes(params.get('search'));
                if (a == 'inbox') return inbox();
                if (a == 'workflows') {
                    Id q = String.isBlank(params.get('quoteId')) ? null : (Id) params.get('quoteId');
                    if (q != null) EsmWorkflows.closeDecidedEscalations(q);
                    List<Object> bs = new List<Object>();
                    for (ESM_Workflow_Blueprint__mdt b : EsmWorkflows.blueprints()) bs.add(new Map<String, Object>{ 'name' => b.DeveloperName, 'label' => b.MasterLabel, 'description' => b.Description__c, 'kind' => b.Kind__c });
                    return new Map<String, Object>{ 'workflows' => q == null ? new List<Object>() : EsmWorkflows.listFor(q), 'blueprints' => bs,
                        'governance' => q == null ? null : EsmWorkflows.governance(q), 'channel' => EsmHarnessSettings.get().workflowChannel };
                }
                if (a == 'process') { Map<String, Object> o = EsmProcessInsights.overview(String.isBlank(params.get('quoteId')) ? null : (Id) params.get('quoteId')); return o; }
                if (a == 'eventlog') return EsmProcessInsights.export(String.isBlank(params.get('quoteId')) ? null : (Id) params.get('quoteId'), params.get('format') == 'csv' ? 'csv' : 'xes',
                    String.isBlank(params.get('since')) ? null : Datetime.valueOfGmt(params.get('since') + ' 00:00:00'));
                if (a == 'me') return me();
                if (a == 'views') return EsmHarnessViews.all(params.get('quoteId'));
                if (a == 'people') return EsmHarnessViews.people(params.get('search'));
                if (a == 'options') return EsmHarnessOptions.view(params.get('group'), String.isBlank(params.get('budget')) ? null : Decimal.valueOf(params.get('budget')));
                if (a == 'shares') return EsmHarnessViews.sharesOf((Id) params.get('id'));
                if (a == 'catalog') return new Map<String, Object>{ 'capabilities' => EsmHarness.catalog(null), 'esmAccess' => hasEsmAccess() };
                if (a == 'jobs') return jobs();
                if (a == 'sites') return sites(params.get('quoteId'), params.get('search'));
                if (a == 'choices') return choices(params.get('quoteId'));
                if (a == 'catalogue') return catalogue(params.get('quoteId'), params.get('kind'));
                // the promotions ESM applies to one offer (the same rule a prepared change is checked with)
                if (a == 'promotionsfor') {
                    List<Object> rows = new List<Object>();
                    Object av = EsmHarnessEsm.svc.matchPromotion('', params.get('offer')).get('available');
                    if (av instanceof List<Object>) for (Object o : (List<Object>) av) { Map<String, Object> p = (Map<String, Object>) o; rows.add(new Map<String, Object>{ 'name' => p.get('name'), 'description' => p.get('description') }); }
                    return new Map<String, Object>{ 'rows' => rows };
                }
                if (a == 'settingsof') return settingsOf(params.get('offer'));
                if (a == 'offersearch') return new Map<String, Object>{ 'offers' => String.isBlank(params.get('q')) || params.get('q').trim().length() < 2 ? new List<Object>() : (List<Object>) EsmHarnessEsm.svc.catalogSearch(params.get('quoteId'), params.get('q').trim(), 15) };
                if (a == 'briefing') return briefing(params.get('quoteId'));
                if (a == 'simple') return simple(params.get('quoteId'), params.get('lineId'));
                if (a == 'quoteview') return EsmHarnessQuoteView.build(params.get('quoteId'), new Map<String, Object>{ 'siteSearch' => params.get('siteSearch'),
                    'siteGroup' => params.get('siteGroup'), 'siteTown' => params.get('siteTown'), 'siteAccess' => params.get('siteAccess'), 'siteOffer' => params.get('siteOffer'), 'siteLine' => params.get('siteLine') });
                if (a == 'runs') return new Map<String, Object>{ 'runs' => runs(params.get('quoteId'), 10) };
                if (a == 'run') {
                    ESM_Harness_Run__c rr = EsmHarness.load((Id) params.get('id'));
                    EsmHarness.Capability rc = EsmHarness.capabilities().get(rr.Capability__c);
                    // a worked-out answer comes back as a read (its card is the answer), not as a change
                    if (rc != null && rc.kind == 'Read') { Map<String, Object> ra = EsmHarness.answerOf(rr, rc); return new Map<String, Object>{ 'kind' => 'read', 'result' => ra, 'card' => EsmHarnessView.forRead(ra) }; }
                    Map<String, Object> v = runView((Id) params.get('id')); return new Map<String, Object>{ 'result' => v, 'card' => EsmHarnessView.forRun(v) };
                }
            } else {
                String quoteId = str(body.get('quoteId'));
                if (a == 'ask') return ask(quoteId, str(body.get('text')), body.get('selection'));
                if (a == 'read') return read(quoteId, str(body.get('capability')), mapOf(body.get('inputs')), body.get('selection'), str(body.get('request')));
                if (a == 'prepare') return prepare(quoteId, str(body.get('capability')), body, body.get('selection'));
                if (a == 'plan') return EsmHarnessDocument.plan(quoteId, body);
                if (a == 'planstatus') return planStatus(quoteId, body.get('steps') instanceof List<Object> ? (List<Object>) body.get('steps') : new List<Object>());
                if (a == 'options') {
                    List<Object> vals = body.get('values') instanceof List<Object> ? (List<Object>) body.get('values') : new List<Object>();
                    return EsmHarnessOptions.prepare(quoteId, str(body.get('capability')), mapOf(body.get('inputs')), str(body.get('vary')), vals, context(quoteId, body.get('selection'), str(body.get('request'))));
                }
                if (a == 'chooseoption') return EsmHarnessOptions.choose(str(body.get('group')), (Id) str(body.get('runId')), new EsmHarness.Context(quoteId, 'IDE', SURFACE));
                if (a == 'prep') return EsmHarnessPrep.run(String.isBlank(quoteId) ? null : (Id) quoteId);
                if (a == 'workflowupdate') return EsmWorkflows.updateFrom(body);
                if (a == 'workflowprepare') {
                    ESM_Workflow__c w = EsmWorkflows.load((Id) str(body.get('workflowId')));
                    Map<String, Object> next = EsmWorkflows.nextOf(w);
                    if (next == null) throw new EsmHarness.HarnessException('This workflow has no result to turn into a change.');
                    Map<String, Object> r = prepare(w.Quote__c, String.valueOf(next.get('capability')), new Map<String, Object>{ 'inputs' => next.get('inputs'), 'request' => ('From ' + w.Name + ': ' + next.get('label')).left(255) }, null);
                    Object res = r.get('result');
                    Object rid = res instanceof Map<String, Object> ? ((Map<String, Object>) res).get('runId') : null;
                    if (rid != null) EsmWorkflows.linkResult(w.Id, (Id) String.valueOf(rid));
                    return r;
                }
                if (a == 'processbackfill') return new Map<String, Object>{ 'jobId' => EsmProcessLog.startBackfill(String.isBlank(quoteId) ? null : (Id) quoteId) };
                if (a == 'tidycarts') return EsmHarnessCarts.tidy(String.isBlank(quoteId) ? null : (Id) quoteId);
                if (a == 'saveview') return EsmHarnessViews.save(quoteId, str(body.get('name')), str(body.get('capability')), body.get('inputs'), body.get('shareWith'), body.get('allQuotes') == true);
                if (a == 'shareview') { List<String> w = new List<String>(); if (body.get('with') instanceof List<Object>) for (Object x : (List<Object>) body.get('with')) w.add(String.valueOf(x)); return EsmHarnessViews.shareWith((Id) str(body.get('id')), w); }
                if (a == 'removeview') { EsmHarnessViews.remove((Id) str(body.get('id'))); return new Map<String, Object>{ 'ok' => true }; }
                if (a == 'addtoartifact') return EsmHarnessViews.addToArtifact((Id) str(body.get('id')), body.get('widgets'));
                if (a == 'saveartifact') return EsmHarnessViews.saveArtifact(quoteId, String.isBlank(str(body.get('id'))) ? null : (Id) str(body.get('id')), str(body.get('name')), body.get('widgets'), body.get('allQuotes') == true);
                if (a == 'wc') {   // the working cart: start, configure, promote, adjust, discard (nothing reaches the quote)
                    String op = str(body.get('op')), cart = str(body.get('cartId')), rootId = str(body.get('rootLineId'));
                    if (op == 'start') return EsmHarnessCart.start(quoteId, str(body.get('offer')));
                    if (op == 'state') return EsmHarnessCart.state(quoteId, cart, rootId);
                    if (op == 'set') return EsmHarnessCart.setValue(quoteId, cart, rootId, str(body.get('code')), str(body.get('value')));
                    if (op == 'promotion') return EsmHarnessCart.promotion(quoteId, cart, rootId, str(body.get('promotionId')), body.get('on') == true);
                    if (op == 'adjust') return EsmHarnessCart.adjust(quoteId, cart, rootId, str(body.get('charge')), str(body.get('method')), EsmHarness.toDecimal(body.get('value')));
                    if (op == 'unadjust') return EsmHarnessCart.removeAdjustment(quoteId, cart, rootId, str(body.get('adjustmentId')));
                    if (op == 'discard') return EsmHarnessCart.discard(quoteId, cart);
                    throw new EsmHarness.HarnessException('Unknown working cart step ' + op);
                }
                if (a == 'openview') {
                    Map<String, Object> r = EsmHarnessViews.recipe((Id) str(body.get('id')));
                    // an artifact with several widgets: each one read again, live
                    if (r.get('widgets') instanceof List<Object>) {
                        List<Object> ws = new List<Object>();
                        for (Object o : (List<Object>) r.get('widgets')) { Map<String, Object> w = (Map<String, Object>) o;
                            // a written answer: asked again, so it is as of today
                            if (w.get('question') != null) { Map<String, Object> g = EsmHarnessGeneral.answer(quoteId, String.valueOf(w.get('question'))); g.put('question', w.get('question')); ws.add(g); continue; }
                            try { ws.add(read(quoteId, String.valueOf(w.get('capability')), mapOf(w.get('inputs')), null, (String) r.get('name'))); }
                            catch (Exception e) { ws.add(new Map<String, Object>{ 'error' => e.getMessage(), 'capability' => w.get('capability') }); } }
                        return new Map<String, Object>{ 'view' => r, 'widgets' => ws, 'kind' => 'artifact' };
                    }
                    Map<String, Object> out = read(quoteId, (String) r.get('capability'), mapOf(r.get('inputs')), null, (String) r.get('name'));
                    out.put('view', r);
                    return out;
                }
                if (a == 'apply' || a == 'discard' || a == 'undo') {
                    Id runId = (Id) str(body.get('runId'));
                    EsmHarness.Context c = new EsmHarness.Context(quoteId, 'IDE', SURFACE);
                    Map<String, Object> v = a == 'apply' ? EsmHarness.apply(runId, c) : a == 'discard' ? EsmHarness.discard(runId, c) : EsmHarness.undoApplied(runId, c);
                    return new Map<String, Object>{ 'result' => v, 'card' => EsmHarnessView.forRun(v) };
                }
                if (a == 'handover') { Map<String, Object> v = EsmHarness.handOver((Id) str(body.get('runId'))); return new Map<String, Object>{ 'result' => v, 'card' => EsmHarnessView.forRun(v) }; }
                if (a == 'prepareagain') {   // the same change from its record, on the quote as it is now; changed values (a setting) replace the recorded ones
                    EsmHarness.Context c = new EsmHarness.Context(quoteId, 'IDE', SURFACE);
                    Map<String, Object> v = EsmHarness.prepareAgain((Id) str(body.get('runId')), mapOf(body.get('changes')), c);
                    return new Map<String, Object>{ 'kind' => 'change', 'replaced' => str(body.get('runId')), 'result' => v, 'card' => EsmHarnessView.forRun(v) };
                }
            }
            return new Map<String, Object>{ 'error' => 'Unknown request ' + method + ' ' + a };
        } catch (Exception e) {
            return new Map<String, Object>{ 'error' => friendly(e.getMessage()) };
        }
    }

    /** "Start from a job": the guided jobs, from their definitions (ESM_Harness_Job__mdt). */
    static Map<String, Object> jobs() {
        List<Object> out = new List<Object>();
        // in their defined order (sorted here: ordering custom metadata by a number is not reliable)
        Map<Integer, List<ESM_Harness_Job__mdt>> bySort = new Map<Integer, List<ESM_Harness_Job__mdt>>();
        for (ESM_Harness_Job__mdt j : [SELECT DeveloperName, MasterLabel, Description__c, Steps__c, Icon__c, Needs_Quote__c, Sort__c FROM ESM_Harness_Job__mdt WHERE Active__c = true]) {
            Integer k = j.Sort__c == null ? 9999 : j.Sort__c.intValue();
            if (!bySort.containsKey(k)) bySort.put(k, new List<ESM_Harness_Job__mdt>());
            bySort.get(k).add(j);
        }
        List<Integer> keys = new List<Integer>(bySort.keySet()); keys.sort();
        List<ESM_Harness_Job__mdt> ordered = new List<ESM_Harness_Job__mdt>();
        for (Integer k : keys) ordered.addAll(bySort.get(k));
        for (ESM_Harness_Job__mdt j : ordered)
            out.add(new Map<String, Object>{ 'name' => j.DeveloperName, 'label' => j.MasterLabel, 'description' => j.Description__c, 'icon' => j.Icon__c, 'needsQuote' => j.Needs_Quote__c,
                'steps' => String.isBlank(j.Steps__c) ? new List<Object>() : JSON.deserializeUntyped(j.Steps__c) });
        return new Map<String, Object>{ 'jobs' => out };
    }

    /** Whether the person can read ESM's quote data (an ESM licence and permission set). */
    public static Boolean hasEsmAccess() {
        Schema.SObjectField f = Schema.SObjectType.Quote.fields.getMap().get('vlocity_cmt__effectiverecurringtotal__c');
        return f != null && f.getDescribe().isAccessible();
    }
    /** ESM data the person cannot read: say so plainly instead of the platform's message. */
    @TestVisible static String friendly(String m) {
        if (m != null && m.contains('vlocity_cmt__') && (m.contains('No such column') || m.contains('sObject type') || m.containsIgnoreCase('insufficient access') || m.contains('not supported')))
            return 'Your user cannot read ESM quote data yet: it needs an ESM licence and the ESM permission sets. Views shared with you still open with the access you have.';
        return m;
    }

    /* ------------------------------------------------------------------ */

    public static Map<String, Object> quotes(String search) {
        String pattern = '%' + (search == null ? '' : search.trim()) + '%';
        List<Object> out = new List<Object>();
        for (Quote q : [SELECT Id, Name, Status, LastModifiedDate, Opportunity.Account.Name FROM Quote
                        WHERE RecordType.DeveloperName = 'EnterpriseQuote' AND vlocity_cmt__ParentQuoteId__c = null AND Name LIKE :pattern WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 25])
            out.add(new Map<String, Object>{ 'id' => q.Id, 'name' => q.Name, 'status' => q.Status, 'account' => q.Opportunity?.Account?.Name, 'modified' => q.LastModifiedDate });
        return new Map<String, Object>{ 'quotes' => out };
    }

    public static final Integer MY_QUOTES = 10;
    /** the quotes listed on My day: the first MY_QUOTES are checked for what needs the person, the rest are listed to open */
    public static final Integer MY_QUOTES_LISTED = 30;

    /**
     * My day, before opening a quote: across the person's recent quotes, what needs them (changes waiting for an answer or ready to
     * review, work ESM is still doing, discounts waiting for approval, and the quote checks that flag something), their quotes with how
     * many things need them, and recent changes. Everything comes from the harness records, ESM's records and the defined checks.
     */
    public static Map<String, Object> inbox() {
        Id me = UserInfo.getUserId();
        // the monthly figure is an ESM field: a person without ESM access still gets My day, without it
        String fields = 'Id, Name, Status, LastModifiedDate, Opportunity.Account.Name, Opportunity.NextStep, Opportunity.CloseDate, ExpirationDate' + (hasEsmAccess() ? ', vlocity_cmt__EffectiveRecurringTotal__c' : '');
        Integer lim = MY_QUOTES;
        Map<Id, Quote> quotes = new Map<Id, Quote>((List<Quote>) Database.queryWithBinds('SELECT ' + fields + ' FROM Quote WHERE RecordType.DeveloperName = \'EnterpriseQuote\' AND vlocity_cmt__ParentQuoteId__c = null AND OwnerId = :me ORDER BY LastModifiedDate DESC LIMIT :lim',
            new Map<String, Object>{ 'me' => me, 'lim' => lim }, AccessLevel.USER_MODE));
        List<Object> items = new List<Object>();
        Map<Id, Integer> things = new Map<Id, Integer>();
        // changes that wait for the person, or that ESM is still working on (any quote)
        Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
        Set<Id> extra = new Set<Id>();
        List<ESM_Harness_Run__c> open = [SELECT Id, Quote__c, Capability__c, Status__c, Preview__c, CreatedDate, Surface__c, Request_Text__c FROM ESM_Harness_Run__c
            WHERE CreatedById = :me AND Status__c IN ('Question', 'Previewed', 'Preparing', 'Applying', 'Undoing') AND CreatedDate = LAST_N_DAYS:7 WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20];
        for (ESM_Harness_Run__c r : open) if (!quotes.containsKey(r.Quote__c)) extra.add(r.Quote__c);
        if (!extra.isEmpty()) quotes.putAll((List<Quote>) Database.queryWithBinds('SELECT ' + fields + ' FROM Quote WHERE Id IN :extra', new Map<String, Object>{ 'extra' => extra }, AccessLevel.USER_MODE));
        for (ESM_Harness_Run__c r : open) {
            Quote q = quotes.get(r.Quote__c);
            if (q == null) continue;
            String title = null;
            try { Map<String, Object> s = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(r.Preview__c)).get('summary'); if (s != null) title = (String) s.get('title'); } catch (Exception e) { }
            EsmHarness.Capability c = caps.get(r.Capability__c);
            Boolean waits = r.Status__c == 'Question' || r.Status__c == 'Previewed';
            Map<String, Object> it = item(q, waits ? 'waiting' : 'working', (title != null ? title : (c == null ? r.Capability__c : c.label)), EsmHarness.statusWords(r.Status__c), r.Id, null, r.CreatedDate);
            // work the assistant prepared in advance: say so, and why
            if (r.Surface__c == EsmHarnessPrep.SURFACE) { it.put('prepared', true); it.put('why', r.Request_Text__c == null ? null : r.Request_Text__c.removeStart('Prepared for you: ')); }
            items.add(it);
            if (waits) count(things, q.Id);
        }
        // discounts waiting for approval on the person's quotes
        for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name, vlocity_cmt__QuoteId__c, vlocity_cmt__ApprovalStatus__c, CreatedDate FROM vlocity_cmt__QuoteDiscount__c
                                                WHERE vlocity_cmt__QuoteId__c IN :quotes.keySet() AND vlocity_cmt__ApprovalStatus__c IN ('Submitted', 'Pending', 'Rejected') WITH USER_MODE LIMIT 20]) {
            Quote q = quotes.get(d.vlocity_cmt__QuoteId__c);
            Boolean rejected = d.vlocity_cmt__ApprovalStatus__c == 'Rejected';
            items.add(item(q, 'approval', d.Name, rejected ? 'rejected: change it or send it again' : 'waiting for approval', null, 'What discounts are on the quote?', d.CreatedDate));
            if (rejected) count(things, q.Id);
        }
        // discounts on anyone's quote waiting for this person (or a queue they are in) to approve: the approver's own list
        try {
            Set<Id> actors = new Set<Id>{ me };
            for (GroupMember gm : [SELECT GroupId FROM GroupMember WHERE UserOrGroupId = :me AND Group.Type = 'Queue' LIMIT 50]) actors.add(gm.GroupId);
            Set<Id> targets = new Set<Id>();
            for (ProcessInstanceWorkitem w : [SELECT ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ActorId IN :actors LIMIT 50])
                if (w.ProcessInstance.TargetObjectId.getSObjectType() == vlocity_cmt__QuoteDiscount__c.SObjectType) targets.add(w.ProcessInstance.TargetObjectId);
            if (!targets.isEmpty())
                for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name, vlocity_cmt__QuoteId__c, vlocity_cmt__QuoteId__r.Name, vlocity_cmt__QuoteId__r.Opportunity.Account.Name, vlocity_cmt__QuoteId__r.Owner.Name, CreatedDate
                                                        FROM vlocity_cmt__QuoteDiscount__c WHERE Id IN :targets WITH USER_MODE LIMIT 20]) {
                    if (quotes.containsKey(d.vlocity_cmt__QuoteId__c)) {   // on the person's own quote: already listed above, now it says it is theirs to decide
                        for (Object o : items) { Map<String, Object> m = (Map<String, Object>) o; if (m.get('kind') == 'approval' && m.get('title') == d.Name && m.get('quoteId') == d.vlocity_cmt__QuoteId__c) m.put('detail', 'waiting for your approval'); }
                        continue;
                    }
                    Quote q = d.vlocity_cmt__QuoteId__r;
                    items.add(item(q, 'approval', d.Name, 'waiting for your approval (' + d.vlocity_cmt__QuoteId__r.Owner.Name + '\'s quote)', null, 'What discounts are on the quote?', d.CreatedDate));
                }
        } catch (Exception e) { }   // approvals are an extra: My day still opens without them

        // the defined quote checks that flag something, and the process monitors (for all the quotes in one go)
        Map<Id, List<Object>> process = new Map<Id, List<Object>>();
        try { process = EsmProcessInsights.findingsFor(quotes.keySet()); } catch (Exception e) { }
        EsmHarnessEsm.skipProcess = true;
        for (Quote q : quotes.values()) {
            try {
                Map<String, Object> at = EsmHarnessEsm.withProcess(q.Id, EsmHarnessEsm.svc.attention(q.Id), process);
                if (at.get('items') instanceof List<Object>) for (Object o : (List<Object>) at.get('items')) {
                    Map<String, Object> m = (Map<String, Object>) o;
                    items.add(item(q, 'attention', str(m.get('title')), null, null, m.get('ask') == null ? 'What needs attention?' : str(m.get('ask')), null));
                    count(things, q.Id);
                }
            } catch (Exception e) { }
        }
        EsmHarnessEsm.skipProcess = false;
        // workflows around the quotes: who has them, and results that are back
        try {
            for (ESM_Workflow__c w : [SELECT Id, Name, Quote__c, Title__c, Status__c, Due__c, CreatedDate, Result_Run__c, Blueprint__c FROM ESM_Workflow__c
                                      WHERE Quote__c IN :quotes.keySet() AND (Status__c NOT IN ('Cancelled', 'Failed', 'Declined', 'Completed') OR (Status__c = 'Completed' AND Result_Run__c = null AND Completed__c = LAST_N_DAYS:7))
                                      WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 30]) {
                Quote q = quotes.get(w.Quote__c);
                Boolean overdue = w.Due__c != null && w.Due__c < System.now();
                if (w.Status__c == 'Completed') {
                    if (w.Blueprint__c != 'Missing_Site_Details' && w.Blueprint__c != 'Site_Survey') continue;
                    items.add(item(q, 'attention', 'Results back: ' + w.Title__c, null, null, 'What came back from ' + w.Name + '?', w.CreatedDate));
                } else items.add(item(q, 'working', w.Status__c + ': ' + w.Title__c, overdue ? 'overdue since ' + w.Due__c.format('d MMM') : (w.Due__c == null ? null : 'due ' + w.Due__c.format('d MMM')), null, 'Which workflows are on this quote?', w.CreatedDate));
                count(things, q.Id);
            }
        } catch (Exception e) { }
        List<Object> mine = new List<Object>();
        for (Quote q : quotes.values()) mine.add(new Map<String, Object>{ 'id' => q.Id, 'name' => q.Name, 'status' => q.Status, 'account' => q.Opportunity?.Account?.Name,
            'modified' => q.LastModifiedDate, 'monthly' => hasEsmAccess() ? q.get('vlocity_cmt__EffectiveRecurringTotal__c') : null, 'things' => things.containsKey(q.Id) ? things.get(q.Id) : 0,
            'nextStep' => q.Opportunity?.NextStep, 'closeDate' => q.Opportunity?.CloseDate, 'expires' => q.ExpirationDate });
        // the person's other quotes, listed only (checked when opened), so every quote they work on is reachable from My day
        Integer more = MY_QUOTES_LISTED - mine.size();
        if (more > 0) {
            Set<Id> seen = quotes.keySet();
            for (Quote q : (List<Quote>) Database.queryWithBinds('SELECT ' + fields + ' FROM Quote WHERE RecordType.DeveloperName = \'EnterpriseQuote\' AND vlocity_cmt__ParentQuoteId__c = null AND OwnerId = :me AND Id NOT IN :seen ORDER BY LastModifiedDate DESC LIMIT :more',
                    new Map<String, Object>{ 'me' => me, 'seen' => seen, 'more' => more }, AccessLevel.USER_MODE))
                mine.add(new Map<String, Object>{ 'id' => q.Id, 'name' => q.Name, 'status' => q.Status, 'account' => q.Opportunity?.Account?.Name,
                    'modified' => q.LastModifiedDate, 'monthly' => hasEsmAccess() ? q.get('vlocity_cmt__EffectiveRecurringTotal__c') : null, 'things' => 0,
                    'nextStep' => q.Opportunity?.NextStep, 'closeDate' => q.Opportunity?.CloseDate, 'expires' => q.ExpirationDate });
        }
        Integer total = 0;
        for (Integer n : things.values()) total += n;
        String lead = total == 0 ? 'Nothing needs you today.' : total + (total == 1 ? ' thing needs' : ' things need') + ' you today, across ' + things.size() + (things.size() == 1 ? ' quote.' : ' quotes.');
        List<Object> recent = new List<Object>();
        // what was done recently, in the change's own words (for example "BT Net 1G for 2 sites"); attempts discarded or answered are left out
        for (ESM_Harness_Run__c r : [SELECT Id, Quote__c, Quote__r.Name, Capability__c, Status__c, Preview__c, CreatedDate FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Status__c NOT IN ('Discarded', 'Answered') WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 6]) {
            EsmHarness.Capability c = caps.get(r.Capability__c);
            String title = null;
            try { Map<String, Object> sm = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(r.Preview__c)).get('summary'); if (sm != null) title = (String) sm.get('title'); } catch (Exception e) { }
            recent.add(new Map<String, Object>{ 'runId' => r.Id, 'quoteId' => r.Quote__c, 'quoteName' => r.Quote__r?.Name, 'title' => title != null ? title : (c == null ? r.Capability__c : c.label), 'statusWords' => EsmHarness.statusWords(r.Status__c), 'when' => r.CreatedDate });
        }
        return new Map<String, Object>{ 'greeting' => greeting(), 'lead' => lead, 'items' => items, 'quotes' => mine, 'recent' => recent, 'currency' => EsmHarnessSettings.get().currencyCode,
            'since' => since(me, quotes.keySet()) };
    }

    /** What happened since yesterday: work prepared for the person, changes applied, discount decisions on their quotes. */
    static String since(Id me, Set<Id> quoteIds) {
        Datetime from24 = System.now().addHours(-24);
        Integer prepared = [SELECT COUNT() FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Surface__c = :EsmHarnessPrep.SURFACE AND CreatedDate >= :from24 WITH USER_MODE];
        Integer applied = [SELECT COUNT() FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Status__c = 'Verified' AND LastModifiedDate >= :from24 WITH USER_MODE];
        Integer approved = 0, rejected = 0;
        if (hasEsmAccess()) for (vlocity_cmt__QuoteDiscount__c d : [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c IN :quoteIds AND LastModifiedDate >= :from24 AND vlocity_cmt__ApprovalStatus__c IN ('Approved', 'Rejected') WITH USER_MODE LIMIT 200]) {
            if (d.vlocity_cmt__ApprovalStatus__c == 'Approved') approved++; else rejected++;
        }
        List<String> parts = new List<String>();
        if (prepared > 0) parts.add('I prepared ' + prepared + ' change' + (prepared == 1 ? '' : 's') + ' for you');
        if (approved > 0) parts.add(approved + ' discount' + (approved == 1 ? ' was' : 's were') + ' approved');
        if (rejected > 0) parts.add(rejected + ' discount' + (rejected == 1 ? ' was' : 's were') + ' rejected');
        if (applied > 0) parts.add(applied + ' change' + (applied == 1 ? ' was' : 's were') + ' applied');
        return parts.isEmpty() ? null : 'Since yesterday: ' + String.join(parts, ', ') + '.';
    }
    static Map<String, Object> item(Quote q, String kind, String title, String detail, Id runId, String ask, Datetime whenAt) {
        return new Map<String, Object>{ 'quoteId' => q.Id, 'quoteName' => q.Name, 'account' => q.Opportunity?.Account?.Name, 'kind' => kind, 'title' => title,
            'detail' => detail, 'runId' => runId, 'ask' => ask, 'when' => whenAt };
    }
    /**
     * Where each step of a document plan stands, from the quote's own change record (not from the browser): the newest change with the
     * same request, applied anywhere (the plan, Changes on the quote, another session). A step is the same request when it is the same kind
     * of change, for the same rows of the document (sites) or with the same offer, sites and settings.
     */
    public static Map<String, Object> planStatus(String quoteId, List<Object> steps) {
        List<ESM_Harness_Run__c> runs = String.isBlank(quoteId) ? new List<ESM_Harness_Run__c>()
            : [SELECT Id, Capability__c, Status__c, Inputs__c FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Status__c IN ('Verified', 'Mismatch', 'Previewed', 'Question', 'Preparing', 'Applying', 'No change')
               WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 200];
        List<Object> out = new List<Object>();
        for (Object o : steps) {
            Map<String, Object> st = o instanceof Map<String, Object> ? (Map<String, Object>) o : new Map<String, Object>();
            String cap = String.valueOf(st.get('capability'));
            String want = planSig(st.get('inputs'));
            Map<String, Object> hit = null;
            for (ESM_Harness_Run__c r : runs) {
                if (r.Capability__c != cap || String.isBlank(r.Inputs__c)) continue;
                if (planSig(JSON.deserializeUntyped(r.Inputs__c)) == want) { hit = new Map<String, Object>{ 'runId' => r.Id, 'status' => r.Status__c }; break; }
            }
            // not found in the record: what the step asks for may already be on the quote (added another way, in the working cart for example)
            if (hit == null || hit.get('status') == 'No change') { if (onQuote(quoteId, cap, st.get('inputs'))) hit = new Map<String, Object>{ 'runId' => null, 'status' => 'Present', 'detail' => differsFrom(quoteId, cap, st.get('inputs')) }; }
            out.add(hit);
        }
        return new Map<String, Object>{ 'steps' => out };
    }
    /** Whether what a plan step asks for is on the quote already: its sites (by name, or street and postcode), or its offer on its quote group. */
    @TestVisible static Boolean onQuote(String quoteId, String cap, Object inputs) {
        if (String.isBlank(quoteId) || !(inputs instanceof Map<String, Object>)) return false;
        Map<String, Object> m = (Map<String, Object>) inputs;
        try {
            if (cap == 'Start_Deal') return true;   // the plan is on the quote the deal made
            if (cap == 'Add_Sites' && m.get('rows') instanceof List<Object>) {
                Set<String> have = new Set<String>();
                for (vlocity_cmt__QuoteMember__c q : [SELECT Name, vlocity_cmt__Title__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 5000]) {
                    if (q.vlocity_cmt__Title__c != null) have.add(q.vlocity_cmt__Title__c.trim().toLowerCase());
                    if (q.Name != null) have.add(q.Name.trim().toLowerCase());
                    if (q.vlocity_cmt__PostalCode__c != null) have.add(q.vlocity_cmt__PostalCode__c.deleteWhitespace().toLowerCase());
                }
                Integer n = 0;
                for (Object o : (List<Object>) m.get('rows')) {
                    Map<String, Object> r = (Map<String, Object>) o; n++;
                    String site = r.get('site') == null ? '' : String.valueOf(r.get('site')).trim().toLowerCase(), pc = r.get('postcode') == null ? '' : String.valueOf(r.get('postcode')).deleteWhitespace().toLowerCase();
                    if (!have.contains(site) && !(pc != '' && have.contains(pc))) return false;
                }
                return n > 0;
            }
            if (cap == 'Add_Offer_To_Sites' && m.get('offer') != null && String.valueOf(m.get('sites')).startsWith('group:')) {
                String g = String.valueOf(m.get('sites')).substringAfter('group:').trim(), offer = String.valueOf(m.get('offer')).trim();
                return [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2.Name = :offer AND vlocity_cmt__QuoteGroupId__r.Name = :g WITH USER_MODE] > 0;
            }
        } catch (Exception e) { }
        return false;
    }
    /** When an offer the step asks for is on the quote with other settings than the document asked for: what it has (said as the quote shows it), else null. */
    @TestVisible static String differsFrom(String quoteId, String cap, Object inputs) {
        if (cap != 'Add_Offer_To_Sites' || !(inputs instanceof Map<String, Object>)) return null;
        Map<String, Object> m = (Map<String, Object>) inputs;
        String asked = m.get('settings') == null ? '' : String.valueOf(m.get('settings')).trim();
        if (String.isBlank(asked) || !String.valueOf(m.get('sites')).startsWith('group:')) return null;
        String g = String.valueOf(m.get('sites')).substringAfter('group:').trim(), offer = String.valueOf(m.get('offer')).trim();
        try {
            for (Object o : (List<Object>) EsmHA_Quote.lines(quoteId, null, 100).get('rows')) {
                Map<String, Object> r = (Map<String, Object>) o;
                if (String.valueOf(r.get('offer')) != offer || !String.valueOf(r.get('appliesTo')).startsWith(g)) continue;
                String has = String.valueOf(r.get('settings')), low = has.toLowerCase();
                for (String t : asked.split(';')) if (String.isNotBlank(t) && !low.contains(t.trim().toLowerCase())) return 'with ' + has + ' (the document asked for ' + asked + ')';
                return null;
            }
        } catch (Exception e) { }
        return null;
    }
    /** What makes two requests the same: the document rows they come from (by sheet and row), or their offer, sites and settings. */
    @TestVisible static String planSig(Object inputs) {
        if (!(inputs instanceof Map<String, Object>)) return '';
        Map<String, Object> m = (Map<String, Object>) inputs;
        List<String> parts = new List<String>();
        if (m.get('rows') instanceof List<Object>) {
            for (Object r : (List<Object>) m.get('rows')) if (r instanceof Map<String, Object>) { Map<String, Object> x = (Map<String, Object>) r; parts.add(String.valueOf(x.get('source') != null ? x.get('source') : x.get('site'))); }
        } else {
            for (String k : new List<String>{ 'offer', 'sites', 'settings', 'customer', 'template', 'name' }) if (m.get(k) != null && String.isNotBlank(String.valueOf(m.get(k)))) parts.add(k + '=' + String.valueOf(m.get(k)).trim().toLowerCase());
        }
        parts.sort();
        return String.join(parts, '|');
    }

    static void count(Map<Id, Integer> m, Id k) { m.put(k, (m.containsKey(k) ? m.get(k) : 0) + 1); }
    /** The signed-in person, for the corner of the workspace: name, job (or profile), initials, and what the assistant may do for them. */
    public static Map<String, Object> me() {
        User u = [SELECT Name, FirstName, LastName, Title, Email, Profile.Name FROM User WHERE Id = :UserInfo.getUserId() WITH USER_MODE];
        String initials = ((String.isBlank(u.FirstName) ? '' : u.FirstName.left(1)) + (String.isBlank(u.LastName) ? '' : u.LastName.left(1))).toUpperCase();
        return new Map<String, Object>{ 'name' => u.Name, 'title' => String.isBlank(u.Title) ? u.Profile?.Name : u.Title, 'email' => u.Email, 'initials' => initials,
            'mode' => FeatureManagement.checkPermission('ESM_Harness_Agent_Apply') ? 'Act within limits' : 'Suggest' };
    }

    static String greeting() {
        Integer h = System.now().hour();
        return (h < 12 ? 'Good morning, ' : h < 18 ? 'Good afternoon, ' : 'Good evening, ') + UserInfo.getFirstName();
    }

    /** The answer first: one sentence, what needs the person today, and what changed recently. */
    static Map<String, Object> briefing(String quoteId) {
        Quote q = [SELECT Id, Name, Status, Opportunity.Account.Name FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        EsmHarness.Context c = new EsmHarness.Context(quoteId, 'IDE', SURFACE);
        Map<String, Object> overview = safeRead('Quote_Overview', c), attention = safeRead('Needs_Attention', c);
        Map<String, Object> ov = overview.get('data') instanceof Map<String, Object> ? (Map<String, Object>) overview.get('data') : new Map<String, Object>();
        Map<String, Object> at = attention.get('data') instanceof Map<String, Object> ? (Map<String, Object>) attention.get('data') : new Map<String, Object>();
        Integer things = at.get('count') == null ? 0 : Integer.valueOf(String.valueOf(at.get('count')));
        List<Map<String, Object>> rs = runs(quoteId, 5);
        Integer waiting = 0;
        for (Map<String, Object> r : rs) if (r.get('status') == 'Previewed' || r.get('status') == 'Question') waiting++;
        String lead = (ov.get('sites') == null ? '' : EsmHarnessSettings.grouped(EsmHarness.toDecimal(ov.get('sites'))).substringBefore('.') + ' sites; ')
            + (things + waiting == 0 ? 'nothing needs you today.' : (things + waiting) + (things + waiting == 1 ? ' thing needs' : ' things need') + ' you today.');
        return new Map<String, Object>{ 'quote' => new Map<String, Object>{ 'id' => q.Id, 'name' => q.Name, 'status' => q.Status, 'account' => q.Opportunity?.Account?.Name },
            'lead' => lead, 'currency' => EsmHarnessSettings.get().currencyCode, 'path' => path(ov), 'policy' => policy(), 'overview' => overview, 'overviewCard' => overview.get('data') == null ? null : EsmHarnessView.forRead(overview),
            'attention' => at.get('items'), 'runs' => rs };
    }
    /**
     * The path to order for an Enterprise Quote, from the live quote: sites, offers, prices (no open working carts or rule messages),
     * approvals (no discount waiting), orders. Each step is done, the current one, or still to do.
     */
    public static Map<String, Object> path(Map<String, Object> ov) {
        Integer sites = int(ov.get('sites')), notChecked = int(ov.get('notChecked')), lines = int(ov.get('rootLines')), carts = int(ov.get('waitingChanges')),
            rules = ov.get('ruleMessages') instanceof List<Object> ? ((List<Object>) ov.get('ruleMessages')).size() : int(ov.get('ruleMessages')), pending = int(ov.get('pendingDiscounts'));
        // once the orders exist, every step before them was done when they were created; what is left is the orders themselves
        if (ov.get('masterOrder') != null) { carts = 0; rules = 0; pending = 0; }
        List<Object[]> steps = new List<Object[]>{
            // products on the quote itself (no site, as the native ESM app adds them) need no sites
            new Object[]{ 'Sites', sites > 0 || lines > 0, sites == 0 ? (lines > 0 ? 'Not needed: offers on the quote itself' : 'No sites yet') : (notChecked > 0 ? notChecked + ' without an access check' : sites + ' sites') },
            new Object[]{ 'Offers', lines > 0, lines == 0 ? 'No offers yet' : lines + ' offer lines' },
            new Object[]{ 'Prices', lines > 0 && carts == 0 && rules == 0, carts > 0 ? carts + ' change' + (carts == 1 ? '' : 's') + ' waiting for you to apply' : rules > 0 ? rules + ' rule message' + (rules == 1 ? '' : 's') : 'Priced' },
            new Object[]{ 'Approvals', lines > 0 && pending == 0, pending > 0 ? pending + ' discount' + (pending == 1 ? '' : 's') + ' waiting' : 'Nothing waiting' },
            // the orders step is done once the orders are submitted; created (still Draft) they are the next step: submit them
            new Object[]{ 'Orders', ov.get('masterOrder') != null && String.valueOf(ov.get('orderStatus')) != 'Draft', ov.get('masterOrder') == null ? 'Create final orders'
                : String.valueOf(ov.get('orderStatus')) == 'Draft'
                    ? 'Submit the orders: ' + ov.get('masterOrder') + ' with ' + ov.get('subOrders') + ' sub-order' + (int(ov.get('subOrders')) == 1 ? '' : 's') + ' (created, not submitted yet)'
                    : 'Orders ' + ov.get('masterOrder') + ' · ' + ov.get('subOrders') + ' sub-order' + (int(ov.get('subOrders')) == 1 ? '' : 's') + (ov.get('orderStatus') == null ? '' : ' (' + ov.get('orderStatus') + ')') } };
        List<Object> out = new List<Object>();
        Boolean currentSet = false;
        Integer left = 0;
        for (Object[] s : steps) {
            Boolean done = (Boolean) s[1];
            String state = done ? 'done' : (currentSet ? 'todo' : 'current');
            if (!done) { currentSet = true; left++; }
            out.add(new Map<String, Object>{ 'label' => s[0], 'state' => state, 'detail' => s[2] });
        }
        return new Map<String, Object>{ 'steps' => out, 'left' => left };
    }

    /**
     * What the assistant may do on a quote, from the definitions and the person's permission: suggest (the person applies), act within
     * limits (only with the agent permission, each limit from its definition), and what always stays with the person.
     */
    public static Map<String, Object> policy() {
        Boolean agentMay = FeatureManagement.checkPermission('ESM_Harness_Agent_Apply');
        List<Object> limits = new List<Object>(), always = new List<Object>();
        for (EsmHarness.Capability c : EsmHarness.capabilities().values()) {
            if (c.kind == 'Read') continue;
            if (c.policy == 'WithinLimits' && c.limitValue != null) limits.add(c.label + ' up to ' + c.limitValue.stripTrailingZeros().toPlainString() + ' ' + (String.isBlank(c.limitMetric) ? '' : c.limitMetric.substringAfter('.')));
            else always.add(c.label);
        }
        // rules that stay with the person whatever is defined (white paper 5.3)
        always.addAll(new List<Object>{ 'Sending anything to the customer', 'Creating orders', 'Approving your own discount' });
        return new Map<String, Object>{ 'mode' => agentMay ? 'Act within limits' : 'Suggest', 'agentMay' => agentMay, 'limits' => limits, 'always' => always,
            'authorityPercent' => EsmHarnessSettings.get().authorityPercent };
    }
    static Integer int(Object o) { return o == null ? 0 : Integer.valueOf(String.valueOf(o)); }

    static Map<String, Object> safeRead(String cap, EsmHarness.Context c) {
        try { return EsmHarness.read(cap, null, c); } catch (Exception e) { return new Map<String, Object>{ 'error' => e.getMessage() }; }
    }

    public static List<Map<String, Object>> runs(String quoteId, Integer n) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
        // the latest changes, and every change still waiting for the person however old (they must never drop out of view)
        List<ESM_Harness_Run__c> rs = [SELECT Id, Capability__c, Status__c, Decision__c, Caller__c, Preview__c, CreatedDate, CreatedBy.Name, Option_Group__c, Option_Label__c FROM ESM_Harness_Run__c
                                       WHERE Quote__c = :quoteId WITH USER_MODE ORDER BY CreatedDate DESC LIMIT :n];
        Set<Id> seen = new Map<Id, ESM_Harness_Run__c>(rs).keySet();
        for (ESM_Harness_Run__c w : [SELECT Id, Capability__c, Status__c, Decision__c, Caller__c, Preview__c, CreatedDate, CreatedBy.Name, Option_Group__c, Option_Label__c FROM ESM_Harness_Run__c
                                     WHERE Quote__c = :quoteId AND Status__c IN ('Previewed', 'Question') AND Id NOT IN :seen WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 50]) rs.add(w);
        for (ESM_Harness_Run__c r : rs) {
            String title = null;
            try { Map<String, Object> s = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(r.Preview__c)).get('summary'); if (s != null) title = (String) s.get('title'); } catch (Exception e) { }
            EsmHarness.Capability c = caps.get(r.Capability__c);
            out.add(new Map<String, Object>{ 'runId' => r.Id, 'title' => title != null ? title : (c == null ? r.Capability__c : c.label), 'status' => r.Status__c,
                'statusWords' => EsmHarness.statusWords(r.Status__c), 'by' => r.CreatedBy.Name, 'via' => r.Caller__c, 'when' => r.CreatedDate,
                'optionGroup' => r.Option_Group__c, 'optionLabel' => r.Option_Label__c });
        }
        return out;
    }

    static Map<String, Object> runView(Id runId) {
        ESM_Harness_Run__c r = EsmHarness.load(runId);
        return EsmHarness.view(r, EsmHarness.capabilities().get(r.Capability__c));
    }

    /** The quote's groups and sites, for choosing the sites a request is about (the selection). At most 200 sites; search narrows them. */
    static Map<String, Object> sites(String quoteId, String search) {
        List<Object> groups = new List<Object>(), out = new List<Object>();
        if (String.isBlank(quoteId)) return new Map<String, Object>{ 'groups' => groups, 'sites' => out, 'total' => 0 };
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, vlocity_cmt__QuoteGroupId__r.Name n, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE GROUP BY vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name ORDER BY vlocity_cmt__QuoteGroupId__r.Name LIMIT 100])
            groups.add(new Map<String, Object>{ 'id' => ar.get('g'), 'name' => ar.get('n'), 'sites' => ar.get('c') });
        String pattern = String.isBlank(search) ? '%' : '%' + search.trim() + '%';
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__Address1__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c
                                             WHERE vlocity_cmt__QuoteId__c = :quoteId AND (vlocity_cmt__Title__c LIKE :pattern OR Name LIKE :pattern OR vlocity_cmt__City__c LIKE :pattern OR vlocity_cmt__PostalCode__c LIKE :pattern) WITH USER_MODE ORDER BY vlocity_cmt__Title__c, Name LIMIT 200])
            out.add(new Map<String, Object>{ 'id' => m.Id, 'name' => String.isBlank(m.vlocity_cmt__Title__c) ? m.Name : m.vlocity_cmt__Title__c,
                'street' => String.join(new List<String>{ m.vlocity_cmt__Address1__c == null ? '' : m.vlocity_cmt__Address1__c, m.Name == null ? '' : m.Name }, ' ').trim(), 'city' => m.vlocity_cmt__City__c, 'postcode' => m.vlocity_cmt__PostalCode__c, 'group' => m.vlocity_cmt__QuoteGroupId__r.Name });
        return new Map<String, Object>{ 'groups' => groups, 'sites' => out, 'total' => [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE] };
    }

    /**
     * The catalogue drawer: what is available to sell, with what is already on the open quote marked. Products, promotions and cart
     * templates come from ESM (the price list of the open quote, or of the person's latest quote on My day); discounts are the quote's own,
     * or the discount approvals across the person's quotes on My day. Read with the person's own access; nothing is changed.
     */
    public static Map<String, Object> catalogue(String quoteId, String kind) {
        String k = String.isBlank(kind) ? 'products' : kind;
        Id me = UserInfo.getUserId();
        String ctx = quoteId;
        if (String.isBlank(ctx) && k != 'discounts') {
            List<Quote> latest = [SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote' AND vlocity_cmt__ParentQuoteId__c = null AND OwnerId = :me WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 1];
            if (!latest.isEmpty()) ctx = latest[0].Id;
        }
        Set<String> onQuote = new Set<String>();
        if (String.isNotBlank(quoteId)) for (AggregateResult ar : [SELECT Product2.Name n FROM QuoteLineItem WHERE QuoteId = :quoteId WITH USER_MODE GROUP BY Product2.Name LIMIT 500]) onQuote.add(String.valueOf(ar.get('n')));
        List<Object> rows = new List<Object>();
        if (k == 'products') {
            List<Object> catalog = ctx == null ? new List<Object>() : (List<Object>) EsmCartApi.getCatalog(ctx, null).get('products');
            // the attributes ESM marks as filterable, with their allowed values, per offer (for the catalogue's filters)
            Set<Id> pids = new Set<Id>();
            for (Object o : catalog) { Object pid = ((Map<String, Object>) o).get('id'); if (pid != null) pids.add((Id) String.valueOf(pid)); }
            Map<Id, Map<String, List<String>>> filtersOf = new Map<Id, Map<String, List<String>>>();
            for (Product2 pr : [SELECT Id, vlocity_cmt__JSONAttribute__c FROM Product2 WHERE Id IN :pids WITH USER_MODE]) filtersOf.put(pr.Id, filterable(pr.vlocity_cmt__JSONAttribute__c));
            for (Object o : catalog) {
                Map<String, Object> p = (Map<String, Object>) o;
                rows.add(new Map<String, Object>{ 'name' => p.get('name'), 'family' => p.get('family') == null || p.get('family') == 'None' ? 'Other' : p.get('family'), 'description' => p.get('description'),
                    'code' => p.get('code'), 'monthly' => p.get('recurring'), 'oneTime' => p.get('oneTime'), 'onQuote' => onQuote.contains(String.valueOf(p.get('name'))),
                    'filters' => p.get('id') == null ? null : filtersOf.get((Id) String.valueOf(p.get('id'))) });
            }
        } else if (k == 'promotions') {
            Datetime promoNow = Datetime.now();
            // promotions only, in date: ESM keeps quote discount templates in the same object, as the Discount record type; those are discounts, not promotions
            Map<Id, List<String>> offersOf = new Map<Id, List<String>>();
            for (vlocity_cmt__PromotionItem__c i : [SELECT vlocity_cmt__PromotionId__c, vlocity_cmt__ProductId__r.Name FROM vlocity_cmt__PromotionItem__c WHERE vlocity_cmt__PromotionId__r.vlocity_cmt__IsActive__c = true AND vlocity_cmt__PromotionId__r.RecordType.DeveloperName = 'Promotion' WITH USER_MODE LIMIT 1000]) {
                if (!offersOf.containsKey(i.vlocity_cmt__PromotionId__c)) offersOf.put(i.vlocity_cmt__PromotionId__c, new List<String>());
                if (i.vlocity_cmt__ProductId__r.Name != null) offersOf.get(i.vlocity_cmt__PromotionId__c).add(i.vlocity_cmt__ProductId__r.Name);
            }
            for (vlocity_cmt__Promotion__c p : [SELECT Id, Name, vlocity_cmt__Code__c, vlocity_cmt__Description__c, vlocity_cmt__EffectiveStartDate__c, vlocity_cmt__EffectiveEndDate__c FROM vlocity_cmt__Promotion__c WHERE vlocity_cmt__IsActive__c = true AND RecordType.DeveloperName = 'Promotion' AND (vlocity_cmt__EffectiveStartDate__c = null OR vlocity_cmt__EffectiveStartDate__c <= :promoNow) AND (vlocity_cmt__EffectiveEndDate__c = null OR vlocity_cmt__EffectiveEndDate__c >= :promoNow) WITH USER_MODE ORDER BY Name LIMIT 200]) {
                List<String> offers = offersOf.containsKey(p.Id) ? offersOf.get(p.Id) : new List<String>();
                Boolean fits = false; for (String o : offers) if (onQuote.contains(o)) fits = true;
                rows.add(new Map<String, Object>{ 'name' => p.Name, 'code' => p.vlocity_cmt__Code__c, 'description' => p.vlocity_cmt__Description__c, 'offers' => offers, 'from' => p.vlocity_cmt__EffectiveStartDate__c == null ? null : p.vlocity_cmt__EffectiveStartDate__c.date(),
                    'until' => p.vlocity_cmt__EffectiveEndDate__c == null ? null : p.vlocity_cmt__EffectiveEndDate__c.date(), 'onQuote' => fits });
            }
        } else if (k == 'templates') {
            if (ctx != null) for (Map<String, Object> t : EsmHarnessEsm.svc.templates(ctx, null)) {
                List<String> products = new List<String>();
                if (t.get('products') instanceof List<Object>) for (Object p : (List<Object>) t.get('products')) products.add(String.valueOf(((Map<String, Object>) p).get('name')));
                rows.add(new Map<String, Object>{ 'name' => t.get('name'), 'category' => t.get('category'), 'description' => t.get('description'), 'products' => products, 'monthly' => t.get('recurring'), 'oneTime' => t.get('oneTime') });
            }
        } else if (k == 'discounts') {
            if (String.isNotBlank(quoteId)) {
                Map<String, Object> r = read(quoteId, 'Quote_Discounts', new Map<String, Object>(), null, null);
                Object data = ((Map<String, Object>) r.get('result')).get('data');
                if (data instanceof Map<String, Object> && ((Map<String, Object>) data).get('rows') instanceof List<Object>) rows.addAll((List<Object>) ((Map<String, Object>) data).get('rows'));
            } else {
                for (vlocity_cmt__QuoteDiscount__c d : [SELECT Name, vlocity_cmt__QuoteId__c, vlocity_cmt__QuoteId__r.Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c
                                                        WHERE vlocity_cmt__QuoteId__r.OwnerId = :me WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 50])
                    rows.add(new Map<String, Object>{ 'name' => d.Name, 'quoteId' => d.vlocity_cmt__QuoteId__c, 'quoteName' => d.vlocity_cmt__QuoteId__r.Name, 'approval' => d.vlocity_cmt__ApprovalStatus__c,
                        'status' => d.vlocity_cmt__ApprovalStatus__c == 'Approved' ? 'Approved' : d.vlocity_cmt__ApprovalStatus__c == 'Rejected' ? 'Rejected' : d.vlocity_cmt__ApprovalStatus__c == null ? 'Not sent for approval' : 'Waiting for approval' });
            }
        }
        return new Map<String, Object>{ 'kind' => k, 'rows' => rows, 'count' => rows.size(), 'onQuote' => String.isNotBlank(quoteId) };
    }

    /** An offer's filterable attributes (as ESM marks them) and their allowed values: { "Access speed" => [100 Mbps, 1 Gbps, 10 Gbps] }. */
    @TestVisible static Map<String, List<String>> filterable(String jsonAttribute) {
        Map<String, List<String>> out = new Map<String, List<String>>();
        if (String.isBlank(jsonAttribute)) return out;
        Object parsed;
        try { parsed = JSON.deserializeUntyped(jsonAttribute); } catch (Exception e) { return out; }
        if (!(parsed instanceof Map<String, Object>)) return out;
        for (Object cat : ((Map<String, Object>) parsed).values()) {
            if (!(cat instanceof List<Object>)) continue;
            for (Object o : (List<Object>) cat) {
                if (!(o instanceof Map<String, Object>)) continue;
                Map<String, Object> a = (Map<String, Object>) o;
                if (a.get('attributefilterable__c') != true || a.get('ishidden__c') == true) continue;
                String label = String.valueOf(a.get('attributedisplayname__c')).trim();
                if (label.length() > 1) label = label.substring(0, 1).toUpperCase() + label.substring(1).toLowerCase();   // "Contract Term" and "Contract term" are one filter
                List<String> values = new List<String>();
                Object rt = a.get('attributeRunTimeInfo');
                if (rt instanceof Map<String, Object> && ((Map<String, Object>) rt).get('values') instanceof List<Object>)
                    for (Object v : (List<Object>) ((Map<String, Object>) rt).get('values')) if (v instanceof Map<String, Object>) values.add(String.valueOf(((Map<String, Object>) v).get('value')));
                if (values.isEmpty() && a.get('value__c') != null) values.add(String.valueOf(a.get('value__c')));
                if (String.isNotBlank(label) && label != 'null' && !values.isEmpty()) out.put(label, values);
            }
        }
        return out;
    }

    /** The settings of an offer and their allowed values, so a form offers them to choose (nothing to type). */
    public static Map<String, Object> settingsOf(String offer) {
        List<Object> out = new List<Object>();
        if (String.isNotBlank(offer)) {
            List<Product2> ps = [SELECT Id FROM Product2 WHERE Name = :offer.trim() AND IsActive = true WITH USER_MODE LIMIT 1];
            if (!ps.isEmpty()) for (EsmCwSettings.Setting st : EsmCwSettings.of(ps[0].Id)) if (st.values.size() > 1)
                out.add(new Map<String, Object>{ 'label' => st.label, 'values' => st.values, 'default' => st.defaultValue });
        }
        return new Map<String, Object>{ 'offer' => offer, 'settings' => out };
    }

    /** What a form can offer to choose from on this quote: its offers and components, quote groups, towns and access types, with how many sites each. */
    public static Map<String, Object> choices(String quoteId) {
        List<Object> offers = new List<Object>(), components = new List<Object>(), cities = new List<Object>(), access = new List<Object>();
        if (String.isBlank(quoteId)) return new Map<String, Object>{ 'offers' => offers, 'components' => components, 'cities' => cities, 'access' => access, 'groups' => new List<Object>() };
        for (AggregateResult ar : [SELECT Product2.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY Product2.Name ORDER BY Product2.Name LIMIT 200])
            offers.add(new Map<String, Object>{ 'name' => ar.get('n'), 'lines' => ar.get('c') });
        for (AggregateResult ar : [SELECT Product2.Name n, COUNT(Id) c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c != null WITH USER_MODE GROUP BY Product2.Name ORDER BY Product2.Name LIMIT 200])
            components.add(new Map<String, Object>{ 'name' => ar.get('n'), 'lines' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__City__c n, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__City__c != null WITH USER_MODE GROUP BY vlocity_cmt__City__c ORDER BY vlocity_cmt__City__c LIMIT 200])
            cities.add(new Map<String, Object>{ 'name' => ar.get('n'), 'sites' => ar.get('c') });
        for (AggregateResult ar : [SELECT vlocity_cmt__BroadbandConnectionType__c n, COUNT(Id) c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE GROUP BY vlocity_cmt__BroadbandConnectionType__c LIMIT 50])
            access.add(new Map<String, Object>{ 'name' => ar.get('n') == null ? 'Not checked' : ar.get('n'), 'sites' => ar.get('c') });
        Map<String, Object> st = sites(quoteId, '');
        return new Map<String, Object>{ 'offers' => offers, 'components' => components, 'cities' => cities, 'access' => access, 'groups' => st.get('groups'), 'total' => st.get('total') };
    }

    static Map<String, Object> ask(String quoteId, String text, Object selection) {
        // a question about the person's quotes in general ("which of my quotes…", "across all quotes"), even from a quote: answered across them
        if (String.isNotBlank(text) && Pattern.matches('(?is).*\\b((my|all|other|our) (enterprise )?quotes|across (all |my )?(the )?quotes|every quote|each quote)\\b.*', text)) return EsmHarnessGeneral.answer(quoteId, text);
        Integer selected = selection instanceof List<Object> ? ((List<Object>) selection).size() : 0;
        Map<String, Object> u = EsmHarnessUnderstand.understand(text, selected);
        // nothing the workspace does fits: answered from what the org holds for the person (other quotes, customers, catalogue, templates, how to)
        if (u.get('capability') == null) return EsmHarnessGeneral.answer(quoteId, text);
        // with no quote open, an action about one quote cannot run: the question is answered across the person's quotes instead
        if (String.isBlank(quoteId) && !QUOTE_FREE.contains(String.valueOf(u.get('capability')))) return EsmHarnessGeneral.answer(quoteId, text);
        // a price asked about an offer that is on this quote, for sites or groups on it, or "due to" / "on this quote": answered from the quote
        // (what it costs there), not from the catalogue (what a new one would cost)
        if (String.isNotBlank(quoteId) && u.get('capability') == 'Price_Offer') {
            Map<String, Object> ins = mapOf(u.get('inputs'));
            String offerWords = str(ins.get('offer'));
            String place = placeNamed(quoteId, text);
            Boolean aboutQuote = place != null || Pattern.matches('(?is).*\\b(due to|on (the|this) quote|in (the|this) quote|on the quote|currently|so far|we are paying|it costs us)\\b.*', text);
            if (offerWords != null && aboutQuote) {
                Integer onQuote = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND Product2.Name LIKE :('%' + offerWords.replace('%', '') + '%') WITH USER_MODE];
                if (onQuote > 0) {
                    EsmHarness.Capability pc = EsmHarness.capabilities().get('Price_Build');
                    Map<String, Object> pin = new Map<String, Object>{ 'offer' => offerWords };
                    if (place != null) pin.put('places', place);
                    u = new Map<String, Object>{ 'capability' => pc.name, 'label' => pc.label, 'kind' => pc.kind, 'inputs' => pin };
                }
            }
        }
        // a quick add that names a site or quote group on the quote ("add Business Internet to Leeds Boar Lane"): it goes on that place,
        // prepared as Add an offer to sites, never on the quote itself
        if (String.isNotBlank(quoteId) && u.get('capability') == 'Quick_Add_Offer') {
            String place = placeNamed(quoteId, text);
            if (place != null) {
                Map<String, Object> ins = mapOf(u.get('inputs')).clone();
                ins.remove('placement'); ins.put('sites', place);
                EsmHarness.Capability ac = EsmHarness.capabilities().get('Add_Offer_To_Sites');
                u = new Map<String, Object>{ 'capability' => ac.name, 'label' => ac.label, 'kind' => ac.kind, 'inputs' => ins };
                Map<String, Object> r = prepare(quoteId, ac.name, new Map<String, Object>{ 'inputs' => ins, 'request' => text }, selection);
                r.put('understood', u);
                return r;
            }
        }
        // an offer named for sites named: prepared as a change at once (review, apply, open in the working cart), the same as every change;
        // Add products opens only when something is left to pick
        if (String.isNotBlank(quoteId) && u.get('capability') == 'Add_Offer_To_Sites') {
            Map<String, Object> ai = mapOf(u.get('inputs'));
            if (str(ai.get('offer')) != null && str(ai.get('sites')) != null) {
                Map<String, Object> r = prepare(quoteId, 'Add_Offer_To_Sites', new Map<String, Object>{ 'inputs' => ai, 'request' => text }, selection);
                r.put('understood', u);
                return r;
            }
        }
        // adding products or a template to sites: Add products opens with what was understood already selected; the rest is picked there
        if (String.isNotBlank(quoteId) && ADD_ROUTE.contains(String.valueOf(u.get('capability')))) {
            Map<String, Object> r = addProducts(quoteId, mapOf(u.get('inputs')), selection, text);
            r.put('understood', u);
            return r;
        }
        Map<String, Object> r = u.get('kind') == 'Read'
            ? read(quoteId, (String) u.get('capability'), (Map<String, Object>) u.get('inputs'), selection, text)
            : prepare(quoteId, (String) u.get('capability'), new Map<String, Object>{ 'inputs' => u.get('inputs'), 'request' => text }, selection);
        r.put('understood', u);
        return r;
    }

    /** The sites or quote groups on the quote named in the words (longest names first), as "A, B"; null when none is named. */
    @TestVisible static String placeNamed(String quoteId, String text) {
        if (String.isBlank(text)) return null;
        String t = ' ' + text.toLowerCase().replaceAll('[^a-z0-9]+', ' ') + ' ';
        List<String> names = new List<String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Name, vlocity_cmt__Title__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE LIMIT 2000])
            names.add(m.vlocity_cmt__Title__c == null ? m.Name : m.vlocity_cmt__Title__c);
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 200]) names.add(g.Name);
        List<String> hit = new List<String>();
        for (String n : names) {
            String k = ' ' + n.toLowerCase().replaceAll('[^a-z0-9]+', ' ').trim() + ' ';
            if (k.trim().length() > 3 && t.contains(k) && !hit.contains(n)) hit.add(n);
        }
        return hit.isEmpty() ? null : String.join(hit, ', ');
    }

    /** What can be asked without a quote open: the catalogue, comparisons, process insight and starting a deal. */
    static final Set<String> QUOTE_FREE = new Set<String>{ 'Compare_Offers', 'Compare_Templates', 'Price_Offer', 'Find_Offers', 'Find_Promotions', 'Find_Templates', 'Process_Insights', 'Start_Deal' };
    /**
     * The Simple view of one offer line (Ankit's configuration panel): its product structure with prices, each setting with the values
     * ESM allows and the one it has, and the totals. Read only: a change is prepared and applied through Change a setting.
     */
    @TestVisible static Map<String, Object> simple(String quoteId, String lineId) {
        QuoteLineItem root = [SELECT Id, Product2Id, Product2.Name, Product2.Description, vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c,
            vlocity_cmt__RootItemId__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c, vlocity_cmt__QuoteMemberId__r.Name, Quantity
            FROM QuoteLineItem WHERE Id = :lineId AND QuoteId = :quoteId WITH USER_MODE];
        List<QuoteLineItem> lines = new List<QuoteLineItem>{ root };
        for (QuoteLineItem l : [SELECT Id, Product2Id, Product2.Name, vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, Quantity
            FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c = :root.vlocity_cmt__RootItemId__c AND vlocity_cmt__ParentItemId__c != null
            AND vlocity_cmt__QuoteMemberId__c = :root.vlocity_cmt__QuoteMemberId__c AND vlocity_cmt__QuoteGroupId__c = :root.vlocity_cmt__QuoteGroupId__c WITH USER_MODE ORDER BY vlocity_cmt__LineNumber__c LIMIT 60]) lines.add(l);
        List<Object> structure = new List<Object>(), settings = new List<Object>();
        Set<String> seen = new Set<String>();
        Decimal rec = 0, one = 0;
        for (QuoteLineItem l : lines) {
            Map<String, Object> vals = new Map<String, Object>();
            if (String.isNotBlank(l.vlocity_cmt__AttributeSelectedValues__c)) try { vals = (Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c); } catch (Exception e) { }
            Decimal r = l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c, o = l.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : l.vlocity_cmt__EffectiveOneTimeTotal__c;
            if (l.Id == root.Id) { rec = r; one = o; }
            structure.add(new Map<String, Object>{ 'name' => l.Product2.Name, 'root' => l.Id == root.Id, 'monthly' => r, 'oneTime' => o, 'quantity' => l.Quantity });
            for (EsmCwSettings.Setting st : EsmHarnessEsm.svc.settingsOf(l.Product2Id)) {
                if (st.values == null || st.values.size() < 2 || seen.contains(st.label) || st.label.equalsIgnoreCase('Tangible')) continue;
                seen.add(st.label);
                settings.add(new Map<String, Object>{ 'code' => st.code, 'label' => st.label, 'values' => st.values, 'value' => vals.get(st.code) == null ? st.defaultValue : String.valueOf(vals.get(st.code)),
                    'product' => l.Product2.Name, 'onRoot' => l.Id == root.Id });
            }
        }
        String placedOn = root.vlocity_cmt__QuoteGroupId__c != null ? root.vlocity_cmt__QuoteGroupId__r.Name : root.vlocity_cmt__QuoteMemberId__c != null ? (root.vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c == null ? root.vlocity_cmt__QuoteMemberId__r.Name : root.vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c) : null;
        return new Map<String, Object>{ 'lineId' => root.Id, 'offer' => root.Product2.Name, 'description' => root.Product2.Description, 'sites' => placedOn, 'groupId' => root.vlocity_cmt__QuoteGroupId__c,
            'structure' => structure, 'settings' => settings, 'monthly' => rec, 'oneTime' => one };
    }

    static final Set<String> CATALOGUE = new Set<String>{ 'Find_Offers', 'Find_Promotions', 'Find_Templates' };
    static final Set<String> ADD_ROUTE = new Set<String>{ 'Add_Offer_To_Sites', 'Apply_Template' };
    /** What a request to add products names, found on the quote and in the catalogue: the offer or template, the promotion and the sites. */
    @TestVisible static Map<String, Object> addProducts(String quoteId, Map<String, Object> inputs, Object selection, String text) {
        EsmHarness.Context c = context(quoteId, selection, text);
        List<Object> productIds = new List<Object>(), templates = new List<Object>(), promotionIds = new List<Object>(), memberIds = new List<Object>(), groupIds = new List<Object>();
        List<String> found = new List<String>(), missing = new List<String>();
        String offerName = null;
        if (String.isNotBlank(str(inputs.get('offer')))) {
            Map<String, Object> o = safe(new EsmHA_Ground(), 'offer', new Map<String, Object>{ 'quoteId' => quoteId, 'offer' => inputs.get('offer'), 'hint' => inputs.get('settings') }, c);
            if (o.get('id') != null && o.get('questions') == null) { productIds.add(o.get('id')); offerName = str(o.get('name')); found.add(offerName); } else missing.add('the offer "' + inputs.get('offer') + '"');
        }
        if (String.isNotBlank(str(inputs.get('template')))) {
            Map<String, Object> t = safe(new EsmHA_Manage(), 'template', new Map<String, Object>{ 'quoteId' => quoteId, 'template' => inputs.get('template') }, c);
            if (t.get('id') != null && t.get('questions') == null) { templates.add(new Map<String, Object>{ 'id' => t.get('id'), 'name' => t.get('name') }); found.add('the template ' + t.get('name')); } else missing.add('the template "' + inputs.get('template') + '"');
        }
        if (String.isNotBlank(str(inputs.get('promotion')))) {
            Map<String, Object> p = safe(new EsmHA_Ground(), 'promotion', new Map<String, Object>{ 'promotion' => inputs.get('promotion'), 'offer' => offerName }, c);
            if (p.get('id') != null) { promotionIds.add(p.get('id')); found.add('the promotion ' + p.get('name')); } else missing.add('the promotion "' + inputs.get('promotion') + '"');
        }
        String sitesLabel = null;
        if (String.isNotBlank(str(inputs.get('sites'))) || selection != null) {
            Map<String, Object> st = safe(new EsmHA_Ground(), 'sites', new Map<String, Object>{ 'quoteId' => quoteId, 'sites' => inputs.get('sites') }, c);
            // "the Retail store sites": try again with the group or town alone
            String plain = str(inputs.get('sites')) == null ? null : str(inputs.get('sites')).replaceAll('(?i)^(the|all|our)\\s+', '').replaceAll('(?i)\\s+(sites?|locations?|stores?|branches|offices?)$', '').trim();
            if (st.get('questions') != null && String.isNotBlank(plain) && plain != str(inputs.get('sites')))
                st = safe(new EsmHA_Ground(), 'sites', new Map<String, Object>{ 'quoteId' => quoteId, 'sites' => plain }, c);
            if (st.get('questions') == null && (st.get('memberIds') instanceof List<Object> || st.get('groupIds') instanceof List<Object>)) {
                if (st.get('memberIds') instanceof List<Object>) memberIds.addAll((List<Object>) st.get('memberIds'));
                if (st.get('groupIds') instanceof List<Object>) groupIds.addAll((List<Object>) st.get('groupIds'));
                sitesLabel = str(st.get('label'));
            } else missing.add('the sites "' + inputs.get('sites') + '"');
        }
        String settings = str(inputs.get('settings'));
        String reply = 'Add products is open' + (found.isEmpty() ? '' : ' with ' + String.join(found, ', ')) + (sitesLabel == null ? '' : ' for ' + sitesLabel) + '.'
            + (missing.isEmpty() ? '' : ' Pick ' + String.join(missing, ' and ') + ' there: I could not tell which.')
            + (String.isBlank(settings) ? '' : ' Set ' + settings + ' in Configure & price.');
        return new Map<String, Object>{ 'kind' => 'addProducts', 'reply' => reply, 'prefill' => new Map<String, Object>{ 'productIds' => productIds, 'templates' => templates, 'promotionIds' => promotionIds,
            'memberIds' => memberIds, 'groupIds' => groupIds, 'settings' => settings, 'sitesLabel' => sitesLabel } };
    }
    static Map<String, Object> safe(EsmHarness.Adapter a, String op, Map<String, Object> input, EsmHarness.Context c) {
        try { return a.run(op, input, c); } catch (Exception e) { return new Map<String, Object>{ 'questions' => new List<Object>{ e.getMessage() } }; }
    }

    static Map<String, Object> read(String quoteId, String capability, Map<String, Object> inputs, Object selection, String request) {
        // the catalogue asked about on My day (no quote open): read on the price list of the person's latest open quote
        if (String.isBlank(quoteId) && CATALOGUE.contains(capability)) try { quoteId = EsmHA_Answer.host(null); } catch (Exception e) { }
        EsmHarness.Context c = context(quoteId, selection, request);
        Map<String, Object> r = EsmHarness.read(capability, inputs, c);
        // a question keeps what was understood already (the offers to compare, ...), so the answer adds to it and nothing is lost
        if (r != null) {
            if (r.get('inputs') == null && inputs != null) r.put('inputs', inputs);
            if (r.get('capability') == null) r.put('capability', capability);
        }
        return new Map<String, Object>{ 'kind' => 'read', 'result' => r, 'card' => EsmHarnessView.forRead(r) };
    }

    static Map<String, Object> prepare(String quoteId, String capability, Map<String, Object> body, Object selection) {
        Map<String, Object> inputs = new Map<String, Object>(mapOf(body.get('inputs')));
        if (body.get('answers') instanceof Map<String, Object>) inputs.put('answers', body.get('answers'));
        List<Object> remember = body.get('remember') instanceof List<Object> ? new List<Object>((List<Object>) body.get('remember')) : new List<Object>();
        // a follow-up answer keeps what the person asked to remember from the earlier answers of the same change
        if (body.get('replaces') != null) {
            List<ESM_Harness_Run__c> prev = [SELECT Preview__c FROM ESM_Harness_Run__c WHERE Id = :str(body.get('replaces')) WITH USER_MODE];
            if (!prev.isEmpty() && String.isNotBlank(prev[0].Preview__c)) {
                Object pv = ((Map<String, Object>) JSON.deserializeUntyped(prev[0].Preview__c)).get('vars');
                if (pv instanceof Map<String, Object> && ((Map<String, Object>) pv).get('remember') instanceof List<Object>) remember.addAll((List<Object>) ((Map<String, Object>) pv).get('remember'));
            }
        }
        if (!remember.isEmpty()) inputs.put('remember', remember);
        EsmHarness.Context c = context(quoteId, selection, str(body.get('request')));
        Map<String, Object> v = EsmHarness.prepare(capability, inputs, c);
        if (body.get('replaces') != null) EsmHarness.supersede((Id) str(body.get('replaces')), (Id) String.valueOf(v.get('runId')));
        return new Map<String, Object>{ 'kind' => 'change', 'result' => v, 'card' => EsmHarnessView.forRun(v) };
    }

    static EsmHarness.Context context(String quoteId, Object selection, String request) {
        EsmHarness.Context c = new EsmHarness.Context(String.isBlank(quoteId) ? null : quoteId, 'IDE', SURFACE);
        c.request = request;
        if (selection instanceof List<Object> && !((List<Object>) selection).isEmpty()) c.vars.put('selection', selection);
        return c;
    }

    static String action() {
        String uri = RestContext.request.requestURI;
        return uri.substringAfter('/esmharness/v1/').substringBefore('?').substringBefore('/').toLowerCase();
    }
    static void respond(Map<String, Object> out) {
        RestContext.response.addHeader('Content-Type', 'application/json');
        RestContext.response.statusCode = out.containsKey('error') ? 400 : 200;
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(out, true));
    }
    static Map<String, Object> mapOf(Object o) { return o instanceof Map<String, Object> ? (Map<String, Object>) o : new Map<String, Object>(); }
    static String str(Object o) { return o == null ? null : String.valueOf(o); }
}
