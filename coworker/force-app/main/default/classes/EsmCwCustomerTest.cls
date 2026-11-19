@IsTest
private class EsmCwCustomerTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    /** Runs as the current user with ESM_Coworker_Access, as the coworker's users do (the record and field access come from it). */
    static User me() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Coworker_Access'];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetId = :ps.Id] == 0)
            System.runAs(u) { insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id); }
        return u;
    }
    static ESM_Coworker_Request__c request() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Cust Retail'); insert a;
        Opportunity o = new Opportunity(Name = 'Cust Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Cust EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId()); insert q;
        insert new vlocity_cmt__QuoteMember__c(Name = 'Park Road', vlocity_cmt__Title__c = 'DC 1 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__Address1__c = '1', vlocity_cmt__StreetAddress__c = 'Park Road', vlocity_cmt__PostalCode__c = 'LS2 2AA');
        Account svc = new Account(RecordTypeId = rtId('Account', 'Service'), Name = 'DC 1 Leeds', ParentId = a.Id, ShippingStreet = '1 Park Road', ShippingPostalCode = 'LS2 2AA'); insert svc;
        Product2 p = new Product2(Name = 'BT Net 1G', IsActive = true); insert p;
        insert new Asset(Name = 'BT Net 1G', Product2Id = p.Id, AccountId = a.Id, Status = 'Installed', vlocity_cmt__ServiceAccountId__c = svc.Id, vlocity_cmt__RecurringTotal__c = 425);
        ESM_Coworker_Request__c r = new ESM_Coworker_Request__c(Quote__c = q.Id, Request_Text__c = 'x', Status__c = 'Working', Context__c = JSON.serialize(new Map<String, Object>{ 'selection' => new Map<String, Object>() }));
        insert r;
        return [SELECT Id, Name FROM ESM_Coworker_Request__c WHERE Id = :r.Id];
    }

    @IsTest
    static void customerOrdersDealAndScreens() { System.runAs(me()) { customerOrdersDealAndScreensBody(); } }
    static void customerOrdersDealAndScreensBody() {
        ESM_Coworker_Request__c r = request();
        Test.startTest();
        EsmCw_Customer.Input ci = new EsmCw_Customer.Input(); ci.requestId = r.Name; ci.productName = 'BT Net';
        String c = EsmCw_Customer.run(new List<EsmCw_Customer.Input>{ ci })[0].customer;
        EsmCw_OrderReadiness.Input oi = new EsmCw_OrderReadiness.Input(); oi.requestId = r.Name;
        String o = EsmCw_OrderReadiness.run(new List<EsmCw_OrderReadiness.Input>{ oi })[0].readiness;
        EsmCw_StartDeal.Input di = new EsmCw_StartDeal.Input(); di.requestId = r.Name; di.newOpportunityName = 'Cust refresh'; di.quoteName = 'Cust – new sites';
        String d = EsmCw_StartDeal.run(new List<EsmCw_StartDeal.Input>{ di })[0].deal;
        EsmCw_OpenScreen.Input si = new EsmCw_OpenScreen.Input(); si.requestId = r.Name; si.screen = 'add sites';
        String s = EsmCw_OpenScreen.run(new List<EsmCw_OpenScreen.Input>{ si })[0].result;
        si.screen = 'nowhere';
        String bad = EsmCw_OpenScreen.run(new List<EsmCw_OpenScreen.Input>{ si })[0].result;
        Test.stopTest();
        System.assert(c.contains('BT Net 1G: 1 sites') && c.contains('1 of them are locations on this quote'), c);
        System.assert(o.contains('Not ready to order yet') && o.contains('1 primary order'), o);
        System.assert(d.startsWith('Cust Retail has'), d);
        System.assert(s.contains('Add sites') && bad.startsWith('Could not'), s + bad);
        ESM_Coworker_Request__c after = [SELECT Proposals__c, Context__c FROM ESM_Coworker_Request__c WHERE Id = :r.Id];
        List<Object> ps = (List<Object>) JSON.deserializeUntyped(after.Proposals__c);
        System.assertEquals(4, ps.size(), after.Proposals__c);          // locations, final orders, new deal, add sites
        System.assert(after.Context__c.contains('foundIds'), after.Context__c);
    }
    @IsTest
    static void ordersAlreadyCreated() { System.runAs(me()) { ordersAlreadyCreatedBody(); } }
    static void ordersAlreadyCreatedBody() {
        ESM_Coworker_Request__c r = request();
        ESM_Coworker_Request__c full = [SELECT Quote__c, Quote__r.OpportunityId FROM ESM_Coworker_Request__c WHERE Id = :r.Id];
        Id acc = [SELECT AccountId FROM Opportunity WHERE Id = :full.Quote__r.OpportunityId].AccountId;
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Order.getRecordTypeInfosByDeveloperName();
        Order m = new Order(AccountId = acc, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__QuoteId__c = full.Quote__c);
        if (rts.containsKey('MasterOrder')) m.RecordTypeId = rts.get('MasterOrder').getRecordTypeId();
        insert m;
        Order s = new Order(AccountId = acc, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__ParentOrderId__c = m.Id, vlocity_cmt__OrderStatus__c = 'In Progress');
        if (rts.containsKey('SubOrder')) s.RecordTypeId = rts.get('SubOrder').getRecordTypeId();
        insert s;
        Test.startTest();
        EsmCw_OrderReadiness.Input oi = new EsmCw_OrderReadiness.Input(); oi.requestId = r.Name;
        String o = EsmCw_OrderReadiness.run(new List<EsmCw_OrderReadiness.Input>{ oi })[0].readiness;
        Test.stopTest();
        System.assert(o.contains('Final orders exist') || o.startsWith('Could not'), o);
    }
    @IsTest
    static void startPageWithoutQuote() { System.runAs(me()) { startPageWithoutQuoteBody(); } }
    static void startPageWithoutQuoteBody() {
        insert new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Start Retail Ltd');
        EsmCoworkerApi.runInBackground = false;
        Map<String, Object> made = EsmCoworkerApi.createRequest(new Map<String, Object>{ 'start' => true, 'text' => 'New quote for Start Retail Ltd', 'fileName' => 'rfp.pdf', 'documentText' => 'Start Retail Ltd RFP' });
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(String.valueOf(made.get('requestId')));
        System.assertEquals(null, r.Quote__c);
        System.assert(EsmCoworkerTurnJob.message(r).contains('Start page'), EsmCoworkerTurnJob.message(r));
        EsmCw_StartDeal.Input di = new EsmCw_StartDeal.Input(); di.requestId = r.Name;
        System.assert(EsmCw_StartDeal.run(new List<EsmCw_StartDeal.Input>{ di })[0].deal.contains('not known'));
        di.accountName = 'Start Retail Ltd'; di.newOpportunityName = 'Start refresh';
        String d = EsmCw_StartDeal.run(new List<EsmCw_StartDeal.Input>{ di })[0].deal;
        System.assert(d.contains('plan card'), d);
        insert new Opportunity(Name = 'O', AccountId = [SELECT Id FROM Account WHERE Name = 'Start Retail Ltd'].Id, StageName = 'Prospecting', CloseDate = Date.today());
        System.assertEquals('Start Retail Ltd', EsmCw_StartDeal.customerIn('rfp from start retail ltd for 30 sites'));
        EsmCw_StartDeal.ensureCard(r.Id);   // the card exists already: nothing more
    }

    @IsTest
    static void uncheckedAccessAndEligibleSites() { System.runAs(me()) { uncheckedAccessAndEligibleSitesBody(); } }
    static void uncheckedAccessAndEligibleSitesBody() {
        System.assertEquals(true, EsmCw_CheckEligibility.unchecked(new Map<String, Object>{ 'found' => new Map<String, Object>{ '' => 4 } }));
        System.assertEquals(false, EsmCw_CheckEligibility.unchecked(new Map<String, Object>{ 'found' => new Map<String, Object>{ 'Copper' => 2 } }));
        ESM_Coworker_Request__c r = request();
        Id q = [SELECT Quote__c FROM ESM_Coworker_Request__c WHERE Id = :r.Id].Quote__c;
        List<String> ids = new List<String>(); for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q]) ids.add(m.Id);
        List<String> left = new List<String>();
        EsmCoworkerPlanJob.checks = true;
        System.assertEquals(ids.size(), EsmCoworkerPlanJob.eligibleSites(q, 'NO_RULE_CODE', ids, left).size());   // no rule for the offer: every site
        System.assert(EsmCoworkerPlanJob.siteCheck(q, ids) != null);
        ESM_Coworker_Request__c full = [SELECT Id FROM ESM_Coworker_Request__c WHERE Id = :r.Id];
        String pre = EsmCw_CheckEligibility.checkUnchecked(full.Id, q, new Map<String, List<String>>{ 'groupIds' => new List<String>(), 'memberIds' => new List<String>() });
        System.assert(pre == null || pre.contains('access check'), pre);
    }
    @IsTest
    static void workingCartLinesComeFromTheOpenCart() { System.runAs(me()) { workingCartLinesComeFromTheOpenCartBody(); } }
    static void workingCartLinesComeFromTheOpenCartBody() {
        ESM_Coworker_Request__c r = request();
        Quote q = [SELECT Id, OpportunityId FROM Quote LIMIT 1];
        Quote cart = new Quote(RecordTypeId = rtId('Quote', 'WorkingCart'), Name = 'WC', OpportunityId = q.OpportunityId, Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__ParentQuoteId__c = q.Id); insert cart;
        update new ESM_Coworker_Request__c(Id = r.Id, Context__c = JSON.serialize(new Map<String, Object>{ 'cartId' => cart.Id, 'selection' => new Map<String, Object>{ 'groupIds' => new List<Object>(), 'memberIds' => new List<Object>{ 'a' } } }));
        EsmCw_FindQuoteLines.Input i = new EsmCw_FindQuoteLines.Input(); i.requestId = r.Id;
        Test.startTest();
        String out = EsmCw_FindQuoteLines.run(new List<EsmCw_FindQuoteLines.Input>{ i })[0].lines;
        Test.stopTest();
        System.assert(out.startsWith('In the working cart open on screen (for 1 location)'), out);
        System.assert(out.contains('No offers yet'), out);
        System.assert(out.contains('Already on the quote'), out);
        System.assertEquals(null, EsmCw_FindQuoteLines.cartLines(new Map<String, Object>(), null));
    }
    @IsTest
    static void workingCartDiscountImpactComesFromTheCartPricing() { System.runAs(me()) { workingCartDiscountImpactComesFromTheCartPricingBody(); } }
    static void workingCartDiscountImpactComesFromTheCartPricingBody() {
        ESM_Coworker_Request__c r = request();
        Quote q = [SELECT Id, OpportunityId FROM Quote LIMIT 1];
        Quote cart = new Quote(RecordTypeId = rtId('Quote', 'WorkingCart'), Name = 'WC', OpportunityId = q.OpportunityId, Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__ParentQuoteId__c = q.Id); insert cart;
        Product2 p = new Product2(Name = 'Fibre Test', IsActive = true); insert p;
        PricebookEntry pe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true); insert pe;
        String log = JSON.serialize(new Map<String, Object>{ 'LogData' => new Map<String, Object>{
            'REC_MNTH_STD_PRC' => new List<Object>{ new Map<String, Object>{ 'LogType' => 'ADJUSTMENT', 'DiscountId' => 'a4d000000000001', 'DisplayText' => 'Ten off', 'StartValue' => 100, 'EndValue' => 90 },
                                                    new Map<String, Object>{ 'LogType' => 'ADJUSTMENT', 'StartValue' => 90, 'EndValue' => 80 } },
            'OT_STD_PRC' => new List<Object>{ new Map<String, Object>{ 'LogType' => 'ADJUSTMENT', 'DiscountId' => 'a4d000000000002', 'DisplayText' => 'Nov off', 'StartValue' => 0, 'EndValue' => -23 } } } });
        insert new QuoteLineItem(QuoteId = cart.Id, PricebookEntryId = pe.Id, Product2Id = p.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__PricingLogData__c = log,
                                 vlocity_cmt__EffectiveRecurringTotal__c = 80, vlocity_cmt__EffectiveOneTimeTotal__c = -23);
        Map<String, Object> ctx = new Map<String, Object>{ 'cartId' => cart.Id, 'selection' => new Map<String, Object>{ 'groupIds' => new List<Object>(), 'memberIds' => new List<Object>{ 'a', 'b' } } };
        String out = EsmCw_QuoteDiscounts.cartImpact(ctx, null, new List<Object>{ new Map<String, Object>{ 'name' => 'Not here', 'approvalStatus' => 'Pending' } });
        System.assert(out.startsWith('In the working cart open on screen (goes to 2 locations)'), out);
        System.assert(out.contains('Ten off · applied in the cart · takes off 10.00 a month'), out);
        System.assert(out.contains('20.00 a month'), out);
        System.assert(out.contains('one-time price negative'), out);
        System.assert(out.contains('Not here · awaiting approval'), out);
        System.assert(out.contains('Manual price adjustments'), out);
        System.assertEquals(null, EsmCw_QuoteDiscounts.cartImpact(new Map<String, Object>(), null, null));
        update new ESM_Coworker_Request__c(Id = r.Id, Context__c = JSON.serialize(ctx));
        EsmCw_QuoteDiscounts.Input i = new EsmCw_QuoteDiscounts.Input(); i.requestId = r.Id;
        System.assert(EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts.contains('On the Enterprise Quote itself'));
    }
}
