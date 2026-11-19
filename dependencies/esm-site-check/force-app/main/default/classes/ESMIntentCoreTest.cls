@isTest
private class ESMIntentCoreTest {

    public class StubInvoker implements ESMIntentCore.ActionInvoker {
        public Map<String, Object> response = new Map<String, Object>();
        public String lastAction;
        public Map<String, Object> invoke(String actionName, Map<String, Object> params) {
            lastAction = actionName;
            return response;
        }
    }

    public class StubIp implements ESMIntentCore.IpRunner {
        public Map<String, Object> response = new Map<String, Object>();
        public Map<String, Object> run(String ipName, Map<String, Object> input) {
            return response;
        }
    }

    @isTest
    static void settingsLoad() {
        ESMIntentCore.Settings s = ESMIntentCore.settings();
        System.assertNotEquals(null, s);
        System.assert(s.siteChunkSize > 0);
        System.assertEquals(s, ESMIntentCore.settings());
    }

    @isTest
    static void actionErrorAndInvoke() {
        StubInvoker inv = new StubInvoker();
        inv.response = new Map<String, Object>{ 'error' => 'bad input' };
        ESMIntentCore.invoker = inv;
        Map<String, Object> out = ESMIntentCore.invokeAction('B2BCmexGetGroupsInvocable', null);
        System.assertEquals('bad input', ESMIntentCore.actionError(out));
        System.assertEquals(null, ESMIntentCore.actionError(new Map<String, Object>{ 'error' => null }));
    }

    @isTest
    static void jobGuard() {
        StubInvoker inv = new StubInvoker();
        inv.response = new Map<String, Object>{ 'status' => 'success', 'asyncJobFound' => true, 'esmAsyncJobIds' => new List<Object>{ 'J1' } };
        ESMIntentCore.invoker = inv;
        ESMIntentCore.JobInfo info = ESMIntentCore.checkJobs('0Q0000000000001');
        System.assertEquals(true, info.running);
        System.assertEquals('J1', info.jobIds[0]);
        Boolean blocked = false;
        try {
            ESMIntentCore.assertNoRunningJob('0Q0000000000001');
        } catch (ESMIntentCore.ToolException e) {
            blocked = e.getMessage().startsWith('BLOCKED');
        }
        System.assert(blocked);

        inv.response = new Map<String, Object>{ 'status' => 'success', 'asyncJobFound' => false, 'apexBatchJobIds' => 'B1' };
        ESMIntentCore.assertNoRunningJob('0Q0000000000001');
        System.assertEquals(false, ESMIntentCore.checkJobs('0Q0000000000001').running);
    }

    public class ThrowingInvoker implements ESMIntentCore.ActionInvoker {
        public Map<String, Object> invoke(String actionName, Map<String, Object> params) {
            throw new ESMIntentCore.ToolException('Script-thrown exception');
        }
    }

    @isTest
    static void jobGuardFallback() {
        ESMIntentCore.invoker = new ThrowingInvoker();
        ESMIntentCore.JobInfo info = ESMIntentCore.checkJobs('0Q0000000000001AAA');
        System.assertEquals('fallback', info.status);
        System.assertEquals(false, info.running);
        ESMIntentCore.assertNoRunningJob('0Q0000000000001AAA');
    }

    @isTest
    static void ipRunner() {
        StubIp ip = new StubIp();
        ip.response = new Map<String, Object>{ 'ok' => true };
        ESMIntentCore.ipRunner = ip;
        System.assertEquals(true, ESMIntentCore.runIp('X', null).get('ok'));
        ip.response = new Map<String, Object>{ 'success' => false, 'result' => new Map<String, Object>{ 'error' => 'boom' } };
        Boolean failed = false;
        try {
            ESMIntentCore.runIp('X', new Map<String, Object>());
        } catch (ESMIntentCore.ToolException e) {
            failed = e.getMessage() == 'boom';
        }
        System.assert(failed);
    }

    @isTest
    static void tokens() {
        String t = ESMIntentCore.previewToken('i', 'q', 'p');
        ESMIntentCore.verifyToken(t, 'i', 'q', 'p');
        Integer errors = 0;
        try { ESMIntentCore.verifyToken(null, 'i', 'q', 'p'); } catch (ESMIntentCore.ToolException e) { errors++; }
        try { ESMIntentCore.verifyToken(t, 'i', 'q', 'changed'); } catch (ESMIntentCore.ToolException e) { errors++; }
        System.assertEquals(2, errors);
    }

    @isTest
    static void helpers() {
        System.assertEquals(3, ESMIntentCore.splitIds('a, b;c').size());
        System.assertEquals(0, ESMIntentCore.splitIds('').size());
        for (String m : new List<String>{ 'BLOCKED x', 'previewToken', 'pricebook', 'required', 'insufficient access', 'other' }) {
            System.assertNotEquals(null, ESMIntentCore.suggestFix(m));
        }
        System.assertEquals(null, ESMIntentCore.suggestFix(null));
        Boolean notFound = false;
        try {
            ESMIntentCore.loadQuote('0Q0000000000001AAA');
        } catch (Exception e) {
            notFound = true;
        }
        System.assert(notFound);
    }

