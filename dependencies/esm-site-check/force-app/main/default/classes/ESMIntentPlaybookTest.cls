@isTest
private class ESMIntentPlaybookTest {

    static String step(Id quoteId) {
        ESMIntentPlaybook.Request r = new ESMIntentPlaybook.Request();
        r.quoteId = quoteId;
        ESMIntentResult res = ESMIntentPlaybook.run(new List<ESMIntentPlaybook.Request>{ r })[0];
        System.assert(res.success, res.message);
        return String.valueOf(((Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(res.resultJson)).get('quote')).get('step'));
    }

    @isTest
    static void sectionsTopicsAndJourney() {
        ESMIntentPlaybook.testText = '## overview\nJourney.\nGolden rules:\n- preview then commit\n## sites\nAdd sites.\n## qualify\nQualify.\n## group\nGroup.\n## configure\nConfigure.\n## validate\nValidate.\n## proposal\nProposal.\n## orders\nOrders.';
        // topics
        ESMIntentPlaybook.Request r = new ESMIntentPlaybook.Request();
        ESMIntentResult ov = ESMIntentPlaybook.run(new List<ESMIntentPlaybook.Request>{ r })[0];
        System.assert(ov.success, ov.message);
        r.topic = 'orders';
        String body = String.valueOf(((Map<String, Object>) JSON.deserializeUntyped(ESMIntentPlaybook.run(new List<ESMIntentPlaybook.Request>{ r })[0].resultJson)).get('playbook'));
        System.assert(body.contains('Orders.') && body.contains('Golden rules'), body);
        r.topic = 'all';
        System.assert(ESMIntentPlaybook.run(new List<ESMIntentPlaybook.Request>{ r })[0].success);
        r.topic = 'nope';
        System.assertEquals(false, ESMIntentPlaybook.run(new List<ESMIntentPlaybook.Request>{ r })[0].success);

        // journey position
        Account a = new Account(Name = 'UC8 Playbook Acct', vlocity_cmt__Status__c = 'Active', vlocity_cmt__Active__c = 'Yes');
        insert a;
        Opportunity o = new Opportunity(Name = 'UC8 PB', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        Quote q = new Quote(Name = 'UC8 PB Quote', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        Test.startTest();
        System.assertEquals('sites', step(q.Id));
        vlocity_cmt__QuoteMember__c m = new vlocity_cmt__QuoteMember__c(Name = 'PB Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location');
        insert m;
        System.assertEquals('qualify', step(q.Id));
        delete m;
        m = new vlocity_cmt__QuoteMember__c(Name = 'PB Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__ServiceabilityLastCheckedDate__c = Datetime.now());
        insert m;
        System.assertEquals('group', step(q.Id));
        insert new vlocity_cmt__QuoteGroup__c(Name = 'Fiber', vlocity_cmt__QuoteId__c = q.Id);
        System.assertEquals('configure', step(q.Id));
        Product2 p = new Product2(Name = 'PB Offer', IsActive = true);
        insert p;
        PricebookEntry pe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 10, IsActive = true);
        insert pe;
        QuoteLineItem l = new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pe.Id, Product2Id = p.Id, Quantity = 1, UnitPrice = 10, vlocity_cmt__QuoteMemberId__c = m.Id);
        insert l;
        System.assertEquals('validate', step(q.Id));
        insert new ESM_Validation_Result__c(Quote__c = q.Id, RootLineId__c = l.Id, Severity__c = 'OK', CheckedAt__c = Datetime.now().addHours(1));
        System.assertEquals('proposal', step(q.Id));
        Test.stopTest();
    }
}