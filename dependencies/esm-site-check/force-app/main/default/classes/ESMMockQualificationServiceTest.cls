@isTest
private class ESMMockQualificationServiceTest {

    static ESMMockQualificationService.Rule rule(String name, String field, String typ, String pat, Integer pr, String addr, Boolean svc, Boolean isDefault, Decimal pct) {
        ESMMockQualificationService.Rule r = new ESMMockQualificationService.Rule();
        r.name = name;
        r.matchField = field;
        r.matchType = typ;
        r.pattern = pat;
        r.priority = pr;
        r.addressResult = addr;
        r.addressMessage = addr == 'Valid' ? null : 'msg';
        r.serviceable = svc;
        r.technology = svc ? 'Fiber' : 'None';
        r.maxDownload = svc ? '1Gbps' : '0';
        r.maxUpload = svc ? '1Gbps' : '0';
        r.reason = 'reason';
        r.isDefault = isDefault;
        r.serviceablePercent = pct;
        return r;
    }

    static void useRules() {
        ESMMockQualificationService.testRules = new List<ESMMockQualificationService.Rule>{
            rule('Def', 'PostalCode', 'StartsWith', '', 999, 'Valid', true, true, 50),
            rule('Inv', 'PostalCode', 'StartsWith', '999', 10, 'Invalid', false, false, null),
            rule('Box', 'Street', 'Contains', 'PO Box', 20, 'Partial', false, false, null),
            rule('Blank', 'Street', 'Equals', '', 25, 'Invalid', false, false, null),
            rule('AK', 'State', 'Regex', '^AK$', 30, 'Valid', false, false, null)
        };
    }

    static Map<String, String> site(String street, String state, String zip) {
        return new Map<String, String>{ 'SiteName' => 'S', 'Street' => street, 'City' => 'X', 'State' => state, 'PostalCode' => zip, 'Country' => 'US' };
    }

    @isTest
    static void evaluateRules() {
        useRules();
        System.assertEquals('Invalid', ESMMockQualificationService.evaluate(site('1 Main', 'CA', '99901')).addressResult);
        System.assertEquals('Partial', ESMMockQualificationService.evaluate(site('PO Box 4', 'CA', '10001')).addressResult);
        System.assertEquals('Invalid', ESMMockQualificationService.evaluate(site('', 'CA', '10001')).addressResult);
        System.assertEquals(false, ESMMockQualificationService.evaluate(site('1 Main', 'AK', '10001')).serviceable);
        Integer served = 0;
        for (Integer i = 0; i < 40; i++) {
            ESMMockQualificationService.Outcome o = ESMMockQualificationService.evaluate(site('1 Main', 'CA', String.valueOf(10000 + i * 7)));
            System.assertEquals('Def', o.ruleName);
            if (o.serviceable) served++;
        }
        System.assert(served > 0 && served < 40, 'default rule should give mixed results');
    }

    @isTest
    static void evaluateWithoutRulesAndRealMetadata() {
        ESMMockQualificationService.testRules = new List<ESMMockQualificationService.Rule>();
        System.assertEquals('NoRule', ESMMockQualificationService.evaluate(site('1 Main', 'CA', '1')).ruleName);
        ESMMockQualificationService.testRules = null;
        System.assertNotEquals(null, ESMMockQualificationService.rules());
        ESMMockQualificationService.Rule bad = rule('R', 'City', 'Regex', '([', 1, 'Valid', true, false, null);
        System.assertEquals(false, ESMMockQualificationService.matches(bad, site('a', 'b', 'c')));
        bad.matchType = 'Unknown';
        System.assertEquals(false, ESMMockQualificationService.matches(bad, site('a', 'b', 'c')));
    }

    @isTest
    static void serviceabilityPayload() {
        useRules();
        ESMMockQualificationService.Outcome o = ESMMockQualificationService.evaluate(site('1 Main', 'AK', '10001'));
        Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(ESMMockQualificationService.serviceabilityJson(o, 'Site A', 'InternetAccess'));
        List<Object> items = (List<Object>) m.get('serviceQualificationItem');
        System.assertEquals('unqualified', ((Map<String, Object>) items[0]).get('qualificationResult'));
    }

    @isTest
    static void qualifyMembers() {
        useRules();
        System.assertEquals(0, ESMMockQualificationService.qualifyMembers(new List<Id>(), true, true).size());
        Account a = new Account(Name = 'UC8 Test');
        insert a;
        Opportunity opp = new Opportunity(Name = 'UC8', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert opp;
        Quote q = new Quote(Name = 'UC8 Q', OpportunityId = opp.Id);
        insert q;
        List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Site 1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location',
                vlocity_cmt__StreetAddress__c = '1 Main St', vlocity_cmt__City__c = 'Austin', vlocity_cmt__State__c = 'TX', vlocity_cmt__PostalCode__c = '73301'),
            new vlocity_cmt__QuoteMember__c(Name = 'Site 2', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location',
                vlocity_cmt__StreetAddress__c = '2 Main St', vlocity_cmt__City__c = 'Austin', vlocity_cmt__State__c = 'TX', vlocity_cmt__PostalCode__c = '99900')
        };
        insert ms;
        Test.startTest();
        List<ESMMockQualificationService.SiteResult> res = ESMMockQualificationService.qualifyMembers(new List<Id>{ ms[0].Id, ms[1].Id }, true, true);
        Test.stopTest();
        System.assertEquals(2, res.size());
        vlocity_cmt__QuoteMember__c m2 = [SELECT vlocity_cmt__AddressValidationResult__c, vlocity_cmt__ServiceabilityData__c FROM vlocity_cmt__QuoteMember__c WHERE Id = :ms[1].Id];
        System.assertEquals('Invalid', m2.vlocity_cmt__AddressValidationResult__c);
        System.assertNotEquals(null, m2.vlocity_cmt__ServiceabilityData__c);
    }

    @isTest
    static void restEndpoints() {
        useRules();
        for (String path : new List<String>{ '/services/apexrest/esm/mock/addressValidation', '/services/apexrest/esm/mock/serviceQualification', '/services/apexrest/esm/mock/other' }) {
            RestRequest req = new RestRequest();
            req.requestURI = path;
            req.httpMethod = 'GET';
            req.addParameter('postalCode', '99901');
            req.addParameter('name', 'Site');
            RestContext.request = req;
            RestContext.response = new RestResponse();
            ESMMockQualificationRest.doGet();
            System.assertNotEquals(null, RestContext.response.responseBody);
        }
    }
}