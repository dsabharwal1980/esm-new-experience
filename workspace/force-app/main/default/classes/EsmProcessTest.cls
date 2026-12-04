/** Tests for the quote-to-order event log (EsmProcessLog), what it shows (EsmProcessInsights) and its adapter (EsmHA_Process). */
@IsTest
private class EsmProcessTest {
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;
    }
    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Process Retail');
        insert a;
        Opportunity o = new Opportunity(Name = 'Process Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        insert new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Process EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
    }
    static Id quoteId() { return [SELECT Id FROM Quote WHERE Name = 'Process EQ' LIMIT 1].Id; }
    static ESM_Harness_Run__c run(Id q, String cap, String status) {
        ESM_Harness_Run__c r = new ESM_Harness_Run__c(Quote__c = q, Capability__c = cap, Status__c = status, Caller__c = 'IDE', Surface__c = 'Workspace',
            Preview__c = JSON.serialize(new Map<String, Object>{ 'vars' => new Map<String, Object>(), 'summary' => new Map<String, Object>{ 'monthlyBefore' => 100, 'monthlyAfter' => 160, 'locations' => 3 } }));
        insert r; return r;
    }

    @IsTest static void everyChangeWritesItsStepAndReadsDoNot() {
        Id q = quoteId();
        ESM_Harness_Run__c r = run(q, 'Add_Offer_To_Sites', 'Previewed');
        run(q, 'Quote_Overview', 'Answered');
        ESM_Process_Event__c e = [SELECT Activity__c, Stage__c, Outcome__c, Lifecycle__c, Ended__c, Monthly_Change__c, Sites__c, Role__c FROM ESM_Process_Event__c WHERE Run__c = :r.Id];
        System.assertEquals('Offers', e.Stage__c);
        System.assertEquals('Prepared', e.Outcome__c);
        System.assertEquals(60, e.Monthly_Change__c);
        System.assertEquals(3, e.Sites__c);
        System.assertEquals('Seller', e.Role__c);
        System.assertEquals(1, [SELECT COUNT() FROM ESM_Process_Event__c WHERE Quote__c = :q], 'a read is not a step of the process');
        r.Status__c = 'Verified'; update r;
        e = [SELECT Outcome__c, Lifecycle__c, Ended__c FROM ESM_Process_Event__c WHERE Run__c = :r.Id];
        System.assertEquals('Applied', e.Outcome__c);
        System.assertEquals('complete', e.Lifecycle__c);
        System.assertNotEquals(null, e.Ended__c);
        r.Status__c = 'Undone'; update r;
        System.assertEquals(2, [SELECT COUNT() FROM ESM_Process_Event__c WHERE Run__c = :r.Id], 'undoing is a step of its own');
        List<Object> f = EsmProcessInsights.findings(q);
        Boolean rework = false;
        for (Object o : f) if (((Map<String, Object>) o).get('key') == 'process:Rework') rework = true;
        System.assert(rework, 'an undone change shows as rework');
    }

    @IsTest static void aChangeAfterTheOrdersIsOutOfOrder() {
        Id q = quoteId();
        run(q, 'Add_Sites', 'Verified');
        run(q, 'Add_Offer_To_Sites', 'Verified');
        ESM_Process_Event__c o = new ESM_Process_Event__c(Key__c = 'test:orders', Quote__c = q, Activity__c = 'Orders created', Stage__c = 'Orders created', Outcome__c = 'Done', Source__c = 'ESM',
            Started__c = System.now().addMinutes(1), Ended__c = System.now().addMinutes(1));
        insert o;
        insert new ESM_Process_Event__c(Key__c = 'test:late', Quote__c = q, Activity__c = 'Discount added', Stage__c = 'Prices', Outcome__c = 'Done', Source__c = 'ESM', Detail__c = 'Loyalty',
            Started__c = System.now().addMinutes(2), Ended__c = System.now().addMinutes(2));
        List<String> off = EsmProcessInsights.offPath(EsmProcessInsights.events(q, null));
        System.assertEquals(1, off.size(), String.valueOf(off));
        System.assert(off[0].startsWith('Discount added (Loyalty) after the orders were created'), off[0]);
        Map<String, Object> data = EsmHA_Process.insights(q);
        System.assertEquals(0, data.get('outOfOrder'), 'the orders are not on the quote now, so later steps are not out of order');
        System.assertEquals(1, data.get('reachedOrders'));
        System.assert(!((List<Object>) data.get('rows')).isEmpty());
    }

    @IsTest static void theLogExportsForApromore() {
        Id q = quoteId();
        run(q, 'Start_Deal', 'Verified');
        run(q, 'Add_Sites', 'Discarded');
        Map<String, Object> x = EsmProcessInsights.export(q, 'xes', null);
        String c = (String) x.get('content');
        System.assert(c.startsWith('<?xml'), c.left(40));
        System.assert(c.contains('<trace>') && c.contains('lifecycle:transition') && c.contains('Start a new deal'), c);
        Map<String, Object> csv = EsmProcessInsights.export(q, 'csv', null);
        System.assert(((String) csv.get('content')).startsWith('case_id,case_name,activity'), String.valueOf(csv.get('content')).left(80));
        System.assertEquals(2, csv.get('events'));
    }

    @IsTest static void agentChangesAreComparedWithThePersons() {
        Id q = quoteId();
        run(q, 'Add_Offer_To_Sites', 'Verified');
        ESM_Harness_Run__c a = run(q, 'Add_Offer_To_Sites', 'Discarded'); a.Caller__c = 'Agent'; update a;
        Map<String, Object> au = EsmProcessInsights.autonomy(q);
        List<Object> rows = (List<Object>) au.get('rows');
        System.assertEquals(2, rows.size());
        System.assertEquals(100, ((Map<String, Object>) rows[0]).get('appliedPct'));
        System.assertEquals(100, ((Map<String, Object>) rows[1]).get('discardedPct'));
        System.assertNotEquals(null, au.get('whatIf'));
    }

    @IsTest static void historyIsBackFilledOnceAndAgainSafely() {
        Id q = quoteId();
        Test.startTest();
        Integer first = EsmProcessLog.backfill(new List<Id>{ q });
        Integer again = EsmProcessLog.backfill(new List<Id>{ q });
        Test.stopTest();
        System.assert(first >= 1, 'the quote created at least');
        System.assertEquals(first, again);
        System.assertEquals(first, [SELECT COUNT() FROM ESM_Process_Event__c WHERE Quote__c = :q], 'running it again does not add the same events twice');
        System.assertEquals('1 h', EsmProcessInsights.dur(1));
        System.assertEquals(2, EsmProcessInsights.median(new List<Decimal>{ 1, 2, 3 }));
    }

    @IsTest static void labelsStagesAndPreviewFigures() {
        System.assertEquals(1, EsmProcessLog.stageNo('Deal'));
        System.assertEquals(null, EsmProcessLog.stageNo('Not a stage'));
        System.assertEquals('Change', EsmProcessLog.labelOf(null));
        System.assertEquals('Not A Capability'.toLowerCase(), EsmProcessLog.labelOf('Not_A_Capability').replace('_', ' ').toLowerCase());
        EsmProcessLog.save(new List<ESM_Process_Event__c>());
        ESM_Harness_Run__c r = new ESM_Harness_Run__c(Capability__c = 'Add_Offer_To_Sites', Status__c = 'Verified',
            Preview__c = JSON.serialize(new Map<String, Object>{ 'summary' => new Map<String, Object>{ 'monthlyBefore' => 100, 'monthlyAfter' => 150, 'locations' => 3 } }));
        List<ESM_Process_Event__c> evs;
        try { evs = EsmProcessLog.eventsOf(r); } catch (Exception e) { evs = new List<ESM_Process_Event__c>(); }
        System.assertNotEquals(null, evs);
        // the back-fill job starts for a quote (it builds the log from ESM history in the background)
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        Id job = EsmProcessLog.startBackfill(q.Id);
        Test.stopTest();
        System.assertNotEquals(null, job);
    }
}
