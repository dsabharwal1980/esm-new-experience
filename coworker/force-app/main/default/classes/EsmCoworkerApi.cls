/**
 * REST bridge between the ESM New Experience screens and the ESM Coworker (runs as the signed-in user).
 *   POST /services/apexrest/esmcoworker/v1/requests        {quoteId, cartId, tab, selection{groupIds,memberIds}, text, agentSessionId, previousRequestId, fileName, fileId}
 *   GET  /services/apexrest/esmcoworker/v1/requests/{id}   status line, reply, proposals
 *   GET  /services/apexrest/esmcoworker/v1/insights?quoteId=  things to check, worked out without the AI
 *   POST /services/apexrest/esmcoworker/v1/requests/{id}/proposals/{pid}/{apply|undo|discard|recheck}  {edits{reason|name}}
 *   POST /services/apexrest/esmcoworker/v1/requests/{id}/proposals/{pid}/state  {state, result}
 */
@RestResource(urlMapping='/esmcoworker/v1/*')
global with sharing class EsmCoworkerApi {

    @HttpPost
    global static void doPost() { respond('POST'); }

    @HttpGet
    global static void doGet() { respond('GET'); }

    public class ApiException extends Exception {}
    @TestVisible static Boolean runInBackground = true;
    /** op → {states it may start from, state while it runs} */
    static final Map<String, List<String>> OPS = new Map<String, List<String>>{
        'apply' => new List<String>{ 'Open,Failed', 'Applying' }, 'undo' => new List<String>{ 'Applied', 'Undoing' },
        'discard' => new List<String>{ 'Open,Stale,Failed', 'Discarding' }, 'recheck' => new List<String>{ 'Open,Stale', 'Checking' } };

    static void respond(String method) {
        RestContext.response.addHeader('Content-Type', 'application/json');
        Map<String, Object> out;
        try {
            List<String> path = new List<String>();
            for (String p : RestContext.request.requestURI.substringAfter('/esmcoworker/v1/').split('/')) if (String.isNotBlank(p)) path.add(p);
            String b = RestContext.request.requestBody == null ? '' : RestContext.request.requestBody.toString();
            Map<String, Object> body = String.isBlank(b) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(b);
            out = route(method, path, body);
        } catch (Exception e) {
            RestContext.response.statusCode = e instanceof ApiException ? 404 : 500;
            out = new Map<String, Object>{ 'error' => e.getMessage() };
        }
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(out));
    }

    static Map<String, Object> route(String method, List<String> path, Map<String, Object> body) {
        if (method == 'POST' && path.size() == 1 && path[0] == 'requests') return createRequest(body);
        if (method == 'POST' && path.size() == 1 && path[0] == 'documents') return createDocument(body);
        if (method == 'POST' && path.size() == 5 && path[0] == 'requests' && path[2] == 'proposals' && path[4] == 'answers') return saveAnswers(path[1], path[3], body);
        if (method == 'POST' && path.size() == 5 && path[0] == 'requests' && path[2] == 'proposals' && path[4] == 'state') return setProposalState(path[1], path[3], body);
        if (method == 'POST' && path.size() == 5 && path[0] == 'requests' && path[2] == 'proposals' && OPS.containsKey(path[4])) return runOp(path[1], path[3], path[4], body);
        if (method == 'GET' && path.size() == 2 && path[0] == 'requests') return view(EsmCoworkerStore.load(path[1]));
        if (method == 'GET' && path.size() == 1 && path[0] == 'insights') return insights(RestContext.request.params.get('quoteId'));
        throw new ApiException('Unknown route');
    }

    @TestVisible static Map<String, Object> createRequest(Map<String, Object> b) {
        String quoteId = (String) b.get('quoteId');
        String text = b.get('text') == null ? '' : String.valueOf(b.get('text')).trim();
        // the start page: no quote yet, the user is creating an Enterprise Quote (with what the customer sent, if attached)
        Boolean start = b.get('start') == true && String.isBlank(quoteId);
        if ((String.isBlank(quoteId) && !start) || String.isBlank(text)) throw new ApiException('quoteId and text are required');
        Quote q = start ? null : [SELECT Id, Name FROM Quote WHERE Id = :quoteId];
        Map<String, Object> ctx = new Map<String, Object>{
            'quoteId' => q == null ? null : q.Id, 'quoteName' => q == null ? null : q.Name, 'tab' => start ? 'start' : b.get('tab'), 'cartId' => b.get('cartId'),
            'selection' => b.get('selection') == null ? new Map<String, Object>() : b.get('selection'),
            'fileName' => b.get('fileName'), 'fileId' => b.get('fileId'), 'start' => start,
            'documentText' => b.get('documentText') == null ? null : String.valueOf(b.get('documentText')).left(6000)
        };
        String session = (String) b.get('agentSessionId');
        // carry what the coworker found earlier in this conversation ("those sites")
        if (b.get('previousRequestId') != null) {
            try {
                ESM_Coworker_Request__c prev = EsmCoworkerStore.load(String.valueOf(b.get('previousRequestId')));
                Map<String, Object> pc = EsmCoworkerStore.context(prev);
                for (String k : new List<String>{ 'foundIds', 'foundLabel', 'eligibilityChecked' }) if (pc.containsKey(k)) ctx.put(k, pc.get(k));
                if (String.isBlank(session)) session = prev.Agent_Session_Id__c;
            } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
        }
        ESM_Coworker_Request__c r = new ESM_Coworker_Request__c(Quote__c = q == null ? null : q.Id, Request_Text__c = text.left(32000), Context__c = JSON.serialize(ctx),
            Status__c = 'Working', Status_Text__c = 'Reading your request…', Agent_Session_Id__c = session);
        insert r;   // the coworker's own request record (ESM_Coworker_Request__c)
        if (runInBackground) System.enqueueJob(new EsmCoworkerTurnJob(r.Id));
        return new Map<String, Object>{ 'requestId' => r.Id, 'status' => 'Working', 'statusText' => r.Status_Text__c };
    }

    /**
     * An attached document: rows parsed in the browser (Excel/CSV) or text read from a PDF. The coworker sorts the sites and maps the
     * wording to the catalog in the background, then shows one plan card. Nothing is created until the user applies it.
     */
    @TestVisible static Map<String, Object> createDocument(Map<String, Object> b) {
        String quoteId = (String) b.get('quoteId');
        String fileName = b.get('fileName') == null ? 'the document' : String.valueOf(b.get('fileName')).left(120);
        List<Object> rows = b.get('rows') instanceof List<Object> ? (List<Object>) b.get('rows') : new List<Object>();
        String text = b.get('text') == null ? null : String.valueOf(b.get('text'));
        if (String.isBlank(quoteId) || (rows.isEmpty() && String.isBlank(text))) throw new ApiException('quoteId and rows or text are required');
        if (rows.size() > 5000) throw new ApiException('The file has more than 5,000 rows; split it into smaller files.');
        Quote q = [SELECT Id, Name FROM Quote WHERE Id = :quoteId];
        ESM_Coworker_Request__c r = new ESM_Coworker_Request__c(Quote__c = q.Id, Request_Text__c = 'Attached ' + fileName, Status__c = 'Working',
            Status_Text__c = String.isNotBlank(text) ? 'Reading ' + fileName + '…' : 'Matching ' + rows.size() + ' rows to the quote…',
            Context__c = JSON.serialize(new Map<String, Object>{ 'quoteId' => q.Id, 'quoteName' => q.Name, 'fileName' => fileName, 'rows' => rows.size(), 'selection' => new Map<String, Object>() }));
        insert r;   // the coworker's own request record (ESM_Coworker_Request__c)
        if (runInBackground) System.enqueueJob(new EsmCoworkerDocJob(r.Id, fileName, rows, text));
        return new Map<String, Object>{ 'requestId' => r.Id, 'status' => 'Working', 'statusText' => r.Status_Text__c };
    }

    /** The user's choices on a document plan card. */
    @TestVisible static Map<String, Object> saveAnswers(String requestId, String pid, Map<String, Object> b) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
        if (p.get('kind') != 'document_plan' || p.get('state') != 'Open') throw new ApiException('Choices can only be changed on an open plan.');
        Map<String, Object> answers = b.get('answers') instanceof Map<String, Object> ? (Map<String, Object>) b.get('answers') : new Map<String, Object>();
        Map<String, Object> pl = EsmCwDocument.answer((Map<String, Object>) p.get('payload'), answers);
        EsmCoworkerStore.updateProposal(r.Id, pid, new Map<String, Object>{ 'payload' => pl, 'facts' => EsmCwDocument.facts(pl) }, null);
        return view(EsmCoworkerStore.load(r.Id));
    }

    /** The user clicked Apply, Undo, Discard or Re-check on a card: ESM does the work in the background, as the user. */
    @TestVisible static Map<String, Object> runOp(String requestId, String pid, String op, Map<String, Object> body) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        Map<String, Object> p = EsmCoworkerStore.proposal(r, pid);
        String state = String.valueOf(p.get('state'));
        if (op == 'apply' && p.get('kind') != 'document_plan' && isStale(p, stamp(r.Quote__c))) throw new ApiException('The quote changed since this was prepared. Re-check it first.');
        if (op == 'apply' && p.get('kind') == 'document_plan' && EsmCwDocument.openQuestions((Map<String, Object>) p.get('payload')) > 0) throw new ApiException('Answer the open choices first.');
        if (!OPS.get(op)[0].split(',').contains(state)) throw new ApiException('Cannot ' + op + ' a proposal that is ' + state + '.');
        Map<String, Object> patch = new Map<String, Object>{ 'state' => OPS.get(op)[1] };
        // the user may edit the drafted reason or the group name before applying
        if (op == 'apply' && body.get('edits') instanceof Map<String, Object>) {
            Map<String, Object> pl = (Map<String, Object>) p.get('payload');
            Map<String, Object> edits = (Map<String, Object>) body.get('edits');
            if (p.get('kind') == 'discount' && edits.get('reason') != null) ((Map<String, Object>) pl.get('def')).put('reason', String.valueOf(edits.get('reason')).left(4000));
            if (p.get('kind') == 'group' && edits.get('name') != null) pl.put('name', String.valueOf(edits.get('name')).left(80));
            patch.put('payload', pl);
        }
        EsmCoworkerStore.updateProposal(r.Id, pid, patch, null);
        if (runInBackground) System.enqueueJob(new EsmCoworkerApplyJob(r.Id, pid, op));
        return view(EsmCoworkerStore.load(r.Id));
    }

    /** Fingerprint of the quote's lines and discounts; a proposal prepared on another fingerprint is out of date. */
    public static Map<String, Object> stamp(String quoteId) {
        AggregateResult l = [SELECT MAX(SystemModstamp) m, COUNT(Id) n FROM QuoteLineItem WHERE QuoteId = :quoteId];
        AggregateResult d = [SELECT MAX(SystemModstamp) m, COUNT(Id) n FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId];
        return new Map<String, Object>{ 'quoteStamp' => String.valueOf(l.get('m')) + '|' + l.get('n') + '|' + String.valueOf(d.get('m')) + '|' + d.get('n') };
    }
    static Boolean isStale(Map<String, Object> p, Map<String, Object> current) {
        if (p.get('kind') == 'document_plan') return false;  // a plan works on site lists and offers, ESM prices it when applied
        return p.get('state') == 'Open' && p.get('quoteStamp') != null && p.get('quoteStamp') != current.get('quoteStamp');
    }

    @TestVisible static Map<String, Object> view(ESM_Coworker_Request__c r) {
        List<Object> ps = EsmCoworkerStore.proposals(r);
        if (!ps.isEmpty()) {
            Map<String, Object> now = stamp(r.Quote__c);
            for (Object o : ps) { Map<String, Object> p = (Map<String, Object>) o; p.put('stale', isStale(p, now)); }
        }
        return new Map<String, Object>{
            'requestId' => r.Id, 'name' => r.Name, 'status' => r.Status__c, 'statusText' => r.Status_Text__c, 'reply' => r.Reply__c,
            'agentSessionId' => r.Agent_Session_Id__c, 'proposals' => ps, 'ms' => r.Ms__c,
            'result' => String.isBlank(r.Result__c) ? null : JSON.deserializeUntyped(r.Result__c)
        };
    }

    @TestVisible static Map<String, Object> setProposalState(String requestId, String pid, Map<String, Object> b) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        String state = (String) b.get('state');
        if (!new Set<String>{ 'Open', 'Applied', 'Discarded', 'Undone', 'Stale' }.contains(state)) throw new ApiException('Unknown state ' + state);
        List<Object> ps = EsmCoworkerStore.proposals(r);
        Boolean found = false;
        for (Object o : ps) {
            Map<String, Object> p = (Map<String, Object>) o;
            if (p.get('id') == pid) { p.put('state', state); if (b.containsKey('result')) p.put('result', b.get('result')); p.put('changedAt', System.now().getTime()); found = true; }
        }
        if (!found) throw new ApiException('Proposal not found');
        update new ESM_Coworker_Request__c(Id = r.Id, Proposals__c = JSON.serialize(ps));
        return view(EsmCoworkerStore.load(r.Id));
    }

    /** What needs attention on the quote, without the AI: counts only. */
    /**
     * "To check" on a quote: worked out without the AI, from the ESM Coworker Check settings (Setup > Custom Metadata Types).
     * Each active setting counts locations, quote lines, quote discounts or quote groups of this quote that match its condition,
     * says so in its own words, and names the screen (and filter) that shows them.
     */
    @TestVisible static List<ESM_Coworker_Check__mdt> checksOverride;
    static final Map<String, List<String>> SOURCES = new Map<String, List<String>>{
        'Locations' => new List<String>{ 'vlocity_cmt__QuoteMember__c', 'vlocity_cmt__QuoteId__c', '' },
        'Quote lines' => new List<String>{ 'QuoteLineItem', 'QuoteId', ' AND vlocity_cmt__ParentItemId__c = null' },
        'Quote discounts' => new List<String>{ 'vlocity_cmt__QuoteDiscount__c', 'vlocity_cmt__QuoteId__c', '' },
        'Quote groups' => new List<String>{ 'vlocity_cmt__QuoteGroup__c', 'vlocity_cmt__QuoteId__c', '' } };
    static final Pattern FIELD_TOKEN = Pattern.compile('\\{([A-Za-z0-9_.]+)\\}');
    static final Pattern COMPARE = Pattern.compile('^\\s*([A-Za-z0-9_.]+)\\s*(>=|<=|!=|>|<|=)\\s*([A-Za-z0-9_.]+)\\s*$');

    public static Map<String, Object> insights(String quoteId) {
        if (String.isBlank(quoteId)) throw new ApiException('quoteId is required');
        List<Object> items = new List<Object>();
        List<ESM_Coworker_Check__mdt> checks = checksOverride != null ? checksOverride : [SELECT DeveloperName, MasterLabel, Source__c, Condition__c, Mode__c, Compare__c, Title__c, Ask__c, Screen__c, Screen_Filter__c
            FROM ESM_Coworker_Check__mdt WHERE Active__c = true ORDER BY Order__c, DeveloperName LIMIT 20];
        for (ESM_Coworker_Check__mdt c : checks) {
            try { items.addAll(runCheck(quoteId, c)); }
            catch (Exception e) { System.debug(LoggingLevel.WARN, 'Check ' + c.DeveloperName + ' skipped: ' + e.getMessage()); }
            if (items.size() >= 10) break;
        }
        return new Map<String, Object>{ 'count' => items.size(), 'items' => items };
    }

    @TestVisible static List<Object> runCheck(String quoteId, ESM_Coworker_Check__mdt c) {
        List<String> src = SOURCES.get(c.Source__c);
        if (src == null) return new List<Object>();
        // a condition with OR is bracketed; one without stays at the top level, where Salesforce allows "Id NOT IN (SELECT ...)"
        String cond = String.isBlank(c.Condition__c) ? '' : c.Condition__c.trim();
        Boolean hasOr = Pattern.compile('(?i)\\sOR\\s').matcher(cond.replaceAll('\\([^()]*\\)', '')).find();
        String condSql = src[1] + ' = :quoteId' + src[2] + (cond == '' ? '' : ' AND ' + (hasOr ? '(' + cond + ')' : cond));
        Map<String, Object> binds = new Map<String, Object>{ 'quoteId' => quoteId };
        Map<String, Object> screen = new Map<String, Object>{ 'screen' => screenKey(c.Screen__c),
            'filter' => String.isBlank(c.Screen_Filter__c) ? null : JSON.deserializeUntyped(c.Screen_Filter__c) };
        List<Object> out = new List<Object>();
        if (c.Mode__c != 'One per record') {
            Integer n = Database.countQueryWithBinds('SELECT COUNT() FROM ' + src[0] + ' WHERE ' + condSql, binds, AccessLevel.USER_MODE);
            if (n == 0) return out;
            Map<String, Object> item = new Map<String, Object>{ 'key' => c.DeveloperName, 'count' => n,
                'title' => fill(c.Title__c, null, n, null), 'ask' => fill(c.Ask__c, null, n, null) };
            item.putAll(screen);
            out.add(item);
            return out;
        }
        // one item per record: the wording can use any field in braces; an optional comparison of two number fields
        Set<String> fields = new Set<String>{ 'Id', 'Name' };
        for (String t : new List<String>{ c.Title__c, c.Ask__c }) if (t != null) { Matcher m = FIELD_TOKEN.matcher(t); while (m.find()) if (m.group(1) != 'n' && m.group(1) != 'diff') fields.add(m.group(1)); }
        Matcher cm = String.isBlank(c.Compare__c) ? null : COMPARE.matcher(c.Compare__c);
        if (cm != null && cm.matches()) { fields.add(cm.group(1)); fields.add(cm.group(3)); } else cm = null;
        for (SObject r : Database.queryWithBinds('SELECT ' + String.join(new List<String>(fields), ', ') + ' FROM ' + src[0] + ' WHERE ' + condSql + ' LIMIT 50', binds, AccessLevel.USER_MODE)) {
            Decimal diff = null;
            if (cm != null) {
                Decimal a = num(r.get(cm.group(1))), b = num(r.get(cm.group(3)));
                if (!compare(a, cm.group(2), b)) continue;
                diff = a - b;
            }
            Map<String, Object> item = new Map<String, Object>{ 'key' => c.DeveloperName + ':' + r.Id, 'count' => diff == null ? 1 : Integer.valueOf(diff),
                'title' => fill(c.Title__c, r, 1, diff), 'ask' => fill(c.Ask__c, r, 1, diff) };
            item.putAll(screen);
            out.add(item);
        }
        return out;
    }

    static String screenKey(String s) { return s == 'Location tab' ? 'locations' : s == 'Summary tab' ? 'summary' : s == 'Discounts' ? 'discounts' : 'none'; }
    static Decimal num(Object o) { return o == null ? 0 : Decimal.valueOf(String.valueOf(o)); }
    static Boolean compare(Decimal a, String op, Decimal b) {
        return op == '>' ? a > b : op == '<' ? a < b : op == '>=' ? a >= b : op == '<=' ? a <= b : op == '=' ? a == b : a != b;
    }
    @TestVisible static String fill(String text, SObject r, Integer n, Decimal diff) {
        if (String.isBlank(text)) return null;
        String out = text.replace('{n}', String.valueOf(n));
        if (diff != null) out = out.replace('{diff}', String.valueOf(diff.intValue()));
        if (r != null) {
            Matcher m = FIELD_TOKEN.matcher(out);
            List<String> found = new List<String>();
            while (m.find()) found.add(m.group(1));
            for (String f : found) {
                Object v;
                try { v = r.get(f); } catch (Exception e) { v = null; }
                out = out.replace('{' + f + '}', v == null ? '' : (v instanceof Decimal ? String.valueOf(((Decimal) v).stripTrailingZeros().toPlainString()) : String.valueOf(v)));
            }
        }
        return out;
    }
}
