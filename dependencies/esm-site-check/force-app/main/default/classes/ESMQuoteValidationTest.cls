@isTest
private class ESMQuoteValidationTest {

    class Reader implements ESMQuoteValidation.ItemReader {
        public Map<String, Object> read(String cartId, String rootLineId) {
            Id child = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c != null LIMIT 1].Id;
            return new Map<String, Object>{ 'result' => new Map<String, Object>{ 'messages' => new List<Object>{
                new Map<String, Object>{ 'messageId' => child + '|x', 'bundleId' => rootLineId, 'code' => '204', 'severity' => 'ERROR', 'message' => 'Required attribute missing for Installation.' } } } };
        }
    }

    class FailingReader implements ESMQuoteValidation.ItemReader {
        public Map<String, Object> read(String cartId, String rootLineId) { throw new ESMIntentCore.ToolException('boom'); }
    }

    static Quote q;
    static QuoteLineItem root;
    static vlocity_cmt__QuoteMember__c site;

    static void setup() {
        Account a = new Account(Name = 'Val Test');
        insert a;
        Opportunity o = new Opportunity(Name = 'Val', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        q = new Quote(Name = 'Val Quote', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        site = new vlocity_cmt__QuoteMember__c(Name = 'Val Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location');
        insert site;
        Product2 p = new Product2(Name = 'Val Offer', IsActive = true);
        Product2 c = new Product2(Name = 'Val Install', IsActive = true);
        insert new List<Product2>{ p, c };
        PricebookEntry pe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 30, IsActive = true);
        PricebookEntry ce = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = c.Id, UnitPrice = 0, IsActive = true);
        insert new List<PricebookEntry>{ pe, ce };
        root = new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pe.Id, Product2Id = p.Id, Quantity = 1, UnitPrice = 30, vlocity_cmt__LineNumber__c = '0001', vlocity_cmt__QuoteMemberId__c = site.Id);
        insert root;
        insert new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = ce.Id, Product2Id = c.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__LineNumber__c = '0001.0001', vlocity_cmt__ParentItemId__c = 'x', vlocity_cmt__QuoteMemberId__c = site.Id);
    }

    @isTest
    static void validatesStoresAndReports() {
        setup();
        ESMQuoteValidation.reader = new Reader();
        ESMQuoteValidation.busyOverride = false;
        Test.startTest();
        Database.executeBatch(new ESMQuoteValidation(q.Id, null, new List<Id>{ site.Id }, null), 10);
        Test.stopTest();
        Map<String, Object> s = ESMQuoteValidation.summary(q.Id);
        System.assertEquals(1, s.get('errors'));
        System.assertEquals(1, s.get('sitesWithErrors'));
        ESMIntentQuoteErrors.Request er = new ESMIntentQuoteErrors.Request();
        er.quoteId = q.Id;
        er.includeWarnings = true;
        ESMIntentResult e = ESMIntentQuoteErrors.run(new List<ESMIntentQuoteErrors.Request>{ er })[0];
        System.assert(e.success, e.message);
        System.assert(e.message.contains('1 error'), e.message);
        // re-validate with a reader that fails: the site gets a READ_FAILED error, old results replaced
        ESMQuoteValidation.reader = new FailingReader();
        ESMQuoteValidation.validateLines(q.Id, new List<Id>{ root.Id }, 'r2');
        System.assertEquals(1, [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :q.Id AND Code__c = 'READ_FAILED']);
    }

    @isTest
    static void okRowsWaitAndTools() {
        setup();
        ESMQuoteValidation.reader = new NoMessages();
        ESMQuoteValidation.validateLines(q.Id, new List<Id>{ root.Id }, 'r1');
        System.assertEquals(0, ESMQuoteValidation.summary(q.Id).get('errors'));
        System.assertEquals(1, [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Severity__c = 'OK']);
        // while ESM is busy nothing is validated (the batch re-schedules itself; skipped in tests)
        ESMQuoteValidation.busyOverride = true;
        ESMQuoteValidation w = new ESMQuoteValidation(q.Id, new List<Id>{ root.Id }, null, '707000000000001AAA');
        Database.QueryLocator ql = w.start(null);
        System.assertEquals(0, Database.query(ql.getQuery()).size(), 'deferred while ESM is busy');
        w.finish(null);
        ESMQuoteValidation.busyOverride = null;
        ESMQuoteValidation.esmBusy(q.Id, '707000000000001AAA');
        ESMQuoteValidation.esmBusy(q.Id, 'a0T000000000001AAA');
        ESMQuoteValidation.busyOverride = false;
        // tools
        ESMIntentValidateQuote.Request vr = new ESMIntentValidateQuote.Request();
        vr.quoteId = q.Id;
        Test.startTest();
        System.assert(ESMIntentValidateQuote.run(new List<ESMIntentValidateQuote.Request>{ vr })[0].success);
        vr.groupNames = 'No Such Group';
        System.assertEquals(false, ESMIntentValidateQuote.run(new List<ESMIntentValidateQuote.Request>{ vr })[0].success);
        Test.stopTest();
        ESMIntentQuoteErrors.Request er = new ESMIntentQuoteErrors.Request();
        er.quoteId = q.Id;
        System.assert(ESMIntentQuoteErrors.run(new List<ESMIntentQuoteErrors.Request>{ er })[0].success);
    }

    @isTest
    static void missingSitesAreErrors() {
        setup();
        vlocity_cmt__QuoteMember__c empty = new vlocity_cmt__QuoteMember__c(Name = 'Empty Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location');
        insert empty;
        ESMQuoteValidation.reader = new NoMessages();
        ESMQuoteValidation.busyOverride = false;
        Test.startTest();
        Database.executeBatch(new ESMQuoteValidation(q.Id, null, new List<Id>{ site.Id, empty.Id }, 'a0T000000000001AAA'), 10);
        Test.stopTest();
        List<ESM_Validation_Result__c> miss = [SELECT SiteName__c FROM ESM_Validation_Result__c WHERE Quote__c = :q.Id AND Code__c = 'NO_LINES_CREATED'];
        System.assertEquals(1, miss.size(), 'only the site without an offer line');
        System.assertEquals('Empty Site', miss[0].SiteName__c);
        System.assertEquals(1, ESMQuoteValidation.summary(q.Id).get('errors'));
        // once that site has an offer line and it is validated, its marker is cleared
        QuoteLineItem other = [SELECT PricebookEntryId, Product2Id FROM QuoteLineItem WHERE Id = :root.Id];
        QuoteLineItem l2 = new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = other.PricebookEntryId, Product2Id = other.Product2Id, Quantity = 1, UnitPrice = 30, vlocity_cmt__QuoteMemberId__c = empty.Id);
        insert l2;
        ESMQuoteValidation.validateLines(q.Id, new List<Id>{ l2.Id }, 'r3');
        System.assertEquals(0, [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :q.Id AND Code__c = 'NO_LINES_CREATED']);
    }

    class FlakyReader implements ESMQuoteValidation.ItemReader {
        Integer calls = 0;
        public Map<String, Object> read(String cartId, String rootLineId) {
            calls++;
            if (calls == 1) throw new ESMIntentCore.ToolException('transient');
            return new Map<String, Object>{ 'result' => new Map<String, Object>{ 'messages' => new List<Object>() } };
        }
    }

    @isTest
    static void retryAndSingleRunGuard() {
        setup();
        ESMQuoteValidation.reader = new FlakyReader();
        ESMQuoteValidation.validateLines(q.Id, new List<Id>{ root.Id }, 'r9');
        System.assertEquals(0, [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :q.Id AND Code__c = 'READ_FAILED'], 'a transient failure is retried');
        ESMQuoteValidation.markRunning(q.Id, 'run1', true);
        System.assert(ESMQuoteValidation.isRunning(q.Id));
        System.assertEquals(true, ESMQuoteValidation.summary(q.Id).get('running'));
        ESMIntentValidateQuote.Request vr = new ESMIntentValidateQuote.Request();
        vr.quoteId = q.Id;
        ESMIntentResult busy = ESMIntentValidateQuote.run(new List<ESMIntentValidateQuote.Request>{ vr })[0];
        System.assert(busy.message.contains('already running'), busy.message);
        ESMQuoteValidation.markRunning(q.Id, 'run1', false);
        System.assertEquals(false, ESMQuoteValidation.isRunning(q.Id));
    }

    @isTest
    static void parsersAndStatus() {
        setup();
        Map<String, Map<String, Decimal>> ov = ESMIntentPriceQuote.parseOverrides(root.Id + ':recurring=4500,onetime=1500');
        System.assertEquals(4500, ov.get(String.valueOf(root.Id)).get('recurring'));
        Boolean bad = false;
        try { ESMIntentPriceQuote.parseOverrides(root.Id + ':foo=1'); } catch (ESMIntentCore.ToolException e) { bad = true; }
        System.assert(bad);
        Map<String, Map<String, String>> la = ESMIntentPriceQuote.parseLineAttributes(root.Id + ':VEPC_ATTR_DOWNLOAD_SPEED=200 Mbps,VEPC_ATTR_CONTRACT_TERM=2 Years');
        System.assertEquals(2, la.get(String.valueOf(root.Id)).size());
        Account a = [SELECT Id, Name FROM Account WHERE Name = 'Val Test'];
        System.assert(ESMIntentStartQuote.status(a, 'Val Quote').success);
        System.assert(ESMIntentStartQuote.status(a, 'Not There').message.contains('not there yet'));
    }

    class NoMessages implements ESMQuoteValidation.ItemReader {
        public Map<String, Object> read(String cartId, String rootLineId) { return new Map<String, Object>{ 'result' => new Map<String, Object>{ 'messages' => new List<Object>() } }; }
    }
}