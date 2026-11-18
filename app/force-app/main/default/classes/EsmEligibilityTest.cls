@IsTest
private class EsmEligibilityTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Elig Test');
        insert a;
        Opportunity o = new Opportunity(Name = 'Elig Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Elig EQ', OpportunityId = o.Id);
        insert q;
        List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
        for (Integer i = 0; i < 30; i++)
            ms.add(new vlocity_cmt__QuoteMember__c(Name = 'Site ' + i, vlocity_cmt__QuoteId__c = q.Id,
                vlocity_cmt__City__c = Math.mod(i, 3) == 0 ? 'Bengaluru' : 'London',
                vlocity_cmt__BroadbandConnectionType__c = i < 20 ? 'Fiber' : (i < 28 ? 'Copper' : null)));
        insert ms;
        vlocity_cmt__CalculationMatrix__c mx = new vlocity_cmt__CalculationMatrix__c(Name = 'ProductEligibilityMatrix');
        insert mx;
        vlocity_cmt__CalculationMatrixVersion__c ver = new vlocity_cmt__CalculationMatrixVersion__c(Name = 'v2', vlocity_cmt__CalculationMatrixId__c = mx.Id, vlocity_cmt__VersionNumber__c = 2, vlocity_cmt__IsEnabled__c = true);
        insert ver;
        String f = 'FUNCTION(\'ESMCustomMatrixEligibilityImpl\', \'containsAny\', ';
        insert new List<vlocity_cmt__CalculationMatrixRow__c>{
            row(ver.Id, 'FF500', f + 'BroadbandConnectionType, \'Fiber\')', 'Needs fibre'),
            row(ver.Id, 'UNI', f + 'City, \'Bengaluru\')', 'Only in Bengaluru'),
            row(ver.Id, 'BOTH', f + 'City, \'Bengaluru\')', 'Only in Bengaluru'),
            row(ver.Id, 'BOTH', f + 'BroadbandConnectionType, \'Fiber,Copper\')', 'Needs fixed access'),
            row(ver.Id, 'ODD', f + 'AddressStatus, \'Valid\')', 'Address must be valid'),
            row(ver.Id, 'ODD2', 'FUNCTION(\'ESMCustomMatrixEligibilityImpl\', \'containsAll\', City, \'London\')', 'x')
        };
    }
    static vlocity_cmt__CalculationMatrixRow__c row(Id ver, String code, String expr, String msg) {
        return new vlocity_cmt__CalculationMatrixRow__c(Name = code, vlocity_cmt__CalculationMatrixVersionId__c = ver, vlocity_cmt__InputData__c = JSON.serialize(new Map<String, Object>{ 'ProductCode' => code }),
            vlocity_cmt__OutputData__c = JSON.serialize(new Map<String, Object>{ 'Expression' => expr, 'ErrorMessage' => msg, 'Result' => 'true' }));
    }

    @IsTest
    static void countsPerDistinctContext() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        Map<String, Object> r = EsmEligibility.evaluate(q.Id, null, null, null, null, null, null, false);
        Test.stopTest();
        System.assertEquals(30, (Integer) r.get('total'));
        Map<String, Object> p = (Map<String, Object>) r.get('products');
        System.assertEquals(10, (Integer) ((Map<String, Object>) p.get('FF500')).get('ineligible'), '8 copper + 2 not set');
        System.assertEquals(20, (Integer) ((Map<String, Object>) p.get('UNI')).get('ineligible'), '10 of 30 are in Bengaluru');
        // BOTH fails when either rule fails: not Bengaluru (20); the 2 without access are not in Bengaluru either -> 20
        Map<String, Object> both = (Map<String, Object>) p.get('BOTH');
        System.assertEquals(20, (Integer) both.get('ineligible'));
        System.assertEquals(2, ((List<Object>) both.get('reasons')).size());
        System.assert((Integer) r.get('contexts') <= 6, 'grouped by distinct (city, access)');
        System.assertEquals(2, ((List<Object>) r.get('unsupported')).size(), 'unknown field and unsupported function are reported');
        System.assert(String.valueOf(r.get('evaluatedBy')).contains('v2'));
    }

    @IsTest
    static void membersForGateAndCache() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Map<String, Object> r = EsmEligibility.evaluate(q.Id, null, null, null, null, null, new Set<String>{ 'FF500' }, true);
        Map<String, Object> ff = (Map<String, Object>) ((Map<String, Object>) r.get('products')).get('FF500');
        System.assertEquals(10, ((List<Object>) ff.get('memberIds')).size());
        System.assertEquals(1, ((Map<String, Object>) r.get('products')).size(), 'only the products asked for');
        Map<String, Object> again = EsmEligibility.evaluate(q.Id, null, null, null, null, null, new Set<String>{ 'FF500' }, true);
        System.assertEquals(true, again.get('cached'));
    }

    @IsTest
    static void restRouteAndHelpers() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/esmcart/bulkeligibility'; req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{ 'quoteId' => q.Id, 'productCodes' => new List<String>{ 'UNI' }, 'withMembers' => true }));
        RestContext.request = req; RestContext.response = new RestResponse();
        EsmCartApi.doPost();
        Map<String, Object> out = (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
        System.assertEquals(20, (Integer) ((Map<String, Object>) ((Map<String, Object>) out.get('products')).get('UNI')).get('ineligible'));
        System.assertEquals(null, EsmEligibility.fieldFor('AddressStatus'), 'not a field on locations');
        System.assertEquals('vlocity_cmt__BroadbandConnectionType__c', EsmEligibility.fieldFor('connectiontype'));
        System.assertEquals(false, EsmEligibility.passes(EsmEligibility.parse('X', 'FUNCTION(\'I\', \'containsAny\', City, \'A,B\')', null), ''));
        System.assertEquals(true, EsmEligibility.passes(EsmEligibility.parse('X', 'FUNCTION(\'I\', \'containsAny\', City, \'A,B\')', null), 'b'));
        System.assertEquals(null, EsmEligibility.parse('X', 'FUNCTION(\'I\', \'containsAny\', City, \'A\') && TRUE', null).fn, 'compound expressions are not parsed');
    }
}
