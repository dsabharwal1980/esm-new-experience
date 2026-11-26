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
                if (a == 'me') return me();
                if (a == 'views') return EsmHarnessViews.all(params.get('quoteId'));
                if (a == 'people') return EsmHarnessViews.people(params.get('search'));
                if (a == 'options') return EsmHarnessOptions.view(params.get('group'), String.isBlank(params.get('budget')) ? null : Decimal.valueOf(params.get('budget')));
                if (a == 'shares') return EsmHarnessViews.sharesOf((Id) params.get('id'));
                if (a == 'catalog') return new Map<String, Object>{ 'capabilities' => EsmHarness.catalog(null), 'esmAccess' => hasEsmAccess() };
                if (a == 'jobs') return jobs();
                if (a == 'sites') return sites(params.get('quoteId'), params.get('search'));
                if (a == 'choices') return choices(params.get('quoteId'));
                if (a == 'offersearch') return new Map<String, Object>{ 'offers' => String.isBlank(params.get('q')) || params.get('q').trim().length() < 2 ? new List<Object>() : (List<Object>) EsmHarnessEsm.svc.catalogSearch(params.get('quoteId'), params.get('q').trim(), 15) };
                if (a == 'briefing') return briefing(params.get('quoteId'));
                if (a == 'runs') return new Map<String, Object>{ 'runs' => runs(params.get('quoteId'), 10) };
                if (a == 'run') { Map<String, Object> v = runView((Id) params.get('id')); return new Map<String, Object>{ 'result' => v, 'card' => EsmHarnessView.forRun(v) }; }
            } else {
                String quoteId = str(body.get('quoteId'));
                if (a == 'ask') return ask(quoteId, str(body.get('text')), body.get('selection'));
                if (a == 'read') return read(quoteId, str(body.get('capability')), mapOf(body.get('inputs')), body.get('selection'), str(body.get('request')));
                if (a == 'prepare') return prepare(quoteId, str(body.get('capability')), body, body.get('selection'));
                if (a == 'plan') return EsmHarnessDocument.plan(quoteId, body);
                if (a == 'options') {
                    List<Object> vals = body.get('values') instanceof List<Object> ? (List<Object>) body.get('values') : new List<Object>();
                    return EsmHarnessOptions.prepare(quoteId, str(body.get('capability')), mapOf(body.get('inputs')), str(body.get('vary')), vals, context(quoteId, body.get('selection'), str(body.get('request'))));
                }
                if (a == 'chooseoption') return EsmHarnessOptions.choose(str(body.get('group')), (Id) str(body.get('runId')), new EsmHarness.Context(quoteId, 'IDE', SURFACE));
                if (a == 'prep') return EsmHarnessPrep.run(String.isBlank(quoteId) ? null : (Id) quoteId);
                if (a == 'saveview') return EsmHarnessViews.save(quoteId, str(body.get('name')), str(body.get('capability')), body.get('inputs'), body.get('shareWith'), body.get('allQuotes') == true);
                if (a == 'shareview') { List<String> w = new List<String>(); if (body.get('with') instanceof List<Object>) for (Object x : (List<Object>) body.get('with')) w.add(String.valueOf(x)); return EsmHarnessViews.shareWith((Id) str(body.get('id')), w); }
                if (a == 'removeview') { EsmHarnessViews.remove((Id) str(body.get('id'))); return new Map<String, Object>{ 'ok' => true }; }
                if (a == 'saveartifact') return EsmHarnessViews.saveArtifact(quoteId, String.isBlank(str(body.get('id'))) ? null : (Id) str(body.get('id')), str(body.get('name')), body.get('widgets'), body.get('allQuotes') == true);
                if (a == 'openview') {
                    Map<String, Object> r = EsmHarnessViews.recipe((Id) str(body.get('id')));
                    // an artifact with several widgets: each one read again, live
                    if (r.get('widgets') instanceof List<Object>) {
                        List<Object> ws = new List<Object>();
                        for (Object o : (List<Object>) r.get('widgets')) { Map<String, Object> w = (Map<String, Object>) o;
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
        // the defined quote checks that flag something
        for (Quote q : quotes.values()) {
            try {
                Map<String, Object> at = EsmHarnessEsm.svc.attention(q.Id);
                if (at.get('items') instanceof List<Object>) for (Object o : (List<Object>) at.get('items')) {
                    Map<String, Object> m = (Map<String, Object>) o;
                    items.add(item(q, 'attention', str(m.get('title')), null, null, m.get('ask') == null ? 'What needs attention?' : str(m.get('ask')), null));
                    count(things, q.Id);
                }
            } catch (Exception e) { }
        }
        List<Object> mine = new List<Object>();
        for (Quote q : quotes.values()) mine.add(new Map<String, Object>{ 'id' => q.Id, 'name' => q.Name, 'status' => q.Status, 'account' => q.Opportunity?.Account?.Name,
            'modified' => q.LastModifiedDate, 'monthly' => hasEsmAccess() ? q.get('vlocity_cmt__EffectiveRecurringTotal__c') : null, 'things' => things.containsKey(q.Id) ? things.get(q.Id) : 0,
            'nextStep' => q.Opportunity?.NextStep, 'closeDate' => q.Opportunity?.CloseDate, 'expires' => q.ExpirationDate });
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
        Integer sites = int(ov.get('sites')), notChecked = int(ov.get('notChecked')), lines = int(ov.get('rootLines')), carts = int(ov.get('openCarts')),
            rules = ov.get('ruleMessages') instanceof List<Object> ? ((List<Object>) ov.get('ruleMessages')).size() : int(ov.get('ruleMessages')), pending = int(ov.get('pendingDiscounts'));
        List<Object[]> steps = new List<Object[]>{
            new Object[]{ 'Sites', sites > 0, sites == 0 ? 'No sites yet' : (notChecked > 0 ? notChecked + ' without an access check' : sites + ' sites') },
            new Object[]{ 'Offers', lines > 0, lines == 0 ? 'No offers yet' : lines + ' offer lines' },
            new Object[]{ 'Prices', lines > 0 && carts == 0 && rules == 0, carts > 0 ? carts + ' working cart' + (carts == 1 ? '' : 's') + ' not applied' : rules > 0 ? rules + ' rule message' + (rules == 1 ? '' : 's') : 'Priced' },
            new Object[]{ 'Approvals', lines > 0 && pending == 0, pending > 0 ? pending + ' discount' + (pending == 1 ? '' : 's') + ' waiting' : 'Nothing waiting' },
            new Object[]{ 'Orders', false, 'Create final orders' } };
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
        for (ESM_Harness_Run__c r : [SELECT Id, Capability__c, Status__c, Decision__c, Caller__c, Preview__c, CreatedDate, CreatedBy.Name, Option_Group__c, Option_Label__c FROM ESM_Harness_Run__c
                                     WHERE Quote__c = :quoteId WITH USER_MODE ORDER BY CreatedDate DESC LIMIT :n]) {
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
        Integer selected = selection instanceof List<Object> ? ((List<Object>) selection).size() : 0;
        Map<String, Object> u = EsmHarnessUnderstand.understand(text, selected);
        if (u.get('capability') == null) return new Map<String, Object>{ 'reply' => u.get('reply') };
        Map<String, Object> r = u.get('kind') == 'Read'
            ? read(quoteId, (String) u.get('capability'), (Map<String, Object>) u.get('inputs'), selection, text)
            : prepare(quoteId, (String) u.get('capability'), new Map<String, Object>{ 'inputs' => u.get('inputs'), 'request' => text }, selection);
        r.put('understood', u);
        return r;
    }

    static Map<String, Object> read(String quoteId, String capability, Map<String, Object> inputs, Object selection, String request) {
        EsmHarness.Context c = context(quoteId, selection, request);
        Map<String, Object> r = EsmHarness.read(capability, inputs, c);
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
