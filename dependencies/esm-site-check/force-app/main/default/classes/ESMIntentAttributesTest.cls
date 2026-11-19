@isTest
private class ESMIntentAttributesTest {

    @isTest
    static void listsCatalogueAndCurrentValues() {
        Account a = new Account(Name = 'UC8 Attr Acct', vlocity_cmt__Status__c = 'Active', vlocity_cmt__Active__c = 'Yes');
        insert a;
        Opportunity o = new Opportunity(Name = 'UC8 Attr', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        Quote q = new Quote(Name = 'UC8 Attr Quote', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Fiber', vlocity_cmt__QuoteId__c = q.Id);
        insert g;

        Product2 root = new Product2(Name = 'UC8 Attr Offer', ProductCode = 'UC8_A_ROOT', IsActive = true);
        Product2 inst = new Product2(Name = 'UC8 Attr Install', ProductCode = 'UC8_A_INST', IsActive = true);
        Product2 opt = new Product2(Name = 'UC8 Attr Static IP', ProductCode = 'UC8_A_IP', IsActive = true);
        insert new List<Product2>{ root, inst, opt };
        insert new List<vlocity_cmt__ProductChildItem__c>{
            new vlocity_cmt__ProductChildItem__c(vlocity_cmt__ParentProductId__c = root.Id, vlocity_cmt__ChildProductId__c = inst.Id, vlocity_cmt__ChildLineNumber__c = '1', vlocity_cmt__MinQuantity__c = 1, vlocity_cmt__MaxQuantity__c = 1, vlocity_cmt__Quantity__c = 1),
            new vlocity_cmt__ProductChildItem__c(vlocity_cmt__ParentProductId__c = root.Id, vlocity_cmt__ChildProductId__c = opt.Id, vlocity_cmt__ChildLineNumber__c = '2', vlocity_cmt__MinQuantity__c = 0, vlocity_cmt__MaxQuantity__c = 1, vlocity_cmt__Quantity__c = 0)
        };
        vlocity_cmt__AttributeCategory__c cat = new vlocity_cmt__AttributeCategory__c(Name = 'UC8 A Cat', vlocity_cmt__Code__c = 'UC8_A_CAT', vlocity_cmt__DisplaySequence__c = 1);
        insert cat;
        vlocity_cmt__Attribute__c term = new vlocity_cmt__Attribute__c(Name = 'Contract Term', vlocity_cmt__Code__c = 'UC8_A_TERM', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        vlocity_cmt__Attribute__c mail = new vlocity_cmt__Attribute__c(Name = 'Contact E-Mail', vlocity_cmt__Code__c = 'UC8_A_MAIL', vlocity_cmt__AttributeCategoryId__c = cat.Id, vlocity_cmt__ActiveFlg__c = true);
        insert new List<vlocity_cmt__Attribute__c>{ term, mail };
        insert new List<vlocity_cmt__AttributeAssignment__c>{
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = root.Id, vlocity_cmt__AttributeId__c = term.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Picklist', vlocity_cmt__Value__c = '1 Year', vlocity_cmt__ValidValuesData__c = '[{"value":"1 Year"},{"value":"2 Years"}]'),
            new vlocity_cmt__AttributeAssignment__c(vlocity_cmt__ObjectId__c = inst.Id, vlocity_cmt__AttributeId__c = mail.Id, vlocity_cmt__AttributeCategoryId__c = cat.Id,
                vlocity_cmt__ValueDataType__c = 'Text', vlocity_cmt__IsRequired__c = true)
        };
        PricebookEntry pr = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = root.Id, UnitPrice = 24, IsActive = true);
        PricebookEntry pi = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = inst.Id, UnitPrice = 0, IsActive = true);
        insert new List<PricebookEntry>{ pr, pi };
        // one group-level offer line for 40 sites, term 2 Years, installation e-mail still empty
        insert new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pr.Id, Product2Id = root.Id, Quantity = 40, UnitPrice = 24, vlocity_cmt__QuoteGroupId__c = g.Id,
            vlocity_cmt__LineNumber__c = '0001', vlocity_cmt__AssetReferenceId__c = 'REF-ROOT', vlocity_cmt__AttributeSelectedValues__c = '{"UC8_A_TERM":"2 Years"}');
        insert new QuoteLineItem(QuoteId = q.Id, PricebookEntryId = pi.Id, Product2Id = inst.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteGroupId__c = g.Id,
            vlocity_cmt__LineNumber__c = '0001.0001', vlocity_cmt__ParentItemId__c = 'REF-ROOT', vlocity_cmt__RootItemId__c = 'REF-ROOT', vlocity_cmt__AssetReferenceId__c = 'REF-INST',
            vlocity_cmt__AttributeSelectedValues__c = '{"UC8_A_MAIL":null}');

        ESMIntentAttributes.Request r = new ESMIntentAttributes.Request();
        r.quoteId = q.Id;
        Test.startTest();
        ESMIntentResult res = ESMIntentAttributes.run(new List<ESMIntentAttributes.Request>{ r })[0];
        System.assert(res.success, res.message);
        Map<String, Object> d = (Map<String, Object>) JSON.deserializeUntyped(res.resultJson);
        System.assertEquals(1, d.get('missingRequired'), res.message);
        String text = String.valueOf(d.get('text'));
        System.assert(text.contains('2 Years on 40 site(s)'), text);
        System.assert(text.contains('UC8 Attr Static IP (optional, not added)'), text);
        System.assert(text.contains('MISSING'), text);
        // one product only; unknown product; unknown line
        r.product = 'Install';
        System.assertEquals(1, ((List<Object>) ((Map<String, Object>) JSON.deserializeUntyped(ESMIntentAttributes.run(new List<ESMIntentAttributes.Request>{ r })[0].resultJson)).get('products')).size());
        r.product = 'Nope';
        System.assertEquals(false, ESMIntentAttributes.run(new List<ESMIntentAttributes.Request>{ r })[0].success);
        r.product = null;
        r.lineId = '0QL000000000001AAA';
        System.assertEquals(false, ESMIntentAttributes.run(new List<ESMIntentAttributes.Request>{ r })[0].success);
        r.lineId = null;
        r.offer = 'UC8_A_ROOT';
        System.assert(ESMIntentAttributes.run(new List<ESMIntentAttributes.Request>{ r })[0].success);
        Test.stopTest();
    }
}