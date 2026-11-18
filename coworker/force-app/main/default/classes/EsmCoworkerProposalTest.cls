@IsTest
private class EsmCoworkerProposalTest {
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
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName();
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Test EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        if (rts.containsKey('EnterpriseQuote')) q.RecordTypeId = rts.get('EnterpriseQuote').getRecordTypeId();
        insert q;
        Product2 p = new Product2(Name = 'BT Net 1G', ProductCode = 'TEST_BTNET1G', IsActive = true, Family = 'Connectivity',
            vlocity_cmt__JSONAttribute__c = '{"CAT":[{"attributeuniquecode__c":"BT_ATTR_RESILIENCE","attributedisplayname__c":"Resilience",'
                + '"attributeRunTimeInfo":{"values":[{"value":"Single"},{"value":"Dual"}],"default":[{"value":"Single"}]}}]}');
        insert p;
        insert new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true);
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0001 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Leeds'),
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0002 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Leeds')
        };
    }

    /** Stands in for the ESM procedures and actions: creates the records ESM would create. */
    class FakeEsm implements EsmCwEsm.Caller {
        public List<String> calls = new List<String>();
        public Map<String, Object> ip(String key, Map<String, Object> input) {
            calls.add(key);
            if (key == 'create_WorkingCart') {
                Quote eq = [SELECT OpportunityId FROM Quote WHERE Id = :String.valueOf(input.get('SalesQuoteId'))];
                Quote wc = new Quote(RecordTypeId = rtId('Quote', 'WorkingCart'), Name = 'WC', OpportunityId = eq.OpportunityId, Pricebook2Id = Test.getStandardPricebookId(), vlocity_cmt__ParentQuoteId__c = eq.Id);
                insert wc;
                return new Map<String, Object>{ 'WorkingCartId' => wc.Id };
            }
            if (key == 'AddQMQGToWC_CopyToEQ') { addLine(String.valueOf(input.get('SalesQuoteId'))); return new Map<String, Object>(); }
            if (key == 'create_NewGroupAssignMembers') {
                insert new vlocity_cmt__QuoteGroup__c(Name = String.valueOf(input.get('GroupName')), vlocity_cmt__QuoteId__c = String.valueOf(input.get('SalesQuoteId')));
                return new Map<String, Object>();
            }
            return new Map<String, Object>();
        }
        public Map<String, Object> action(String name, Map<String, Object> params) {
            calls.add(name);
            if (name == 'vlocity_cmt__CpqCartAddProductInvocable') addLine(String.valueOf(params.get('cartId')));
            if (name == 'vlocity_cmt__SalesConfigTemplateApplyInvocable') { addLine(String.valueOf(params.get('cartId'))); return new Map<String, Object>{ 'success' => true }; }
            if (name == 'vlocity_cmt__B2BCmexAsyncJobStatusInvocable') return new Map<String, Object>{ 'asyncJobFound' => false };
            return new Map<String, Object>();
        }
        public void addLine(String cartId) {
            Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_BTNET1G'];
            PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p.Id LIMIT 1];
            insert new QuoteLineItem(QuoteId = cartId, Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0,
                vlocity_cmt__RecurringCalculatedPrice__c = 445.50, vlocity_cmt__EffectiveRecurringTotal__c = 445.50, vlocity_cmt__OneTimeCalculatedPrice__c = 500, vlocity_cmt__EffectiveOneTimeTotal__c = 500);
        }
    }

    static User me() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Coworker_Access'];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetId = :ps.Id] == 0)
            System.runAs(u) { insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id); }
        return u;
    }

    static ESM_Coworker_Request__c request(Boolean withFound) {
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ'];
        List<String> ids = new List<String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c]) ids.add(m.Id);
        Map<String, Object> ctx = new Map<String, Object>{ 'selection' => new Map<String, Object>() };
        if (withFound) { ctx.put('foundIds', ids); ctx.put('foundUngroupedIds', ids); ctx.put('foundLabel', '2 locations (Leeds)'); }
        ESM_Coworker_Request__c r = new ESM_Coworker_Request__c(Quote__c = q.Id, Request_Text__c = 'Add BT Net 1G to the Leeds sites', Status__c = 'Done', Context__c = JSON.serialize(ctx));
        insert r;
        return EsmCoworkerStore.load(r.Id);
    }

    static void useCatalog() {
        Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_BTNET1G'];
        PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p.Id LIMIT 1];
        EsmCw_FindProducts.catalogOverride = new List<Object>{ new Map<String, Object>{ 'id' => p.Id, 'name' => 'BT Net 1G', 'code' => 'TEST_BTNET1G', 'pricebookEntryId' => pbe.Id, 'recurring' => 495, 'oneTime' => 500 } };
    }

    static EsmCw_PrepareCart.Output prepare(ESM_Coworker_Request__c r, String settings) {
        EsmCw_PrepareCart.Input i = new EsmCw_PrepareCart.Input();
        i.requestId = r.Name; i.productName = 'BT Net 1G'; i.settings = settings;
        return EsmCw_PrepareCart.run(new List<EsmCw_PrepareCart.Input>{ i })[0];
    }

    @IsTest
    static void cartProposalApplyUndoDiscard() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            EsmCoworkerApplyJob.chain = false;
            EsmCoworkerApi.runInBackground = false;
            useCatalog();
            ESM_Coworker_Request__c none = request(false);
            System.assert(prepare(none, null).result.startsWith('No locations'), 'needs locations');
            ESM_Coworker_Request__c r = request(true);
            EsmCw_PrepareCart.Output bad = prepare(r, 'Resilience = Triple');
            System.assert(!bad.prepared && bad.result.contains('choose Single, Dual'), bad.result);
            System.assert(prepare(r, 'Colour = Red').result.contains('not a setting'));
            Test.startTest();
            EsmCw_PrepareCart.Output ok = prepare(r, 'Resilience = Dual');
            System.assert(ok.prepared, ok.result);
            System.assert(ok.result.contains('445.50 a month each'), ok.result);
            System.assert(ok.result.contains('891.00 in total'), ok.result);
            System.assert(prepare(r, 'Resilience = Dual').result.startsWith('Already prepared'));
            r = EsmCoworkerStore.load(r.Id);
            Map<String, Object> p = EsmCoworkerStore.proposal(r, 'p1');
            System.assertEquals('cart', p.get('kind'));
            System.assertEquals(false, ((Map<String, Object>) ((List<Object>) EsmCoworkerApi.view(r).get('proposals'))[0]).get('stale'));

            // apply: ESM adds the line, the coworker records it, then removes the working cart
            EsmCoworkerApi.runOp(r.Id, 'p1', 'apply', new Map<String, Object>());
            new EsmCoworkerApplyJob(r.Id, 'p1', 'apply').execute(null);
            new EsmCoworkerApplyJob(r.Id, 'p1', 'finish').execute(null);
            new EsmCoworkerApplyJob(r.Id, 'p1', 'discardcart').execute(null);
            p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            System.assertEquals('Applied', p.get('state'), JSON.serialize(p));
            System.assertEquals(1, ((List<Object>) ((Map<String, Object>) p.get('result')).get('rootIds')).size());
            System.assert(fake.calls.contains('AddQMQGToWC_CopyToEQ'));

            // undo: the standard bulk delete gets the recorded line
            EsmCoworkerApi.runOp(r.Id, 'p1', 'undo', new Map<String, Object>());
            EsmCoworkerApplyJob.inBatch = true;   // undo runs as a batch step
            new EsmCoworkerApplyJob(r.Id, 'p1', 'undo').execute(null);
            System.assertEquals('Undoing', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            System.assert(fake.calls.contains('ESM_BulkDeleteQuoteLineItems'));
            new EsmCoworkerApplyJob(r.Id, 'p1', 'undocheck', 0).execute(null);
            System.assertEquals('Undoing', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'), 'lines still there');
            delete [SELECT Id FROM QuoteLineItem WHERE QuoteId = :r.Quote__c];
            new EsmCoworkerApplyJob(r.Id, 'p1', 'undocheck', 1).execute(null);
            System.assertEquals('Undone', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            EsmCoworkerApplyJob.inBatch = false;
            Test.stopTest();

            // a second proposal is out of date once the quote changed, and can be discarded
            ESM_Coworker_Request__c r2 = request(true);
            EsmCoworkerStore.addProposal(r2, new Map<String, Object>{ 'kind' => 'cart', 'title' => 'x', 'facts' => new List<Object>{ 'a', 'b', 'c', 'd' }, 'payload' => new Map<String, Object>(), 'quoteStamp' => 'old' });
            Map<String, Object> v = EsmCoworkerApi.view(EsmCoworkerStore.load(r2.Id));
            System.assertEquals(true, ((Map<String, Object>) ((List<Object>) v.get('proposals'))[0]).get('stale'));
            Boolean blocked = false;
            try { EsmCoworkerApi.runOp(r2.Id, 'p1', 'apply', new Map<String, Object>()); } catch (Exception e) { blocked = e.getMessage().contains('Re-check'); }
            System.assert(blocked, 'stale proposal must be re-checked before apply');
            EsmCoworkerApi.runOp(r2.Id, 'p1', 'discard', new Map<String, Object>());
            new EsmCoworkerApplyJob(r2.Id, 'p1', 'discard').execute(null);
            System.assertEquals('Discarded', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r2.Id), 'p1').get('state'));
        }
    }

    @IsTest
    static void offerGoesIntoTheWorkingCartOpenOnScreen() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            EsmCoworkerApplyJob.chain = false;
            EsmCoworkerApi.runInBackground = false;
            useCatalog();
            ESM_Coworker_Request__c r = request(true);
            Quote eq = [SELECT Id, OpportunityId FROM Quote WHERE Name = 'Test EQ'];
            Id rt = [SELECT Id FROM RecordType WHERE SobjectType = 'Quote' AND DeveloperName = 'WorkingCart' LIMIT 1].Id;
            Quote wc = new Quote(Name = 'Mine', OpportunityId = eq.OpportunityId, Pricebook2Id = Test.getStandardPricebookId(), RecordTypeId = rt, vlocity_cmt__ParentQuoteId__c = eq.Id);
            insert wc;
            Map<String, Object> ctx = EsmCoworkerStore.context(r);
            ctx.put('cartId', wc.Id); ctx.put('cartMode', 'add');
            update new ESM_Coworker_Request__c(Id = r.Id, Context__c = JSON.serialize(ctx));
            r = EsmCoworkerStore.load(r.Id);
            Test.startTest();
            EsmCw_PrepareCart.Output ok = prepare(r, 'Resilience = Dual');
            System.assert(ok.prepared && ok.result.startsWith('Added BT Net 1G to the working cart open on screen'), ok.result);
            System.assert(!fake.calls.contains('create_WorkingCart'), 'no second cart');
            System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :wc.Id]);
            Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            Map<String, Object> pl = (Map<String, Object>) p.get('payload');
            System.assertEquals(true, pl.get('inOpenCart'));
            System.assertEquals(String.valueOf(wc.Id), String.valueOf(pl.get('cartId')));
            System.assertEquals(null, p.get('primary'), 'applied with the cart on screen, not from the card');
            // the card does not apply the user's cart, and discarding it keeps the cart
            new EsmCoworkerApplyJob(r.Id, 'p1', 'apply').execute(null);
            System.assertEquals('Failed', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            new EsmCoworkerApplyJob(r.Id, 'p1', 'discard').execute(null);
            System.assertEquals('Discarded', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            System.assertEquals(1, [SELECT COUNT() FROM Quote WHERE Id = :wc.Id]);
            // editing a quote line: nothing is added
            ctx.put('cartMode', 'edit');
            update new ESM_Coworker_Request__c(Id = r.Id, Context__c = JSON.serialize(ctx));
            System.assert(prepare(EsmCoworkerStore.load(r.Id), null).result.contains('editing a quote line'));
            Test.stopTest();
        }
    }

    @IsTest
    static void groupProposalApplyUndo() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            EsmCoworkerApplyJob.chain = false;
            EsmCoworkerApi.runInBackground = false;
            ESM_Coworker_Request__c r = request(true);
            EsmCw_PrepareGroup.Input i = new EsmCw_PrepareGroup.Input(); i.requestId = r.Id; i.groupName = 'Email sites';
            EsmCw_PrepareGroup.Output o = EsmCw_PrepareGroup.run(new List<EsmCw_PrepareGroup.Input>{ i })[0];
            System.assert(o.prepared, o.result);
            Test.startTest();
            EsmCoworkerApi.runOp(r.Id, 'p1', 'apply', new Map<String, Object>{ 'edits' => new Map<String, Object>{ 'name' => 'Email sites 7 Nov' } });
            new EsmCoworkerApplyJob(r.Id, 'p1', 'apply').execute(null);
            Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            System.assertEquals('Applied', p.get('state'), JSON.serialize(p));
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteGroup__c WHERE Name = 'Email sites 7 Nov']);
            EsmCoworkerApi.runOp(r.Id, 'p1', 'undo', new Map<String, Object>());
            new EsmCoworkerApplyJob(r.Id, 'p1', 'undo').execute(null);
            Test.stopTest();
            System.assertEquals('Undone', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            System.assert(fake.calls.contains('Remove_QuoteGroup'));
            Boolean wrong = false;
            try { EsmCoworkerApi.runOp(r.Id, 'p1', 'undo', new Map<String, Object>()); } catch (Exception e) { wrong = true; }
            System.assert(wrong, 'cannot undo twice');
            // no locations found / all grouped
            ESM_Coworker_Request__c r0 = request(false);
            i.requestId = r0.Id;
            System.assert(!EsmCw_PrepareGroup.run(new List<EsmCw_PrepareGroup.Input>{ i })[0].prepared);
        }
    }

    @IsTest
    static void discountDraftAndSettings() {
        System.runAs(me()) {
            ESM_Coworker_Request__c r = request(true);
            // an empty quote: nothing to discount, so no card
            EsmCw_DraftDiscount.Input d0 = new EsmCw_DraftDiscount.Input();
            d0.requestId = r.Id; d0.value = 5;
            System.assert(EsmCw_DraftDiscount.run(new List<EsmCw_DraftDiscount.Input>{ d0 })[0].result.contains('no lines'));
            Product2 bt = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_BTNET1G'];
            PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :bt.Id LIMIT 1];
            insert new QuoteLineItem(QuoteId = r.Quote__c, Product2Id = bt.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0,
                vlocity_cmt__RecurringCharge__c = 495, vlocity_cmt__RecurringCalculatedPrice__c = 445.50, vlocity_cmt__EffectiveRecurringTotal__c = 445.50);
            Test.startTest();
            EsmCw_DraftDiscount.Input d = new EsmCw_DraftDiscount.Input();
            d.requestId = r.Id; d.value = 8; d.method = 'percent'; d.charge = 'recurring'; d.reason = 'Competitor at 7%';
            EsmCw_DraftDiscount.Output o = EsmCw_DraftDiscount.run(new List<EsmCw_DraftDiscount.Input>{ d })[0];
            System.assertNotEquals(null, o.result);
            d.value = 150;
            System.assert(EsmCw_DraftDiscount.run(new List<EsmCw_DraftDiscount.Input>{ d })[0].result.contains('above 100'));
            d.value = 8; d.productNames = 'Nothing Like This';
            System.assert(!EsmCw_DraftDiscount.run(new List<EsmCw_DraftDiscount.Input>{ d })[0].prepared);
            Test.stopTest();
            Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_BTNET1G'];
            System.assert(EsmCwSettings.describe(p.Id).contains('Resilience: Single, Dual (default Single)'));
            useCatalog();
            EsmCw_FindProducts.Input fp = new EsmCw_FindProducts.Input(); fp.requestId = r.Id; fp.searchText = 'BT Net 1G';
            System.assert(EsmCw_FindProducts.run(new List<EsmCw_FindProducts.Input>{ fp })[0].products.contains('Settings of BT Net 1G'));
            // nightly tidy-up runs without errors
            EsmCoworkerCleanup.keepDays = 0;
            new EsmCoworkerCleanup.Job().execute(null);
        }
    }

    @IsTest
    static void wrapperErrorsSurface() {
        Boolean thrown = false;
        try { EsmCwEsm.createWorkingCart('0Q0000000000000'); } catch (Exception e) { thrown = true; }
        System.assert(thrown);
        EsmCwEsm.caller = new FakeEsm();
        System.assertEquals(false, EsmCwEsm.asyncRunning('0Q0000000000000'));
    }

    @IsTest
    static void batchDiscountRecheckAndCleanup() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            EsmCoworkerApplyJob.chain = false;
            EsmCoworkerApi.runInBackground = false;
            useCatalog();
            ESM_Coworker_Request__c r = request(true);
            System.assert(prepare(r, null).prepared);
            // pretend it targets many locations: ESM applies in the background
            Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            Map<String, Object> pl = (Map<String, Object>) p.get('payload');
            List<Object> many = new List<Object>();
            for (Integer k = 0; k < 60; k++) many.add('a0X000000000000');
            pl.put('memberIds', many);
            EsmCoworkerStore.updateProposal(r.Id, 'p1', new Map<String, Object>{ 'payload' => pl }, null);
            Test.startTest();
            new EsmCoworkerApplyJob(r.Id, 'p1', 'apply').execute(null);
            System.assert(fake.calls.contains('AddQMQGToWC_CopyToEQBatch'));
            new EsmCoworkerApplyJob(r.Id, 'p1', 'finish', 1).execute(null);
            new EsmCoworkerApplyJob(r.Id, 'p1', 'recheck').execute(null);
            new EsmCoworkerApplyJob(r.Id, 'p1', 'reprice').execute(null);

            // discount proposal: apply and recheck go through the existing discount operations
            ESM_Coworker_Request__c rd = request(true);
            EsmCoworkerStore.addProposal(rd, new Map<String, Object>{ 'kind' => 'discount', 'title' => 'd', 'facts' => new List<Object>{ 'a', 'b', 'c', 'd' },
                'payload' => new Map<String, Object>{ 'needsApproval' => true, 'def' => new Map<String, Object>{ 'name' => 'Test 8%', 'charge' => 'recurring', 'method' => 'percent', 'value' => 8, 'productIds' => new List<Object>(), 'reason' => 'r' } } });
            EsmCoworkerApi.runOp(rd.Id, 'p1', 'apply', new Map<String, Object>{ 'edits' => new Map<String, Object>{ 'reason' => 'Competitor at 7%' } });
            new EsmCoworkerApplyJob(rd.Id, 'p1', 'apply').execute(null);
            new EsmCoworkerApplyJob(rd.Id, 'p1', 'recheck').execute(null);
            EsmCoworkerStore.updateProposal(rd.Id, 'p1', new Map<String, Object>{ 'state' => 'Applied', 'result' => new Map<String, Object>{ 'discountId' => null } }, null);
            new EsmCoworkerApplyJob(rd.Id, 'p1', 'undo').execute(null);
            Test.stopTest();
            System.assertNotEquals(null, EsmCoworkerStore.proposal(EsmCoworkerStore.load(rd.Id), 'p1').get('state'));

            // expired proposals are discarded overnight
            ESM_Coworker_Request__c old = request(true);
            EsmCoworkerStore.addProposal(old, new Map<String, Object>{ 'kind' => 'cart', 'title' => 'old', 'payload' => new Map<String, Object>{ 'cartId' => r.Id } });
            Test.setCreatedDate(old.Id, System.now().addHours(-30));
            EsmCoworkerCleanup.run();
            System.assertEquals('Discarded', EsmCoworkerStore.proposal(EsmCoworkerStore.load(old.Id), 'p1').get('state'));
            new EsmCoworkerCleanup().execute((SchedulableContext) null);
        }
    }

    @IsTest
    static void wrappers() {
        FakeEsm fake = new FakeEsm();
        EsmCwEsm.caller = fake;
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ'];
        EsmCwEsm.setAttribute('x', 'y', 'C', 'V', true);
        EsmCwEsm.deleteLines(q.Id, new List<String>{ 'a' });
        EsmCwEsm.removeGroup(q.Id, 'g');
        EsmCwEsm.applyToQuote(q.Id, 'c', new List<String>(), new List<String>{ 'm' }, true);
        System.assert(fake.calls.contains('vlocity_cmt__CpqCartUpdateProductAttributesInvocable'));
        Boolean thrown = false;
        EsmCwEsm.caller = EsmCwEsm.live();
        try { EsmCwEsm.action('vlocity_cmt__DoesNotExistInvocable', new Map<String, Object>()); } catch (Exception e) { thrown = true; }
        System.assert(thrown);
    }

    @IsTest
    static void promotionOnCart() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            useCatalog();
            System.assertNotEquals(null, EsmCwPromotions.available(null), 'live query runs');
            EsmCwPromotions.promotionsOverride = new List<Map<String, Object>>{
                new Map<String, Object>{ 'id' => 'a4YWs000002qZJxMAM', 'name' => 'BT Net launch: 15% off', 'code' => 'BT_NET_LAUNCH', 'description' => '15% off the monthly price', 'offers' => new List<String>{ 'BT Net 1G' } },
                new Map<String, Object>{ 'id' => 'a4YWs000002qZJyMAM', 'name' => 'Broadband free install', 'code' => 'BB_INSTALL', 'description' => 'Free installation', 'offers' => new List<String>{ 'Full Fibre 500 Pro' } } };
            ESM_Coworker_Request__c r = request(true);
            EsmCw_FindPromotions.Input fi = new EsmCw_FindPromotions.Input();
            fi.requestId = r.Name; fi.productNames = 'BT Net 1G';
            String found = EsmCw_FindPromotions.run(new List<EsmCw_FindPromotions.Input>{ fi })[0].promotions;
            System.assert(found.contains('BT Net launch') && !found.contains('free install'), found);
            fi.productNames = 'Digital Voice Standard';
            System.assert(EsmCw_FindPromotions.run(new List<EsmCw_FindPromotions.Input>{ fi })[0].promotions.startsWith('No promotion'));

            EsmCw_PrepareCart.Input i = new EsmCw_PrepareCart.Input();
            i.requestId = r.Name; i.productName = 'BT Net 1G'; i.promotion = 'the free install promotion';
            EsmCw_PrepareCart.Output bad = EsmCw_PrepareCart.run(new List<EsmCw_PrepareCart.Input>{ i })[0];
            System.assert(!bad.prepared && bad.result.contains('not a promotion for BT Net 1G') && bad.result.contains('BT Net launch'), bad.result);
            i.promotion = 'launch promotion';
            EsmCw_PrepareCart.Output ok = EsmCw_PrepareCart.run(new List<EsmCw_PrepareCart.Input>{ i })[0];
            System.assert(ok.prepared, ok.result);
            System.assert(fake.calls.contains('vlocity_cmt__CpqCartAddPromotionInvocable'), JSON.serialize(fake.calls));
            Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            System.assert(String.valueOf(((List<Object>) p.get('facts'))[1]).contains('BT Net launch: 15% off'), JSON.serialize(p.get('facts')));
            System.assertEquals('BT Net launch: 15% off', ((Map<String, Object>) p.get('payload')).get('promotionName'));
        }
    }

    @IsTest
    static void cardStepsRunAsBatches() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            ESM_Coworker_Request__c r = request(true);
            Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ'];
            fake.addLine(q.Id);
            List<String> roots = new List<String>();
            for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :q.Id]) roots.add(l.Id);
            EsmCoworkerStore.addProposal(r, new Map<String, Object>{ 'kind' => 'cart', 'title' => 'x', 'facts' => new List<Object>{ 'a', 'b', 'c', 'd' },
                'payload' => new Map<String, Object>{ 'productName' => 'BT Net 1G' }, 'state' => 'Applied', 'result' => new Map<String, Object>{ 'rootIds' => roots } });
            EsmCoworkerStepBatch.chain = false;
            new EsmCoworkerApplyJob(r.Id, 'p1', 'undo').execute(null);   // hands over to a batch step
            Test.startTest();
            EsmCoworkerStepBatch b = new EsmCoworkerStepBatch(r.Id, 'p1', 'undo', 0);
            b.start(null);
            b.execute(null, new List<String>{ 'undo' });
            b.finish(null);
            Test.stopTest();
            System.assert(fake.calls.contains('ESM_BulkDeleteQuoteLineItems'), JSON.serialize(fake.calls));
            System.assertEquals('Undoing', EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1').get('state'));
            System.assertNotEquals(null, EsmCoworkerApplyJob.pending, 'the wait step is handed back to the batch');
            EsmCoworkerApplyJob.inBatch = false;
        }
    }

    @IsTest
    static void templateOnCart() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'TEST_BTNET1G'];
            EsmCwTemplates.templatesOverride = new List<Object>{
                new Map<String, Object>{ 'id' => 'a7aWs0000000pybIAA', 'name' => 'Distribution centre - Resilient BT Net 1G', 'category' => 'Distribution centre', 'recurring' => 894.95,
                    'products' => new List<Object>{ new Map<String, Object>{ 'productId' => p.Id, 'name' => 'BT Net 1G', 'code' => 'TEST_BTNET1G' } }, 'promotions' => new List<Object>() },
                new Map<String, Object>{ 'id' => 'a7aWs0000000pwzIAA', 'name' => 'Retail store - Full Fibre 500 and voice', 'category' => 'Retail store', 'recurring' => 98.01,
                    'products' => new List<Object>{ new Map<String, Object>{ 'productId' => p.Id, 'name' => 'Full Fibre 500 Pro', 'code' => 'TEST_BTNET1G' } }, 'promotions' => new List<Object>{ 'Full Fibre 500 launch: 15% off' } } };
            ESM_Coworker_Request__c r = request(true);
            EsmCw_FindTemplates.Input fi = new EsmCw_FindTemplates.Input();
            fi.requestId = r.Name; fi.searchText = 'store template';
            String found = EsmCw_FindTemplates.run(new List<EsmCw_FindTemplates.Input>{ fi })[0].templates;
            System.assert(found.contains('Retail store') && !found.contains('Distribution'), found);

            EsmCw_PrepareTemplate.Input i = new EsmCw_PrepareTemplate.Input();
            i.requestId = r.Name; i.templateName = 'template';
            System.assert(EsmCw_PrepareTemplate.run(new List<EsmCw_PrepareTemplate.Input>{ i })[0].result.contains('Several templates match'));
            i.templateName = 'the distribution centre template';
            EsmCw_PrepareTemplate.Output ok = EsmCw_PrepareTemplate.run(new List<EsmCw_PrepareTemplate.Input>{ i })[0];
            System.assert(ok.prepared, ok.result);
            System.assert(fake.calls.contains('vlocity_cmt__SalesConfigTemplateApplyInvocable'));
            Map<String, Object> pr = EsmCoworkerStore.proposal(EsmCoworkerStore.load(r.Id), 'p1');
            System.assertEquals('Distribution centre - Resilient BT Net 1G for 2 locations', pr.get('title'));
            System.assert(String.valueOf(((List<Object>) pr.get('facts'))[2]).startsWith('445.50 a month each'), JSON.serialize(pr.get('facts')));
            System.assert(EsmCw_PrepareTemplate.run(new List<EsmCw_PrepareTemplate.Input>{ i })[0].result.startsWith('Already prepared'));
        }
    }

    @IsTest
    static void wholeGroupsReplaceLocations() {
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Test EQ'];
        List<vlocity_cmt__QuoteMember__c> ms = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id];
        List<String> ids = new List<String>();
        for (vlocity_cmt__QuoteMember__c m : ms) ids.add(m.Id);
        Map<String, List<String>> none = EsmCw_PrepareCart.wholeGroups(q.Id, ids, new List<String>());
        System.assertEquals(2, none.get('memberIds').size(), 'locations without a group stay locations');
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Leeds stores', vlocity_cmt__QuoteId__c = q.Id);
        insert g;
        for (vlocity_cmt__QuoteMember__c m : ms) m.vlocity_cmt__QuoteGroupId__c = g.Id;
        update ms;
        Map<String, List<String>> all = EsmCw_PrepareCart.wholeGroups(q.Id, ids, new List<String>());
        System.assertEquals(new List<String>{ g.Id }, all.get('groupIds'), 'a complete group is applied as the group');
        System.assertEquals(0, all.get('memberIds').size());
        Map<String, List<String>> part = EsmCw_PrepareCart.wholeGroups(q.Id, new List<String>{ ids[0] }, new List<String>());
        System.assertEquals(0, part.get('groupIds').size(), 'part of a group stays location by location');
        System.assertEquals(1, part.get('memberIds').size());
    }
}
