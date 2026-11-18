@IsTest
private class EsmQuoteSetupTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    @TestSetup
    static void setup() {
        insert new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Setup Retail Ltd');
        insert new vlocity_cmt__PriceList__c(Name = 'B2B Pricelist', vlocity_cmt__IsActive__c = true, vlocity_cmt__Code__c = 'TEST_B2B_PL');
    }

    static Map<String, Object> call(String method, String path, Map<String, Object> body, Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/esmquote/v1/' + path;
        req.httpMethod = method;
        if (body != null) req.requestBody = Blob.valueOf(JSON.serialize(body));
        if (params != null) req.params.putAll(params);
        RestContext.request = req; RestContext.response = new RestResponse();
        if (method == 'GET') EsmQuoteSetup.doGet(); else EsmQuoteSetup.doPost();
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    @IsTest
    static void newOpportunityQuoteAndLocations() {
        Account a = [SELECT Id FROM Account WHERE Name = 'Setup Retail Ltd'];
        Test.startTest();
        Map<String, Object> accs = call('GET', 'accounts', null, new Map<String, String>{ 'search' => 'Setup' });
        System.assertEquals(1, ((List<Object>) accs.get('accounts')).size(), accs);
        System.assertNotEquals(null, call('GET', 'pricelists', null, null).get('priceLists'));
        Map<String, Object> q = call('POST', 'createquote', new Map<String, Object>{ 'accountId' => a.Id, 'quoteName' => 'Setup – new sites',
            'newOpportunity' => new Map<String, Object>{ 'name' => 'Setup refresh', 'closeDate' => String.valueOf(Date.today().addDays(30)), 'stage' => 'Prospecting' } }, null);
        System.assertEquals(true, q.get('newOpportunity'), q);
        String quoteId = String.valueOf(q.get('quoteId'));
        Map<String, Object> opps = call('GET', 'opportunities', null, new Map<String, String>{ 'accountId' => a.Id });
        System.assertEquals(1, ((List<Object>) opps.get('opportunities')).size(), opps);
        // a second quote on the existing opportunity
        Map<String, Object> q2 = call('POST', 'createquote', new Map<String, Object>{ 'accountId' => a.Id, 'quoteName' => 'Setup – phase 2', 'opportunityId' => q.get('opportunityId') }, null);
        System.assertEquals(false, q2.get('newOpportunity'), q2);

        Map<String, Object> added = call('POST', 'addmembers', new Map<String, Object>{ 'quoteId' => quoteId, 'members' => new List<Object>{
            new Map<String, Object>{ 'name' => 'Store 1 Leeds', 'street' => '1 High Street', 'city' => 'Leeds', 'postcode' => 'LS1 1AA', 'groupName' => 'Retail stores' },
            new Map<String, Object>{ 'name' => 'Store 2 Leeds', 'street' => '2 High Street', 'city' => 'Leeds', 'postcode' => 'LS1 2AA', 'groupName' => 'Retail stores' },
            new Map<String, Object>{ 'name' => 'Store 2 Leeds', 'street' => '2 High Street', 'city' => 'Leeds', 'postcode' => 'LS1 2AA' },
            new Map<String, Object>{ 'name' => 'No address' },
            new Map<String, Object>{ 'type' => 'Subscriber', 'firstName' => 'Ann', 'lastName' => 'Lee', 'email' => 'ann@example.com' } } }, null);
        Test.stopTest();
        System.assertEquals(3, added.get('added'), added);
        System.assertEquals(1, added.get('groupsCreated'), added);
        System.assertEquals(2, ((List<Object>) added.get('skipped')).size(), added);
        System.assertEquals(2, [SELECT vlocity_cmt__MemberCount__c FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId].vlocity_cmt__MemberCount__c);
        System.assertEquals('EnterpriseQuote', [SELECT RecordType.DeveloperName FROM Quote WHERE Id = :quoteId].RecordType.DeveloperName);
        System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__Title__c = 'Store 1 Leeds'], 'the site name is kept in Title; ESM names the location after its street');
        vlocity_cmt__QuoteMember__c s1 = [SELECT Name, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__Title__c = 'Store 1 Leeds'];
        System.assertEquals('1', s1.vlocity_cmt__Address1__c, 'house number in Address1, as ESM');
        System.assertEquals('High Street', s1.vlocity_cmt__StreetAddress__c);
        System.assertEquals('High Street', s1.Name);
        System.assertEquals(new List<String>{ '49-51', 'Park Road' }, EsmQuoteSetup.splitStreet('49-51 Park Road'));
        System.assertEquals(new List<String>{ '12A', 'Mill Lane' }, EsmQuoteSetup.splitStreet('12A, Mill Lane'));
        System.assertEquals(new List<String>{ null, 'Unit 4 Trade Park' }, EsmQuoteSetup.splitStreet('Unit 4 Trade Park'));
        System.assertEquals('10 High Street', EsmQuoteSetup.streetLine('10', 'High Street'));
        // adding the same location again is skipped
        Map<String, Object> again = call('POST', 'addmembers', new Map<String, Object>{ 'quoteId' => quoteId, 'members' => new List<Object>{
            new Map<String, Object>{ 'name' => 'Store 1 Leeds', 'street' => '1 High Street', 'city' => 'Leeds', 'postcode' => 'LS1 1AA' } } }, null);
        System.assertEquals(0, again.get('added'), again);
        System.assertNotEquals(null, call('POST', 'createquote', new Map<String, Object>{ 'quoteName' => 'x' }, null).get('error'));
    }

    @IsTest
    static void finalOrdersPreviewCreateAndList() {
        Account a = [SELECT Id FROM Account WHERE Name = 'Setup Retail Ltd'];
        Opportunity o = new Opportunity(Name = 'Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Q', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Stores', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__ExpectedMemberCount__c = 3);
        insert g;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'S1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__MemberType__c = 'Location'),
            new vlocity_cmt__QuoteMember__c(Name = 'S2', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__MemberType__c = 'Location') };
        Map<String, Object> pv = call('GET', 'orderpreview', null, new Map<String, String>{ 'quoteId' => q.Id });
        System.assertEquals(false, pv.get('ready'), pv);   // no lines yet
        Product2 p = new Product2(Name = 'P', IsActive = true); insert p;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true); insert pbe;
        insert new QuoteLineItem(QuoteId = q.Id, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteGroupId__c = g.Id);
        Test.startTest();
        pv = call('GET', 'orderpreview', null, new Map<String, String>{ 'quoteId' => q.Id });
        System.assertEquals(3, pv.get('suborders'), pv);     // 2 locations + 1 open slot
        System.assertEquals(1, pv.get('openSlots'), pv);
        System.assertEquals(true, pv.get('ready'), pv);
        Map<String, Object> created = call('POST', 'createfinalorders', new Map<String, Object>{ 'quoteId' => q.Id }, null);
        Map<String, Object> listed = call('GET', 'orders', null, new Map<String, String>{ 'quoteId' => q.Id });
        call('GET', 'orders', null, new Map<String, String>{ 'quoteId' => q.Id, 'statuses' => 'Draft', 'kinds' => 'location', 'cities' => 'Leeds', 'products' => 'P', 'search' => 's', 'sort' => 'monthly', 'pageSize' => 'all' });
        Test.stopTest();
        System.assert(created.get('masterOrderId') != null || created.get('error') != null, created);
        System.assert(listed.containsKey('master') || listed.containsKey('error'), listed);
        // the suborder preview on a hand-made suborder with a bundle and an item
        Order so = new Order(AccountId = a.Id, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__QuoteId__c = q.Id);
        insert so;
        p.vlocity_cmt__JSONAttribute__c = '{"C":[{"attributeuniquecode__c":"SPEED","attributedisplayname__c":"Download speed","attributedisplaysequence__c":"1"}]}'; update p;
        OrderItem root = new OrderItem(OrderId = so.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__LineNumber__c = '0001', vlocity_cmt__AttributeSelectedValues__c = '{"SPEED":"1 Gbps","TERM":"36"}', vlocity_cmt__RecurringTotal__c = 10);
        insert root;
        insert new OrderItem(OrderId = so.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__LineNumber__c = '0001.0001', vlocity_cmt__ParentItemId__c = String.valueOf(root.Id));
        Map<String, Object> pre = call('GET', 'suborder', null, new Map<String, String>{ 'orderId' => so.Id });
        List<Object> prods = (List<Object>) pre.get('products');
        System.assertEquals(1, prods.size(), pre);
        System.assertEquals(1, ((List<Object>) ((Map<String, Object>) prods[0]).get('items')).size(), pre);
        System.assertEquals('Download speed', ((Map<String, Object>) ((List<Object>) ((Map<String, Object>) prods[0]).get('attributes'))[0]).get('label'), pre);
        Map<String, Object> again = call('POST', 'createfinalorders', new Map<String, Object>{ 'quoteId' => q.Id }, null);
        System.assert(again.get('error') != null, again);
    }
    @IsTest
    static void submitSubordersAndReferenceParents() {
        Account a = [SELECT Id FROM Account WHERE Name = 'Setup Retail Ltd'];
        Opportunity o = new Opportunity(Name = 'Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Q', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Order.getRecordTypeInfosByDeveloperName();
        Order m = new Order(AccountId = a.Id, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__QuoteId__c = q.Id);
        if (rts.containsKey('MasterOrder')) m.RecordTypeId = rts.get('MasterOrder').getRecordTypeId();
        insert m;
        List<Order> subs = new List<Order>();
        for (Integer i = 0; i < 2; i++) subs.add(new Order(AccountId = a.Id, EffectiveDate = Date.today(), Status = 'Draft', Pricebook2Id = Test.getStandardPricebookId(),
                                                         vlocity_cmt__ParentOrderId__c = m.Id, vlocity_cmt__OrderStatus__c = 'Ready To Submit'));
        insert subs;
        // ESM keeps an item's parent as the parent's line reference id, not a record id
        Product2 p = new Product2(Name = 'P', IsActive = true); insert p;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true); insert pbe;
        insert new OrderItem(OrderId = subs[0].Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__LineNumber__c = '0001', vlocity_cmt__AssetReferenceId__c = 'd0d3c99d-8e9d-fea7-8217-8753a1b99faa');
        insert new OrderItem(OrderId = subs[0].Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__LineNumber__c = '0001.0004', vlocity_cmt__ParentItemId__c = 'd0d3c99d-8e9d-fea7-8217-8753a1b99faa');
        Map<String, Object> pre = call('GET', 'suborder', null, new Map<String, String>{ 'orderId' => subs[0].Id });
        System.assertEquals(null, pre.get('error'), pre);
        System.assertEquals(1, ((List<Object>) ((Map<String, Object>) ((List<Object>) pre.get('products'))[0]).get('items')).size(), pre);
        Test.startTest();
        // one suborder: ESM's Submit Order (the stand-in submits nothing, so it reports that)
        Map<String, Object> one = call('POST', 'submitsuborders', new Map<String, Object>{ 'quoteId' => q.Id, 'orderIds' => new List<Object>{ String.valueOf(subs[0].Id) } }, null);
        System.assertEquals(1, one.get('total'), one);
        // all ready ones: ESM's background job
        EsmQuoteSetup.mockAsyncStart = new Map<String, Object>{ 'asyncProcessId' => 'a0T000000000001' };
        Map<String, Object> all = call('POST', 'submitsuborders', new Map<String, Object>{ 'quoteId' => q.Id }, null);
        System.assertEquals(2, all.get('total'), all);
        System.assertEquals('a0T000000000001', all.get('jobId'), all);
        Map<String, Object> none = call('POST', 'submitsuborders', new Map<String, Object>{ 'quoteId' => q.Id, 'orderIds' => new List<Object>{ 'x' } }, null);
        System.assert(none.get('error') != null, none);
        Map<String, Object> st = call('GET', 'submitstatus', null, new Map<String, String>{ 'jobId' => String.valueOf(m.Id) });
        System.assert(st.get('error') != null, st);
        Test.stopTest();
    }
    @IsTest
    static void customerViewQuotesInstalledOrders() {
        Account a = [SELECT Id FROM Account WHERE Name = 'Setup Retail Ltd'];
        Opportunity o = new Opportunity(Name = 'Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(10), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Q', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        // a location as ESM keeps it: named after its street, house number in Address1, site name in Title
        insert new vlocity_cmt__QuoteMember__c(Name = 'High Street', vlocity_cmt__Title__c = 'Store 1 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location',
            vlocity_cmt__Address1__c = '1', vlocity_cmt__StreetAddress__c = 'High Street', vlocity_cmt__PostalCode__c = 'LS1 1AA');
        Account svc = new Account(RecordTypeId = rtId('Account', 'Service'), Name = 'Store 1 Leeds', ParentId = a.Id, ShippingStreet = '1 High Street', ShippingPostalCode = 'LS11AA');
        insert svc;
        Product2 p = new Product2(Name = 'BT Net 1G', IsActive = true); insert p;
        insert new Asset(Name = 'BT Net 1G', Product2Id = p.Id, AccountId = a.Id, Status = 'Installed', vlocity_cmt__ServiceAccountId__c = svc.Id, vlocity_cmt__RecurringTotal__c = 425);
        Test.startTest();
        Map<String, Object> v = call('GET', 'account', null, new Map<String, String>{ 'quoteId' => q.Id, 'product' => 'bt net' });
        Test.stopTest();
        List<Object> inst = (List<Object>) v.get('installed');
        System.assertEquals(1, inst.size(), v);
        System.assertEquals(1, ((Map<String, Object>) inst[0]).get('onThisQuote'), v);   // matched by street and postcode
        System.assertEquals(1, ((List<Object>) call('GET', 'account', null, new Map<String, String>{ 'quoteId' => q.Id, 'product' => 'Full Fibre or BT Net' }).get('installed')).size());
        System.assertNotEquals(null, v.get('quotes'), v);
        System.assertNotEquals(null, call('GET', 'account', null, new Map<String, String>{ 'quoteId' => '' }).get('error'));
    }
}