    class SlackMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            System.assert(req.getEndpoint().startsWith('callout:ESM_Slack_Webhook'));
            System.assert(req.getBody().contains('Done: test') || req.getBody().contains('rolled back'), req.getBody());
            HttpResponse r = new HttpResponse();
            r.setStatusCode(200);
            r.setBody('ok');
            return r;
        }
    }

    class FailedJob implements FinalizerContext {
        public Id getAsyncApexJobId() { return null; }
        public String getRequestId() { return 'r'; }
        public ParentJobResult getResult() { return ParentJobResult.UNHANDLED_EXCEPTION; }
        public Exception getException() { return new ESMIntentCore.ToolException('FAILED: boom'); }
    }

    @isTest
    static void slackNotifierAndFailureNotice() {
        ESMSlackNotifier.botOverride = false; // this test covers the webhook path
        ESMSlackNotifier.isConfigured(); // reads the org setting (placeholder or real address)
        ESMSlackNotifier.configuredOverride = false;
        ESMIntentCore.notify('Not sent', 'webhook off', null); // nothing is queued when not configured
        ESMSlackNotifier.botOverride = false; // webhook path
        ESMSlackNotifier.configuredOverride = true;
        Test.setMock(HttpCalloutMock.class, new SlackMock());
        Test.startTest();
        ESMIntentCore.notify('Done: test', 'All <good> & done', null);
        new ESMBackgroundRunner.FailureNotice('Applying a discount', null, false).execute(new FailedJob());
        Test.stopTest();
        String m = ESMSlackNotifier.message('Done: test', 'a <b>', null);
        System.assert(m.contains('&lt;b&gt;'), m);
    }

    @isTest
    static void siteFileNeedsStreetAndCityOrZip() {
        ESMSiteParser.ParseResult p = ESMSiteParser.parse('name,street,city,state,zip\nOK,1 Main,Austin,TX,73301\nNo Street,,Austin,TX,73301\nNo Town,2 Main,,TX,\n', null);
        System.assertEquals(1, p.valid.size());
        System.assertEquals(2, p.invalid.size());
        System.assertEquals('Missing street address', p.invalid[0].error);
        System.assertEquals('Missing city or postal code', p.invalid[1].error);
    }

    @isTest
    static void loadQuoteByIdOrName() {
        Account a = new Account(Name = 'UC8 Lookup Acct');
        insert a;
        Opportunity o = new Opportunity(Name = 'UC8 Lookup', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        Quote q1 = new Quote(Name = 'Acme Retail 60 sites (UC-8 Test)', OpportunityId = o.Id);
        Quote q2 = new Quote(Name = 'Acme Retail 5 sites (UC-8 Test)', OpportunityId = o.Id);
        insert new List<Quote>{ q1, q2 };
        System.assertEquals(q1.Id, ESMIntentCore.loadQuote(q1.Id).Id);
        System.assertEquals(q1.Id, ESMIntentCore.loadQuote('Acme Retail 60 sites').Id, 'partial name with one match');
        System.assertEquals(q2.Id, ESMIntentCore.loadQuote('acme retail 5 sites (uc-8 test) quote').Id, 'exact name, any case, trailing "quote"');
        for (String bad : new List<String>{ 'Acme Retail', 'No Such Quote 123', '', '0Q0000000000001AAA' }) {
            Boolean failed = false;
            try { ESMIntentCore.loadQuote(bad); } catch (ESMIntentCore.ToolException e) { failed = true; }
            System.assert(failed, bad);
        }
    }

    class SlackBotMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse r = new HttpResponse();
            r.setStatusCode(200);
            String ep = req.getEndpoint();
            if (ep.contains('users.lookupByEmail')) r.setBody('{"ok":true,"user":{"id":"U123"}}');
            else r.setBody('{"ok":true,"channel":"C999","ts":"1700000000.000100"}');
            return r;
        }
    }

    @isTest
    static void slackBotDmAndThread() {
        Id noMemberUser = [SELECT Id FROM User WHERE ESM_Slack_Member_Id__c = null LIMIT 1].Id; // the running user may have a real member id
        Test.setMock(HttpCalloutMock.class, new SlackBotMock());
        System.assertEquals('U123', ESMSlackNotifier.lookupUser('x@example.com'), 'Slack user found by e-mail');
        System.assertEquals('U123', ESMSlackNotifier.slackUserFor(noMemberUser, 'a+b@example.com'), 'found via e-mail when no member id is set');
        Account a = new Account(Name = 'UC8 Slack Acct');
        insert a;
        Opportunity o = new Opportunity(Name = 'UC8 Slack', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        Quote q = new Quote(Name = 'UC8 Slack Quote', OpportunityId = o.Id);
        insert q;
        ESMSlackNotifier.botOverride = true;
        Test.setMock(HttpCalloutMock.class, new SlackBotMock());
        Test.startTest();
        ESMIntentCore.notify('Done: test job', 'Discount applied', q.Id);
        Test.stopTest();
        System.assertEquals('C999|1700000000.000100', [SELECT ESM_Slack_Thread__c FROM Quote WHERE Id = :q.Id].ESM_Slack_Thread__c, 'thread remembered per quote');
        List<Object> b = ESMSlackNotifier.blocks('Failed: x', 'why', 'Q', 'https://x', true, 'ctx');
        System.assertEquals(3, b.size());
    }
}