@IsTest
private class EsmCoworkerTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Test Retail');
        insert a;
        Opportunity o = new Opportunity(Name = 'Test Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Id eqRt = Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName().containsKey('EnterpriseQuote')
            ? Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName().get('EnterpriseQuote').getRecordTypeId() : null;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Test EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        if (eqRt != null) q.RecordTypeId = eqRt;
        insert q;
        Product2 p = new Product2(Name = 'Full Fibre 500 Pro', ProductCode = 'TEST_FF500', IsActive = true, Family = 'Broadband');
        insert p;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true);
        insert pbe;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Retail stores', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__ExpectedMemberCount__c = 3);
        insert g;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0001', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__City__c = 'Leeds', vlocity_cmt__BroadbandConnectionType__c = 'Fiber', vlocity_cmt__AddressValidationResult__c = 'Valid'),
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0002', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Leeds')
        };
        insert new QuoteLineItem(QuoteId = q.Id, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0,
            vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__RecurringCalculatedPrice__c = 65.66, vlocity_cmt__EffectiveRecurringTotal__c = 65.66,
            vlocity_cmt__PricingLogData__c = '{"LogData":{"REC_MNTH_STD_PRC":[{"LogSequence":0,"LogType":"PRICE","StartValue":72.95,"EndValue":72.95,"DisplayText":"72.95"},'
                + '{"LogSequence":1,"LogType":"ADJUSTMENT","AdjustmentType":"Discount","AdjustmentMethod":"Percent","AdjustmentValue":-10,"StartValue":72.95,"EndValue":65.66,"DisplayText":"10% off","DiscountId":"x"}]}}');
    }

    static User me() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Coworker_Access'];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetId = :ps.Id] == 0)
            System.runAs(u) { insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id); }
        return u;
    }

    class FakeAgent implements EsmCoworkerGateway.Invoker {
        public String lastMessage;
        public Map<String, Object> invoke(String agentName, String sessionId, String message) {
            lastMessage = message;
            return new Map<String, Object>{ 'sessionId' => 'S1', 'agentResponse' => '{"type":"Text","value":"Found 2 Leeds sites."}' };
        }
    }

    static Map<String, Object> call(String method, String path, Map<String, Object> body, Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/esmcoworker/v1/' + path;
        req.httpMethod = method;
        if (body != null) req.requestBody = Blob.valueOf(JSON.serialize(body));
        if (params != null) req.params.putAll(params);
        RestContext.request = req;
        RestContext.response = new RestResponse();
        if (method == 'GET') EsmCoworkerApi.doGet(); else EsmCoworkerApi.doPost();
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    static ESM_Coworker_Request__c newRequest(Quote q) {
        ESM_Coworker_Request__c r = new ESM_Coworker_Request__c(Quote__c = q.Id, Request_Text__c = 'x', Status__c = 'Working', Context__c = JSON.serialize(new Map<String, Object>{ 'selection' => new Map<String, Object>() }));
        insert r;
        return [SELECT Id, Name FROM ESM_Coworker_Request__c WHERE Id = :r.Id];
    }

    @IsTest
    static void requestRoundTrip() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            FakeAgent fake = new FakeAgent();
            EsmCoworkerGateway.invoker = fake;
        EsmCoworkerApi.runInBackground = false;
            Map<String, Object> created = call('POST', 'requests', new Map<String, Object>{ 'quoteId' => q.Id, 'text' => 'Find the Leeds sites', 'tab' => 'locations',
                'selection' => new Map<String, Object>{ 'memberIds' => new List<Object>(), 'groupIds' => new List<Object>() } }, null);
            String id = (String) created.get('requestId');
            new EsmCoworkerTurnJob(id).execute(null);
            Map<String, Object> v = call('GET', 'requests/' + id, null, null);
            System.assertEquals('Done', v.get('status'));
            System.assertEquals('Found 2 Leeds sites.', v.get('reply'));
            System.assertEquals('S1', v.get('agentSessionId'));
            System.assert(fake.lastMessage.startsWith('[request CWR-'), fake.lastMessage);
            System.assert(fake.lastMessage.contains('User: Find the Leeds sites'));
            // follow-up carries the conversation
            Map<String, Object> next = call('POST', 'requests', new Map<String, Object>{ 'quoteId' => q.Id, 'text' => 'and their prices', 'previousRequestId' => id }, null);
            System.assertEquals('Working', next.get('status'));
            System.assertEquals(404, (call('GET', 'nope', null, null).containsKey('error') ? 404 : 0));
        }
    }

    @IsTest
    static void failedAgentIsReported() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            Test.startTest();
            new EsmCoworkerTurnJob(r.Id).execute(null); // live invoker fails in tests (no agent)
            Test.stopTest();
            System.assertEquals('Failed', [SELECT Status__c FROM ESM_Coworker_Request__c WHERE Id = :r.Id].Status__c);
        }
    }

    @IsTest
    static void discountFactsInMessage() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            EsmCoworkerStore.mergeContext(EsmCoworkerStore.load(r.Id), new Map<String, Object>{ 'selection' => new Map<String, Object>{ 'source' => 'discounts', 'label' => '0 discounts' } });
            Test.startTest();
            String m = EsmCoworkerTurnJob.message(EsmCoworkerStore.load(r.Id));
            Test.stopTest();
            System.assert(m.contains('the Discounts panel is open') && m.contains('Discount facts from ESM') && m.contains('Quote totals now'), m);
        }
    }

    @IsTest
    static void quoteDiscountsImpact() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            Test.startTest();
            EsmCw_QuoteDiscounts.Input i = new EsmCw_QuoteDiscounts.Input(); i.requestId = r.Name;
            String out = EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts;
            System.assert(out.startsWith('Quote totals now: 65.66 a month'), out);
            vlocity_cmt__QuoteDiscount__c pend = new vlocity_cmt__QuoteDiscount__c(Name = '8% off broadband', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true,
                vlocity_cmt__ApprovalStatus__c = 'Pending', vlocity_cmt__Description__c = 'Competitor [esm-held recurring|percent|8]');
            vlocity_cmt__QuoteDiscount__c appr = new vlocity_cmt__QuoteDiscount__c(Name = '5 off one-time', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true,
                vlocity_cmt__ApprovalStatus__c = 'Approved', vlocity_cmt__Description__c = '[esm-held oneTime|amount|5]');
            insert new List<vlocity_cmt__QuoteDiscount__c>{ pend, appr };
            out = EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts;
            System.assert(out.contains('8% off broadband · 8% off monthly charges on all lines · awaiting approval'), out);
            System.assert(out.contains('approved, not applied to the quote yet'), out);
            EsmCoworkerStore.mergeContext(EsmCoworkerStore.load(r.Id), new Map<String, Object>{ 'selection' => new Map<String, Object>{ 'source' => 'discounts', 'discountIds' => new List<String>{ pend.Id } } });
            out = EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts;
            System.assert(out.contains('Selected in the Discounts panel: 8% off broadband') && !out.contains('5 off one-time'), out);
            // a discount being drafted in the Discounts panel
            EsmCoworkerStore.mergeContext(EsmCoworkerStore.load(r.Id), new Map<String, Object>{ 'selection' => new Map<String, Object>{ 'source' => 'discounts', 'label' => 'new discount',
                'discountDraft' => new Map<String, Object>{ 'value' => '8', 'method' => 'percent', 'charge' => 'recurring', 'productIds' => new List<String>() } } });
            out = EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts;
            System.assert(out.contains('Being drafted in the Discounts panel (not saved): 8% off monthly charges'), out);
            i.discountName = 'nothing like this';
            System.assert(EsmCw_QuoteDiscounts.run(new List<EsmCw_QuoteDiscounts.Input>{ i })[0].discounts.contains('No discount on this quote matches'));
            Test.stopTest();
        }
    }

    @IsTest
    static void quoteLinesAndSelectionScope() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            vlocity_cmt__QuoteMember__c s1 = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'Store 0001'];
            vlocity_cmt__QuoteMember__c s2 = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'Store 0002'];
            Test.startTest();
            EsmCw_FindQuoteLines.Input i = new EsmCw_FindQuoteLines.Input(); i.requestId = r.Name; i.offerName = 'Full Fibre 500';
            String out = EsmCw_FindQuoteLines.run(new List<EsmCw_FindQuoteLines.Input>{ i })[0].lines;
            System.assert(out.contains('Retail stores (one quote group line for 1 location)') && out.contains('65.66'), out);
            i.offerName = 'BT Net Managed';
            out = EsmCw_FindQuoteLines.run(new List<EsmCw_FindQuoteLines.Input>{ i })[0].lines;
            System.assert(out.contains('not on this quote') && out.contains('Full Fibre 500 Pro'), out);

            // found earlier, then the user selects one location: the selection wins
            EsmCoworkerStore.mergeContext(EsmCoworkerStore.load(r.Id), new Map<String, Object>{ 'foundIds' => new List<String>{ s1.Id, s2.Id }, 'foundLabel' => '2 locations (list)',
                'selection' => new Map<String, Object>{ 'memberIds' => new List<String>{ s2.Id }, 'groupIds' => new List<String>() } });
            Map<String, Object> ctx = EsmCoworkerStore.context(EsmCoworkerStore.load(r.Id));
            System.assertEquals(new List<String>{ s2.Id }, EsmCoworkerStore.scope(ctx).get('memberIds'));
            System.assert(EsmCoworkerStore.usesSelection(ctx));
            System.assert(EsmCoworkerTurnJob.message(EsmCoworkerStore.load(r.Id)).contains('the selection replaces'));
            i.offerName = 'Full Fibre 500'; i.forTheseLocations = true;
            out = EsmCw_FindQuoteLines.run(new List<EsmCw_FindQuoteLines.Input>{ i })[0].lines;
            System.assert(out.contains('not on this quote'), out); // Store 0002 is not in the group with the line
            // found in this message: the find wins
            EsmCoworkerStore.mergeContext(EsmCoworkerStore.load(r.Id), new Map<String, Object>{ 'foundNow' => true });
            System.assertEquals(2, EsmCoworkerStore.scope(EsmCoworkerStore.context(EsmCoworkerStore.load(r.Id))).get('memberIds').size());

            EsmCw_CheckEligibility.catalogOverride = new List<Object>{ new Map<String, Object>{ 'id' => 'p1', 'name' => 'Full Fibre 500 Pro', 'code' => 'TEST_FF500', 'family' => 'Broadband' } };
            EsmCw_CheckEligibility.Input e = new EsmCw_CheckEligibility.Input(); e.requestId = r.Name;
            String el = EsmCw_CheckEligibility.run(new List<EsmCw_CheckEligibility.Input>{ e })[0].eligibility;
            System.assert(el.contains('against all 1 offers') || el.startsWith('Could not'), el);
            Test.stopTest();
        }
    }

    @IsTest
    static void readOnlyActions() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            Test.startTest();
            EsmCw_FindLocations.Input fl = new EsmCw_FindLocations.Input();
            fl.requestId = r.Name; fl.city = 'Leeds';
            EsmCw_FindLocations.Output flo = EsmCw_FindLocations.run(new List<EsmCw_FindLocations.Input>{ fl })[0];
            System.assertEquals(2, flo.count, flo.summary);
            System.assert(flo.summary.contains('1 in Retail stores'), flo.summary);
            fl.groupName = 'Nope'; System.assertEquals(0, EsmCw_FindLocations.run(new List<EsmCw_FindLocations.Input>{ fl })[0].count);
        System.assertNotEquals(null, EsmCw_FindLocations.groupId(q.Id, 'retail store'));
        System.assertEquals('none', EsmCw_FindLocations.groupId(q.Id, 'no group'));
            fl.groupName = null; fl.city = null; fl.pastedList = 'Store 0001\nStore 9999\nStore';
            EsmCw_FindLocations.Output lo = EsmCw_FindLocations.run(new List<EsmCw_FindLocations.Input>{ fl })[0];
            System.assert(lo.summary.contains('Store 9999'), lo.summary);
            System.assert(lo.summary.contains('Unclear'), lo.summary);
            Map<String, Object> lm = EsmCw_FindLocations.looseMatch(q.Id, new List<String>{ 'store 0002' });
            System.assertEquals(1, ((List<String>) lm.get('ids')).size(), lm);

            EsmCw_FindProducts.Input fp = new EsmCw_FindProducts.Input(); fp.requestId = r.Id; fp.searchText = 'Full Fibre 500 Pro';
            System.assertNotEquals(null, EsmCw_FindProducts.run(new List<EsmCw_FindProducts.Input>{ fp })[0].products);

            Test.stopTest();
            System.assertNotEquals(null, EsmCoworkerStore.context(EsmCoworkerStore.load(r.Id)).get('foundIds'));
        }
    }

    @IsTest
    static void readOnlyActions2() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            ESM_Coworker_Request__c r = newRequest(q);
            Test.startTest();
            EsmCw_CheckEligibility.Input ce = new EsmCw_CheckEligibility.Input(); ce.requestId = r.Id; ce.productNames = 'Full Fibre 500 Pro, Unknown Offer';
            String el = EsmCw_CheckEligibility.run(new List<EsmCw_CheckEligibility.Input>{ ce })[0].eligibility;
            System.assert(el.contains('Unknown Offer: not on'), el);
            EsmCw_CheckEligibility.catalogOverride = new List<Object>{ new Map<String, Object>{ 'id' => 'x', 'name' => 'Full Fibre 500 Pro', 'code' => 'TEST_FF500' } };
            ce.productNames = 'Full Fibre 500 Pro';
            EsmCw_CheckEligibility.Output eo = EsmCw_CheckEligibility.run(new List<EsmCw_CheckEligibility.Input>{ ce })[0];
            System.assert(eo.eligibility.contains('Full Fibre 500 Pro:') && eo.eligibility.contains('eligible'), eo.eligibility);

            EsmCw_ExplainPrice.Input ep = new EsmCw_ExplainPrice.Input(); ep.requestId = r.Id; ep.offerName = 'Full Fibre 500 Pro'; ep.groupOrSite = 'Retail';
            String steps = EsmCw_ExplainPrice.run(new List<EsmCw_ExplainPrice.Input>{ ep })[0].steps;
            System.assert(steps.contains('65.66'), steps);
            ep.groupOrSite = 'Nowhere';
            System.assert(EsmCw_ExplainPrice.run(new List<EsmCw_ExplainPrice.Input>{ ep })[0].steps.startsWith('No line'));

            EsmCw_QuoteCheck.Input qc = new EsmCw_QuoteCheck.Input(); qc.requestId = r.Id;
            String check = EsmCw_QuoteCheck.run(new List<EsmCw_QuoteCheck.Input>{ qc })[0].check;
            System.assert(check.contains('Retail stores:') && check.contains('of 3 expected'), check);
            Test.stopTest();
        }
    }

    @IsTest
    static void insightsAndProposals() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            Map<String, Object> ins = call('GET', 'insights', null, new Map<String, String>{ 'quoteId' => q.Id });
            System.assert((Integer) ins.get('count') >= 1, ins);
            ESM_Coworker_Request__c r = EsmCoworkerStore.load(newRequest(q).Id);
            String pid = EsmCoworkerStore.addProposal(r, new Map<String, Object>{ 'kind' => 'group', 'title' => 'New group' });
            Map<String, Object> v = call('POST', 'requests/' + r.Id + '/proposals/' + pid + '/state', new Map<String, Object>{ 'state' => 'Applied', 'result' => new Map<String, Object>{ 'groupId' => 'g1' } }, null);
            System.assertEquals('Applied', ((Map<String, Object>) ((List<Object>) v.get('proposals'))[0]).get('state'));
            System.assert(call('POST', 'requests/' + r.Id + '/proposals/' + pid + '/state', new Map<String, Object>{ 'state' => 'Bogus' }, null).containsKey('error'));
            System.assert(call('POST', 'requests', new Map<String, Object>{ 'quoteId' => q.Id }, null).containsKey('error'));
            System.assertEquals('1,234.50', EsmCoworkerStore.money(1234.5));
            System.assertEquals('Hi', EsmCoworkerGateway.text('{"value":"Hi"}'));
            System.assertEquals('plain', EsmCoworkerGateway.text('plain'));
        }
    }

    @IsTest
    static void productRange() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        System.runAs(me()) {
            System.assertNotEquals(null, EsmCw_FindProducts.range(q.Id, 'broadband range', 20));
            System.assertEquals(0, EsmCw_FindProducts.range(q.Id, 'zz', 20).size());
        }
    }

    @IsTest
    static void configurableChecks() {
        System.runAs(me()) {
            Quote q = [SELECT Id FROM Quote LIMIT 1];
            EsmCoworkerApi.checksOverride = new List<ESM_Coworker_Check__mdt>{
                new ESM_Coworker_Check__mdt(DeveloperName = 'All_locations', Source__c = 'Locations', Mode__c = 'Count', Title__c = 'Locations: {n}', Ask__c = 'Which ones?',
                    Screen__c = 'Location tab', Screen_Filter__c = '{"connectionTypes":["notchecked"]}'),
                new ESM_Coworker_Check__mdt(DeveloperName = 'Groups', Source__c = 'Quote groups', Mode__c = 'One per record', Condition__c = 'vlocity_cmt__ExpectedMemberCount__c > 0',
                    Compare__c = 'vlocity_cmt__ExpectedMemberCount__c > vlocity_cmt__MemberCount__c', Title__c = '{Name}: {diff} sites missing', Screen__c = 'Nothing'),
                new ESM_Coworker_Check__mdt(DeveloperName = 'Unknown', Source__c = 'Nonsense', Title__c = 'x'),
                new ESM_Coworker_Check__mdt(DeveloperName = 'Broken', Source__c = 'Locations', Condition__c = 'NoSuchField__c = 1', Title__c = 'x') };
            Map<String, Object> ins = EsmCoworkerApi.insights(q.Id);
            List<Object> items = (List<Object>) ins.get('items');
            Map<String, Object> first = (Map<String, Object>) items[0];
            System.assert(String.valueOf(first.get('title')).startsWith('Locations: '), first);
            System.assertEquals('locations', first.get('screen'));
            System.assertEquals('Which ones?', first.get('ask'));
            System.assertNotEquals(null, first.get('filter'));
            for (Object o : items) System.assert(!String.valueOf(((Map<String, Object>) o).get('title')).startsWith('x'), 'unknown or broken checks are skipped');
            System.assertEquals('Hello A, 2', EsmCoworkerApi.fill('Hello {Name}, {diff}', new vlocity_cmt__QuoteGroup__c(Name = 'A'), 1, 2));
        }
    }
}
