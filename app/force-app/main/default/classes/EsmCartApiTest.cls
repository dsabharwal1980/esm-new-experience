@IsTest
private class EsmCartApiTest {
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
        Product2 p = new Product2(Name = 'Full Fibre 500 Pro', ProductCode = 'TEST_FF500', IsActive = true, Family = 'Broadband',
            vlocity_cmt__JSONAttribute__c = '{"CAT":[{"attributedisplayname__c":"Download speed","attributefilterable__c":true,"value__c":"500 Mbps"}]}');
        insert p;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true);
        insert pbe;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Retail stores', vlocity_cmt__QuoteId__c = q.Id);
        insert g;
        insert new vlocity_cmt__QuoteMember__c(Name = 'Store 0001', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id,
            vlocity_cmt__City__c = 'London', vlocity_cmt__BroadbandConnectionType__c = 'Fiber');
        insert new QuoteLineItem(QuoteId = q.Id, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0,
            vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__RecurringCalculatedPrice__c = 65.66, vlocity_cmt__EffectiveRecurringTotal__c = 65.66,
            vlocity_cmt__PricingLogData__c = '{"LogData":{"REC_MNTH_STD_PRC":[{"LogSequence":0,"LogType":"PRICE","StartValue":72.95,"EndValue":72.95,"DisplayText":"72.95"},'
                + '{"LogSequence":1,"LogType":"ADJUSTMENT","AdjustmentType":"Discount","AdjustmentMethod":"Percent","AdjustmentValue":-10,"StartValue":72.95,"EndValue":65.66,"DisplayText":"10% off","DiscountId":"x"}]}}');
    }

    private static Map<String, Object> callGet(String path, Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/esmcart/' + path;
        req.httpMethod = 'GET';
        if (params != null) req.params.putAll(params);
        RestContext.request = req;
        RestContext.response = new RestResponse();
        EsmCartApi.doGet();
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }
    private static Map<String, Object> callPost(String path, Map<String, Object> body) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/esmcart/' + path;
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(body));
        RestContext.request = req;
        RestContext.response = new RestResponse();
        EsmCartApi.doPost();
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    @IsTest
    static void readRoutes() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        System.assertNotEquals(null, callGet('quotes', null).get('quotes'));
        Map<String, Object> ctx = callGet('context', new Map<String, String>{ 'quoteId' => q.Id });
        System.assertNotEquals(null, ctx.get('scope'));
        Map<String, Object> members = callGet('members', new Map<String, String>{ 'quoteId' => q.Id, 'search' => 'Store', 'page' => '1', 'pageSize' => '10', 'connectionType' => 'Fiber' });
        System.assertEquals(1, (Integer) members.get('total'));
        System.assertEquals(1, (Integer) callGet('memberids', new Map<String, String>{ 'quoteId' => q.Id, 'city' => 'London' }).get('total'));
        callGet('catalog', new Map<String, String>{ 'quoteId' => q.Id });
        Map<String, Object> lines = callGet('quotelines', new Map<String, String>{ 'quoteId' => q.Id });
        List<Object> products = (List<Object>) lines.get('products');
        System.assertEquals(1, products.size());
        Map<String, Object> v = (Map<String, Object>) ((List<Object>) ((Map<String, Object>) products[0]).get('variants'))[0];
        System.assertEquals(2, ((List<Object>) v.get('recurringTrail')).size(), 'list price + discount step');
        // Summary as in ESM: one row per root line, paged
        Map<String, Object> sum = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'page' => '1', 'pageSize' => '10' });
        System.assertEquals(1, (Integer) sum.get('total'));
        System.assertEquals(1, ((List<Object>) sum.get('rows')).size());
        System.assertEquals(0, ((List<Object>) callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'search' => 'zzz-none' }).get('rows')).size());
        System.assertEquals(404, (callGet('nope', null).containsKey('error') ? 404 : 0));
        Test.stopTest();
    }

    @IsTest
    static void finishEditKeepsLineWithoutReplacement() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        QuoteLineItem l = [SELECT Id FROM QuoteLineItem LIMIT 1];
        Test.startTest();
        Map<String, Object> r = callPost('finishedit', new Map<String, Object>{ 'quoteId' => q.Id, 'oldRootIds' => new List<Object>{ l.Id } });
        Test.stopTest();
        System.assertEquals(0, (Integer) r.get('removedLines'), 'no replacement exists, so the line is kept');
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem]);
    }

    @IsTest
    static void editSaveReplacesOnlyTheOldRecords() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        QuoteLineItem l = [SELECT Id, Product2Id, PricebookEntryId, QuoteId FROM QuoteLineItem LIMIT 1];
        vlocity_cmt__QuoteGroup__c g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c LIMIT 1];
        insert new vlocity_cmt__QuoteMember__c(Name = 'M1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id);
        update new QuoteLineItem(Id = l.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__RootItemId__c = 'ref-1', vlocity_cmt__AssetReferenceId__c = 'ref-1');
        Test.startTest();
        Map<String, Object> prep = callPost('prepareeditsave', new Map<String, Object>{ 'quoteId' => q.Id, 'oldRootIds' => new List<Object>{ l.Id } });
        System.assertEquals(1, ((List<Object>) prep.get('oldLineIds')).size(), prep);
        System.assert(prep.get('groupSize') != null, prep);
        // ESM's copy: same offer and group, same references, another record
        QuoteLineItem copy = new QuoteLineItem(QuoteId = q.Id, Product2Id = l.Product2Id, PricebookEntryId = l.PricebookEntryId, Quantity = 1, UnitPrice = 0,
            vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__RootItemId__c = 'ref-1', vlocity_cmt__AssetReferenceId__c = 'ref-1');
        insert copy;
        Map<String, Object> r = callPost('finishedit', new Map<String, Object>{ 'quoteId' => q.Id, 'oldRootIds' => new List<Object>{ l.Id }, 'oldLineIds' => prep.get('oldLineIds') });
        Test.stopTest();
        System.assertEquals(1, (Integer) r.get('removedLines'), r);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :l.Id], 'the old record is replaced');
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :copy.Id], 'the copy, sharing the references, stays');
    }

    @IsTest
    static void quoteDiscountsCreatePreviewRemove() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Group aq = [SELECT Id FROM Group WHERE DeveloperName = 'ESM_Discount_Approvals' AND Type = 'Queue' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if ([SELECT COUNT() FROM GroupMember WHERE GroupId = :aq.Id AND UserOrGroupId = :UserInfo.getUserId()] == 0) insert new GroupMember(GroupId = aq.Id, UserOrGroupId = UserInfo.getUserId());
        }
        QuoteLineItem l = [SELECT Id, Product2Id FROM QuoteLineItem LIMIT 1];
        vlocity_cmt__QuoteGroup__c g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c LIMIT 1];
        g.vlocity_cmt__MemberCount__c = 10; update g;
        List<vlocity_cmt__PricingVariable__c> pvs = new List<vlocity_cmt__PricingVariable__c>();
        for (String c : new List<String>{ 'REC_MNTH_STD_PRC_ADJ_PCT', 'REC_MNTH_STD_PRC_ADJ_ABS', 'OT_STD_PRC_ADJ_PCT', 'OT_STD_PRC_ADJ_ABS' })
            if ([SELECT COUNT() FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = :c] == 0)
                pvs.add(new vlocity_cmt__PricingVariable__c(Name = c, vlocity_cmt__Code__c = c, vlocity_cmt__ChargeType__c = 'Adjustment', vlocity_cmt__Type__c = 'Price', vlocity_cmt__SubType__c = 'Standard', vlocity_cmt__IsActive__c = true));
        insert pvs;
        Test.startTest();
        // preview: 5% of the line's price (65.66 here, no list price on the test line) on 1 line of a group with 10 locations
        Map<String, Object> pv = callPost('discountpreview', new Map<String, Object>{ 'cartId' => q.Id, 'charge' => 'recurring', 'method' => 'percent', 'value' => 5 });
        System.assertEquals(1, pv.get('lines'));
        System.assertEquals(32.83, Decimal.valueOf(String.valueOf(pv.get('total'))).setScale(2));
        Map<String, Object> pv2 = callPost('discountpreview', new Map<String, Object>{ 'cartId' => q.Id, 'charge' => 'recurring', 'method' => 'amount', 'value' => 5, 'productIds' => new List<Object>{ 'none' } });
        System.assertEquals(0, pv2.get('lines'));
        // create a custom discount for chosen products, then list it
        Map<String, Object> added = callPost('adddiscount', new Map<String, Object>{ 'cartId' => q.Id, 'name' => 'Loyalty 5% monthly', 'charge' => 'recurring', 'method' => 'percent', 'value' => 5, 'productIds' => new List<Object>{ l.Product2Id } });
        System.assertNotEquals(null, added.get('createdId'));
        vlocity_cmt__QuoteDiscount__c d = [SELECT Id, vlocity_cmt__AppliesToAllItems__c, (SELECT vlocity_cmt__AdjustmentValue__c FROM vlocity_cmt__QuoteDiscountPricing__r), (SELECT Id FROM vlocity_cmt__QuoteDiscountItems__r) FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :String.valueOf(added.get('createdId'))];
        System.assertEquals(false, d.vlocity_cmt__AppliesToAllItems__c);
        System.assertEquals(1, d.vlocity_cmt__QuoteDiscountItems__r.size());
        Map<String, Object> list1 = callGet('discounts', new Map<String, String>{ 'cartId' => q.Id });
        System.assertEquals(1, ((List<Object>) list1.get('discounts')).size());
        if (d.vlocity_cmt__QuoteDiscountPricing__r.isEmpty()) {
            // with the approval process active, a custom discount is held: no pricing (no price changes) until it is approved
            System.assertEquals(true, ((Map<String, Object>) ((List<Object>) list1.get('discounts'))[0]).get('held'));
            System.assertEquals('percent', EsmCartApi.heldPricing([SELECT vlocity_cmt__Description__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :d.Id].vlocity_cmt__Description__c).get('method'));
            Boolean notYet = false;
            try { EsmCartApi.applyApprovedDiscount(new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => d.Id }); } catch (Exception e) { notYet = e.getMessage().contains('not approved'); }
            System.assert(notYet, 'cannot be applied before approval');
            update new vlocity_cmt__QuoteDiscount__c(Id = d.Id, vlocity_cmt__ApprovalStatus__c = 'Approved');
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c = :d.Id], 'approved is not applied');
            Map<String, Object> list2 = callPost('applydiscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => d.Id });
            System.assertEquals(1, list2.get('activated'), 'applied when the user chooses to');
        }
        System.assertEquals(-5, [SELECT vlocity_cmt__AdjustmentValue__c FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c = :d.Id LIMIT 1].vlocity_cmt__AdjustmentValue__c);
        // invalid input is refused with a plain message
        Map<String, Object> bad = callPost('adddiscount', new Map<String, Object>{ 'cartId' => q.Id, 'name' => 'Too much', 'method' => 'percent', 'value' => 150 });
        System.assert(String.valueOf(bad.get('error')).contains('100%'));
        // remove returns the definition so it can be undone
        Map<String, Object> rem = callPost('removediscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => d.Id });
        System.assertEquals('Loyalty 5% monthly', ((Map<String, Object>) rem.get('removed')).get('name'));
        // a working cart's changes reach the quote after Apply
        Map<String, Object> sync = callPost('syncdiscounts', new Map<String, Object>{ 'quoteId' => q.Id, 'remove' => new List<Object>{ 'Nothing like this' },
            'add' => new List<Object>{ new Map<String, Object>{ 'name' => 'One-time 20 off', 'charge' => 'oneTime', 'method' => 'amount', 'value' => 20 } } });
        System.assertEquals(1, sync.get('added'));
        System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND Name = 'One-time 20 off' AND vlocity_cmt__AppliesToAllItems__c = true]);
        Map<String, Object> sync2 = callPost('syncdiscounts', new Map<String, Object>{ 'quoteId' => q.Id, 'remove' => new List<Object>{ 'One-time 20 off' } });
        System.assertEquals(1, sync2.get('removed'));
        Map<String, Object> rp = callPost('reprice', new Map<String, Object>{ 'cartId' => q.Id });
        System.assertEquals(true, rp.get('done'), 'a small cart is priced at once by ESM priceCart');
        // a large quote: ESM's background bulk pricing, followed with repricestatus
        vlocity_cmt__AsyncProcess__c job = new vlocity_cmt__AsyncProcess__c(Name = 'Bulk price', vlocity_cmt__Status__c = 'InProgress', vlocity_cmt__ItemsToProcessList__c = '["a","b"]');
        insert job;
        EsmCartApi.forceBackgroundPricing = true;
        EsmCartApi.mockAsyncStart = new Map<String, Object>{ 'asyncProcessId' => job.Id, 'code' => 202 };
        Map<String, Object> bg = callPost('reprice', new Map<String, Object>{ 'cartId' => q.Id });
        System.assertEquals(false, bg.get('done'));
        System.assertEquals(job.Id, bg.get('jobId'));
        Map<String, Object> st = callGet('repricestatus', new Map<String, String>{ 'jobId' => job.Id });
        System.assertEquals(false, st.get('done'));
        System.assertEquals(2, st.get('total'));
        job.vlocity_cmt__Status__c = 'Success'; update job;
        System.assertEquals(true, callGet('repricestatus', new Map<String, String>{ 'jobId' => job.Id }).get('done'));
        Test.stopTest();
    }

    @IsTest
    static void customDiscountApproval() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Group g = [SELECT Id FROM Group WHERE DeveloperName = 'ESM_Discount_Approvals' AND Type = 'Queue' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if ([SELECT COUNT() FROM GroupMember WHERE GroupId = :g.Id AND UserOrGroupId = :UserInfo.getUserId()] == 0) insert new GroupMember(GroupId = g.Id, UserOrGroupId = UserInfo.getUserId());
        }
        List<vlocity_cmt__PricingVariable__c> pvs = new List<vlocity_cmt__PricingVariable__c>();
        for (String c : new List<String>{ 'REC_MNTH_STD_PRC_ADJ_PCT', 'REC_MNTH_STD_PRC_ADJ_ABS', 'OT_STD_PRC_ADJ_PCT', 'OT_STD_PRC_ADJ_ABS' })
            if ([SELECT COUNT() FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = :c] == 0)
                pvs.add(new vlocity_cmt__PricingVariable__c(Name = c, vlocity_cmt__Code__c = c, vlocity_cmt__ChargeType__c = 'Adjustment', vlocity_cmt__Type__c = 'Price', vlocity_cmt__SubType__c = 'Standard', vlocity_cmt__IsActive__c = true));
        insert pvs;
        Test.startTest();
        // a custom discount on the Enterprise Quote goes for approval
        Map<String, Object> added = callPost('adddiscount', new Map<String, Object>{ 'cartId' => q.Id, 'name' => 'Deal 7%', 'charge' => 'recurring', 'method' => 'percent', 'value' => 7, 'reason' => 'Matching a competitor' });
        Id did = (Id) String.valueOf(added.get('createdId'));
        System.assertEquals('Pending', [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :did].vlocity_cmt__ApprovalStatus__c);
        Map<String, Object> l = callGet('discounts', new Map<String, String>{ 'cartId' => q.Id });
        Map<String, Object> d0 = (Map<String, Object>) ((List<Object>) l.get('discounts'))[0];
        System.assertEquals(true, d0.get('canDecide'));
        System.assertNotEquals(null, d0.get('approver'));
        System.assertEquals(true, ((Map<String, Object>) l.get('approval')).get('active'));
        // rejecting needs a reason
        Map<String, Object> bad = callPost('decidediscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => did, 'decision' => 'Reject' });
        System.assert(String.valueOf(bad.get('error')).contains('why'));
        callPost('decidediscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => did, 'decision' => 'Reject', 'comments' => 'Too deep for this deal size' });
        System.assertEquals('Rejected', [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :did].vlocity_cmt__ApprovalStatus__c);
        Map<String, Object> l2 = callGet('discounts', new Map<String, String>{ 'cartId' => q.Id });
        System.assertEquals('Too deep for this deal size', ((Map<String, Object>) ((List<Object>) l2.get('discounts'))[0]).get('decisionComment'));
        // send again, then approve
        callPost('resubmitdiscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => did, 'reason' => 'Agreed with the customer for 3 years' });
        callPost('decidediscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => did, 'decision' => 'Approve', 'comments' => 'OK' });
        System.assertEquals('Approved', [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :did].vlocity_cmt__ApprovalStatus__c);
        Test.stopTest();
    }

    @IsTest
    static void pendingDiscountRemovalRecallsApproval() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Group g = [SELECT Id FROM Group WHERE DeveloperName = 'ESM_Discount_Approvals' AND Type = 'Queue' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            if ([SELECT COUNT() FROM GroupMember WHERE GroupId = :g.Id AND UserOrGroupId = :UserInfo.getUserId()] == 0) insert new GroupMember(GroupId = g.Id, UserOrGroupId = UserInfo.getUserId());
        }
        if ([SELECT COUNT() FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = 'REC_MNTH_STD_PRC_ADJ_PCT'] == 0)
            insert new vlocity_cmt__PricingVariable__c(Name = 'REC_MNTH_STD_PRC_ADJ_PCT', vlocity_cmt__Code__c = 'REC_MNTH_STD_PRC_ADJ_PCT', vlocity_cmt__ChargeType__c = 'Adjustment', vlocity_cmt__Type__c = 'Price', vlocity_cmt__SubType__c = 'Standard', vlocity_cmt__IsActive__c = true);
        Test.startTest();
        Map<String, Object> a2 = callPost('adddiscount', new Map<String, Object>{ 'cartId' => q.Id, 'name' => 'Deal 3%', 'charge' => 'recurring', 'method' => 'percent', 'value' => 3 });
        Id did = (Id) String.valueOf(a2.get('createdId'));
        System.assertEquals(1, [SELECT COUNT() FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId = :did]);
        callPost('removediscount', new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => did });
        System.assertEquals(0, [SELECT COUNT() FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId = :did]);
        Test.stopTest();
    }

    @IsTest
    static void cartAndDiscountRoutes() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        vlocity_cmt__QuoteDiscount__c d = new vlocity_cmt__QuoteDiscount__c(Name = '10% off recurring', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true);
        insert d;
        List<vlocity_cmt__PricingVariable__c> pv = [SELECT Id FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = 'REC_MNTH_STD_PRC_ADJ_PCT' LIMIT 1];
        if (!pv.isEmpty()) insert new vlocity_cmt__QuoteDiscountPricing__c(vlocity_cmt__QuoteDiscountId__c = d.Id, vlocity_cmt__AdjustmentValue__c = -10, vlocity_cmt__PricingVariableId__c = pv[0].Id);
        Test.startTest();
        Map<String, Object> ctx = callGet('context', new Map<String, String>{ 'quoteId' => q.Id });
        System.assertNotEquals(null, ctx.get('quoteAdjustments'));
        Map<String, Object> cart = callGet('cart', new Map<String, String>{ 'cartId' => q.Id });
        System.assertNotEquals(null, cart);
        callPost('save', new Map<String, Object>{ 'cartId' => q.Id, 'quoteId' => q.Id });
        Test.stopTest();
    }

    @IsTest
    static void scopedRoutes() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        vlocity_cmt__QuoteGroup__c g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c LIMIT 1];
        vlocity_cmt__QuoteMember__c m = [SELECT Id FROM vlocity_cmt__QuoteMember__c LIMIT 1];
        Test.startTest();
        Map<String, String> both = new Map<String, String>{ 'quoteId' => q.Id, 'groupIds' => g.Id, 'memberIds' => m.Id };
        System.assertEquals(1, (Integer) ((Map<String, Object>) callGet('context', both).get('scope')).get('total'));
        callGet('context', new Map<String, String>{ 'quoteId' => q.Id, 'memberIds' => m.Id });
        callGet('members', new Map<String, String>{ 'quoteId' => q.Id, 'groupIds' => g.Id, 'groupId' => g.Id, 'targetGroupIds' => g.Id });
        callGet('memberids', new Map<String, String>{ 'quoteId' => q.Id, 'groupIds' => g.Id, 'targetGroupIds' => g.Id, 'connectionType' => 'Fiber' });
        System.assertEquals(1, ((List<Object>) callGet('quotelines', new Map<String, String>{ 'quoteId' => q.Id, 'groupIds' => g.Id }).get('products')).size());
        Test.stopTest();
    }

    @IsTest
    static void promotionAndManualSteps() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        QuoteLineItem l = [SELECT Id FROM QuoteLineItem LIMIT 1];
        vlocity_cmt__Promotion__c pr = new vlocity_cmt__Promotion__c(Name = 'Launch 15% off', vlocity_cmt__Code__c = 'TEST_PROMO', vlocity_cmt__IsActive__c = true);
        insert pr;
        l.vlocity_cmt__RecurringCalculatedPrice__c = 52.71;
        l.vlocity_cmt__PricingLogData__c = '{"LogData":{"REC_MNTH_STD_PRC":['
            + '{"LogSequence":0,"LogType":"PRICE","StartValue":72.95,"EndValue":72.95,"DisplayText":"72.95"},'
            + '{"LogSequence":2,"LogType":"ADJUSTMENT","AdjustmentType":"Discount","AdjustmentMethod":"Percent","AdjustmentValue":-15,"StartValue":65.66,"EndValue":55.81,"DisplayText":"15% off","PromotionId":"' + pr.Id + '"},'
            + '{"LogSequence":1,"LogType":"ADJUSTMENT","AdjustmentType":"Discount","AdjustmentMethod":"Percent","AdjustmentValue":-10,"StartValue":72.95,"EndValue":65.66,"DisplayText":"10% off","DiscountId":"x"},'
            + '{"LogSequence":3,"LogType":"ADJUSTMENT","AdjustmentType":"Discount","AdjustmentMethod":"Absolute","AdjustmentValue":-2,"StartValue":55.81,"EndValue":53.81,"DisplayText":"Discount applied by Admin","Source":"Agent","AppliedBy":"Admin","PricingAdjustmentId":"y"}]}}';
        update l;
        insert new vlocity_cmt__QuoteAppliedPromotion__c(vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__PromotionId__c = pr.Id);
        // ESM's CPQ_GetPromotionsAppliedToCart record, as returned in esm264 (field objects with a value)
        EsmCartApi.mockAppliedPromotions = new List<Object>{ new Map<String, Object>{ 'Id' => new Map<String, Object>{ 'value' => 'a4a000000000001AAA' },
            'vlocity_cmt__PromotionId__c' => new Map<String, Object>{ 'value' => String.valueOf(pr.Id) }, 'name' => 'Launch 15% off',
            'Description' => new Map<String, Object>{ 'value' => '15% off' } } };
        Test.startTest();
        Map<String, Object> lines = callGet('quotelines', new Map<String, String>{ 'quoteId' => q.Id });
        Map<String, Object> v = (Map<String, Object>) ((List<Object>) ((Map<String, Object>) ((List<Object>) lines.get('products'))[0]).get('variants'))[0];
        List<Object> trail = (List<Object>) v.get('recurringTrail');
        System.assertEquals(5, trail.size(), 'list, discount, promotion, manual, and the remaining manual difference to net');
        System.assertEquals('promotion', ((Map<String, Object>) trail[2]).get('kind'));
        System.assertNotEquals(null, ((Map<String, Object>) trail[2]).get('promotionId'));
        System.assertNotEquals(null, ((Map<String, Object>) trail[3]).get('adjustmentId'));
        callGet('context', new Map<String, String>{ 'quoteId' => q.Id });
        System.assertNotEquals(null, callGet('linetree', new Map<String, String>{ 'cartId' => q.Id, 'lineId' => l.Id }).get('items'));
        List<Object> ap = (List<Object>) callGet('appliedpromotions', new Map<String, String>{ 'cartId' => q.Id }).get('promotions');
        System.assertEquals(1, ap.size());
        System.assertEquals('TEST_PROMO', ((Map<String, Object>) ap[0]).get('code'), 'the promotion definition is added from the catalog');
        System.assertEquals('15% off', ((Map<String, Object>) ap[0]).get('description'));
        Test.stopTest();
    }

    @IsTest
    static void bundleTreeWithRules() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        QuoteLineItem root = [SELECT Id, Product2Id FROM QuoteLineItem LIMIT 1];
        Product2 child = new Product2(Name = 'Backup Router', ProductCode = 'TEST_BACKUP', IsActive = true);
        insert child;
        insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = child.Id, UnitPrice = 0, IsActive = true);
        insert new vlocity_cmt__ProductChildItem__c(Name = 'Backup Router', vlocity_cmt__ParentProductId__c = root.Product2Id, vlocity_cmt__ChildProductId__c = child.Id,
            vlocity_cmt__MinQuantity__c = 0, vlocity_cmt__MaxQuantity__c = 1, vlocity_cmt__Quantity__c = 0, vlocity_cmt__ChildLineNumber__c = '10');
        vlocity_cmt__ProductRelationship__c rel = new vlocity_cmt__ProductRelationship__c(Name = 'Dual adds backup', vlocity_cmt__Product2Id__c = root.Product2Id,
            vlocity_cmt__RelatedProductId__c = child.Id, vlocity_cmt__RelationshipType__c = 'Auto-Add', vlocity_cmt__MinQuantity__c = 0, vlocity_cmt__MaxQuantity__c = 1, vlocity_cmt__DefaultQuantity__c = 1);
        insert rel;
        insert new vlocity_cmt__ProductRelationship__c(Name = 'Relies', vlocity_cmt__Product2Id__c = child.Id, vlocity_cmt__RelatedProductId__c = root.Product2Id,
            vlocity_cmt__RelationshipType__c = 'ReliesOn', vlocity_cmt__MinQuantity__c = 0, vlocity_cmt__MaxQuantity__c = 1, vlocity_cmt__DefaultQuantity__c = 1);
        vlocity_cmt__Rule__c rule = new vlocity_cmt__Rule__c(Name = 'Dual adds backup', vlocity_cmt__IsActive__c = true);
        insert rule;
        vlocity_cmt__EntityFilter__c ef = new vlocity_cmt__EntityFilter__c(Name = 'Resilience Dual', vlocity_cmt__IsActive__c = true);
        insert ef;
        insert new vlocity_cmt__EntityFilterCondition__c(vlocity_cmt__EntityFilterId__c = ef.Id, vlocity_cmt__Type__c = 'Attribute',
            vlocity_cmt__FieldName__c = 'Cat:CAT.Service resilience:ATTR', vlocity_cmt__Operator__c = '=', vlocity_cmt__Value__c = 'Dual', vlocity_cmt__Index__c = 0);
        insert new vlocity_cmt__RuleFilter__c(vlocity_cmt__RuleId__c = rule.Id, vlocity_cmt__EntityFilterId__c = ef.Id, vlocity_cmt__Sequence__c = 10);
        insert new vlocity_cmt__RuleAction__c(vlocity_cmt__RuleId__c = rule.Id, vlocity_cmt__ProductRelationshipId__c = rel.Id, vlocity_cmt__Index__c = 1);
        // ESM getCartsItems: the root line, with the backup router as a child product not added yet (shape as returned in esm264)
        EsmCartApi.mockCartsItems = new Map<String, Object>{ 'records' => new List<Object>{ new Map<String, Object>{
            'fields' => new Map<String, Object>{ 'Product2Id' => String.valueOf(root.Product2Id), 'Name' => 'Root' },
            'nameResult' => new Map<String, Object>{ 'childProducts' => new Map<String, Object>{ 'records' => new List<Object>{ new Map<String, Object>{
                'fields' => new Map<String, Object>{ 'Product2Id' => String.valueOf(child.Id), 'Name' => 'Backup Router', 'minQuantity' => 0, 'maxQuantity' => 1, 'defaultQuantity' => 0,
                    'PricebookEntryId' => new Map<String, Object>{ 'value' => 'x' } } } } } } } } };
        Test.startTest();
        Map<String, Object> t = callGet('linetree', new Map<String, String>{ 'cartId' => q.Id, 'lineId' => root.Id });
        Map<String, Object> bs = callGet('bundlestructure', new Map<String, String>{ 'cartId' => q.Id, 'lineId' => root.Id });
        System.assertEquals(1, ((List<Object>) bs.get('structure')).size());
        System.assertEquals('x', ((Map<String, Object>) ((List<Object>) bs.get('structure'))[0]).get('pricebookEntryId'));
        Map<String, Object> t2 = callGet('linetree', new Map<String, String>{ 'cartId' => q.Id, 'lineId' => root.Id, 'products' => String.valueOf(child.Id) });
        System.assertEquals(1, ((List<Object>) t2.get('autoAdds')).size(), 'rules found from the products the screen passes');
        Test.stopTest();
        List<Object> autos = (List<Object>) t.get('autoAdds');
        System.assertEquals(1, autos.size());
        System.assertEquals('Service resilience is Dual', ((Map<String, Object>) autos[0]).get('because'));
        System.assertEquals(1, ((List<Object>) t.get('structure')).size());
        System.assertEquals(1, ((List<Object>) t.get('reliesOn')).size());
    }

    @IsTest
    static void cartTemplates() {
        Quote q = [SELECT Id, OpportunityId, Pricebook2Id FROM Quote LIMIT 1];
        // stands in for what ESM's save-template service creates (a Template Quote, record type set by ESM; the service cannot run in tests)
        Quote tq = new Quote(Name = 'Retail store template', OpportunityId = q.OpportunityId, Pricebook2Id = q.Pricebook2Id);
        insert tq;
        QuoteLineItem src = [SELECT Product2Id, PricebookEntryId FROM QuoteLineItem LIMIT 1];
        insert new QuoteLineItem(QuoteId = tq.Id, Product2Id = src.Product2Id, PricebookEntryId = src.PricebookEntryId, Quantity = 2, UnitPrice = 0,
            vlocity_cmt__AttributeSelectedValues__c = '{"CAT_SPEED":"500 Mbps"}', vlocity_cmt__PricingLogData__c = '{"PricingAdjustmentId":"y"}');
        insert new vlocity_cmt__SalesConfigTemplate__c(Name = 'Retail store', vlocity_cmt__Status__c = 'Approved', vlocity_cmt__Category__c = 'Retail', vlocity_cmt__TemplateQuoteId__c = tq.Id);
        EsmCartApi.mockHandler = new Map<String, Object>{ 'success' => true, 'result' => new Map<String, Object>{ 'records' => new List<Object>(), 'messages' => new List<Object>{ new Map<String, Object>{ 'message' => 'ok' } } } };
        Test.startTest();
        Map<String, Object> r = callGet('templates', new Map<String, String>{ 'quoteId' => q.Id });
        Map<String, Object> applied = callPost('applytemplate', new Map<String, Object>{ 'cartId' => q.Id, 'templateId' => 'x' });
        Test.stopTest();
        List<Object> ts = (List<Object>) r.get('templates');
        System.assertEquals(1, ts.size());
        Map<String, Object> t = (Map<String, Object>) ts[0];
        System.assertEquals(1, ((List<Object>) t.get('products')).size());
        System.assertEquals(1, t.get('adjustedLines'));
        System.assertEquals(true, applied.get('success'));
        System.assertEquals('ok', ((List<Object>) applied.get('messages'))[0]);
    }

    @IsTest
    static void eligibilityFromMatrix() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        vlocity_cmt__CalculationMatrix__c mx = new vlocity_cmt__CalculationMatrix__c(Name = 'ProductEligibilityMatrix');
        insert mx;
        vlocity_cmt__CalculationMatrixVersion__c ver = new vlocity_cmt__CalculationMatrixVersion__c(Name = 'v1', vlocity_cmt__CalculationMatrixId__c = mx.Id, vlocity_cmt__VersionNumber__c = 1, vlocity_cmt__IsEnabled__c = true);
        insert ver;
        insert new vlocity_cmt__CalculationMatrixRow__c(Name = 'r1', vlocity_cmt__CalculationMatrixVersionId__c = ver.Id, vlocity_cmt__InputData__c = '{"ProductCode":"TEST_FF500"}',
            vlocity_cmt__OutputData__c = '{"ErrorMessage":"Needs fibre","Expression":"FUNCTION(\'ESMCustomMatrixEligibilityImpl\', \'containsAny\', BroadbandConnectionType, \'Copper\')","Result":"true"}');
        Test.startTest();
        Map<String, Object> r = callGet('eligibility', new Map<String, String>{ 'quoteId' => q.Id });
        Test.stopTest();
        System.assertEquals(1, (Integer) r.get('total'));
        Map<String, Object> pr = (Map<String, Object>) ((Map<String, Object>) r.get('products')).get('TEST_FF500');
        System.assertEquals(1, (Integer) pr.get('ineligible'), 'the only member is on Fiber, the rule requires Copper');
    }

    @IsTest
    static void catalogFollowsEsmOffers() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Map<String, Object> all = EsmCartApi.getCatalog(q.Id, null);
        System.assertEquals('Price list (ESM offers unavailable)', all.get('source'), 'tests cannot call ESM; the price list is used and labelled');
        // search words: case, spaces and hyphens ignored; nothing found for unknown words
        List<Object> ps = (List<Object>) all.get('products');
        if (!ps.isEmpty()) {
            String nm = String.valueOf(((Map<String, Object>) ps[0]).get('name'));
            System.assert(!((List<Object>) EsmCartApi.getCatalog(q.Id, nm.toUpperCase().replace(' ', '')).get('products')).isEmpty(), nm);
        }
        System.assertEquals(0, ((List<Object>) EsmCartApi.getCatalog(q.Id, 'zz-no-such-offer').get('products')).size());
        System.assertEquals('sdwan', EsmCartApi.searchKey('SD-WAN'));
        EsmCartApi.offersOverride = new Set<Id>();
        Map<String, Object> none = EsmCartApi.getCatalog(q.Id, null);
        System.assertEquals('ESM offers', none.get('source'));
        System.assertEquals(0, ((List<Object>) none.get('products')).size(), 'a product ESM does not offer is not shown');
    }

    @IsTest
    static void unknownPostRoute() {
        Test.startTest();
        System.assert(callPost('nope', new Map<String, Object>()).containsKey('error'));
        Test.stopTest();
    }

    @IsTest
    static void summaryAndLocationFilters() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Id g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c LIMIT 1].Id;
        Id prod = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_FF500'].Id;
        String today = String.valueOf(Date.today());
        Test.startTest();
        Map<String, Object> facets = callGet('summaryfacets', new Map<String, String>{ 'quoteId' => q.Id, 'rootProductIds' => prod });
        String f = JSON.serialize(new Map<String, Object>{ 'addedFrom' => today, 'addedTo' => today, 'rootProductIds' => new List<String>{ prod },
            'appliedTo' => 'group', 'groupIds' => new List<String>{ g }, 'actions' => new List<String>{ 'Add' }, 'minMonthly' => '10', 'maxMonthly' => '100', 'sort' => 'newest' });
        Map<String, Object> hit = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => f });
        Map<String, Object> miss = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'childProductId' => prod, 'appliedTo' => 'location', 'sort' => 'priceDesc' }) });
        String mf = JSON.serialize(new Map<String, Object>{ 'addedFrom' => today, 'addedTo' => today, 'groupIds' => new List<String>{ g, 'none' }, 'cities' => new List<String>{ 'London' },
            'connectionTypes' => new List<String>{ 'Fiber', 'notchecked' }, 'products' => 'with', 'sort' => 'newest' });
        Map<String, Object> members = callGet('memberlist', new Map<String, String>{ 'quoteId' => q.Id, 'search' => 'Store', 'filters' => mf });
        Map<String, Object> without = callGet('memberlist', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'products' => 'without', 'addressStatuses' => new List<String>{ 'Valid' }, 'sort' => 'city' }) });
        Map<String, Object> ids = callGet('memberlistids', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'groupIds' => new List<String>{ 'none' }, 'sort' => 'group' }) });
        Id oneMember = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id LIMIT 1].Id;
        Map<String, Object> byIds = callGet('memberlistids', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'ids' => new List<String>{ oneMember } }) });
        System.assertEquals(1, ((List<Object>) byIds.get('ids')).size(), byIds);
        Map<String, Object> mfacets = callGet('memberfacets', new Map<String, String>{ 'quoteId' => q.Id });
        QuoteLineItem rootLine = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :q.Id LIMIT 1];
        rootLine.vlocity_cmt__RootItemId__c = 'ref-1'; rootLine.vlocity_cmt__AssetReferenceId__c = 'ref-1'; update rootLine;
        Map<String, Object> items = callGet('rootitems', new Map<String, String>{ 'quoteId' => q.Id, 'lineId' => rootLine.Id });
        String nowIso = Datetime.now().addHours(-1).formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''), laterIso = Datetime.now().addHours(1).formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
        Map<String, Object> exact = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'addedFrom' => nowIso, 'addedTo' => laterIso }) });
        update new vlocity_cmt__QuoteGroup__c(Id = g, vlocity_cmt__ExpectedMemberCount__c = 10);
        Map<String, Object> slots = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id });
        Map<String, Object> words = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'search' => 'Fibre London', 'filters' => JSON.serialize(new Map<String, Object>{ 'priceChanges' => new List<String>{ 'promotion', 'manual' } }) });
        Map<String, Object> pasted = callPost('memberlistids', new Map<String, Object>{ 'quoteId' => q.Id, 'filters' => new Map<String, Object>{ 'list' => new List<String>{ 'Store 0001', 'Store 9999' }, 'offerIds' => new List<String>{ prod } } });
        Map<String, Object> pastedPage = callPost('memberlist', new Map<String, Object>{ 'quoteId' => q.Id, 'page' => 1, 'pageSize' => 10, 'search' => 'Store London', 'filters' => new Map<String, Object>{ 'list' => new List<String>{ 'Store 0001' } } });
        Test.stopTest();
        System.assertEquals(1, ((List<Object>) facets.get('rootProducts')).size());
        System.assertEquals(1, ((List<Object>) facets.get('groups')).size());
        System.assertNotEquals(null, facets.get('lastAdded'));
        System.assertEquals(1, hit.get('total'));
        System.assertNotEquals(null, ((Map<String, Object>) ((List<Object>) ((Map<String, Object>) ((List<Object>) hit.get('rows'))[0]).get('variants'))[0]).get('createdDate'));
        System.assertEquals(0, miss.get('total'));
        System.assertEquals(1, members.get('total'));
        System.assertEquals('Retail stores', ((Map<String, Object>) ((List<Object>) members.get('rows'))[0]).get('group'));
        System.assertEquals(0, without.get('total'));
        System.assertEquals(0, ids.get('total'));
        System.assertEquals(1, ((List<Object>) mfacets.get('cities')).size());
        System.assertEquals(1, ((List<Object>) mfacets.get('groups')).size());
        System.assertEquals(1, mfacets.get('notChecked'));
        System.assertEquals(1, mfacets.get('quoted'));
        System.assertEquals(0, mfacets.get('notQuoted'));
        System.assertEquals(1, ((List<Object>) mfacets.get('offers')).size());
        System.assertEquals(1, ((List<Object>) items.get('items')).size());
        System.assertEquals(true, ((Map<String, Object>) ((List<Object>) items.get('items'))[0]).get('root'));
        System.assertEquals(0, words.get('total'));
        System.assertEquals(1, exact.get('total'));
        System.assertEquals(656.6, Decimal.valueOf(String.valueOf(slots.get('recurringExpected'))));
        System.assertEquals(10, ((Map<String, Object>) ((List<Object>) ((Map<String, Object>) ((List<Object>) slots.get('rows'))[0]).get('variants'))[0]).get('expected'));
        System.assertNotEquals(null, words.get('recurringTotal'));
        System.assertEquals(1, pasted.get('total'));
        System.assertEquals('Store 9999', ((List<Object>) pasted.get('unmatched'))[0]);
        System.assertEquals(1, ((List<Object>) pasted.get('inGroups')).size());
        System.assertEquals(1, pastedPage.get('total'));
    }
    @IsTest
    static void summarySettingsSearchAndFilter() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        QuoteLineItem root = [SELECT Id, Product2Id FROM QuoteLineItem WHERE QuoteId = :q.Id LIMIT 1];
        update new Product2(Id = root.Product2Id, vlocity_cmt__JSONAttribute__c = '{"CAT":[{"attributeuniquecode__c":"ACC","attributedisplayname__c":"Access bandwidth","attributedisplaysequence__c":1}]}');
        update new QuoteLineItem(Id = root.Id, vlocity_cmt__RootItemId__c = 'ref-s', vlocity_cmt__AssetReferenceId__c = 'ref-s', vlocity_cmt__AttributeSelectedValues__c = '{"ACC":"10 Gbps"}');
        Test.startTest();
        Map<String, Object> facets = callGet('summaryfacets', new Map<String, String>{ 'quoteId' => q.Id });
        Map<String, Object> found = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'search' => '10 Gbps' });
        Map<String, Object> filtered = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'settings' => new List<String>{ 'Access bandwidth=10 Gbps' } }) });
        Map<String, Object> none = callGet('summarylines', new Map<String, String>{ 'quoteId' => q.Id, 'filters' => JSON.serialize(new Map<String, Object>{ 'settings' => new List<String>{ 'Access bandwidth=1 Gbps' } }) });
        Test.stopTest();
        Map<String, Object> s0 = (Map<String, Object>) ((List<Object>) facets.get('settings'))[0];
        System.assertEquals('Access bandwidth', s0.get('label'));
        System.assertEquals(1, found.get('total'), found);
        System.assertEquals(1, filtered.get('total'));
        System.assertEquals(0, none.get('total'));
        List<Object> settings = (List<Object>) ((Map<String, Object>) ((List<Object>) ((Map<String, Object>) ((List<Object>) filtered.get('rows'))[0]).get('variants'))[0]).get('settings');
        System.assertEquals('10 Gbps', ((Map<String, Object>) settings[0]).get('value'));
    }

    @IsTest
    static void groupLinesCarryOneUnitPerLocation() {
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ' LIMIT 1];
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Sites', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberCount__c = 3);
        insert g;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'A', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id),
            new vlocity_cmt__QuoteMember__c(Name = 'B', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id),
            new vlocity_cmt__QuoteMember__c(Name = 'C', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id) };
        System.assertEquals(3, EsmCartApi.groupSizes(q.Id, String.valueOf(g.Id)).get(String.valueOf(g.Id)));
        // ESM's group line: quantity 3 (one per location), totals for the whole group
        QuoteLineItem esmLine = new QuoteLineItem(Quantity = 3, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__EffectiveRecurringTotal__c = 300);
        System.assertEquals(100, EsmCartApi.perLocation(esmLine.vlocity_cmt__EffectiveRecurringTotal__c, esmLine));
        // a group line added before ESM's quantity step: one location's configuration
        QuoteLineItem oldLine = new QuoteLineItem(Quantity = 1, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__EffectiveRecurringTotal__c = 100);
        System.assertEquals(100, EsmCartApi.perLocation(oldLine.vlocity_cmt__EffectiveRecurringTotal__c, oldLine));
        // a location line keeps its own quantity
        System.assertEquals(1, EsmCartApi.groupQty(new QuoteLineItem(Quantity = 2)));
    }

    @IsTest
    static void approvedDiscountReleasesWorkingCartCopies() {
        if ([SELECT COUNT() FROM vlocity_cmt__PricingVariable__c WHERE vlocity_cmt__Code__c = 'REC_MNTH_STD_PRC_ADJ_ABS'] == 0)
            insert new vlocity_cmt__PricingVariable__c(Name = 'Recurring adjustment', vlocity_cmt__Code__c = 'REC_MNTH_STD_PRC_ADJ_ABS');
        Quote q = [SELECT Id, OpportunityId, Pricebook2Id FROM Quote WHERE Name = 'Test EQ' LIMIT 1];
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName();
        Quote wc = new Quote(RecordTypeId = rtId('Quote', 'WorkingCart'), Name = 'WC', OpportunityId = q.OpportunityId, Pricebook2Id = q.Pricebook2Id, vlocity_cmt__ParentQuoteId__c = q.Id);
        if (rts.containsKey('WorkingCart')) wc.RecordTypeId = rts.get('WorkingCart').getRecordTypeId();
        insert wc;
        Quote wc2 = wc.clone(false, true); wc2.Name = 'WC2';
        insert wc2;   // opened before the discount existed: no copy, the approved discount is added to it on apply
        vlocity_cmt__QuoteDiscount__c onQuote = new vlocity_cmt__QuoteDiscount__c(Name = 'Held 5', vlocity_cmt__QuoteId__c = q.Id,
            vlocity_cmt__AppliesToAllItems__c = true, vlocity_cmt__Description__c = 'why\n[esm-held recurring|amount|5]');
        vlocity_cmt__QuoteDiscount__c inCart = new vlocity_cmt__QuoteDiscount__c(Name = 'Held 5', vlocity_cmt__QuoteId__c = wc.Id,
            vlocity_cmt__AppliesToAllItems__c = true, vlocity_cmt__Description__c = 'why\n[esm-held recurring|amount|5]');
        insert new List<vlocity_cmt__QuoteDiscount__c>{ onQuote, inCart };
        update new List<vlocity_cmt__QuoteDiscount__c>{ new vlocity_cmt__QuoteDiscount__c(Id = onQuote.Id, vlocity_cmt__ApprovalStatus__c = 'Approved'),
                                                         new vlocity_cmt__QuoteDiscount__c(Id = inCart.Id, vlocity_cmt__ApprovalStatus__c = 'Pending') };
        Test.startTest();
        Map<String, Object> r = EsmCartApi.applyApprovedDiscount(new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => onQuote.Id });
        // applied earlier on the quote: Apply again still releases a copy left in an open cart, then reports it is already applied
        Boolean already = false;
        try { EsmCartApi.applyApprovedDiscount(new Map<String, Object>{ 'cartId' => q.Id, 'discountId' => onQuote.Id }); } catch (Exception e) { already = e.getMessage().contains('already'); }
        Test.stopTest();
        if (rts.containsKey('WorkingCart')) {
            System.assertEquals(2, r.get('cartCopiesReleased'), r);
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :wc2.Id AND Name = 'Held 5']);
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c = :inCart.Id]);
        }
        System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscountPricing__c WHERE vlocity_cmt__QuoteDiscountId__c = :onQuote.Id]);
        System.assert(already);
    }

    @IsTest
    static void copiedDiscountsAreRemovedAfterApply() {
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ' LIMIT 1];
        vlocity_cmt__QuoteDiscount__c original = new vlocity_cmt__QuoteDiscount__c(Name = 'Nov 20 Discount 1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true);
        insert original;
        insert new vlocity_cmt__QuoteDiscount__c(Name = 'Nov 20 Discount 1', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true);   // ESM's copy from the cart
        insert new vlocity_cmt__QuoteDiscount__c(Name = 'Other discount', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__AppliesToAllItems__c = true);
        Test.startTest();
        Integer n = EsmCartApi.removeCopiedDuplicates(q.Id);
        Test.stopTest();
        System.assertEquals(1, n, 'only the copy goes');
        List<vlocity_cmt__QuoteDiscount__c> left = [SELECT Id, Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND Name IN ('Nov 20 Discount 1', 'Other discount') ORDER BY Name];
        System.assertEquals(2, left.size());
        System.assertEquals(original.Id, left[0].Id, 'the original stays');
        System.assertEquals(0, EsmCartApi.removeCopiedDuplicates(q.Id), 'nothing left to remove');
    }
}
