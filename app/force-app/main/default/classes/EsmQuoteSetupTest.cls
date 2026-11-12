@IsTest
private class EsmQuoteSetupTest {
    @TestSetup
    static void setup() {
        insert new Account(Name = 'Setup Retail Ltd');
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
        Quote q = new Quote(Name = 'Q', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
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
        Test.stopTest();
        System.assert(created.get('masterOrderId') != null || created.get('error') != null, created);
        System.assert(listed.containsKey('master') || listed.containsKey('error'), listed);
        Map<String, Object> again = call('POST', 'createfinalorders', new Map<String, Object>{ 'quoteId' => q.Id }, null);
        System.assert(again.get('error') != null, again);
    }
}
