@IsTest
private class EsmCwPromotionTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    /** Stands in for ESM: removing an applied promotion removes it whole (as ESM does); applying one is recorded. */
    class FakeEsm implements EsmCwEsm.Caller {
        public List<String> calls = new List<String>();
        public Map<String, Object> ip(String key, Map<String, Object> input) {
            calls.add(key);
            if (key == 'ESM_DeleteAppliedPromotions') {
                Id ap = (Id) String.valueOf(input.get('id'));
                delete [SELECT Id FROM vlocity_cmt__QuoteAppliedPromotionItem__c WHERE vlocity_cmt__QuoteAppliedPromotionId__c = :ap];
                delete [SELECT Id FROM vlocity_cmt__QuoteAppliedPromotion__c WHERE Id = :ap];
            }
            return new Map<String, Object>{ 'code' => '202' };
        }
        public Map<String, Object> action(String name, Map<String, Object> params) {
            calls.add(name + ':' + String.valueOf(params.get('promotionId')));
            return new Map<String, Object>();
        }
    }

    @IsTest
    static void sharedPromotionIsRemovedWholeAndAppliedAgainThroughEsm() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Promo Test');
        insert a;
        Opportunity o = new Opportunity(Name = 'Promo Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Promo EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        Product2 p = new Product2(Name = 'Full Fibre 500 Pro', ProductCode = 'T_FF500P', IsActive = true);
        insert p;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true);
        insert pbe;
        QuoteLineItem mine = new QuoteLineItem(QuoteId = q.Id, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0);
        QuoteLineItem other = new QuoteLineItem(QuoteId = q.Id, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0);
        insert new List<QuoteLineItem>{ mine, other };
        vlocity_cmt__Promotion__c promo = new vlocity_cmt__Promotion__c(Name = 'Launch 15% off', vlocity_cmt__Code__c = 'T_LAUNCH', vlocity_cmt__IsActive__c = true);
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.vlocity_cmt__Promotion__c.getRecordTypeInfosByDeveloperName();
        if (rts.containsKey('Promotion')) promo.RecordTypeId = rts.get('Promotion').getRecordTypeId();
        insert promo;
        vlocity_cmt__QuoteAppliedPromotion__c ap = new vlocity_cmt__QuoteAppliedPromotion__c(vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__PromotionId__c = promo.Id);
        insert ap;
        insert new List<vlocity_cmt__QuoteAppliedPromotionItem__c>{
            new vlocity_cmt__QuoteAppliedPromotionItem__c(vlocity_cmt__QuoteAppliedPromotionId__c = ap.Id, vlocity_cmt__QuoteLineItemId__c = mine.Id),
            new vlocity_cmt__QuoteAppliedPromotionItem__c(vlocity_cmt__QuoteAppliedPromotionId__c = ap.Id, vlocity_cmt__QuoteLineItemId__c = other.Id) };
        FakeEsm fake = new FakeEsm();
        EsmCwEsm.caller = fake;
        Test.startTest();
        EsmCwEsm.clearPromotions(q.Id, new List<String>{ mine.Id });
        Map<String, Object> res = new Map<String, Object>();
        EsmCwEsm.rememberShared(res);
        List<String> remembered = new List<String>((List<String>) res.get('reapplyPromotions'));
        Boolean applied = EsmCwEsm.reapplyNext(q.Id, res);
        Test.stopTest();
        System.assert(fake.calls.contains('ESM_DeleteAppliedPromotions'), 'the shared promotion is removed through ESM');
        System.assertEquals(new List<String>{ String.valueOf(promo.Id) }, remembered, 'the shared promotion is remembered to apply again');
        System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteAppliedPromotionItem__c WHERE vlocity_cmt__QuoteLineItemId__c = :other.Id], 'removed whole by ESM, not per line');
        System.assert(applied, 'the promotion is applied again');
        System.assert(fake.calls.contains('vlocity_cmt__CpqCartAddPromotionInvocable:' + promo.Id), 'applied again through ESM\'s add-promotion action');
        System.assertEquals(0, ((List<String>) res.get('reapplyPromotions')).size(), 'nothing left to apply');
        System.assertEquals(false, EsmCwEsm.reapplyNext(q.Id, res));
    }
}
