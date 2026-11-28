/** Tests for the workflows around a quote (EsmWorkflows, EsmHA_Workflow): blueprints, stand-in and API connector, answers, results, governance. */
@IsTest
private class EsmWorkflowsTest {
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;
    }
    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Workflow Retail');
        insert a;
        Opportunity o = new Opportunity(Name = 'Workflow Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Workflow EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Leeds Store', vlocity_cmt__Title__c = 'Leeds Store', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Leeds', vlocity_cmt__PostalCode__c = 'LS1 1AA'),
            new vlocity_cmt__QuoteMember__c(Name = 'York Store', vlocity_cmt__Title__c = 'York Store', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'York', vlocity_cmt__PostalCode__c = 'YO1 1AA', vlocity_cmt__BroadbandConnectionType__c = 'Copper'),
            new vlocity_cmt__QuoteMember__c(Name = 'Hull Store', vlocity_cmt__Title__c = 'Hull Store', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Hull', vlocity_cmt__PostalCode__c = 'HU1 1AA', vlocity_cmt__BroadbandConnectionType__c = 'Fiber') };
    }
    static Id quoteId() { return [SELECT Id FROM Quote WHERE Name = 'Workflow EQ' LIMIT 1].Id; }
    static Map<String, Object> answer(Id wid, Id taskId, String status, Map<String, Object> a) {
        return EsmWorkflows.updateFrom(new Map<String, Object>{ 'workflowId' => wid, 'tasks' => new List<Object>{ new Map<String, Object>{ 'taskId' => taskId, 'status' => status, 'answer' => a, 'by' => 'test' } } });
    }

    @IsTest static void aSurveyComesBackAsAccessResultsToApply() {
        Id q = quoteId();
        Map<String, Object> pv = EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Site survey' });
        System.assertEquals(2, pv.get('count'), 'the unchecked and the copper site, not the fibre one');
        Map<String, Object> started = EsmWorkflows.start(q, pv, null);
        System.assertEquals('Waiting on field team', started.get('status'));
        System.assertEquals(2, started.get('tasks'));
        ESM_Workflow__c w = EsmWorkflows.load((Id) started.get('workflowId'));
        System.assertEquals('Stand-in', w.Channel__c);
        Map<String, Object> v;
        for (ESM_Workflow_Task__c k : w.Tasks__r) v = answer(w.Id, k.Id, 'Done', new Map<String, Object>{ 'access' => 'Fiber' });
        System.assertEquals('Completed', v.get('status'));
        Map<String, Object> next = (Map<String, Object>) v.get('next');
        System.assertEquals('Record_Access_Result', next.get('capability'));
        // the result as a change: preview, apply, check, undo
        EsmHA_Workflow a = new EsmHA_Workflow();
        EsmHarness.Context ctx = new EsmHarness.Context(q, 'IDE', 'Test');
        Map<String, Object> inputs = (Map<String, Object>) next.get('inputs');
        Map<String, Object> ap = a.run('accessPreview', new Map<String, Object>{ 'results' => inputs.get('results') }, ctx);
        System.assertEquals(2, ap.get('count'));
        Map<String, Object> rec = a.run('recordAccess', new Map<String, Object>{ 'preview' => ap }, ctx);
        System.assertEquals(true, a.run('verifyAccess', new Map<String, Object>{ 'recorded' => rec }, ctx).get('ok'));
        System.assertEquals(3, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q AND vlocity_cmt__BroadbandConnectionType__c = 'Fiber']);
        a.run('restoreAccess', new Map<String, Object>{ 'recorded' => rec }, ctx);
        System.assertEquals('Copper', [SELECT vlocity_cmt__BroadbandConnectionType__c FROM vlocity_cmt__QuoteMember__c WHERE Name = 'York Store'].vlocity_cmt__BroadbandConnectionType__c);
        System.assert([SELECT COUNT() FROM ESM_Process_Event__c WHERE Quote__c = :q AND Source__c = 'Workflow'] >= 3, 'the workflow is in the event log');
        // a site already surveyed is not suggested again
        System.assertEquals(0, ((List<Object>) a.run('suggestSurvey', new Map<String, Object>{ 'quoteId' => q }, ctx).get('suggestions')).size());
    }

    @IsTest static void theCustomerCompletesTheSitesLeftOut() {
        Id q = quoteId();
        Map<String, Object> row = new Map<String, Object>{ 'site' => 'Cardiff Office', 'street' => '6 Central Square', 'city' => 'Cardiff' };
        ESM_Harness_Run__c r = new ESM_Harness_Run__c(Quote__c = q, Capability__c = 'Add_Sites', Status__c = 'Verified', Caller__c = 'IDE', Inputs__c = JSON.serialize(new Map<String, Object>{ 'group' => 'Site office' }),
            Preview__c = JSON.serialize(new Map<String, Object>{ 'vars' => new Map<String, Object>(), 'summary' => new Map<String, Object>{ 'incomplete' => new List<Object>{ row } } }));
        insert r;
        EsmHA_Workflow a = new EsmHA_Workflow();
        EsmHarness.Context ctx = new EsmHarness.Context(q, 'IDE', 'Test');
        List<Object> sug = (List<Object>) a.run('suggestMissingDetails', new Map<String, Object>{ 'quoteId' => q }, ctx).get('suggestions');
        System.assertEquals(1, sug.size());
        Map<String, Object> pv = EsmWorkflows.preview(q, (Map<String, Object>) ((Map<String, Object>) sug[0]).get('inputs'));
        System.assert(String.valueOf(pv.get('facts')).contains('postcode'), String.valueOf(pv.get('facts')));
        Id wid = (Id) EsmWorkflows.start(q, pv, null).get('workflowId');
        ESM_Workflow__c w = EsmWorkflows.load(wid);
        System.assertEquals('Waiting on customer', w.Status__c);
        Map<String, Object> filled = new Map<String, Object>(row); filled.put('postcode', 'CF10 4UW');
        Map<String, Object> v = answer(wid, w.Tasks__r[0].Id, 'Done', new Map<String, Object>{ 'rows' => new List<Object>{ filled } });
        Map<String, Object> next = (Map<String, Object>) v.get('next');
        System.assertEquals('Add_Sites', next.get('capability'));
        System.assertEquals('Site office', ((Map<String, Object>) next.get('inputs')).get('group'));
        System.assertEquals(1, ((List<Object>) a.run('resultsSites', new Map<String, Object>{ 'quoteId' => q }, ctx).get('suggestions')).size());
        EsmWorkflows.linkResult(wid, r.Id);
        System.assertEquals(0, ((List<Object>) a.run('resultsSites', new Map<String, Object>{ 'quoteId' => q }, ctx).get('suggestions')).size(), 'a result becomes a change once');
        System.assertEquals(0, ((List<Object>) a.run('suggestMissingDetails', new Map<String, Object>{ 'quoteId' => q }, ctx).get('suggestions')).size(), 'chased once');
    }

    @IsTest static void largeQuotesNeedSignOffBeforeOrders() {
        Id q = quoteId();
        EsmHarnessSettings.get().governanceOver = -1;   // every quote is above the threshold here
        EsmHA_Workflow a = new EsmHA_Workflow();
        EsmHarness.Context ctx = new EsmHarness.Context(q, 'IDE', 'Test');
        Map<String, Object> g = a.run('governanceCheck', new Map<String, Object>(), ctx);
        System.assertEquals(false, g.get('ok'));
        System.assert(String.valueOf(g.get('message')).contains('Start the Bid governance workflow'), String.valueOf(g.get('message')));
        Id wid = (Id) EsmWorkflows.start(q, EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Bid governance' }), null).get('workflowId');
        ESM_Workflow__c w = EsmWorkflows.load(wid);
        System.assertEquals(4, w.Tasks__r.size());
        System.assertEquals('Waiting for sign-off', w.Status__c);
        for (Integer i = 0; i < 3; i++) answer(wid, w.Tasks__r[i].Id, 'Done', new Map<String, Object>{ 'decision' => 'Signed off' });
        System.assertEquals(false, a.run('governanceCheck', new Map<String, Object>(), ctx).get('ok'), 'not until all have signed off');
        answer(wid, w.Tasks__r[3].Id, 'Done', new Map<String, Object>{ 'decision' => 'Signed off' });
        System.assertEquals(true, a.run('governanceCheck', new Map<String, Object>(), ctx).get('ok'));
        System.assertEquals(null, EsmWorkflows.nextOf(EsmWorkflows.load(wid)), 'sign-offs do not change the quote');
    }

    @IsTest static void aDeclinedSignOffAndACancelledWorkflowEnd() {
        Id q = quoteId();
        Id wid = (Id) EsmWorkflows.start(q, EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Bid governance' }), null).get('workflowId');
        ESM_Workflow__c w = EsmWorkflows.load(wid);
        for (ESM_Workflow_Task__c k : w.Tasks__r) answer(wid, k.Id, k.Role__c == 'Legal' ? 'Declined' : 'Done', new Map<String, Object>{ 'comment' => 'x' });
        System.assertEquals('Declined', EsmWorkflows.load(wid).Status__c);
        ESM_Harness_Run__c m = new ESM_Harness_Run__c(Quote__c = q, Capability__c = 'Save_Edited_Lines', Status__c = 'Mismatch', Caller__c = 'IDE', Read_Back__c = '{"ok":false,"details":"1 of 2 price adjustments kept"}');
        insert m;
        Map<String, Object> pv = EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Mismatch follow-up' });
        System.assert(String.valueOf(pv.get('facts')).contains('1 of 2 price adjustments kept'), String.valueOf(pv.get('facts')));
        Id mid = (Id) EsmWorkflows.start(q, pv, null).get('workflowId');
        System.assertEquals('With support', EsmWorkflows.load(mid).Status__c);
        EsmWorkflows.cancel(mid);
        System.assertEquals('Cancelled', EsmWorkflows.load(mid).Status__c);
        try { EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Approval escalation' }); System.assert(false); }
        catch (EsmWorkflows.WorkflowException e) { System.assert(e.getMessage().contains('waiting for approval')); }
        try { EsmWorkflows.blueprint('Teleport'); System.assert(false); } catch (EsmWorkflows.WorkflowException e) { System.assert(e.getMessage().contains('Site survey')); }
        System.assertEquals(2, ((List<Object>) new EsmHA_Workflow().run('status', new Map<String, Object>(), new EsmHarness.Context(q, 'IDE', 'Test')).get('rows')).size() - 0);
    }

    @IsTest static void aRecentSurveyWinsInEsmsSiteCheck() {
        Id q = quoteId();
        vlocity_cmt__QuoteMember__c hull = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'Hull Store'];
        vlocity_cmt__QuoteMember__c york = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'York Store'];
        // the field team found copper at Hull last week; York's survey is too old to count
        hull.ESM_Survey_Access__c = 'Copper'; hull.ESM_Surveyed_On__c = Datetime.now().addDays(-7);
        york.ESM_Survey_Access__c = 'None'; york.ESM_Surveyed_On__c = Datetime.now().addDays(-400);
        update new List<vlocity_cmt__QuoteMember__c>{ hull, york };
        // what ESM's writer returns after the supplier said Fiber everywhere
        List<Object> members = new List<Object>{
            new Map<String, Object>{ 'Id' => String.valueOf(hull.Id), 'vlocity_cmt__BroadbandConnectionType__c' => 'Fiber' },
            new Map<String, Object>{ 'Id' => String.valueOf(york.Id), 'vlocity_cmt__BroadbandConnectionType__c' => 'Fiber' } };
        Map<String, Object> out = new Map<String, Object>();
        new EsmSiteSurvey().invokeMethod('keepSurveyed', new Map<String, Object>{ 'MemberIds' => new List<Object>{ String.valueOf(hull.Id), String.valueOf(york.Id) }, 'Members' => members }, out, new Map<String, Object>());
        System.assertEquals(1, out.get('surveyedKept'));
        List<Object> back = (List<Object>) out.get('members');
        System.assertEquals('Copper', ((Map<String, Object>) back[0]).get('vlocity_cmt__BroadbandConnectionType__c'), 'the screen shows the survey');
        System.assertEquals('Fiber', ((Map<String, Object>) back[1]).get('vlocity_cmt__BroadbandConnectionType__c'), 'an old survey does not count');
        System.assertEquals('Copper', [SELECT vlocity_cmt__BroadbandConnectionType__c FROM vlocity_cmt__QuoteMember__c WHERE Id = :hull.Id].vlocity_cmt__BroadbandConnectionType__c);
        // ESM's writer returns the site records themselves: corrected in place
        List<Object> recs = new List<Object>{ new vlocity_cmt__QuoteMember__c(Id = hull.Id, vlocity_cmt__BroadbandConnectionType__c = 'Fiber') };
        EsmSiteSurvey.keepSurveyed(new Map<String, Object>{ 'MemberIds' => new List<Object>{ String.valueOf(hull.Id) }, 'Members' => recs });
        System.assertEquals('Copper', ((vlocity_cmt__QuoteMember__c) recs[0]).vlocity_cmt__BroadbandConnectionType__c);
        // order members are left alone, the ids can come as text, and a bad input never fails ESM's check
        Map<String, Object> o2 = (Map<String, Object>) new EsmSiteSurvey().call('keepSurveyed', new Map<String, Object>{ 'ObjectType' => 'Order', 'MemberIds' => String.valueOf(hull.Id) });
        System.assertEquals(0, o2.get('surveyedKept'));
        System.assertEquals(1, EsmSiteSurvey.idsOf(String.valueOf(hull.Id) + ', not-an-id').size());
        System.assertEquals(0, EsmSiteSurvey.keepSurveyed(new Map<String, Object>{ 'MemberIds' => 42 }).get('surveyedKept'));
        // a site with a survey in force is not suggested for another survey
        for (vlocity_cmt__QuoteMember__c m : EsmWorkflows.surveySites(q, new Map<String, Object>())) System.assertNotEquals(hull.Id, m.Id);
    }

    @IsTest static void recordingASurveyKeepsItAndUndoPutsItBack() {
        Id q = quoteId();
        vlocity_cmt__QuoteMember__c york = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'York Store'];
        EsmHA_Workflow a = new EsmHA_Workflow();
        EsmHarness.Context ctx = new EsmHarness.Context(q, 'IDE', 'Test');
        Map<String, Object> ap = a.run('accessPreview', new Map<String, Object>{ 'results' => JSON.serialize(new List<Object>{ new Map<String, Object>{ 'id' => york.Id, 'access' => 'fibre' } }), 'workflow' => 'WF-1' }, ctx);
        System.assert(String.valueOf(ap.get('facts')).contains('supplier'), String.valueOf(ap.get('facts')));
        Map<String, Object> rec = a.run('recordAccess', new Map<String, Object>{ 'preview' => JSON.deserializeUntyped(JSON.serialize(ap)) }, ctx);
        vlocity_cmt__QuoteMember__c m = [SELECT vlocity_cmt__BroadbandConnectionType__c, ESM_Survey_Access__c, ESM_Survey_Ref__c, ESM_Surveyed_On__c FROM vlocity_cmt__QuoteMember__c WHERE Id = :york.Id];
        System.assertEquals('Fiber', m.vlocity_cmt__BroadbandConnectionType__c);
        System.assertEquals('Fiber', m.ESM_Survey_Access__c);
        System.assert(m.ESM_Survey_Ref__c.startsWith('WF-1'), m.ESM_Survey_Ref__c);
        a.run('restoreAccess', new Map<String, Object>{ 'recorded' => JSON.deserializeUntyped(JSON.serialize(rec)) }, ctx);
        m = [SELECT vlocity_cmt__BroadbandConnectionType__c, ESM_Survey_Access__c, ESM_Surveyed_On__c FROM vlocity_cmt__QuoteMember__c WHERE Id = :york.Id];
        System.assertEquals('Copper', m.vlocity_cmt__BroadbandConnectionType__c);
        System.assertEquals(null, m.ESM_Survey_Access__c);
        System.assertEquals(null, m.ESM_Surveyed_On__c);
    }

    class Tenant implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            System.assert(req.getEndpoint().startsWith('callout:AFOps/workflows'), req.getEndpoint());
            System.assert(req.getBody().contains('esm-site-survey'), req.getBody());
            HttpResponse r = new HttpResponse(); r.setStatusCode(201); r.setBody('{"id":"afo-123"}'); return r;
        }
    }
    @IsTest static void theApiConnectorSendsTheBlueprintAndTakesTheCallback() {
        Id q = quoteId();
        EsmHarnessSettings s = EsmHarnessSettings.get(); s.workflowChannel = 'API'; s.workflowEndpoint = 'AFOps';
        Map<String, Object> pv = EsmWorkflows.preview(q, new Map<String, Object>{ 'blueprint' => 'Site survey', 'sites' => 'York Store' });
        System.assertEquals(1, pv.get('count'));
        Test.setMock(HttpCalloutMock.class, new Tenant());
        Test.startTest();
        Id wid = (Id) EsmWorkflows.start(q, pv, null).get('workflowId');
        Test.stopTest();
        ESM_Workflow__c w = EsmWorkflows.load(wid);
        System.assertEquals('afo-123', w.External_Id__c);
        // the tenant reports back by its own id and the site key
        Map<String, Object> v = EsmWorkflows.updateFrom(new Map<String, Object>{ 'externalId' => 'afo-123', 'tasks' => new List<Object>{ new Map<String, Object>{ 'key' => w.Tasks__r[0].Item_Key__c, 'answer' => new Map<String, Object>{ 'access' => 'None' } } } });
        System.assertEquals('Completed', v.get('status'));
    }
}
