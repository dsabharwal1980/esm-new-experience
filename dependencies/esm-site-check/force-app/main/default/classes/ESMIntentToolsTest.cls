@isTest
private class ESMIntentToolsTest {

    public class Stub implements ESMIntentCore.ActionInvoker {
        public Map<String, Map<String, Object>> responses = new Map<String, Map<String, Object>>();
        public Map<String, Object> invoke(String actionName, Map<String, Object> params) {
            return responses.containsKey(actionName) ? responses.get(actionName) : new Map<String, Object>();
        }
    }

    public class IpStub implements ESMIntentCore.IpRunner {
        public Map<String, Object> run(String ipName, Map<String, Object> input) {
            if (ipName == 'CPQ_StartMassDiscountExpanded') {
                lastDiscountInput = input;
                return new Map<String, Object>{ 'code' => 202, 'asyncProcessId' => 'a0TWs00000TEST1MAJ', 'statusMessage' => 'Job accepted.' };
            }
            return new Map<String, Object>{ 'ok' => true };
        }
    }

    static Map<String, Object> lastDiscountInput;
    static Quote q;
    static vlocity_cmt__QuoteGroup__c grp;
    static List<vlocity_cmt__QuoteMember__c> members;

    static void setup(Boolean withLines) {
        ESMIntentCore.cachedSettings = new ESMIntentCore.Settings();
        ESMIntentCore.cachedSettings.useMockQualification = true;
        ESMMockQualificationService.testRules = new List<ESMMockQualificationService.Rule>();
        ESMMockQualificationService.Rule def = new ESMMockQualificationService.Rule();
        def.name = 'Def'; def.isDefault = true; def.priority = 999; def.addressResult = 'Valid'; def.serviceable = true;
        def.technology = 'Fiber'; def.maxDownload = '1Gbps'; def.maxUpload = '1Gbps'; def.matchField = 'PostalCode'; def.matchType = 'StartsWith'; def.pattern = '';
        ESMMockQualificationService.testRules.add(def);

        Account a = new Account(Name = 'UC8 Tools Test Account', vlocity_cmt__Status__c = 'Active', vlocity_cmt__Active__c = 'Yes');
        insert a;
        Opportunity opp = new Opportunity(Name = 'UC8', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert opp;
        q = new Quote(Name = 'UC8 Tools Quote', OpportunityId = opp.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        grp = new vlocity_cmt__QuoteGroup__c(Name = 'TX Sites', vlocity_cmt__QuoteId__c = q.Id);
        insert grp;
        members = new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Store 1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__StreetAddress__c = '1 Main', vlocity_cmt__City__c = 'Austin', vlocity_cmt__State__c = 'TX', vlocity_cmt__PostalCode__c = '73301'),
            new vlocity_cmt__QuoteMember__c(Name = 'Store 2', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__StreetAddress__c = '2 Main', vlocity_cmt__City__c = 'Dallas', vlocity_cmt__State__c = 'TX', vlocity_cmt__PostalCode__c = '75001'),
            new vlocity_cmt__QuoteMember__c(Name = 'Store 3', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__StreetAddress__c = '3 Main', vlocity_cmt__City__c = 'Reno', vlocity_cmt__State__c = 'NV', vlocity_cmt__PostalCode__c = '89501', vlocity_cmt__QuoteGroupId__c = grp.Id)
        };
        insert members;
        if (withLines) {
            Product2 p = new Product2(Name = 'UC8 Internet', ProductCode = 'UC8_NET', IsActive = true);
            insert p;
            PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 100, IsActive = true);
            insert pbe;
            insert new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pbe.Id, Product2Id = p.Id, Quantity = 1, UnitPrice = 100,
                vlocity_cmt__QuoteMemberId__c = members[2].Id, vlocity_cmt__QuoteGroupId__c = grp.Id, vlocity_cmt__RecurringCharge__c = 100);
            // the quote counts as validated (no errors) so order creation is allowed
            Id rootLine = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :q.Id LIMIT 1].Id;
            insert new ESM_Validation_Result__c(Quote__c = q.Id, RootLineId__c = rootLine, Severity__c = 'OK', CheckedAt__c = Datetime.now().addHours(1));
        }
        Stub s = new Stub();
        s.responses.put('B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'status' => 'success', 'asyncJobFound' => false });
        s.responses.put('B2BCmexCreateQuoteInvocable', new Map<String, Object>{ 'quoteId' => q.Id, 'opportunityId' => opp.Id });
        s.responses.put('B2BCmexCreateQuoteMembersInvocable', new Map<String, Object>{ 'isSuccess' => true });
        s.responses.put('B2BCmexCreateGroupInvocable', new Map<String, Object>{ 'quoteGroup' => new Map<String, Object>{ 'Id' => grp.Id } });
        s.responses.put('B2BCmexAddMemQGInvocable', new Map<String, Object>{ 'isSuccess' => true });
        s.responses.put('B2BCmexAddProductsToECInvocable', new Map<String, Object>{ 'success' => true, 'batchJobId' => '707000000000001AAA' });
        s.responses.put('B2BCmexBulkAttributeUpdateInvocable', new Map<String, Object>{ 'success' => true, 'asyncJobId' => 'J1', 'status' => 'ACCEPTED' });
        s.responses.put('B2BCmexBulkPriceUpdateInvocable', new Map<String, Object>{ 'success' => true, 'asyncJobId' => 'J2', 'status' => 'ACCEPTED' });
        s.responses.put('CpqCartApplyAdjustmentInvocable', new Map<String, Object>{ 'records' => new List<Object>() });
        s.responses.put('CpqCartGetPromotionInvocable', new Map<String, Object>{ 'records' => new List<Object>{ new Map<String, Object>{ 'Id' => 'a1', 'Name' => 'Holiday 10' } } });
        s.responses.put('B2BCmexHasCartErrorsInvocable', new Map<String, Object>{ 'hasCartErrors' => false });
        ESMIntentCore.invoker = s;
        ESMIntentCore.ipRunner = new IpStub();
    }

    static AsyncApexJob fakeJob(String cls, Datetime createdAt, Datetime completedAt) {
        return (AsyncApexJob) JSON.deserialize(JSON.serialize(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'type' => 'AsyncApexJob' }, 'Id' => '707000000000009AAA',
            'ApexClass' => new Map<String, Object>{ 'attributes' => new Map<String, Object>{ 'type' => 'ApexClass' }, 'Name' => cls },
            'CreatedDate' => createdAt, 'CompletedDate' => completedAt }), AsyncApexJob.class);
    }

    @isTest
    static void jobsAreMatchedToTheirQuote() {
        setup(true);
        Datetime past = Datetime.now().addHours(-1), future = Datetime.now().addHours(2);
        System.assert(ESMIntentTrackJobs.belongsToQuote(fakeJob('ESMQuoteValidation', past, future), q.Id), 'validation results saved while it ran');
        System.assert(ESMIntentTrackJobs.belongsToQuote(fakeJob('ESMSiteLoader', past, future), q.Id), 'sites created while it ran');
        System.assert(ESMIntentTrackJobs.belongsToQuote(fakeJob('B2BCmexMoveQLIsWcToEC', past, future), q.Id), 'lines written while it ran');
        System.assert(!ESMIntentTrackJobs.belongsToQuote(fakeJob('ESMQualifier', past, future), q.Id), 'no site was qualified');
        Datetime longAgo = Datetime.now().addDays(-3);
        System.assert(!ESMIntentTrackJobs.belongsToQuote(fakeJob('B2BCmexAddProductsInBatch', longAgo, longAgo.addMinutes(5)), q.Id), 'another quote');
        System.assert(ESMIntentTrackJobs.belongsToQuote(fakeJob('ESMBackgroundRunner', past, future), q.Id), 'unknown jobs are kept');
    }

    @isTest
    static void slackRunFixes() {
        setup(true);
        // 1) promotions: no name -> list (ESM returns records as JSON strings)
        ((Stub) ESMIntentCore.invoker).responses.put('CpqCartGetPromotionInvocable', new Map<String, Object>{ 'records' => new List<Object>{
            '{"Id":"a1","Name":"Installation Free","vlocity_cmt__Code__c":"FREE_INST","category":"Qualified"}' } });
        ESMIntentPriceQuote.Request pr = new ESMIntentPriceQuote.Request();
        pr.quoteId = q.Id; pr.action = 'promotion';
        ESMIntentResult list1 = ESMIntentPriceQuote.handle(pr);
        System.assert(list1.success, list1.message);
        System.assert(list1.message.contains('Installation Free'), list1.message);
        pr.promotion = 'FREE_INST'; pr.mode = 'preview';
        System.assert(ESMIntentPriceQuote.handle(pr).success, 'preview by code');

        // 2) job check: an error from the OOTB status action is "unknown", not "running"
        ((Stub) ESMIntentCore.invoker).responses.put('B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'error' => 'Script-thrown exception' });
        System.assertEquals(false, ESMIntentCore.checkJobs(q.Id).running, 'error answer must fall back to job records');
        ((Stub) ESMIntentCore.invoker).responses.put('B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'status' => 'pending' });
        System.assertEquals(false, ESMIntentCore.checkJobs(q.Id).running, 'running without job ids must be confirmed');

        // 3) group line: attribute change becomes remove + re-add with the same settings plus the change
        Product2 p2 = [SELECT Id FROM Product2 WHERE ProductCode = 'UC8_NET' LIMIT 1];
        vlocity_cmt__AttributeCategory__c cat = new vlocity_cmt__AttributeCategory__c(Name = 'UC8 Cat', vlocity_cmt__Code__c = 'UC8_CAT2', vlocity_cmt__DisplaySequence__c = 1);
        insert cat;
        vlocity_cmt__Attribute__c aTerm = new vlocity_cmt__Attribute__c(Name = 'Term', vlocity_cmt__Code__c = 'UC8_TERM2', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        insert aTerm;
        insert new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = p2.Id, vlocity_cmt__AttributeId__c = aTerm.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
            vlocity_cmt__ValueDataType__c = 'Picklist', vlocity_cmt__Value__c = '12', vlocity_cmt__ValidValuesData__c = '[{"value":"12"},{"value":"36"}]');
        vlocity_cmt__QuoteGroup__c g2 = new vlocity_cmt__QuoteGroup__c(Name = 'Fiber T', vlocity_cmt__QuoteId__c = q.Id);
        insert g2;
        PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p2.Id LIMIT 1];
        insert new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pbe.Id, Product2Id = p2.Id, Quantity = 1, UnitPrice = 100,
            vlocity_cmt__QuoteGroupId__c = g2.Id, vlocity_cmt__AttributeSelectedValues__c = '{"UC8_TERM2":"12"}');
        ((Stub) ESMIntentCore.invoker).responses.put('CpqCartDeleteItemInvocable', new Map<String, Object>{ 'successMessage' => 'deleted' });
        ((Stub) ESMIntentCore.invoker).responses.put('B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'status' => 'success', 'asyncJobFound' => false });
        ESMIntentPriceQuote.Request gr = new ESMIntentPriceQuote.Request();
        gr.quoteId = q.Id; gr.action = 'attribute'; gr.groupNames = 'Fiber T'; gr.attributes = 'Term=36'; gr.mode = 'preview';
        ESMIntentResult gp = ESMIntentPriceQuote.handle(gr);
        System.assert(gp.success, gp.message);
        System.assert(gp.message.contains('replace'), gp.message);
        gr.mode = 'commit'; gr.previewToken = gp.previewToken;
        Test.startTest();
        ESMIntentResult gc = ESMIntentPriceQuote.handle(gr);
        Test.stopTest();
        System.assert(gc.success, gc.message);
        System.assert(gc.message.startsWith('Replaced'), gc.message);
    }

    static String csv() {
        return 'Site Name,Street Address,City,State,Zip\nNew A,10 Elm,Austin,TX,73301\nNew B,"11, Oak",Dallas,TX,75001\n,,,,\nBad Row,,,,\nStore 1,1 Main,Austin,TX,73301\n';
    }

    @isTest
    static void startQuoteAndAddSites() {
        setup(false);
        Test.startTest();
        ESMIntentStartQuote.Request r = new ESMIntentStartQuote.Request();
        r.account = 'UC8 Tools Test';
        r.quoteName = 'New Quote';
        r.priceList = 'missing-price-list';
        System.assertEquals(false, ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0].success);

        ESMIntentAddSites.Request a = new ESMIntentAddSites.Request();
        a.quoteId = q.Id;
        a.sitesCsv = csv();
        ESMIntentResult p = ESMIntentAddSites.run(new List<ESMIntentAddSites.Request>{ a })[0];
        System.assertEquals(true, p.success, p.message);
        a.mode = 'commit';
        a.previewToken = p.previewToken;
        ESMIntentResult c = ESMIntentAddSites.run(new List<ESMIntentAddSites.Request>{ a })[0];
        System.assertEquals(true, c.success, c.message);
        a.previewToken = 'wrong';
        System.assertEquals(false, ESMIntentAddSites.run(new List<ESMIntentAddSites.Request>{ a })[0].success);

        ContentVersion cv = new ContentVersion(Title = 'sites', PathOnClient = 'sites.csv', VersionData = Blob.valueOf(csv()), FirstPublishLocationId = q.Id);
        insert cv;
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        ESMIntentAddSites.Request f = new ESMIntentAddSites.Request();
        f.quoteId = q.Id;
        f.contentDocumentId = docId;
        System.assertEquals(true, ESMIntentAddSites.run(new List<ESMIntentAddSites.Request>{ f })[0].success);
        ESMIntentAddSites.Request none = new ESMIntentAddSites.Request();
        none.quoteId = q.Id;
        System.assertEquals(false, ESMIntentAddSites.run(new List<ESMIntentAddSites.Request>{ none })[0].success);
        Test.stopTest();
    }

    @isTest
    static void loaderAsyncAndLimits() {
        setup(false);
        ESMIntentCore.cachedSettings.syncSiteLimit = 1;
        ESMIntentCore.cachedSettings.siteChunkSize = 2; // one batch chunk in tests (tests allow a single batch execute)
        List<Map<String, Object>> ms = new List<Map<String, Object>>{ new Map<String, Object>{ 'Name' => 'X' }, new Map<String, Object>{ 'Name' => 'Y' } };
        Test.startTest();
        Map<String, Object> r = ESMSiteLoader.load(q.Id, ms);
        Test.stopTest();
        System.assertEquals('async', r.get('mode'));
        List<Map<String, Object>> tooMany = new List<Map<String, Object>>();
        for (Integer i = 0; i < 2501; i++) tooMany.add(new Map<String, Object>{ 'Name' => 'S' + i });
        Boolean blocked = false;
        try { ESMSiteLoader.load(q.Id, tooMany); } catch (ESMIntentCore.ToolException e) { blocked = true; }
        System.assert(blocked);
    }

    @isTest
    static void qualifyAndGroup() {
        setup(false);
        Test.startTest();
        ESMIntentQualifySites.Request qr = new ESMIntentQualifySites.Request();
        qr.quoteId = q.Id;
        ESMIntentResult res = ESMIntentQualifySites.run(new List<ESMIntentQualifySites.Request>{ qr })[0];
        System.assertEquals(true, res.success, res.message);
        System.assertEquals(true, ESMIntentQualifySites.run(new List<ESMIntentQualifySites.Request>{ qr })[0].success); // nothing left to check

        ESMIntentCore.cachedSettings.syncSiteLimit = 0;
        qr.onlyUnchecked = false;
        qr.checks = 'serviceability';
        System.assertNotEquals(null, ESMIntentQualifySites.run(new List<ESMIntentQualifySites.Request>{ qr })[0].jobId);

        ESMIntentGroupSites.Request g = new ESMIntentGroupSites.Request();
        g.quoteId = q.Id;
        g.groupBy = 'state';
        ESMIntentResult gp = ESMIntentGroupSites.run(new List<ESMIntentGroupSites.Request>{ g })[0];
        System.assertEquals(true, gp.success, gp.message);
        g.mode = 'commit';
        g.previewToken = gp.previewToken;
        ESMIntentResult gc = ESMIntentGroupSites.run(new List<ESMIntentGroupSites.Request>{ g })[0];
        System.assertEquals(true, gc.success, gc.message);
        for (String groupByMode : new List<String>{ 'city', 'serviceable', 'technology', 'list' }) {
            ESMIntentGroupSites.Request g2 = new ESMIntentGroupSites.Request();
            g2.quoteId = q.Id;
            g2.groupBy = groupByMode;
            g2.groupName = 'Acme';
            g2.memberIds = members[0].Id;
            g2.includeGrouped = true;
            System.assertEquals(true, ESMIntentGroupSites.run(new List<ESMIntentGroupSites.Request>{ g2 })[0].success);
        }
        Test.stopTest();
        System.assertNotEquals(null, ESMIntentGroupSites.groupIdFrom(null, q.Id, 'TX Sites'));
    }

    @isTest
    static void realModeQualifier() {
        setup(false);
        ESMIntentCore.cachedSettings.useMockQualification = false;
        List<ESMMockQualificationService.SiteResult> r = ESMQualifier.qualifyChunk(q.Id, new List<Id>{ members[0].Id }, true, true);
        System.assertEquals(1, r.size());
    }

    @isTest
    static void pricing() {
        setup(true);
        // catalogue: the offer has a numeric ATTR_TERM attribute (codes are always checked against the catalogue)
        Product2 net = [SELECT Id FROM Product2 WHERE ProductCode = 'UC8_NET' LIMIT 1];
        vlocity_cmt__AttributeCategory__c cat = new vlocity_cmt__AttributeCategory__c(Name = 'UC8 Cat', vlocity_cmt__Code__c = 'UC8_CAT_P', vlocity_cmt__DisplaySequence__c = 1);
        insert cat;
        vlocity_cmt__Attribute__c term = new vlocity_cmt__Attribute__c(Name = 'Term', vlocity_cmt__Code__c = 'ATTR_TERM', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        insert term;
        insert new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = net.Id, vlocity_cmt__AttributeId__c = term.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ValueDataType__c = 'Number');
        ESMIntentPriceQuote.Request wrong = new ESMIntentPriceQuote.Request();
        wrong.quoteId = q.Id;
        wrong.action = 'attribute';
        wrong.attributes = 'NOT_A_CODE=1';
        ESMIntentResult wr = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ wrong })[0];
        System.assertEquals(false, wr.success, 'unknown attribute codes must be rejected before anything is sent');
        System.assert(wr.message.contains('Valid'), wr.message);
        Test.startTest();
        for (String action : new List<String>{ 'attribute', 'price', 'discount', 'promotion' }) {
            ESMIntentPriceQuote.Request r = new ESMIntentPriceQuote.Request();
            r.quoteId = q.Id;
            r.action = action;
            r.attributeCode = 'ATTR_TERM';
            r.value = action == 'attribute' ? '36' : '10';
            r.promotion = 'Holiday';
            ESMIntentResult p = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ r })[0];
            System.assertEquals(true, p.success, action + ': ' + p.message);
            r.mode = 'commit';
            r.previewToken = p.previewToken;
            ESMIntentResult c = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ r })[0];
            System.assertEquals(true, c.success, action + ': ' + c.message);
        }
        ESMIntentPriceQuote.Request bad = new ESMIntentPriceQuote.Request();
        bad.quoteId = q.Id;
        bad.action = 'unknown';
        System.assertEquals(false, ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ bad })[0].success);
        bad.action = 'promotion';
        bad.promotion = 'Nope';
        System.assertEquals(false, ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ bad })[0].success);
        Test.stopTest();
    }

    @isTest
    static void quoteLevelDiscount() {
        setup(true);
        Test.startTest();
        // custom: 5 (amount) off recurring and one-time, sent to ESM Mass Discount V2 in the cart's shape
        ESMIntentPriceQuote.Request r = new ESMIntentPriceQuote.Request();
        r.quoteId = q.Id;
        r.action = 'discount';
        r.value = '5';
        r.discountType = 'amount';
        r.charge = 'both';
        ESMIntentResult p = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ r })[0];
        System.assertEquals(true, p.success, p.message);
        System.assert(p.message.contains('all lines'), p.message);
        r.mode = 'commit';
        r.previewToken = p.previewToken;
        ESMIntentResult c = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ r })[0];
        System.assertEquals(true, c.success, c.message);
        System.assertEquals('yes', lastDiscountInput.get('createCustomDiscount'));
        Map<String, Object> items = (Map<String, Object>) lastDiscountInput.get('items');
        Map<String, Object> rec = (Map<String, Object>) ((List<Object>) items.get('records'))[0];
        List<Object> discounts = (List<Object>) ((Map<String, Object>) rec.get('Discount')).get('discounts');
        System.assertEquals(2, discounts.size());
        System.assertEquals(-5, (Decimal) ((Map<String, Object>) discounts[0]).get('value'));
        // whole quote only; percent must be <= 100; template must exist
        ESMIntentPriceQuote.Request f = new ESMIntentPriceQuote.Request();
        f.quoteId = q.Id;
        f.action = 'discount';
        f.value = '10';
        f.groupNames = 'Fiber';
        System.assertEquals(false, ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ f })[0].success);
        f.groupNames = null;
        f.value = '150';
        System.assertEquals(false, ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ f })[0].success);
        f.value = null;
        f.discountTemplate = 'No Such Discount';
        ESMIntentResult nf = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ f })[0];
        System.assertEquals(false, nf.success);
        System.assert(nf.message.contains('Available'), nf.message);
        // design-time template
        List<RecordType> rt = [SELECT Id FROM RecordType WHERE SobjectType = 'vlocity_cmt__Promotion__c' AND DeveloperName = 'Discount' LIMIT 1];
        if (!rt.isEmpty()) {
            insert new vlocity_cmt__Promotion__c(Name = 'UC8 Test Template', vlocity_cmt__Code__c = 'UC8_TEST_TPL', RecordTypeId = rt[0].Id, vlocity_cmt__IsActive__c = true, vlocity_cmt__AppliesToAllItems__c = true, vlocity_cmt__DiscountType__c = 'Order');
            f.discountTemplate = 'UC8 Test';
            ESMIntentResult tp = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ f })[0];
            System.assertEquals(true, tp.success, tp.message);
            f.mode = 'commit';
            f.previewToken = tp.previewToken;
            ESMIntentResult tc = ESMIntentPriceQuote.run(new List<ESMIntentPriceQuote.Request>{ f })[0];
            System.assertEquals(true, tc.success, tc.message);
            System.assertEquals('no', lastDiscountInput.get('createCustomDiscount'));
        }
        Test.stopTest();
    }

    @isTest
    static void summaryProposalOrdersTrack() {
        setup(true);
        Test.startTest();
        ESMIntentQuoteSummary.Request s = new ESMIntentQuoteSummary.Request();
        s.quoteId = q.Id;
        s.includeSites = true;
        ESMIntentResult sr = ESMIntentQuoteSummary.run(new List<ESMIntentQuoteSummary.Request>{ s })[0];
        System.assertEquals(true, sr.success, sr.message);

        ESMIntentProposal.Request p = new ESMIntentProposal.Request();
        p.quoteId = q.Id;
        p.intro = 'Thank you';
        ESMIntentResult pr = ESMIntentProposal.run(new List<ESMIntentProposal.Request>{ p })[0];
        System.assertEquals(true, pr.success, pr.message);

        ESMIntentOrders.Request o = new ESMIntentOrders.Request();
        o.quoteId = q.Id;
        ESMIntentResult op = ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ o })[0];
        System.assertEquals(true, op.success, op.message);
        o.mode = 'commit';
        o.previewToken = op.previewToken;
        System.assertEquals(true, ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ o })[0].success);
        for (String act : new List<String>{ 'status', 'submit', 'other' }) {
            ESMIntentOrders.Request o2 = new ESMIntentOrders.Request();
            o2.quoteId = q.Id;
            o2.action = act;
            ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ o2 });
        }

        ESMIntentTrackJobs.Request t = new ESMIntentTrackJobs.Request();
        t.quoteId = q.Id;
        t.jobIds = '707000000000001AAA';
        ESMIntentResult tr = ESMIntentTrackJobs.run(new List<ESMIntentTrackJobs.Request>{ t })[0];
        System.assertEquals(true, tr.success, tr.message);
        Test.stopTest();
    }

    @isTest
    static void ordersWithMaster() {
        setup(true);
        Quote qq = [SELECT AccountId FROM Quote WHERE Id = :q.Id];
        Id rt = [SELECT Id FROM RecordType WHERE SobjectType = 'Order' AND DeveloperName = 'MasterOrder' LIMIT 1].Id;
        Order master = new Order(AccountId = qq.AccountId, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(),
            vlocity_cmt__QuoteId__c = q.Id, RecordTypeId = rt);
        insert master;
        insert new Order(AccountId = qq.AccountId, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__ParentOrderId__c = master.Id);
        Test.startTest();
        ESMIntentOrders.Request st = new ESMIntentOrders.Request();
        st.quoteId = q.Id;
        st.action = 'status';
        ESMIntentResult s = ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ st })[0];
        System.assertEquals(true, s.success, s.message);
        ESMIntentOrders.Request sub = new ESMIntentOrders.Request();
        sub.quoteId = q.Id;
        sub.action = 'submit';
        ESMIntentResult p = ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ sub })[0];
        System.assertEquals(true, p.success, p.message);
        sub.mode = 'commit';
        sub.previewToken = p.previewToken;
        System.assertEquals(true, ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ sub })[0].success);
        ESMIntentOrders.Request cr = new ESMIntentOrders.Request();
        cr.quoteId = q.Id;
        ESMIntentResult cp = ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ cr })[0];
        cr.mode = 'commit';
        cr.previewToken = cp.previewToken;
        ESMIntentOrders.run(new List<ESMIntentOrders.Request>{ cr });
        Test.stopTest();
    }

    @isTest
    static void failures() {
        setup(false);
        ESMIntentQuoteSummary.Request s = new ESMIntentQuoteSummary.Request();
        s.quoteId = '0Q0000000000000AAA';
        System.assertEquals(false, ESMIntentQuoteSummary.run(new List<ESMIntentQuoteSummary.Request>{ s })[0].success);
        ESMIntentTrackJobs.Request t = new ESMIntentTrackJobs.Request();
        t.quoteId = '0Q0000000000000AAA';
        System.assertEquals(false, ESMIntentTrackJobs.run(new List<ESMIntentTrackJobs.Request>{ t })[0].success);
        ESMIntentProposal.Request p = new ESMIntentProposal.Request();
        p.quoteId = '0Q0000000000000AAA';
        System.assertEquals(false, ESMIntentProposal.run(new List<ESMIntentProposal.Request>{ p })[0].success);
        ESMIntentConfigureOffer.Request c = new ESMIntentConfigureOffer.Request();
        c.quoteId = q.Id;
        c.offer = 'x';
        System.assertEquals(false, ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ c })[0].success);
        System.assertEquals(2, ESMIntentConfigureOffer.parseAttributes('A=1; B=true; C=1 Gbps; D=2.5; bad', 'P').size() - 2);
        ESMIntentResult f = ESMIntentResult.fail('preview', null, 'BLOCKED: job running');
        System.assertNotEquals(null, f.fix);
    }

    @isTest
    static void backgroundCommitAndRunner() {
        setup(false);
        ESMIntentCore.cachedSettings.runEsmActionsInBackground = true;
        ESMIntentCore.testAllowBackground = true;
        ESMIntentGroupSites.Request g = new ESMIntentGroupSites.Request();
        g.quoteId = q.Id;
        g.groupBy = 'state';
        ESMIntentResult p = ESMIntentGroupSites.handle(g);
        g.mode = 'commit';
        g.previewToken = p.previewToken;
        Test.startTest();
        ESMIntentResult c = ESMIntentGroupSites.handle(g);
        System.assert(c.success, c.message);
        System.assertNotEquals(null, c.jobId);
        ESMIntentGroupSites.handle(g); // second confirm while the first job is queued
        Test.stopTest();
        ESMIntentCore.inBackground = false;

        // runner paths: success, failure, dry run, and dispatch for every supported intent
        ESMIntentGroupSites.Request g2 = new ESMIntentGroupSites.Request();
        g2.quoteId = q.Id; g2.groupBy = 'list'; g2.memberIds = members[0].Id; g2.groupName = 'Bg';
        g2.previewToken = ESMIntentGroupSites.handle(g2).previewToken;
        g2.mode = 'commit';
        new ESMBackgroundRunner('group_sites', q.Id, JSON.serialize(g2), 'Creating Bg').execute(null);
        ESMIntentCore.inBackground = false;
        Boolean failed = false;
        try { new ESMBackgroundRunner('nope', q.Id, '{}', 'x').execute(null); } catch (ESMBackgroundRunner.BackgroundException e) { failed = e.getMessage().startsWith('FAILED'); }
        System.assert(failed);
        ESMIntentCore.inBackground = false;
        ESMBackgroundRunner dry = new ESMBackgroundRunner('generate_orders_for_sites', q.Id, JSON.serialize(new Map<String, Object>{ 'quoteId' => q.Id, 'action' => 'status' }), 'Status');
        dry.dryRun = true;
        Boolean dryOk = false;
        try { dry.execute(null); } catch (ESMBackgroundRunner.BackgroundException e) { dryOk = e.getMessage().startsWith('DRYRUN OK'); }
        System.assert(dryOk);
        String qj = JSON.serialize(new Map<String, Object>{ 'quoteId' => q.Id });
        System.assertNotEquals(null, ESMBackgroundRunner.dispatch('configure_offer_for_sites', qj));
        System.assertNotEquals(null, ESMBackgroundRunner.dispatch('price_multisite_quote', qj));
        ESMIntentCore.inBackground = false;
    }
}