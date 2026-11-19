@isTest
private class ESMIntentConfigureOfferTest {

    static vlocity_cmt__PriceList__c pl;
    static Product2 offer;

    static void catalog() {
        pl = new vlocity_cmt__PriceList__c(Name = 'UC8 Test PL', vlocity_cmt__Code__c = 'UC8_TEST_PL', vlocity_cmt__IsActive__c = true, vlocity_cmt__Pricebook2Id__c = Test.getStandardPricebookId());
        insert pl;
        offer = new Product2(Name = 'UC8 Business Internet', ProductCode = 'UC8_BIZ_NET', IsActive = true);
        insert offer;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = offer.Id, UnitPrice = 99, IsActive = true);
        insert pbe;
        insert new vlocity_cmt__PriceListEntry__c(vlocity_cmt__PriceListId__c = pl.Id, vlocity_cmt__ProductId__c = offer.Id, vlocity_cmt__IsActive__c = true, vlocity_cmt__PriceBookEntryId__c = pbe.Id);
    }

    @isTest
    static void previewAndCommit() {
        ESMIntentToolsTest_Stub.install();
        catalog();
        Account a = new Account(Name = 'UC8 Cfg Test');
        insert a;
        Opportunity opp = new Opportunity(Name = 'UC8 Cfg', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert opp;
        Quote q = new Quote(Name = 'UC8 Cfg Quote', OpportunityId = opp.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        q.vlocity_cmt__PriceListId__c = pl.Id;
        update q;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Cfg Group', vlocity_cmt__QuoteId__c = q.Id);
        insert g;
        vlocity_cmt__QuoteMember__c m = new vlocity_cmt__QuoteMember__c(Name = 'Cfg Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location',
            vlocity_cmt__StreetAddress__c = '1 Main', vlocity_cmt__PostalCode__c = '73301', vlocity_cmt__QuoteGroupId__c = g.Id);
        insert m;

        Test.startTest();
        ESMIntentConfigureOffer.Request r = new ESMIntentConfigureOffer.Request();
        r.quoteId = q.Id;
        r.offer = 'UC8_BIZ_NET';
        r.addOns = 'UC8 Business';
        r.groupNames = 'Cfg Group';
        r.memberIds = m.Id;
        r.attributes = null;
        ESMIntentResult p = ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r })[0];
        System.assertEquals(true, p.success, p.message);
        r.mode = 'commit';
        r.previewToken = p.previewToken;
        ESMIntentResult c = ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r })[0];
        System.assertEquals(true, c.success, c.message);

        r.mode = 'preview';
        r.allServiceable = true;
        r.memberIds = null;
        r.groupNames = null;
        ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r });
        r.allServiceable = null;
        r.groupNames = 'Missing Group';
        System.assertEquals(false, ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r })[0].success);
        r.groupNames = null;
        System.assertEquals(false, ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r })[0].success);
        r.groupNames = 'Cfg Group';
        r.offer = 'no-such-offer';
        System.assertEquals(false, ESMIntentConfigureOffer.run(new List<ESMIntentConfigureOffer.Request>{ r })[0].success);
        Test.stopTest();
    }

    @isTest
    static void attributePlan() {
        Product2 root = new Product2(Name = 'UC8 Root', ProductCode = 'UC8_ROOT', IsActive = true);
        Product2 child = new Product2(Name = 'UC8 Static', ProductCode = 'UC8_STATIC', IsActive = true);
        Product2 inst = new Product2(Name = 'UC8 Install', ProductCode = 'UC8_INST', IsActive = true);
        insert new List<Product2>{ root, child, inst };
        vlocity_cmt__AttributeCategory__c cat = new vlocity_cmt__AttributeCategory__c(Name = 'UC8 Cat', vlocity_cmt__Code__c = 'UC8_CAT', vlocity_cmt__DisplaySequence__c = 1);
        insert cat;
        vlocity_cmt__Attribute__c aNum = new vlocity_cmt__Attribute__c(Name = 'Number of IPs', vlocity_cmt__Code__c = 'UC8_NUM_IPS', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        vlocity_cmt__Attribute__c aMail = new vlocity_cmt__Attribute__c(Name = 'Contact Email', vlocity_cmt__Code__c = 'UC8_EMAIL', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        vlocity_cmt__Attribute__c aTerm = new vlocity_cmt__Attribute__c(Name = 'Term', vlocity_cmt__Code__c = 'UC8_TERM', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        vlocity_cmt__Attribute__c aFlag = new vlocity_cmt__Attribute__c(Name = 'Managed', vlocity_cmt__Code__c = 'UC8_FLAG', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        insert new List<vlocity_cmt__Attribute__c>{ aNum, aMail, aTerm, aFlag };
        insert new List<vlocity_cmt__AttributeAssignment__c>{
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = child.Id, vlocity_cmt__AttributeId__c = aNum.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Picklist', vlocity_cmt__Value__c = '2', vlocity_cmt__IsRequired__c = true, vlocity_cmt__ValidValuesData__c = '[{"value":"2"},{"value":"5"}]'),
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = inst.Id, vlocity_cmt__AttributeId__c = aMail.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Text', vlocity_cmt__IsRequired__c = true),
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = root.Id, vlocity_cmt__AttributeId__c = aTerm.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Number', vlocity_cmt__Value__c = '12', vlocity_cmt__IsRequired__c = true),
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = root.Id, vlocity_cmt__AttributeId__c = aFlag.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Checkbox')
        };
        List<ESMIntentConfigureOffer.ProductRef> scope = new List<ESMIntentConfigureOffer.ProductRef>{
            new ESMIntentConfigureOffer.ProductRef(root.Id, 'UC8_ROOT', 'UC8 Root', 'offer'),
            new ESMIntentConfigureOffer.ProductRef(inst.Id, 'UC8_INST', 'UC8 Install', 'default child'),
            new ESMIntentConfigureOffer.ProductRef(child.Id, 'UC8_STATIC', 'UC8 Static', 'optional child')
        };
        // nothing provided: the required e-mail is asked for; root default and the optional child are filled from defaults
        ESMIntentConfigureOffer.AttributePlan p1 = ESMIntentConfigureOffer.planAttributes(null, scope);
        System.assertEquals(1, p1.needsInput.size());
        Boolean childSelected = false;
        for (Map<String, Object> e : p1.entries) if (e.get('productCode') == 'UC8_STATIC') childSelected = true;
        System.assert(childSelected, 'optional child must be selected through its productCode');
        // all provided, by label and by code, typed values
        ESMIntentConfigureOffer.AttributePlan p2 = ESMIntentConfigureOffer.planAttributes('UC8 Install.Contact Email=it@acme.com; UC8 Static.UC8_NUM_IPS=5; Term=24; Managed=yes', scope);
        System.assertEquals(0, p2.needsInput.size());
        System.assertEquals(4, p2.entries.size());
        // invalid picklist value, unknown attribute, unknown product, non-number
        for (String bad : new List<String>{ 'UC8 Static.UC8_NUM_IPS=7', 'Nope=1', 'Other.Term=1', 'Term=abc' }) {
            Boolean failed = false;
            try { ESMIntentConfigureOffer.planAttributes(bad, scope); } catch (ESMIntentCore.ToolException e) { failed = true; }
            System.assert(failed, bad);
        }
        // an optional child without attributes cannot be selected
        Product2 bare = new Product2(Name = 'UC8 Bare', ProductCode = 'UC8_BARE', IsActive = true);
        insert bare;
        Boolean blocked = false;
        try { ESMIntentConfigureOffer.planAttributes(null, new List<ESMIntentConfigureOffer.ProductRef>{ new ESMIntentConfigureOffer.ProductRef(bare.Id, 'UC8_BARE', 'UC8 Bare', 'optional child') }); }
        catch (ESMIntentCore.ToolException e) { blocked = true; }
        System.assert(blocked);
    }

    @isTest
    static void startQuoteWithPriceList() {
        catalog();
        Account a = new Account(Name = 'UC8 Start Unique Acct 9911', vlocity_cmt__Status__c = 'Active', vlocity_cmt__Active__c = 'Yes');
        insert a;
        Opportunity opp = new Opportunity(Name = 'UC8 S', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert opp;
        Quote q = new Quote(Name = 'UC8 S Quote', OpportunityId = opp.Id);
        insert q;
        ESMIntentToolsTest_Stub.created = q.Id;
        ESMIntentToolsTest_Stub.install();
        Test.startTest();
        ESMIntentStartQuote.Request r = new ESMIntentStartQuote.Request();
        r.account = a.Id;
        r.quoteName = 'UC8 New';
        r.priceList = 'UC8 Test PL';
        r.sitesCsv = 'name,street,city,state,zip\nA,1 Main,Austin,TX,73301\n';
        ESMIntentResult p = ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0];
        System.assertEquals(true, p.success, p.message);
        r.mode = 'commit';
        r.previewToken = p.previewToken;
        ESMIntentResult c = ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0];
        System.assertEquals(true, c.success, c.message);
        r.mode = 'commit';
        r.sitesCsv = null;
        r.opportunityId = opp.Id;
        r.previewToken = ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ new ESMIntentStartQuoteTestReq(r).req })[0].previewToken;
        ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r });
        r.account = 'UC8 Start Unique Acct 9911';
        r.mode = 'preview';
        System.assertEquals(true, ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0].success);
        Account inactive = new Account(Name = 'UC8 Inactive Acct 9912');
        insert inactive;
        r.account = inactive.Id;
        ESMIntentResult ina = ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0];
        System.assertEquals(false, ina.success);
        System.assert(ina.message.contains('not ready for an enterprise quote'), ina.message);
        r.account = 'zz-no-such-account-zz';
        System.assertEquals(false, ESMIntentStartQuote.run(new List<ESMIntentStartQuote.Request>{ r })[0].success);
        Test.stopTest();
    }

    /** helper that copies a request as a preview */
    class ESMIntentStartQuoteTestReq {
        ESMIntentStartQuote.Request req = new ESMIntentStartQuote.Request();
        ESMIntentStartQuoteTestReq(ESMIntentStartQuote.Request src) {
            req.account = src.account;
            req.quoteName = src.quoteName;
            req.priceList = src.priceList;
            req.opportunityId = src.opportunityId;
            req.sitesCsv = src.sitesCsv;
            req.mode = 'preview';
        }
    }
}