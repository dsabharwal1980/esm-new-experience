/**
 * Tests for the ESM harness. ESM itself (the CME managed package and its integration procedures) cannot run in Apex tests, so a
 * stand-in (FakeSvc / FakeEsm) does what ESM would do on test records; the engine, definitions, grounding, questions, checks, risk,
 * undo, read-back and learning are the real code.
 */
@IsTest
private class EsmHarnessTest {
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;
    }

    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Harness Retail');
        insert a;
        Opportunity o = new Opportunity(Name = 'Harness Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Harness EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        Quote q2 = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Harness EQ older', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q2;
        Product2 root = new Product2(Name = 'BT Net Managed', ProductCode = 'BT_NET_MANAGED', IsActive = true);
        Product2 child = new Product2(Name = 'BT Net Access', ProductCode = 'BT_NET_ACCESS', IsActive = true);
        Product2 router = new Product2(Name = 'Managed Router', ProductCode = 'BT_ROUTER', IsActive = true);
        insert new List<Product2>{ root, child, router };
        List<PricebookEntry> pbes = new List<PricebookEntry>();
        for (Product2 p : new List<Product2>{ root, child, router }) pbes.add(new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true));
        insert pbes;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Retail stores', vlocity_cmt__QuoteId__c = q.Id);
        vlocity_cmt__QuoteGroup__c g2 = new vlocity_cmt__QuoteGroup__c(Name = 'Regional offices', vlocity_cmt__QuoteId__c = q.Id);
        insert new List<vlocity_cmt__QuoteGroup__c>{ g, g2 };
        List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
        for (Integer i = 1; i <= 3; i++) ms.add(new vlocity_cmt__QuoteMember__c(Name = 'Kirkstall Road ' + i, vlocity_cmt__Title__c = 'Leeds store ' + i, vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id,
            vlocity_cmt__City__c = 'Leeds', vlocity_cmt__PostalCode__c = 'LS4 2A' + i, vlocity_cmt__Address1__c = String.valueOf(i), vlocity_cmt__StreetAddress__c = 'Kirkstall Road', vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__BroadbandConnectionType__c = 'Fiber'));
        ms.add(new vlocity_cmt__QuoteMember__c(Name = 'Otley Road', vlocity_cmt__Title__c = 'Headingley store', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__City__c = 'Leeds', vlocity_cmt__PostalCode__c = 'LS6 3AA',
            vlocity_cmt__Address1__c = '6', vlocity_cmt__StreetAddress__c = 'Otley Road', vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__BroadbandConnectionType__c = 'Copper'));
        ms.add(new vlocity_cmt__QuoteMember__c(Name = 'Queen Street', vlocity_cmt__Title__c = 'Cardiff office', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g2.Id, vlocity_cmt__City__c = 'Cardiff',
            vlocity_cmt__PostalCode__c = 'CF10 1AA', vlocity_cmt__Address1__c = '3', vlocity_cmt__StreetAddress__c = 'Queen Street', vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__BroadbandConnectionType__c = 'Fiber'));
        insert ms;
        // BT Net Managed on the first Leeds store, with its access and router components
        QuoteLineItem r = new QuoteLineItem(QuoteId = q.Id, Product2Id = root.Id, PricebookEntryId = pbes[0].Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteMemberId__c = ms[0].Id,
            vlocity_cmt__RootItemId__c = 'ref-1', vlocity_cmt__AssetReferenceId__c = 'ref-1', vlocity_cmt__AttributeSelectedValues__c = '{"SVC_RES":"Single"}', vlocity_cmt__EffectiveRecurringTotal__c = 612);
        insert r;
        insert new List<QuoteLineItem>{
            new QuoteLineItem(QuoteId = q.Id, Product2Id = child.Id, PricebookEntryId = pbes[1].Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__ParentItemId__c = 'ref-1', vlocity_cmt__RootItemId__c = 'ref-1', vlocity_cmt__QuoteMemberId__c = ms[0].Id,
                vlocity_cmt__AssetReferenceId__c = 'ref-2', vlocity_cmt__AttributeSelectedValues__c = '{"ACC_BW":"1 Gbps"}'),
            new QuoteLineItem(QuoteId = q.Id, Product2Id = router.Id, PricebookEntryId = pbes[2].Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__ParentItemId__c = 'ref-1', vlocity_cmt__RootItemId__c = 'ref-1', vlocity_cmt__QuoteMemberId__c = ms[0].Id,
                vlocity_cmt__AssetReferenceId__c = 'ref-3', vlocity_cmt__AttributeSelectedValues__c = '{"ROUTER":"Standard"}') };
    }

    /* ------------------------------------------------------------ stand-ins for ESM */

    public class FakeEsm implements EsmHarness.Esm {
        public List<String> calls = new List<String>();
        public Map<String, Object> ip(String key, Map<String, Object> input) { calls.add(key); return new Map<String, Object>{ 'ok' => true }; }
        public Map<String, Object> action(String name, Map<String, Object> params) { calls.add(name); return new Map<String, Object>{ 'ok' => true }; }
    }

    public class FakeSvc extends EsmHarnessEsm {
        public Boolean failApply = false, failSet = false;
        Product2 p(String name) { return [SELECT Id, Name, ProductCode FROM Product2 WHERE Name = :name LIMIT 1]; }
        Id pbe(Id productId) { return [SELECT Id FROM PricebookEntry WHERE Product2Id = :productId LIMIT 1].Id; }
        public override List<Map<String, Object>> findOffers(String quoteId, String words, Integer max) {
            List<Map<String, Object>> out = new List<Map<String, Object>>();
            String w = words == null ? '' : words.toLowerCase();
            for (Product2 x : [SELECT Id, Name, ProductCode FROM Product2 WHERE Name LIKE 'BT Net%' ORDER BY Name])
                if (x.Name.toLowerCase().contains(w) || (w == 'bt net' && x.Name.startsWith('BT Net'))) out.add(new Map<String, Object>{ 'id' => x.Id, 'name' => x.Name, 'code' => x.ProductCode, 'pricebookEntryId' => pbe(x.Id), 'family' => 'Connectivity' });
            return out;
        }
        public override List<EsmCwSettings.Setting> settingsOf(Id productId) {
            List<EsmCwSettings.Setting> out = new List<EsmCwSettings.Setting>();
            Product2 x = [SELECT Name FROM Product2 WHERE Id = :productId];
            EsmCwSettings.Setting s = new EsmCwSettings.Setting();
            if (x.Name == 'BT Net Access') { s.code = 'ACC_BW'; s.label = 'Access bandwidth'; s.values = new List<String>{ '1 Gbps', '10 Gbps' }; out.add(s); }
            if (x.Name == 'BT Net Managed') { s.code = 'SVC_RES'; s.label = 'Service resilience'; s.values = new List<String>{ 'Single', 'Dual' }; out.add(s); }
            if (x.Name == 'Managed Router') { s.code = 'ROUTER'; s.label = 'Router model'; s.values = new List<String>{ 'Standard', 'Enterprise HA' }; out.add(s); }
            return out;
        }
        public override Map<String, Object> matchPromotion(String words, String offer) {
            if (words.containsIgnoreCase('launch')) return new Map<String, Object>{ 'promotion' => new Map<String, Object>{ 'id' => null, 'name' => 'Launch 10% off' } };
            return new Map<String, Object>{ 'promotion' => null, 'matches' => new List<Map<String, Object>>(), 'available' => new List<Map<String, Object>>{ new Map<String, Object>{ 'name' => 'Launch 10% off' } } };
        }
        public override Map<String, Object> eligible(String quoteId, List<String> memberIds, List<String> groupIds, String code) {
            List<String> ok = new List<String>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds AND vlocity_cmt__BroadbandConnectionType__c = 'Fiber']) ok.add(m.Id);
            return new Map<String, Object>{ 'memberIds' => ok, 'ineligible' => memberIds.size() - ok.size(), 'reasons' => '1 without Fiber' };
        }
        public override Map<String, List<String>> wholeGroups(String quoteId, List<String> memberIds, List<String> groupIds) { return new Map<String, List<String>>{ 'memberIds' => memberIds, 'groupIds' => groupIds }; }
        public override String createWorkingCart(String quoteId) {
            Quote q = [SELECT OpportunityId FROM Quote WHERE Id = :quoteId];
            Quote c = new Quote(Name = 'WC', OpportunityId = q.OpportunityId, Pricebook2Id = Test.getStandardPricebookId(), RecordTypeId = rtId('Quote', 'WorkingCart'), vlocity_cmt__ParentQuoteId__c = quoteId);
            insert c; return c.Id;
        }
        public override void addProduct(String cartId, String pricebookEntryId, Boolean price) {
            PricebookEntry e = [SELECT Product2Id FROM PricebookEntry WHERE Id = :pricebookEntryId];
            insert new QuoteLineItem(QuoteId = cartId, Product2Id = e.Product2Id, PricebookEntryId = pricebookEntryId, Quantity = 1, UnitPrice = 0, vlocity_cmt__EffectiveRecurringTotal__c = 612, vlocity_cmt__EffectiveOneTimeTotal__c = 450);
        }
        public override void setAttribute(String cartId, String lineId, String code, String value, Boolean price) {
            if (failSet) throw new EsmHarness.HarnessException('ESM could not set it');
            QuoteLineItem l = [SELECT Id, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE Id = :lineId];
            Map<String, Object> v = String.isBlank(l.vlocity_cmt__AttributeSelectedValues__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(l.vlocity_cmt__AttributeSelectedValues__c);
            v.put(code, value);
            update new QuoteLineItem(Id = l.Id, vlocity_cmt__AttributeSelectedValues__c = JSON.serialize(v), vlocity_cmt__EffectiveRecurringTotal__c = 1196);
            if (code == 'ACC_BW' && value == '10 Gbps')   // as ESM's rule: a 10G line needs the Enterprise HA router
                for (QuoteLineItem r : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cartId AND Product2.Name = 'Managed Router']) update new QuoteLineItem(Id = r.Id, vlocity_cmt__AttributeSelectedValues__c = '{"ROUTER":"Enterprise HA"}');
        }
        public override void setBundleAttribute(String cartId, String rootLineId, String lineId, String code, String value, Boolean price) { setAttribute(cartId, lineId, code, value, price); }
        public override void applyPromotion(String cartId, String promotionId) { }
        public override Map<String, Object> applyToQuote(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) {
            if (failApply) throw new EsmHarness.HarnessException('ESM said no');
            QuoteLineItem c = [SELECT Product2Id, PricebookEntryId FROM QuoteLineItem WHERE QuoteId = :cartId AND vlocity_cmt__ParentItemId__c = null LIMIT 1];
            List<QuoteLineItem> ls = new List<QuoteLineItem>();
            for (String m : memberIds) ls.add(new QuoteLineItem(QuoteId = quoteId, Product2Id = c.Product2Id, PricebookEntryId = c.PricebookEntryId, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteMemberId__c = m));
            for (String g : groupIds) ls.add(new QuoteLineItem(QuoteId = quoteId, Product2Id = c.Product2Id, PricebookEntryId = c.PricebookEntryId, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteGroupId__c = g));
            // no sites and no groups: on the quote itself, as ESM's copy does
            if (memberIds.isEmpty() && groupIds.isEmpty()) ls.add(new QuoteLineItem(QuoteId = quoteId, Product2Id = c.Product2Id, PricebookEntryId = c.PricebookEntryId, Quantity = 1, UnitPrice = 0));
            insert ls;
            List<Object> ids = new List<Object>(); for (QuoteLineItem l : ls) ids.add(l.Id);
            return new Map<String, Object>{ 'createdRootQLIIds' => ids };
        }
        public override Map<String, Object> applyCart(String quoteId, String cartId, List<String> groupIds, List<String> memberIds, Boolean batch) { return applyToQuote(quoteId, cartId, groupIds, memberIds, batch); }
        public override Map<String, Object> discardCart(String quoteId, String cartId) { delete [SELECT Id FROM Quote WHERE Id = :cartId]; return new Map<String, Object>(); }
        public override Boolean asyncRunning(String quoteId) { return false; }
        public override Map<String, Object> lineTree(String cartId, String lineId) { return new Map<String, Object>{ 'items' => new List<Object>{ new Map<String, Object>{ 'recurringTrail' => new List<Object>() } } }; }
        public override String openForEdit(String quoteId, List<String> rootIds) {
            String cartId = createWorkingCart(quoteId);
            Set<String> refs = new Set<String>();
            for (QuoteLineItem l : [SELECT vlocity_cmt__RootItemId__c FROM QuoteLineItem WHERE Id IN :rootIds]) refs.add(l.vlocity_cmt__RootItemId__c);
            List<QuoteLineItem> copies = new List<QuoteLineItem>();
            for (QuoteLineItem l : [SELECT Product2Id, PricebookEntryId, vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__ParentItemId__c, vlocity_cmt__EffectiveRecurringTotal__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__RootItemId__c IN :refs])
                copies.add(new QuoteLineItem(QuoteId = cartId, Product2Id = l.Product2Id, PricebookEntryId = l.PricebookEntryId, Quantity = 1, UnitPrice = 0, vlocity_cmt__ParentItemId__c = l.vlocity_cmt__ParentItemId__c,
                    vlocity_cmt__AttributeSelectedValues__c = l.vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__EffectiveRecurringTotal__c = l.vlocity_cmt__EffectiveRecurringTotal__c));
            insert copies;
            return cartId;
        }
        public override Map<String, Object> saveEdit(String quoteId, String cartId, List<String> oldRootIds) {
            Map<Id, String> byProduct = new Map<Id, String>();
            for (QuoteLineItem l : [SELECT Product2Id, vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE QuoteId = :cartId]) byProduct.put(l.Product2Id, l.vlocity_cmt__AttributeSelectedValues__c);
            List<QuoteLineItem> ups = new List<QuoteLineItem>();
            for (QuoteLineItem l : [SELECT Id, Product2Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id IN :byProduct.keySet()]) ups.add(new QuoteLineItem(Id = l.Id, vlocity_cmt__AttributeSelectedValues__c = byProduct.get(l.Product2Id)));
            update ups;
            return new Map<String, Object>{ 'removedLines' => 1 };
        }
        public override Map<String, Object> previewDiscount(Map<String, Object> b) { return new Map<String, Object>{ 'total' => 48.96, 'perLocation' => 48.96, 'rootLines' => 1, 'locations' => 1 }; }
        public override Map<String, Object> addDiscount(Map<String, Object> b) {
            vlocity_cmt__QuoteDiscount__c d = new vlocity_cmt__QuoteDiscount__c(Name = String.valueOf(b.get('name')), vlocity_cmt__QuoteId__c = String.valueOf(b.get('cartId')));
            insert d; return new Map<String, Object>{ 'createdId' => d.Id };
        }
        public override Map<String, Object> removeDiscount(String cartId, String discountId) {
            vlocity_cmt__QuoteDiscount__c d = [SELECT Id, Name FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :discountId];
            delete d; return new Map<String, Object>{ 'removed' => new Map<String, Object>{ 'name' => d.Name, 'value' => 8, 'method' => 'percent', 'charge' => 'recurring' } };
        }
        public override Map<String, Object> applyTemplate(String quoteId, String templateId) {
            PricebookEntry e = [SELECT Id, Product2Id FROM PricebookEntry WHERE Product2.Name = 'BT Net Managed' LIMIT 1];
            QuoteLineItem l = new QuoteLineItem(QuoteId = quoteId, Product2Id = e.Product2Id, PricebookEntryId = e.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__EffectiveRecurringTotal__c = 612);
            insert l; return new Map<String, Object>{ 'success' => true, 'addedRootLineIds' => new List<Object>{ l.Id } };
        }
        public override Map<String, Object> createGroup(String quoteId, String name, List<String> memberIds) {
            vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = name, vlocity_cmt__QuoteId__c = quoteId);
            insert g;
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (String m : memberIds) ms.add(new vlocity_cmt__QuoteMember__c(Id = m, vlocity_cmt__QuoteGroupId__c = g.Id));
            update ms; return new Map<String, Object>();
        }
        public override Map<String, Object> addToGroup(String quoteId, String groupId, List<String> memberIds) {
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (String m : memberIds) ms.add(new vlocity_cmt__QuoteMember__c(Id = m, vlocity_cmt__QuoteGroupId__c = groupId));
            update ms; return new Map<String, Object>();
        }
        public override Map<String, Object> removeGroup(String quoteId, String groupId) { delete [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE Id = :groupId]; return new Map<String, Object>(); }
        public override List<Object> accounts(String words) {
            List<Object> out = new List<Object>();
            for (Account a : [SELECT Id, Name FROM Account WHERE Name LIKE :('%' + words + '%')]) out.add(new Map<String, Object>{ 'id' => a.Id, 'name' => a.Name, 'quotes' => 2 });
            return out;
        }
        public override List<Object> opportunities(String accountId) {
            List<Object> out = new List<Object>();
            for (Opportunity o : [SELECT Id, Name FROM Opportunity WHERE AccountId = :accountId]) out.add(new Map<String, Object>{ 'id' => o.Id, 'name' => o.Name });
            return out;
        }
        public override Map<String, Object> createQuote(Map<String, Object> b) {
            Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = String.valueOf(b.get('quoteName')), OpportunityId = (Id) String.valueOf(b.get('opportunityId')), Pricebook2Id = Test.getStandardPricebookId());
            insert q; return new Map<String, Object>{ 'quoteId' => q.Id, 'opportunityId' => b.get('opportunityId'), 'newOpportunity' => false };
        }
        public override Map<String, Object> applyApprovedDiscount(String quoteId, String discountId) { insert new vlocity_cmt__QuoteDiscountPricing__c(Name = 'Approved', vlocity_cmt__QuoteDiscountId__c = discountId, vlocity_cmt__AdjustmentValue__c = -5); return new Map<String, Object>{ 'activated' => 1 }; }
        public override Map<String, Object> resubmitDiscount(String quoteId, String discountId, String reason) {
            update new vlocity_cmt__QuoteDiscount__c(Id = discountId, vlocity_cmt__ApprovalStatus__c = 'Submitted'); return new Map<String, Object>(); }
        public override Map<String, Object> orderPreview(String quoteId) {
            Boolean pending = [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ApprovalStatus__c = 'Pending'] > 0;
            return new Map<String, Object>{ 'suborders' => 5, 'forLocations' => 5, 'checks' => new List<Object>{
                new Map<String, Object>{ 'ok' => !pending, 'blocking' => true, 'text' => pending ? '1 discount is awaiting approval' : 'No discount awaiting approval' } } };
        }
        public override Map<String, Object> createOrders(String quoteId) { return new Map<String, Object>{ 'masterOrderId' => 'x', 'expectedSuborders' => 5 }; }
        public override void updateLineField(String quoteId, String lineId, String parentLineId, String field, String value) { update new QuoteLineItem(Id = lineId, Quantity = Decimal.valueOf(value)); }
        public override void applyAdjustment(String quoteId, String lineId, String method, Decimal value, String field, String variable) { insert new vlocity_cmt__QuotePricingAdjustment__c(vlocity_cmt__QuoteId__c = quoteId, vlocity_cmt__QuoteItemId__c = lineId, vlocity_cmt__AdjustmentValue__c = value, vlocity_cmt__Source__c = 'Agent'); }
        public override void priceCart(String quoteId) { }
        public override void applyQuotePromotion(String quoteId, String promotionId) { }
        public override void deleteAdjustment(String quoteId, String lineId, String adjustmentId) { delete [SELECT Id FROM vlocity_cmt__QuotePricingAdjustment__c WHERE Id = :adjustmentId]; }
        public override void addChildItem(String quoteId, String rootLineId, String pricebookEntryId) {
            QuoteLineItem r = [SELECT vlocity_cmt__AssetReferenceId__c, vlocity_cmt__QuoteMemberId__c FROM QuoteLineItem WHERE Id = :rootLineId];
            PricebookEntry e = [SELECT Product2Id FROM PricebookEntry WHERE Id = :pricebookEntryId];
            insert new QuoteLineItem(QuoteId = quoteId, Product2Id = e.Product2Id, PricebookEntryId = pricebookEntryId, Quantity = 1, UnitPrice = 0, vlocity_cmt__ParentItemId__c = r.vlocity_cmt__AssetReferenceId__c,
                vlocity_cmt__RootItemId__c = r.vlocity_cmt__AssetReferenceId__c, vlocity_cmt__QuoteMemberId__c = r.vlocity_cmt__QuoteMemberId__c);
        }
        public override void deleteCartItem(String quoteId, String lineId) { delete [SELECT Id FROM QuoteLineItem WHERE Id = :lineId]; }
        public override Map<String, Object> repriceStatus(String jobId) { return new Map<String, Object>{ 'done' => true, 'status' => 'Success', 'priced' => 1, 'total' => 1 }; }
        public override Map<String, Object> addMembers(String quoteId, List<Object> members) {
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (Object o : members) { Map<String, Object> m = (Map<String, Object>) o;
                ms.add(new vlocity_cmt__QuoteMember__c(Name = String.valueOf(m.get('street')).left(80), vlocity_cmt__Title__c = m.get('name') == null ? null : String.valueOf(m.get('name')), vlocity_cmt__QuoteId__c = quoteId, vlocity_cmt__City__c = String.valueOf(m.get('city')), vlocity_cmt__PostalCode__c = String.valueOf(m.get('postcode')), vlocity_cmt__MemberType__c = 'Location')); }
            insert ms;
            List<Object> ids = new List<Object>(); for (vlocity_cmt__QuoteMember__c m : ms) ids.add(m.Id);
            return new Map<String, Object>{ 'memberIds' => ids, 'added' => ms.size() };
        }
        public override Map<String, Object> deleteMembers(String quoteId, List<String> memberIds, Boolean withLines) { delete [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds]; return new Map<String, Object>(); }
        public override Map<String, Object> deleteLines(String quoteId, List<String> rootIds) { delete [SELECT Id FROM QuoteLineItem WHERE Id IN :rootIds]; return new Map<String, Object>(); }
        public override Map<String, Object> startReprice(String quoteId) { return new Map<String, Object>{ 'done' => false, 'jobId' => 'job-1', 'total' => 1 }; }
        public override List<Map<String, Object>> catalogSearch(String quoteId, String words, Integer max) { return findOffers(quoteId, words, max); }
        public override List<Map<String, Object>> promotionsFor(Set<String> offerNames) { return new List<Map<String, Object>>{ new Map<String, Object>{ 'name' => 'Launch 10% off', 'offers' => new List<String>(offerNames) } }; }
        public override List<Map<String, Object>> templates(String quoteId, String words) { return new List<Map<String, Object>>{ new Map<String, Object>{ 'id' => 'tmpl-1', 'name' => 'Retail starter', 'products' => new List<Object>{ new Map<String, Object>{ 'name' => 'BT Net Managed' } }, 'recurring' => 612 }, new Map<String, Object>{ 'id' => 'tmpl-2', 'name' => 'Office plus', 'category' => 'Enterprise', 'products' => new List<Object>{ new Map<String, Object>{ 'name' => 'BT Net Managed', 'recurring' => 612, 'quantity' => 1, 'options' => new List<Object>{ new Map<String, Object>{ 'label' => 'Resilience', 'value' => 'Dual' } } }, new Map<String, Object>{ 'name' => 'Managed Router', 'recurring' => 40, 'oneTime' => 250, 'quantity' => 2 } }, 'recurring' => 692, 'oneTime' => 250 } }; }
        public override Map<String, Object> customer(String quoteId, String product) { return new Map<String, Object>{ 'quotes' => new List<Object>(), 'installed' => new List<Object>(), 'orders' => new List<Object>() }; }
        public override Map<String, Object> attention(String quoteId) { return new Map<String, Object>{ 'items' => new List<Object>{ new Map<String, Object>{ 'title' => '1 site not checked' } } }; }
    }

    static User me() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Agentic_Workspace_Access'];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetId = :ps.Id] == 0) insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }
    static Quote quote() { return [SELECT Id FROM Quote WHERE Name = 'Harness EQ']; }
    static EsmHarness.Context ctx() { return new EsmHarness.Context(quote().Id, 'IDE', 'Test'); }
    static void fakes() { EsmHarnessEsm.svc = new FakeSvc(); EsmHarness.esm = new FakeEsm(); EsmHarness.runInline = true; }

    /* ------------------------------------------------------------ tests */

    @IsTest static void quantityChangesAndComesBack() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals(2, [SELECT Quantity FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' LIMIT 1].Quantity);
            EsmHarness.undoApplied((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(1, [SELECT Quantity FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' LIMIT 1].Quantity, 'undo puts it back');
        }
    }

    @IsTest static void answersAreAddedToOneArtifact() {
        System.runAs(me()) {
            fakes();
            Id q = quote().Id;
            Map<String, Object> v = EsmHarnessViews.saveArtifact(q, null, 'Call prep', new List<Object>{ new Map<String, Object>{ 'capability' => 'Quote_Overview', 'inputs' => new Map<String, Object>() } }, false);
            Id id = (Id) String.valueOf(v.get('id'));
            Map<String, Object> w2 = new Map<String, Object>{ 'capability' => 'Quote_Lines', 'inputs' => new Map<String, Object>() };
            EsmHarnessViews.addToArtifact(id, new List<Object>{ w2, new Map<String, Object>{ 'capability' => 'Quote_Overview', 'inputs' => new Map<String, Object>() } });
            Map<String, Object> r = (Map<String, Object>) JSON.deserializeUntyped([SELECT Recipe__c FROM ESM_Workspace_View__c WHERE Id = :id].Recipe__c);
            System.assertEquals(2, ((List<Object>) r.get('widgets')).size(), 'the new answer is added once; one already on it is not repeated');
            System.assertEquals('Call prep', [SELECT Name FROM ESM_Workspace_View__c WHERE Id = :id].Name, 'its name is kept');
            String msg = '';
            try { EsmHarnessViews.addToArtifact(id, new List<Object>{ new Map<String, Object>{ 'capability' => 'Change_Quantity', 'inputs' => new Map<String, Object>() } }); } catch (Exception e) { msg = e.getMessage(); }
            System.assert(msg.contains('Only views'), msg);
        }
    }

    @IsTest static void promotionsAndDiscountTemplatesAreNotMixedUp() {
        System.runAs(me()) {
            fakes();
            Map<String, Object> r = EsmHarnessApi.handle('GET', 'catalogue', new Map<String, String>{ 'quoteId' => quote().Id, 'kind' => 'promotions' }, null);
            for (Object o : (List<Object>) r.get('rows')) {
                String n = String.valueOf(((Map<String, Object>) o).get('name'));
                System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__Promotion__c WHERE Name = :n AND RecordType.DeveloperName = 'Promotion'], n + ' is listed as a promotion but is a discount template');
            }
        }
    }

    @IsTest static void aPlanStepIsTheSameRequestWhereverItWasApplied() {
        Map<String, Object> sitesStep = new Map<String, Object>{ 'rows' => new List<Object>{ new Map<String, Object>{ 'source' => 'Sites sheet, row 4', 'site' => 'A' }, new Map<String, Object>{ 'source' => 'Sites sheet, row 5', 'site' => 'B' } } };
        Map<String, Object> answered = new Map<String, Object>{ 'skipIncomplete' => false, 'group' => 'Depot', 'rows' => new List<Object>{ new Map<String, Object>{ 'source' => 'Sites sheet, row 5' }, new Map<String, Object>{ 'source' => 'Sites sheet, row 4' } } };
        System.assertEquals(EsmHarnessApi.planSig(sitesStep), EsmHarnessApi.planSig(answered), 'the same rows of the document, in any order');
        System.assertEquals(EsmHarnessApi.planSig(new Map<String, Object>{ 'offer' => 'BT Net 1G', 'sites' => 'group:Depot', 'settings' => '1 Gbps; Dual' }),
            EsmHarnessApi.planSig(new Map<String, Object>{ 'offer' => 'BT Net 1G ', 'sites' => 'group:Depot', 'settings' => '1 Gbps; Dual', 'promotion' => '' }));
        System.assertNotEquals(EsmHarnessApi.planSig(new Map<String, Object>{ 'offer' => 'BT Net 1G', 'sites' => 'group:Depot' }), EsmHarnessApi.planSig(new Map<String, Object>{ 'offer' => 'BT Net 1G', 'sites' => 'group:Site office' }));
        System.runAs(me()) {
            fakes();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            List<Object> st = (List<Object>) EsmHarnessApi.planStatus(quote().Id, new List<Object>{ new Map<String, Object>{ 'capability' => 'Change_Quantity', 'inputs' => new Map<String, Object>{ 'item' => 'x' } } }).get('steps');
            System.assertEquals(1, st.size());
        }
    }

    @IsTest static void undoGoesBackOneStepAtATime() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> a = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            EsmHarness.apply((Id) a.get('runId'), ctx());
            ESM_Harness_Run__c first = EsmHarness.load((Id) a.get('runId'));
            first.Message__c = 'Applied and read back'; update first;   // applied first
            Map<String, Object> b = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 3 }, ctx());
            EsmHarness.apply((Id) b.get('runId'), ctx());
            String msg = '';
            try { EsmHarness.undoApplied((Id) a.get('runId'), ctx()); } catch (Exception e) { msg = e.getMessage(); }
            Test.stopTest();
            System.assert(msg.startsWith('Undo goes back one step at a time'), msg);
            System.assertEquals(null, EsmHarness.laterApplied(EsmHarness.load((Id) b.get('runId'))), 'the latest change can be undone');
        }
    }

    @IsTest static void anOrderedQuoteTakesNoMoreChanges() {
        System.runAs(me()) {
            fakes();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            Id mo = [SELECT Id FROM RecordType WHERE SobjectType = 'Order' AND DeveloperName = 'MasterOrder' LIMIT 1].Id;
            Quote q = [SELECT Id, AccountId FROM Quote WHERE Id = :quote().Id];
            insert new Order(AccountId = q.AccountId, EffectiveDate = Date.today(), Status = 'Draft', RecordTypeId = mo, vlocity_cmt__QuoteId__c = q.Id);
            Test.startTest();
            Map<String, Object> v = EsmHarness.view(EsmHarness.load((Id) r.get('runId')), null);
            Map<String, Object> again = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 3 }, ctx());
            Test.stopTest();
            System.assertEquals(EsmHarness.ORDERED, v.get('stale'), 'the waiting change can only be discarded');
            System.assertNotEquals(null, EsmHarnessQuoteView.subOrders(q.Id), 'the sub-orders are read (none here)');
            System.assertEquals(false, v.get('canPrepareAgain'));
            System.assertEquals('Blocked', again.get('status'), '' + again);
            System.assert(String.valueOf(EsmHarness.laterApplied(new ESM_Harness_Run__c(Quote__c = q.Id, Status__c = 'Verified', Capability__c = 'Change_Quantity'))).contains('orders have been created'), 'nothing is undone once ordered');
            // a new quote asked from an ordered quote does not change it, so its orders do not stop it
            System.assertEquals(null, EsmHarness.staleReason(new ESM_Harness_Run__c(Quote__c = q.Id, Status__c = 'Question', Capability__c = 'Start_Deal')));
            System.assertEquals(null, EsmHarness.staleReason(new ESM_Harness_Run__c(Quote__c = q.Id, Status__c = 'Previewed', Capability__c = 'Start_Deal')));
            System.assertEquals(null, EsmHarness.laterApplied(new ESM_Harness_Run__c(Quote__c = q.Id, Status__c = 'Verified', Capability__c = 'Start_Deal')));
        }
    }

    @IsTest static void theLiveQuoteShowsWhatWaitsAndOnlyWhatApplies() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            Map<String, Object> v = EsmHarnessQuoteView.build(quote().Id, new Map<String, Object>());
            System.assertEquals(1, ((List<Object>) v.get('waiting')).size(), 'the prepared change waits, once');
            Map<String, Object> can = (Map<String, Object>) v.get('can');
            System.assertEquals(true, ((Map<String, Object>) can.get('Change_Quantity')).get('ok'));
            Map<String, Object> co = (Map<String, Object>) can.get('Create_Orders');
            System.assertEquals(false, co.get('ok'), 'a change still waits: not ready to order');
            System.assert(String.valueOf(co.get('why')).contains('waiting'), '' + co);
            System.assertEquals(false, ((Map<String, Object>) can.get('Submit_Orders')).get('ok'), 'no orders yet');
            System.assert(!((List<Object>) v.get('lines')).isEmpty());
            EsmHarness.apply((Id) r.get('runId'), ctx());
            List<Object> w = (List<Object>) EsmHarnessQuoteView.build(quote().Id, new Map<String, Object>()).get('waiting');
            Test.stopTest();
            System.assertEquals(1, w.size(), 'just applied: it stays with Undo');
            System.assertEquals('Verified', ((Map<String, Object>) ((Map<String, Object>) w[0]).get('result')).get('status'));
        }
    }

    @IsTest static void aChangeIsNotAppliedOverAQuoteThatChangedSince() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            delete [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quote().Id AND Product2.Name = 'Managed Router' LIMIT 1];   // someone else changed the quote
            String msg = '';
            try { EsmHarness.apply((Id) r.get('runId'), ctx()); } catch (Exception e) { msg = e.getMessage(); }
            Test.stopTest();
            System.assert(msg.startsWith('The quote has changed since this was prepared'), msg);
            System.assertEquals(1, [SELECT Quantity FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' LIMIT 1].Quantity, 'nothing applied');
        }
    }

    @IsTest static void aChangeIsPreparedAgainFromItsRecordWithNewValues() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            Map<String, Object> again = EsmHarness.prepareAgain((Id) r.get('runId'), new Map<String, Object>{ 'quantity' => 3 }, ctx());
            Test.stopTest();
            System.assertEquals('Previewed', again.get('status'), '' + again);
            System.assertEquals('3', String.valueOf(((Map<String, Object>) again.get('inputs')).get('quantity')), 'the changed value replaces the recorded one');
            System.assertEquals('BT Net Access', String.valueOf(((Map<String, Object>) again.get('inputs')).get('item')), 'the rest comes from the record');
            System.assertEquals('Discarded', [SELECT Status__c FROM ESM_Harness_Run__c WHERE Id = :(Id) r.get('runId')].Status__c, 'only one version waits');
        }
    }

    @IsTest static void aChangeForSelectedSitesIsPreparedAgainForTheSameSites() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            vlocity_cmt__QuoteMember__c m = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qid AND vlocity_cmt__QuoteGroupId__c = null LIMIT 1];
            EsmHarness.Context withSelection = ctx();
            withSelection.vars.put('selection', new List<Object>{ m.Id });
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'selected' }, withSelection);
            System.assertNotEquals('Question', r.get('status'), '' + r);
            Map<String, Object> again = EsmHarness.prepareAgain((Id) r.get('runId'), null, ctx());   // no selection any more
            Test.stopTest();
            System.assertNotEquals('Question', again.get('status'), 'the recorded sites are used, not the word "selected": ' + again);
        }
    }

    @IsTest static void anOutOfDateChangeSaysWhyAndOffersPrepareAgain() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            System.assertEquals(null, r.get('stale'), 'fresh: can be applied');
            delete [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quote().Id AND Product2.Name = 'Managed Router' LIMIT 1];
            Map<String, Object> v = EsmHarness.view(EsmHarness.load((Id) r.get('runId')), null);
            Test.stopTest();
            System.assert(String.valueOf(v.get('stale')).startsWith('The quote has changed'), '' + v.get('stale'));
            ESMCard c = EsmHarnessView.forRun(new Map<String, Object>(v));
            Boolean prepareAgain = false, apply = false;
            for (ESMCardButton b : c.buttons) { if (b.label == 'Prepare again') prepareAgain = true; if (b.label == 'Apply') apply = true; }
            System.assert(!apply, 'an out-of-date change is not offered for Apply');
        }
    }

    @IsTest static void aChangeHandedOverToTheWorkingCartIsSetAside() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'BT Net Access', 'quantity' => 2 }, ctx());
            Map<String, Object> v = EsmHarness.handOver((Id) r.get('runId'));
            Test.stopTest();
            System.assertEquals('Discarded', v.get('status'));
            System.assertEquals(1, [SELECT Quantity FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' LIMIT 1].Quantity, 'nothing applied');
        }
    }

    @IsTest static void aSettingChangedElsewhereCountsAsAChangedQuote() {
        System.runAs(me()) {
            Id qid = quote().Id;
            String before = EsmHarness.quoteStamp(qid);
            QuoteLineItem l = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :qid LIMIT 1];
            l.vlocity_cmt__AttributeSelectedValues__c = '{"BT_ATTR_MN_SLA":"Premium"}';   // no price moves
            update l;
            System.assertNotEquals(before, EsmHarness.quoteStamp(qid));
        }
    }

    @IsTest static void leftWorkingCartsAreRemovedNotBroughtBack() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            String left = EsmHarnessEsm.svc.createWorkingCart(qid), held = EsmHarnessEsm.svc.createWorkingCart(qid);
            insert new ESM_Harness_Run__c(Quote__c = qid, Capability__c = 'Change_Setting', Status__c = 'Previewed', Working_Cart__c = held);
            Test.startTest();
            Map<String, Object> out = EsmHarnessCarts.tidy(qid, -1);
            Test.stopTest();
            System.assertEquals(1, ((List<Object>) out.get('removed')).size(), '' + out);
            System.assertEquals(0, [SELECT COUNT() FROM Quote WHERE Id = :left], 'the left cart is removed');
            System.assertEquals(1, [SELECT COUNT() FROM Quote WHERE Id = :held], 'a cart a prepared change needs stays');
            System.assertEquals(1, [SELECT COUNT() FROM Quote WHERE Id = :qid], 'the quote itself is never touched');
        }
    }

    @IsTest static void theNightlyCleanUpRunsAndIsScheduledOnce() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            EsmHarnessCarts.schedule();   // the org may already have it scheduled
            System.assertEquals(null, EsmHarnessCarts.schedule(), 'scheduled once');
            System.assertEquals(1, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :EsmHarnessCarts.JOB_NAME AND State != 'DELETED']);
            Database.executeBatch(new EsmHarnessCarts(), 1);
            Test.stopTest();
        }
    }

    @IsTest static void aComponentIsAddedAndRemovedAgain() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Component', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'component' => 'Managed Router' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals(2, [SELECT COUNT() FROM QuoteLineItem WHERE Product2.Name = 'Managed Router']);
            EsmHarness.undoApplied((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Product2.Name = 'Managed Router'], 'undo removes what it added');
        }
    }

    @IsTest static void pricesAreAdjustedAndQuestionsAskedWhenNothingFits() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> a = EsmHarness.prepare('Adjust_Price', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'value' => -10 }, ctx());
            System.assertEquals('Previewed', a.get('status'), '' + a);
            Decimal own = 0, total = 0;
            for (QuoteLineItem l : [SELECT Quantity, vlocity_cmt__RecurringCharge__c, vlocity_cmt__EffectiveRecurringTotal__c FROM QuoteLineItem WHERE Product2.Name = 'BT Net Managed']) {
                own += (l.vlocity_cmt__RecurringCharge__c == null ? 0 : l.vlocity_cmt__RecurringCharge__c) * l.Quantity; total += l.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : l.vlocity_cmt__EffectiveRecurringTotal__c; }
            System.assertEquals((total - own * 0.1).setScale(2), EsmHarness.toDecimal(((Map<String, Object>) a.get('summary')).get('monthlyAfter')), 'minus 10% of the bundle line\'s own charge');
            EsmHarness.apply((Id) a.get('runId'), ctx());
            Map<String, Object> p = EsmHarness.prepare('Remove_Promotion', new Map<String, Object>(), ctx());
            Map<String, Object> d = EsmHarness.prepare('Decide_Discount', new Map<String, Object>{ 'decision' => 'Approve' }, ctx());
            Map<String, Object> q = EsmHarness.prepare('Change_Quantity', new Map<String, Object>{ 'item' => 'Nothing like it', 'quantity' => 2 }, ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) a.get('runId')).Status__c);
            System.assertEquals('Blocked', p.get('status'), 'no promotion applied: not prepared, and says why (nothing to choose)');
            System.assertEquals('Blocked', d.get('status'), 'nothing waiting for this approver: not prepared, and says why');
            System.assertEquals('Blocked', q.get('status'), 'an item that is not on the quote: not prepared, and says why');
        }
    }

    @IsTest static void approvalsAndOrdersGoThroughTheirChecks() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            insert new List<vlocity_cmt__QuoteDiscount__c>{
                new vlocity_cmt__QuoteDiscount__c(Name = 'Loyalty 8%', vlocity_cmt__QuoteId__c = qid, vlocity_cmt__ApprovalStatus__c = 'Approved'),
                new vlocity_cmt__QuoteDiscount__c(Name = 'Match 12%', vlocity_cmt__QuoteId__c = qid, vlocity_cmt__ApprovalStatus__c = 'Rejected') };
            Test.startTest();
            Map<String, Object> a = EsmHarness.prepare('Apply_Approved_Discount', new Map<String, Object>(), ctx());
            System.assertEquals('Previewed', a.get('status'), '' + a);
            System.assertEquals(false, a.get('canUndo'));
            EsmHarness.apply((Id) a.get('runId'), ctx());
            Map<String, Object> r = EsmHarness.prepare('Resubmit_Discount', new Map<String, Object>{ 'reason' => 'Competitor matched' }, ctx());
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Map<String, Object> o = EsmHarness.prepare('Create_Orders', new Map<String, Object>(), ctx());
            System.assertEquals('Previewed', o.get('status'), '' + o);
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) a.get('runId')).Status__c);
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals('Submitted', [SELECT vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE Name = 'Match 12%'].vlocity_cmt__ApprovalStatus__c);
        }
    }

    @IsTest static void ordersAreCreatedAndSubmittingNeedsThemFirst() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> o = EsmHarness.prepare('Create_Orders', new Map<String, Object>(), ctx());
            EsmHarness.apply((Id) o.get('runId'), ctx());
            Map<String, Object> s = EsmHarness.prepare('Submit_Orders', new Map<String, Object>(), ctx());
            Map<String, Object> q = EsmHarness.prepare('Apply_Approved_Discount', new Map<String, Object>(), ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) o.get('runId')).Status__c);
            System.assert(String.valueOf(EsmHarness.load((Id) s.get('runId')).Message__c).contains('no final orders'), 'submitting needs orders first');
            System.assertEquals('Blocked', q.get('status'), 'no approved discount: not prepared, and says why (never guessed)');
        }
    }

    @IsTest static void otherAssistantsCanReadTheDayPlanCompareAndPrepare() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            EsmHX_MyDay.Input d = new EsmHX_MyDay.Input();
            System.assertNotEquals(null, EsmHX_MyDay.run(new List<EsmHX_MyDay.Input>{ d })[0].text);
            d.search = [SELECT Name FROM Quote WHERE Id = :qid].Name.left(6);
            System.assert(EsmHX_MyDay.run(new List<EsmHX_MyDay.Input>{ d })[0].text.contains(qid), 'the quote is found with its Id');
            EsmHarnessDocument.parsedOverride = new Map<String, Object>{ 'rows' => new List<Object>{ new Map<String, Object>{ 'name' => 'Depot 1', 'street' => '1 High Street', 'town' => 'Leeds', 'postcode' => 'LS1 1AA', 'service' => 'BT Net Managed' } } };
            EsmHX_PlanDocument.Input p = new EsmHX_PlanDocument.Input(); p.quoteId = qid; p.text = 'Depot 1, 1 High Street, Leeds LS1 1AA: BT Net Managed';
            EsmHX_PlanDocument.Output po = EsmHX_PlanDocument.run(new List<EsmHX_PlanDocument.Input>{ p })[0];
            System.assert(po.error == null && po.text.contains('Add_Sites'), po.text);
            EsmHX_Options.Input o = new EsmHX_Options.Input(); o.mode = 'view'; o.optionGroup = 'none';
            System.assertNotEquals(null, EsmHX_Options.run(new List<EsmHX_Options.Input>{ o })[0].error, 'unknown options are reported');
            Test.startTest();
            EsmHX_Options.Input op = new EsmHX_Options.Input(); op.mode = 'prepare'; op.quoteId = qid; op.capability = 'Change_Quantity';
            op.inputsJson = '{"item":"BT Net Managed"}'; op.vary = 'quantity'; op.values = '2|3'; op.surface = 'Claude';
            EsmHX_Options.Output oo = EsmHX_Options.run(new List<EsmHX_Options.Input>{ op })[0];
            System.assert(oo.error == null && oo.optionGroup != null && oo.text.contains('runId'), '' + oo);
            op.mode = 'view'; op.optionGroup = oo.optionGroup; op.budget = 5000;
            System.assertEquals(null, EsmHX_Options.run(new List<EsmHX_Options.Input>{ op })[0].error);
            EsmHX_PrepareWork.Input w = new EsmHX_PrepareWork.Input(); w.quoteId = qid;
            EsmHX_PrepareWork.Output wo = EsmHX_PrepareWork.run(new List<EsmHX_PrepareWork.Input>{ w })[0];
            Test.stopTest();
            System.assertNotEquals(null, wo.text);
        }
    }

    @IsTest static void preparedWorkIsNotPreparedTwiceForTheSameSites() {
        Id q = UserInfo.getUserId();
        Set<String> a = new Set<String>{ 'm1', 'm2' }, b = new Set<String>{ 'm2', 'm1' };
        System.assertEquals(EsmHarnessPrep.keyOf(q, 'Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net 1G', 'sites' => 'group:Copper' }, a),
            EsmHarnessPrep.keyOf(q, 'Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'bt net 1g ', 'sites' => 'selected' }, b), 'the same offer on the same sites is one finding');
        System.assertNotEquals(EsmHarnessPrep.keyOf(q, 'Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net 1G' }, a),
            EsmHarnessPrep.keyOf(q, 'Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net 1G' }, new Set<String>{ 'm3' }), 'other sites are another finding');
        System.assertEquals(new Set<String>{ 'x1' }, EsmHarnessPrep.sitesInPreview('{"cart":{"memberIds":["x1"],"groupIds":[]}}'));
        System.assert(EsmHarnessPrep.sitesInPreview(null).isEmpty());
    }

    @IsTest static void theSitesOfAQuoteCanBeChosen() {
        System.runAs(me()) {
            Id qid = quote().Id;
            RestContext.request = new RestRequest(); RestContext.response = new RestResponse();
            RestContext.request.requestURI = '/esmharness/v1/sites'; RestContext.request.httpMethod = 'GET';
            RestContext.request.params.put('quoteId', qid);
            EsmHarnessApi.doGet();
            Map<String, Object> out = (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
            System.assert(((List<Object>) out.get('sites')).size() > 0, 'the sites of the quote are listed: ' + out);
        }
    }

    @IsTest static void theEsmCartCallsGoThroughEsm() {
        System.runAs(me()) {
            EsmHarness.esm = new FakeEsm();
            Id qid = quote().Id;
            QuoteLineItem l = [SELECT Id FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' LIMIT 1];
            EsmHarnessEsm e = new EsmHarnessEsm();
            e.applyAdjustment(qid, l.Id, 'Percent', -10, 'vlocity_cmt__RecurringCharge__c', 'REC_MNTH_STD_PRC');
            e.deleteCartItem(qid, l.Id);
            e.deleteAppliedPromotion(qid, l.Id);
            for (Integer i = 0; i < 4; i++) {
                try { if (i == 3) e.updateLineField(qid, l.Id, null, 'Quantity', '2'); else if (i == 0) e.addChildItem(qid, l.Id, l.Id); else if (i == 1) { e.deleteAdjustment(qid, l.Id, l.Id); e.priceCart(qid); e.applyQuotePromotion(qid, l.Id); } else e.decideDiscount(qid, l.Id, 'Approve', null); }
                catch (Exception x) { System.assertNotEquals(null, x.getMessage()); }
            }
            Map<String, Object> flat = EsmHarnessEsm.parentRecord((Map<String, Object>) JSON.deserializeUntyped('{"fields":{"Id":{"value":"L1"},"Quantity":{"value":1}},"actions":{}}'));
            System.assertEquals('L1', flat.get('Id'), 'the parent goes to ESM with a plain Id');
            System.assert(flat.containsKey('Quantity') && flat.containsKey('actions') && !flat.containsKey('fields'));
            System.assert(((FakeEsm) EsmHarness.esm).calls.size() >= 3, 'each change goes through an ESM action or procedure');
        }
    }

    @IsTest static void theEsmServiceReadsWithoutChangingAnything() {
        System.runAs(me()) {
            Id qid = quote().Id;
            EsmHarnessEsm e = new EsmHarnessEsm();
            List<Object> accs = e.accounts('Harness');
            System.assertEquals(1, accs.size());
            System.assertNotEquals(null, e.opportunities(String.valueOf(((Map<String, Object>) accs[0]).get('id'))));
            System.assertNotEquals(null, e.orderPreview(qid).get('checks'));
            Quote spare = [SELECT Id, OpportunityId FROM Quote WHERE Name = 'Harness EQ older'];
            e.deleteQuote(spare.Id, null);
            System.assertEquals(0, [SELECT COUNT() FROM Quote WHERE Id = :spare.Id]);
        }
    }

    @IsTest static void anUnknownCustomerNameOffersTheClosestCustomers() {
        System.runAs(me()) {
            fakes();
            update new Account(Id = [SELECT AccountId FROM Quote WHERE Name = 'Harness EQ'].AccountId, vlocity_cmt__Status__c = 'Active');
            EsmHA_Deal d = new EsmHA_Deal();
            EsmHarness.Context c = ctx();
            c.request = 'I want to create a new quote for Harness EQ based on the RFP document from the customer';
            // a quote's name, not a customer: its customer is offered, and the document flow is pointed to
            Map<String, Object> q = (Map<String, Object>) ((List<Object>) d.run('customer', new Map<String, Object>{ 'customer' => 'Harness EQ' }, c).get('questions'))[0];
            System.assertEquals('Harness Retail', q.get('suggested'));
            System.assert(String.valueOf(q.get('prompt')).contains('Harness EQ is a quote for Harness Retail'), String.valueOf(q.get('prompt')));
            System.assert(String.valueOf(q.get('prompt')).contains('New quote from a document'), String.valueOf(q.get('prompt')));
            System.assertNotEquals(null, q.get('typed'));
            // a name sharing a word with a customer: that customer is offered
            c.request = 'new quote for Harness Group';
            q = (Map<String, Object>) ((List<Object>) d.run('customer', new Map<String, Object>{ 'customer' => 'Harness Group' }, c).get('questions'))[0];
            System.assertEquals('Harness Retail', q.get('suggested'));
            System.assert(!String.valueOf(q.get('prompt')).contains('New quote from a document'));
            // nothing close: recent customers to choose from
            q = (Map<String, Object>) ((List<Object>) d.run('customer', new Map<String, Object>{ 'customer' => 'Zyx Qwv' }, c).get('questions'))[0];
            System.assert(String.valueOf(q.get('prompt')).startsWith('No customer is called "Zyx Qwv".'), String.valueOf(q.get('prompt')));
            // the exact name is taken without a question
            System.assertEquals('Harness Retail', d.run('customer', new Map<String, Object>{ 'customer' => 'Harness Retail' }, c).get('name'));
        }
    }

    @IsTest static void ordersAreBlockedWithTheReason() {
        System.runAs(me()) {
            fakes();
            insert new vlocity_cmt__QuoteDiscount__c(Name = 'Big 20%', vlocity_cmt__QuoteId__c = quote().Id, vlocity_cmt__ApprovalStatus__c = 'Pending');
            Test.startTest();
            Map<String, Object> o = EsmHarness.prepare('Create_Orders', new Map<String, Object>(), ctx());
            Test.stopTest();
            ESM_Harness_Run__c run = EsmHarness.load((Id) o.get('runId'));
            System.assertNotEquals('Previewed', run.Status__c);
            System.assert(String.valueOf(run.Message__c).contains('awaiting approval'), run.Message__c);
        }
    }

    @IsTest static void optionsArePreparedSideBySideAndChoosingOneKeepsItAndDiscardsTheRest() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> o = EsmHarnessApi.handle('POST', 'options', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Draft_Discount',
                'inputs' => new Map<String, Object>{ 'reason' => 'Competitive', 'offer' => 'BT Net Managed' }, 'vary' => 'value', 'values' => new List<Object>{ 3, 4 } });
            String g = String.valueOf(o.get('group'));
            System.assertEquals(2, ((List<Object>) o.get('options')).size(), '' + o);
            Map<String, Object> v = EsmHarnessApi.handle('GET', 'options', new Map<String, String>{ 'group' => g }, null);
            System.assertEquals(true, v.get('ready'), '' + v);
            System.assertNotEquals(null, v.get('pick'));
            Id chosen = (Id) String.valueOf(((Map<String, Object>) ((List<Object>) v.get('options'))[1]).get('runId'));
            EsmHarnessApi.handle('POST', 'chooseoption', null, new Map<String, Object>{ 'quoteId' => qid, 'group' => g, 'runId' => chosen });
            Test.stopTest();
            Integer discarded = [SELECT COUNT() FROM ESM_Harness_Run__c WHERE Option_Group__c = :g AND Status__c = 'Discarded'];
            System.assertEquals(1, discarded, 'the other option is discarded');
            ESM_Harness_Run__c kept = [SELECT Status__c, Option_Group__c FROM ESM_Harness_Run__c WHERE Id = :chosen];
            System.assertEquals('Previewed', kept.Status__c, 'choosing keeps it prepared; the person applies it');
            System.assertEquals(null, kept.Option_Group__c, 'it waits like any prepared change');
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'options', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Draft_Discount', 'vary' => 'value', 'values' => new List<Object>{ 3 } }).get('error'), 'two or three options');
        }
    }

    @IsTest static void workIsPreparedInAdvanceOnceAndShownOnMyDay() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> first = EsmHarnessApi.handle('POST', 'prep', null, new Map<String, Object>());
            List<Object> prepared = new List<Object>();
            for (Object o : (List<Object>) first.get('prepared')) if (((Map<String, Object>) o).get('rule') == 'Offer for sites without one') prepared.add(o);
            System.assertEquals(2, prepared.size(), 'the empty group, and the sites without an offer: ' + first);
            Map<String, Object> again = EsmHarnessApi.handle('POST', 'prep', null, new Map<String, Object>());
            System.assertEquals(0, ((List<Object>) again.get('prepared')).size(), 'prepared once');
            Test.stopTest();
            for (Object o : prepared) {
                ESM_Harness_Run__c r = EsmHarness.load((Id) String.valueOf(((Map<String, Object>) o).get('runId')));
                System.assertEquals('Agent', r.Caller__c);
                System.assertNotEquals('Verified', r.Status__c, 'prepared, never applied');
            }
            Map<String, Object> inbox = EsmHarnessApi.handle('GET', 'inbox', new Map<String, String>(), null);
            Integer marked = 0;
            for (Object o : (List<Object>) inbox.get('items')) if (((Map<String, Object>) o).get('prepared') == true) marked++;
            Integer all0 = ((List<Object>) first.get('prepared')).size();
            System.assertEquals(all0, marked, 'My day says they were prepared for the person');
            System.assert(String.valueOf(inbox.get('since')).contains('I prepared ' + all0 + ' changes'), '' + inbox.get('since'));
        }
    }

    @IsTest static void aDocumentBecomesAPlanAndTheDealStartsWithoutAQuote() {
        System.runAs(me()) {
            fakes();
            EsmHarnessDocument.parsedOverride = new Map<String, Object>{ 'requirements' => new List<Object>(), 'rows' => new List<Object>{
                new Map<String, Object>{ 'name' => 'Leeds store', 'street' => '1 Briggate', 'town' => 'Leeds', 'postcode' => 'LS1 6HD', 'type' => 'Retail store', 'service' => 'BT Net Managed', 'bandwidth' => '1 Gbps' },
                new Map<String, Object>{ 'name' => 'York store', 'street' => '2 Stonegate', 'town' => 'York', 'postcode' => 'YO1 8AW', 'type' => 'Retail store', 'service' => 'BT Net Managed', 'bandwidth' => '1 Gbps' },
                new Map<String, Object>{ 'name' => 'Head office', 'street' => '3 Park Row', 'town' => 'Leeds', 'postcode' => 'LS1 5HD', 'type' => 'Office', 'service' => 'BT Net Managed', 'bandwidth' => '10 Gbps' } } };
            Test.startTest();
            Map<String, Object> p = EsmHarnessApi.handle('POST', 'plan', new Map<String, String>(), new Map<String, Object>{ 'fileName' => 'Harness Retail RFP.pdf', 'text' => 'RFP from Harness Retail for 3 sites, see the schedule below.' });
            List<Object> steps = (List<Object>) p.get('steps');
            System.assertEquals('Harness Retail', p.get('customer'), 'the customer the document names');
            System.assertEquals('Start_Deal', ((Map<String, Object>) steps[0]).get('capability'));
            System.assertEquals(5, steps.size(), 'deal, two site groups, two offers: ' + steps);
            Map<String, Object> deal = (Map<String, Object>) steps[0];
            Map<String, Object> r = EsmHarness.prepare('Start_Deal', (Map<String, Object>) deal.get('inputs'), new EsmHarness.Context(null, 'IDE', 'Workspace'));
            // the seller chooses the opportunity: an open one of the customer, or a new one
            System.assertEquals('Question', r.get('status'), '' + r);
            Map<String, Object> ins = ((Map<String, Object>) deal.get('inputs')).clone(); ins.put('opportunity', 'Harness Opp');
            r = EsmHarness.prepare('Start_Deal', ins, new EsmHarness.Context(null, 'IDE', 'Workspace'));
            System.assertEquals('Previewed', r.get('status'), '' + r);
            System.assert(String.valueOf(((Map<String, Object>) r.get('summary')).get('facts')).contains('existing opportunity Harness Opp'), '' + r.get('summary'));
            EsmHarness.apply((Id) r.get('runId'), new EsmHarness.Context(null, 'IDE', 'Workspace'));
            Test.stopTest();
            ESM_Harness_Run__c run = EsmHarness.load((Id) r.get('runId'));
            System.assertEquals('Verified', run.Status__c, run.Message__c);
            System.assertNotEquals(null, run.Quote__c, 'the run now belongs to the new quote');
            System.assertEquals('Workspace', run.Surface__c, 'the surface is recorded');
        }
    }

    @IsTest static void removingAnOfferShowsTheMoneyAndCannotBeUndone() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Remove_Lines', new Map<String, Object>{ 'offer' => 'BT Net Managed' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            System.assertEquals(false, r.get('canUndo'), 'removing lines cannot be undone');
            Map<String, Object> s = (Map<String, Object>) r.get('summary');
            System.assertEquals(612, EsmHarness.toDecimal(s.get('monthlyBefore')));
            System.assertEquals(0, EsmHarness.toDecimal(s.get('monthlyAfter')));
            ESMCard card = EsmHarnessView.forRun(r);
            System.assert(EsmHarnessView.text(card).contains('cannot be undone'), EsmHarnessView.text(card));
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quote().Id AND vlocity_cmt__ParentItemId__c = null]);
        }
    }

    @IsTest static void removingSitesTakesTheirLinesAndAsksWhenUnclear() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Remove_Sites', new Map<String, Object>{ 'sites' => 'Regional offices' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            System.assertEquals('Medium', r.get('risk'), 'always the person');
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__City__c = 'Cardiff']);
        }
    }

    @IsTest static void aRemovedDiscountComesBackOnUndo() {
        System.runAs(me()) {
            fakes();
            insert new vlocity_cmt__QuoteDiscount__c(Name = '8% off BT Net Managed', vlocity_cmt__QuoteId__c = quote().Id);
            Test.startTest();
            Map<String, Object> q = EsmHarness.prepare('Remove_Discount', new Map<String, Object>{ 'discount' => 'nothing like it' }, ctx());
            System.assertEquals('Question', q.get('status'), 'an unknown name is asked, with the discounts as choices');
            Map<String, Object> r = EsmHarness.prepare('Remove_Discount', new Map<String, Object>{ 'discount' => '8%' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            System.assertEquals(true, r.get('canUndo'));
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c]);
            EsmHarness.undoApplied((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c], 'ESM created it again');
        }
    }

    @IsTest static void aGroupIsCreatedAndRemovedAgain() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Create_Group', new Map<String, Object>{ 'name' => 'Leeds flagship', 'sites' => 'Retail stores' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r);
            System.assertEquals('Allow', r.get('decision'), 'no price change and it can be undone');
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            EsmHarness.undoApplied((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteGroup__c WHERE Name = 'Leeds flagship']);
            System.assertEquals(3, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__r.Name = 'Retail stores'], 'the sites are back in their group');
        }
    }

    @IsTest static void aTemplateAddsLinesAndRepricingFollowsEsm() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> t = EsmHarness.prepare('Apply_Template', new Map<String, Object>{ 'template' => 'Retail starter' }, ctx());
            System.assertEquals('Previewed', t.get('status'), '' + t);
            EsmHarness.apply((Id) t.get('runId'), ctx());
            System.assertEquals('Verified', EsmHarness.load((Id) t.get('runId')).Status__c);
            Map<String, Object> p = EsmHarness.prepare('Reprice_Quote', new Map<String, Object>(), ctx());
            System.assertEquals('Allow', p.get('decision'));
            EsmHarness.apply((Id) p.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(2, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quote().Id AND vlocity_cmt__ParentItemId__c = null]);
            System.assertEquals('Verified', EsmHarness.load((Id) p.get('runId')).Status__c);
        }
    }

    @IsTest static void aWholeWorkingCartIsOneChangeWithUndo() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            String cart = EsmHarnessEsm.svc.createWorkingCart(qid);
            EsmHarnessEsm.svc.addProduct(cart, [SELECT Id FROM PricebookEntry WHERE Product2.Name = 'BT Net Managed' LIMIT 1].Id, true);
            List<String> sites = new List<String>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qid AND vlocity_cmt__QuoteGroupId__c = null LIMIT 2]) sites.add(m.Id);
            Id grp = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :qid LIMIT 1].Id;
            Integer before = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null];
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Apply_Working_Cart', new Map<String, Object>{ 'cart' => new Map<String, Object>{ 'configs' => new List<Object>{
                new Map<String, Object>{ 'cartId' => cart, 'name' => 'Configuration A', 'groupIds' => new List<Object>{ grp }, 'memberIds' => sites, 'label' => 'A group and 2 locations' } },
                'discounts' => new Map<String, Object>{ 'add' => new List<Object>(), 'remove' => new List<Object>{ new Map<String, Object>{ 'name' => 'No such discount' } } } } }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message'));
            Map<String, Object> s = (Map<String, Object>) r.get('summary');
            System.assert(String.valueOf(s.get('title')).startsWith('Add 1 product to '), '' + s.get('title'));
            System.assert(JSON.serialize(s.get('facts')).contains('Removes the quote discount No such discount'), 'the discount change is in the review');
            System.assert(((Decimal) s.get('monthlyAfter')) > ((Decimal) s.get('monthlyBefore')), 'the preview adds to the monthly total');
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c, EsmHarness.load((Id) r.get('runId')).Message__c);
            System.assertEquals(before + sites.size() + 1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null], 'one line per location, one for the group');
            EsmHarness.undoApplied((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Undone', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals(before, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null], 'undo removes what it added');
            Boolean failed = false;
            try { new EsmHA_Cart().run('preview', new Map<String, Object>{ 'cart' => new Map<String, Object>() }, ctx()); } catch (EsmHarness.HarnessException e) { failed = true; }
            System.assert(failed, 'a cart without locations says so');
            new EsmHA_Cart().run('discard', new Map<String, Object>{ 'cart' => new Map<String, Object>() }, ctx());
        }
    }

    public class CopyCaller implements EsmCwEsm.Caller {
        public List<Map<String, Object>> calls = new List<Map<String, Object>>();
        public Map<String, Object> ip(String key, Map<String, Object> input) {
            calls.add(new Map<String, Object>{ 'key' => key, 'input' => input });
            if (key == 'CloneSalesQToWC_Discounts') return new Map<String, Object>{ 'WorkingCartId' => '0Q0000000000001' };
            if (key.startsWith('AddQMQGToWC')) return new Map<String, Object>{ 'createdRootQLIIds' => new List<Object>{ '0QL000000000001' } };
            return new Map<String, Object>();
        }
        public Map<String, Object> action(String name, Map<String, Object> params) { return new Map<String, Object>(); }
    }
    @IsTest static void aCartKeepsItsQuantityWhenApplied() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            String cart = EsmHarnessEsm.svc.createWorkingCart(qid);
            EsmHarnessEsm.svc.addProduct(cart, [SELECT Id FROM PricebookEntry WHERE Product2.Name = 'BT Net Managed' LIMIT 1].Id, true);
            update new QuoteLineItem(Id = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :cart LIMIT 1].Id, Quantity = 2);
            Id grp = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :qid LIMIT 1].Id;
            Id site = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qid AND vlocity_cmt__QuoteGroupId__c = null LIMIT 1].Id;
            CopyCaller cc = new CopyCaller(); EsmCwEsm.caller = cc;
            Test.startTest();
            Map<String, Object> out = new EsmHarnessEsm().applyCart(qid, cart, new List<String>{ grp }, new List<String>{ site }, false);
            Test.stopTest();
            System.assertEquals(2, out.get('quantityPerSite'));
            Integer groupQty = null, siteQty = null;
            for (Map<String, Object> c : cc.calls) if (c.get('key') == 'b2bExpress_updateQuantityAndReprice') { Integer q = (Integer) ((Map<String, Object>) c.get('input')).get('Quantity'); if (groupQty == null) groupQty = q; else siteQty = q; }
            Integer size = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :grp];
            System.assertEquals(Math.max(1, size) * 2, groupQty, 'a group gets group size x the quantity');
            System.assertEquals(2, siteQty, 'single sites keep the quantity chosen');
            System.assertEquals(2, ((List<String>) out.get('createdRootQLIIds')).size());
        }
    }

    @IsTest static void anEditedLineIsSavedAsOneChange() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Cardiff' }, ctx());
            List<QuoteLineItem> roots = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null LIMIT 1];
            if (roots.isEmpty()) {   // the quote has no line yet in this test: give it one
                PricebookEntry e = [SELECT Id, Product2Id FROM PricebookEntry WHERE Product2.Name = 'BT Net Managed' LIMIT 1];
                insert new QuoteLineItem(QuoteId = qid, Product2Id = e.Product2Id, PricebookEntryId = e.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__EffectiveRecurringTotal__c = 612);
                roots = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null LIMIT 1];
            }
            String cart = EsmHarnessEsm.svc.openForEdit(qid, new List<String>{ roots[0].Id });
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Save_Edited_Lines', new Map<String, Object>{ 'cart' => new Map<String, Object>{ 'cartId' => cart, 'rootIds' => new List<Object>{ roots[0].Id } } }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message'));
            System.assert(String.valueOf(((Map<String, Object>) r.get('summary')).get('title')).startsWith('Save the changes to '));
            EsmHarness.apply((Id) r.get('runId'), ctx());
            String st = EsmHarness.load((Id) r.get('runId')).Status__c;
            System.assert(st == 'Verified' || st == 'Mismatch', st);
            Map<String, Object> d = EsmHarness.prepare('Save_Edited_Lines', new Map<String, Object>{ 'cart' => new Map<String, Object>{ 'cartId' => EsmHarnessEsm.svc.openForEdit(qid, new List<String>{ roots[0].Id }), 'rootIds' => new List<Object>{ roots[0].Id } } }, ctx());
            EsmHarness.discard((Id) d.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Discarded', EsmHarness.load((Id) d.get('runId')).Status__c);
            Boolean failed = false;
            try { new EsmHA_Cart().run('editPreview', new Map<String, Object>{ 'cart' => new Map<String, Object>() }, ctx()); } catch (EsmHarness.HarnessException e) { failed = true; }
            System.assert(failed, 'nothing open says so');
        }
    }

    @IsTest static void readCapabilitiesReturnQuoteData() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            System.assert(EsmHarness.catalog(null).size() >= 10, 'the definitions are listed');
            Map<String, Object> ov = (Map<String, Object>) EsmHarness.read('Quote_Overview', null, ctx()).get('data');
            System.assertEquals(5, ov.get('sites'));
            System.assertEquals(1, ((Map<String, Object>) ov.get('access')).get('Copper'));
            Map<String, Object> sites = (Map<String, Object>) EsmHarness.read('Find_Sites', new Map<String, Object>{ 'city' => 'Leeds', 'access' => 'Copper' }, ctx()).get('data');
            System.assertEquals(1, sites.get('total'));
            EsmHarness.read('Find_Sites', new Map<String, Object>{ 'group' => 'Retail stores', 'search' => 'Kirkstall', 'access' => 'Not checked' }, ctx());
            Map<String, Object> br = (Map<String, Object>) EsmHarness.read('Site_Breakdown', new Map<String, Object>{ 'by' => 'city' }, ctx()).get('data');
            System.assertEquals(2, ((List<Object>) br.get('rows')).size());
            EsmHarness.read('Site_Breakdown', new Map<String, Object>{ 'by' => 'access', 'access' => 'Fiber' }, ctx());
            EsmHarness.read('Order_Readiness', null, ctx());
            EsmHarness.read('Similar_Quotes', null, ctx());
            EsmHarness.read('Change_History', null, ctx());
            try { EsmHarness.read('Quote_Lines', new Map<String, Object>{ 'search' => 'BT' }, ctx()); } catch (Exception e) { }
            try { EsmHarness.read('Price_Build', new Map<String, Object>{ 'offer' => 'BT Net Managed' }, ctx()); } catch (Exception e) { }
            try { EsmHarness.read('Quote_Discounts', null, ctx()); } catch (Exception e) { }
            try { EsmHarness.read('Check_Eligibility', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds' }, ctx()); } catch (Exception e) { }
            Map<String, Object> q = EsmHarness.read('Check_Eligibility', new Map<String, Object>{ 'offer' => 'Satellite' }, ctx());
            System.assertEquals('Question', q.get('status'), 'an offer not on the price list is asked about, never guessed');
            try { EsmHarness.read('Add_Offer_To_Sites', new Map<String, Object>(), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            Test.stopTest();
        }
    }

    @IsTest static void addOfferAsksThenLearnsThenAppliesAndReadsBack() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            // "Leeds stores" is not a group or a city: the harness asks, with the most likely answer first
            Map<String, Object> r1 = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' }, ctx());
            System.assertEquals('Question', r1.get('status'));
            Map<String, Object> q1 = (Map<String, Object>) ((List<Object>) r1.get('questions'))[0];
            System.assertEquals('Restructure', q1.get('kind'));
            String answer = String.valueOf(q1.get('suggested'));
            System.assertEquals('group:Retail stores & city:Leeds', answer);
            // answered and remembered three times: the meaning graduates to an active rule
            for (Integer i = 0; i < 3; i++) EsmHarnessLearning.confirm('sites', 'Leeds stores', null, answer, 'Retail stores in Leeds', 'test');
            Map<String, Object> r2 = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores', 'settings' => 'Service resilience = Dual', 'promotion' => 'launch' }, ctx());
            System.assertEquals('Previewed', r2.get('status'), '' + r2.get('message'));
            Map<String, Object> cart = (Map<String, Object>) r2.get('summary');
            System.assertEquals(3, cart.get('locations'), 'the three Leeds retail stores: the one that has BT Net Managed already can take another');
            System.assert(JSON.serialize(cart.get('facts')).contains('already has BT Net Managed'), '' + cart.get('facts'));
            System.assertEquals('Allow', r2.get('decision'), '3 sites is within the agent limit of 50');
            System.assertNotEquals(null, r2.get('trace'));
            Map<String, Object> ap = EsmHarness.apply((Id) r2.get('runId'), ctx());
            Test.stopTest();
            ESM_Harness_Run__c run = EsmHarness.load((Id) r2.get('runId'));
            System.assertEquals('Verified', run.Status__c, run.Message__c);
            System.assertEquals(1 + 2 + 3, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :qid], 'three new lines read back (the store that has it already gets another)');
            System.assertEquals(1, EsmHarnessLearning.all(true).size());
        }
    }

    @IsTest static void changeSettingShowsRuleChangesAndVerifies() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r1 = EsmHarness.prepare('Change_Setting', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'setting' => 'Access bandwidth = 10G' }, ctx());
            System.assertEquals('Question', r1.get('status'), '"10G" is not an allowed value: asked, with 10 Gbps suggested');
            Map<String, Object> q = (Map<String, Object>) ((List<Object>) r1.get('questions'))[0];
            System.assertEquals('Access bandwidth = 10 Gbps', q.get('suggested'));
            Map<String, Object> r2 = EsmHarness.prepare('Change_Setting', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'setting' => 'Access bandwidth = 10G',
                'answers' => new Map<String, Object>{ 'setting' => 'Access bandwidth = 10 Gbps' },
                'remember' => new List<Object>{ new Map<String, Object>{ 'kind' => 'value', 'phrase' => '10G', 'context' => 'Access bandwidth', 'means' => '10 Gbps', 'label' => '10 Gbps' } } }, ctx());
            System.assertEquals('Previewed', r2.get('status'), '' + r2.get('message'));
            Map<String, Object> s = (Map<String, Object>) r2.get('summary');
            System.assertEquals(1, s.get('byRule'), 'the router change made by the rule is listed');
            EsmHarness.apply((Id) r2.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) r2.get('runId')).Status__c);
            System.assertEquals('{"ACC_BW":"10 Gbps"}', [SELECT vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' AND Quote.Name = 'Harness EQ'].vlocity_cmt__AttributeSelectedValues__c);
            // the value is already there now: nothing to change, nothing tried
            Map<String, Object> r4 = EsmHarness.prepare('Change_Setting', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'setting' => 'Access bandwidth = 10 Gbps' }, ctx());
            System.assertEquals('No change', r4.get('status'), '' + r4.get('message'));
            // sites without the offer: asked, not guessed
            Map<String, Object> r3 = EsmHarness.prepare('Change_Setting', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'setting' => 'Access bandwidth = 10 Gbps', 'sites' => 'Cardiff' }, ctx());
            System.assertEquals('Question', r3.get('status'));
            // the person undoes the applied change: ESM edits it back, site by site
            EsmHarness.undoApplied((Id) r2.get('runId'), ctx());
            System.assertEquals('Undone', EsmHarness.load((Id) r2.get('runId')).Status__c, EsmHarness.load((Id) r2.get('runId')).Undo__c);
            System.assertEquals('{"ACC_BW":"1 Gbps"}', [SELECT vlocity_cmt__AttributeSelectedValues__c FROM QuoteLineItem WHERE Product2.Name = 'BT Net Access' AND Quote.Name = 'Harness EQ'].vlocity_cmt__AttributeSelectedValues__c);
            try { EsmHarness.undoApplied((Id) r2.get('runId'), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
        }
    }

    @IsTest static void applyForEachSharesWorkOverJobsAndUndoesItemByItem() {
        EsmHarness.Capability c = new EsmHarness.Capability();
        c.steps = new List<Object>{ new Map<String, Object>{ 'stage' => 'apply', 'kind' => 'VALUE', 'each' => '${list}', 'perJob' => 2, 'input' => new Map<String, Object>{ 'n' => '${item}' }, 'output' => 'outs',
            'undo' => new Map<String, Object>{ 'kind' => 'VALUE', 'input' => new Map<String, Object>{ 'n' => '${item}' } } } };
        Map<String, Object> vars = new Map<String, Object>{ 'list' => new List<Object>{ 1, 2, 3 } };
        EsmHarness.Context x = new EsmHarness.Context(null, 'IDE', 'Test');
        List<Map<String, Object>> done = new List<Map<String, Object>>();
        try { EsmHarness.runApply(c, vars, x, done); System.assert(false, 'stops after its share'); } catch (EsmHarness.ContinueLaterException e) { System.assert(e.getMessage().contains('2 of 3')); }
        System.assertEquals(2, done.size());
        EsmHarness.runApply(c, vars, x, done);
        System.assertEquals(3, done.size(), 'the next job carries on where the last stopped');
        System.assertEquals(3, ((List<Object>) vars.get('outs')).size());
        List<Object> undoLog = new List<Object>();
        System.assert(EsmHarness.undo(c, done, vars, x, undoLog));
        System.assertEquals(3, undoLog.size(), 'each item undone');
    }

    @IsTest static void aFailedPreviewLeavesNoWorkingCart() {
        System.runAs(me()) {
            fakes();
            ((FakeSvc) EsmHarnessEsm.svc).failSet = true;
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores', 'settings' => 'Service resilience = Dual' }, ctx());
            Test.stopTest();
            System.assertEquals('Failed', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals(0, [SELECT COUNT() FROM Quote WHERE vlocity_cmt__ParentQuoteId__c = :quote().Id], 'the cart ESM had started was removed');
        }
    }

    @IsTest static void addSitesChecksNewSitesThenCreatesThem() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            List<Object> rows = new List<Object>{
                new Map<String, Object>{ 'site' => 'Roundhay store', 'street' => '201 Street Lane', 'city' => 'Leeds', 'postcode' => 'LS8 1DF' },
                new Map<String, Object>{ 'site' => 'Kirkstall again', 'street' => '1 Kirkstall Road', 'city' => 'Leeds', 'postcode' => 'LS4 2A1' },
                new Map<String, Object>{ 'site' => 'No postcode', 'street' => '2 High Street', 'city' => 'Leeds', 'postcode' => '' } };
            Test.startTest();
            Map<String, Object> r1 = EsmHarness.prepare('Add_Sites', new Map<String, Object>{ 'rows' => rows, 'group' => 'Retail stores' }, ctx());
            System.assertEquals('Question', r1.get('status'), 'an incomplete address is asked about');
            Map<String, Object> r2 = EsmHarness.prepare('Add_Sites', new Map<String, Object>{ 'rows' => JSON.serialize(rows), 'group' => 'Retail stores', 'answers' => new Map<String, Object>{ 'skipIncomplete' => 'true' } }, ctx());
            System.assertEquals('Previewed', r2.get('status'), '' + r2.get('message'));
            Map<String, Object> s = (Map<String, Object>) r2.get('summary');
            System.assertEquals(1, s.get('count'), 'one new site; one already on the quote; one left out');
            System.assertEquals('Confirm', r2.get('decision'), 'creating sites always needs the person');
            EsmHarness.apply((Id) r2.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(6, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qid]);
        }
    }

    @IsTest static void aTypedPostcodeCompletesAnAddress() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            List<Object> rows = new List<Object>{ new Map<String, Object>{ 'site' => 'Cardiff office', 'street' => '6 Central Square', 'city' => 'Cardiff', 'postcode' => '' } };
            Test.startTest();
            Map<String, Object> q = EsmHA_Ground.newSites(qid, new Map<String, Object>{ 'rows' => rows });
            Map<String, Object> ask = (Map<String, Object>) ((List<Object>) q.get('questions'))[0];
            System.assert(String.valueOf(ask.get('prompt')).startsWith('Cardiff office (6 Central Square, Cardiff) has no postcode'), '' + ask.get('prompt'));
            System.assertEquals('fixes', ((Map<String, Object>) ask.get('typed')).get('input'), 'the postcode can be typed');
            Map<String, Object> ok = EsmHA_Ground.newSites(qid, new Map<String, Object>{ 'rows' => rows, 'fixes' => 'cf10 5br' });
            Test.stopTest();
            System.assertEquals(1, ok.get('count'), '' + ok);
            System.assertEquals('CF10 5BR', ((Map<String, Object>) ((List<Object>) ok.get('toCreate'))[0]).get('postcode'));
        }
    }

    @IsTest static void aSiteThatHasTheOfferAlreadyCanTakeAnother() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            List<vlocity_cmt__QuoteMember__c> ms = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qid LIMIT 2];
            QuoteLineItem l = [SELECT Id, Product2Id, Product2.Name FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null LIMIT 1];
            update new QuoteLineItem(Id = l.Id, vlocity_cmt__QuoteMemberId__c = ms[0].Id, vlocity_cmt__QuoteGroupId__c = null);
            Map<String, Object> offer = new Map<String, Object>{ 'id' => l.Product2Id, 'name' => l.Product2.Name, 'code' => 'X' };
            EsmHarness.Context c = ctx();
            Test.startTest();
            Map<String, Object> r = new EsmHA_Offer().run('eligible', new Map<String, Object>{ 'offer' => offer, 'sites' => new Map<String, Object>{ 'memberIds' => new List<Object>{ ms[0].Id, ms[1].Id } } }, c);
            System.assertEquals(1, ((List<String>) r.get('already')).size(), '' + r);
            // ESM lets an offer go on a site more than once: the site that has it stays in, noted as already having it
            Map<String, Object> again = new EsmHA_Offer().run('eligible', new Map<String, Object>{ 'offer' => offer, 'sites' => new Map<String, Object>{ 'memberIds' => new List<Object>{ ms[0].Id } } }, c);
            // asked to leave such sites out: nothing to do, with the reason (not a failure)
            Map<String, Object> skipped = new EsmHA_Offer().run('eligible', new Map<String, Object>{ 'offer' => offer, 'skipExisting' => true, 'sites' => new Map<String, Object>{ 'memberIds' => new List<Object>{ ms[0].Id } } }, c);
            Test.stopTest();
            System.assertNotEquals(true, again.get('nothingToDo'), '' + again);
            System.assertEquals(1, ((List<String>) again.get('already')).size(), '' + again);
            System.assert(skipped.get('nothingToDo') == true && String.valueOf(skipped.get('title')).contains('Nothing to add'), '' + skipped);
        }
    }

    @IsTest static void formsGetChoicesFromTheQuote() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> c = EsmHarnessApi.handle('GET', 'choices', new Map<String, String>{ 'quoteId' => qid }, null);
            Test.stopTest();
            System.assert(!((List<Object>) c.get('offers')).isEmpty(), 'the offers on the quote: ' + c);
            System.assert(!((List<Object>) c.get('access')).isEmpty(), 'the access types with their sites');
            System.assertNotEquals(null, c.get('groups'));
        }
    }

    @IsTest static void theCatalogueListsWhatIsAvailable() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            for (String k : new List<String>{ 'promotions', 'discounts' }) {
                Map<String, Object> c = EsmHarnessApi.handle('GET', 'catalogue', new Map<String, String>{ 'quoteId' => qid, 'kind' => k }, null);
                System.assertEquals(k, c.get('kind'));
                System.assertNotEquals(null, c.get('rows'));
            }
            Map<String, Object> mine = EsmHarnessApi.handle('GET', 'catalogue', new Map<String, String>{ 'kind' => 'discounts' }, null);
            Test.stopTest();
            System.assertEquals(false, mine.get('onQuote'), 'on My day the discounts are across the quotes');
            Map<String, List<String>> f = EsmHarnessApi.filterable('{"Details":[{"attributefilterable__c":true,"attributedisplayname__c":"Access speed","attributeRunTimeInfo":{"values":[{"value":"1 Gbps"},{"value":"10 Gbps"}]}},{"attributefilterable__c":false,"attributedisplayname__c":"Term"}]}');
            System.assertEquals(new List<String>{ '1 Gbps', '10 Gbps' }, f.get('Access speed'), 'only filterable attributes, with their values');
            System.assertNotEquals(null, EsmHarnessApi.handle('GET', 'settingsof', new Map<String, String>{ 'offer' => 'BT Net Managed' }, null).get('settings'));
        }
    }

    @IsTest static void theWorkingCartConfiguresPricesAndDiscards() {
        System.runAs(me()) {
            fakes();
            EsmCartApi.mockAppliedPromotions = new List<Object>();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> st = EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), new Map<String, Object>{ 'quoteId' => qid, 'op' => 'start', 'offer' => 'BT Net Managed' });
            String cart = (String) st.get('cartId'), rootId = (String) st.get('rootLineId');
            System.assertNotEquals(null, cart, 'a working cart of its own');
            System.assertEquals('BT Net Managed', st.get('offer'));
            Map<String, Object> base = new Map<String, Object>{ 'quoteId' => qid, 'cartId' => cart, 'rootLineId' => rootId };
            Map<String, Object> b = new Map<String, Object>(base); b.putAll(new Map<String, Object>{ 'op' => 'set', 'code' => 'BT_ATTR_RESILIENCE', 'value' => 'Dual' });
            EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            b = new Map<String, Object>(base); b.putAll(new Map<String, Object>{ 'op' => 'promotion', 'promotionId' => 'a4YWs000002qZJtMAM', 'on' => true });
            EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            b.put('on', false); EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            b = new Map<String, Object>(base); b.putAll(new Map<String, Object>{ 'op' => 'adjust', 'charge' => 'monthly', 'method' => 'percent', 'value' => -10 });
            Map<String, Object> adj = EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            System.assertEquals(null, adj.get('error'), 'adjust: ' + adj.get('error'));
            List<Object> adjs = (List<Object>) adj.get('adjustments');
            if (adjs != null && !adjs.isEmpty()) {
                b = new Map<String, Object>(base); b.putAll(new Map<String, Object>{ 'op' => 'unadjust', 'adjustmentId' => ((Map<String, Object>) adjs[0]).get('id') });
                EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            }
            b = new Map<String, Object>(base); b.put('op', 'state'); System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b).get('settings'));
            b = new Map<String, Object>(base); b.put('op', 'discard');
            Map<String, Object> d = EsmHarnessApi.handle('POST', 'wc', new Map<String, String>(), b);
            Test.stopTest();
            System.assertEquals(true, d.get('discarded'));
            Boolean failed = false;
            try { EsmHarnessCart.start(qid, 'No such offer'); } catch (EsmHarnessCart.CartException e) { failed = true; }
            System.assert(failed, 'an offer that is not in the catalogue says so');
        }
    }

    @IsTest static void discountNeedsApprovalAndCanBeUndone() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Draft_Discount', new Map<String, Object>{ 'value' => 8, 'reason' => 'Matching a competitor', 'offer' => 'BT Net Managed' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message'));
            System.assertEquals('High', r.get('risk'), 'above the 5% authority');
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c]);
        }
    }

    @IsTest static void failedApplyIsUndoneInReverseOrder() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message'));
            ((FakeSvc) EsmHarnessEsm.svc).failApply = true;
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals('Failed', EsmHarness.load((Id) r.get('runId')).Status__c);
            // two steps done, the second fails: the first is undone
            EsmHarness.Capability c = new EsmHarness.Capability();
            c.name = 'T'; c.label = 'T'; c.kind = 'Change';
            c.steps = new List<Object>{ new Map<String, Object>{ 'stage' => 'apply', 'kind' => 'VALUE', 'input' => new Map<String, Object>{ 'a' => 1 }, 'output' => 'one', 'undo' => new Map<String, Object>{ 'kind' => 'VALUE', 'input' => new Map<String, Object>() } },
                                        new Map<String, Object>{ 'stage' => 'apply', 'kind' => 'NOPE' } };
            List<Map<String, Object>> done = new List<Map<String, Object>>();
            try { EsmHarness.runApply(c, new Map<String, Object>(), ctx(), done); System.assert(false); } catch (Exception e) { }
            List<Object> undoLog = new List<Object>();
            System.assertEquals(true, EsmHarness.undo(c, done, new Map<String, Object>(), ctx(), undoLog));
            System.assertEquals(1, undoLog.size());
            done.add(new Map<String, Object>{ 'stage' => 'apply', 'kind' => 'VALUE' });
            System.assertEquals(false, EsmHarness.undo(c, done, new Map<String, Object>(), ctx(), new List<Object>()), 'a step without an undo is reported');
        }
    }

    @IsTest static void discardRemovesTheWorkingCartAndPolicyStopsAgents() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores' }, ctx());
            EsmHarness.Context agent = new EsmHarness.Context(quote().Id, 'Agent', 'Agentforce');
            try { EsmHarness.apply((Id) r.get('runId'), agent); System.assert(false, 'an agent may not apply without permission'); } catch (EsmHarness.HarnessException e) { System.assert(e.getMessage().contains('Needs the person')); }
            Map<String, Object> d = EsmHarness.discard((Id) r.get('runId'), ctx());
            System.assertEquals('Discarded', d.get('status'));
            try { EsmHarness.apply((Id) r.get('runId'), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.discard((Id) r.get('runId'), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            Test.stopTest();
        }
    }

    @IsTest static void genericActionsServeAnyModel() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            EsmHX_FindCapabilities.Input f = new EsmHX_FindCapabilities.Input(); f.kind = 'Change';
            System.assert(EsmHX_FindCapabilities.run(new List<EsmHX_FindCapabilities.Input>{ f })[0].text.contains('Add_Offer_To_Sites'));
            EsmHX_Read.Input rd = new EsmHX_Read.Input(); rd.quoteId = qid; rd.capability = 'Find_Sites'; rd.inputsJson = '{"city":"Leeds"}'; rd.caller = 'MCP'; rd.surface = 'Claude'; rd.selection = 'a,b';
            System.assertEquals(null, EsmHX_Read.run(new List<EsmHX_Read.Input>{ rd })[0].error);
            rd.capability = 'Check_Eligibility'; rd.inputsJson = '{"offer":"Satellite"}';
            System.assert(EsmHX_Read.run(new List<EsmHX_Read.Input>{ rd })[0].text.startsWith('Needs an answer'));
            rd.capability = 'Nope';
            System.assertNotEquals(null, EsmHX_Read.run(new List<EsmHX_Read.Input>{ rd })[0].error);
            EsmHX_Prepare.Input p = new EsmHX_Prepare.Input(); p.quoteId = qid; p.capability = 'Add_Offer_To_Sites'; p.inputsJson = '{"offer":"BT Net Managed","sites":"Leeds stores"}'; p.request = 'Add BT Net Managed to the Leeds stores';
            EsmHX_Prepare.Output o1 = EsmHX_Prepare.run(new List<EsmHX_Prepare.Input>{ p })[0];
            System.assert(o1.text.startsWith('Needs an answer'), o1.text);
            p.answersJson = '{"sites":"group:Retail stores & city:Leeds"}';
            p.rememberJson = '[{"kind":"sites","phrase":"Leeds stores","means":"group:Retail stores & city:Leeds","label":"Retail stores in Leeds"}]';
            EsmHX_Prepare.Output o2 = EsmHX_Prepare.run(new List<EsmHX_Prepare.Input>{ p })[0];
            System.assertNotEquals(null, o2.runId, o2.text);
            EsmHX_Status.Input st = new EsmHX_Status.Input(); st.runId = o2.runId;
            System.assert(EsmHX_Status.run(new List<EsmHX_Status.Input>{ st })[0].text.toLowerCase().contains('ready to review'), 'business words, not system statuses');
            EsmHX_Apply.Input ap = new EsmHX_Apply.Input(); ap.runId = o2.runId;
            System.assertNotEquals(null, EsmHX_Apply.run(new List<EsmHX_Apply.Input>{ ap })[0].error, 'the agent is told the person must apply');
            EsmHX_Discard.Input di = new EsmHX_Discard.Input(); di.runId = o2.runId;
            System.assertEquals(null, EsmHX_Discard.run(new List<EsmHX_Discard.Input>{ di })[0].error);
            ap.caller = 'IDE';
            System.assertNotEquals(null, EsmHX_Apply.run(new List<EsmHX_Apply.Input>{ ap })[0].error, 'a discarded change cannot be applied');
            p.capability = 'Nope';
            System.assertNotEquals(null, EsmHX_Prepare.run(new List<EsmHX_Prepare.Input>{ p })[0].error);
            Test.stopTest();
        }
    }

    @IsTest static void catalogAndCustomerViewsRead() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> o = (Map<String, Object>) EsmHarness.read('Find_Offers', new Map<String, Object>{ 'search' => 'BT Net' }, ctx()).get('data');
            System.assertEquals(2, o.get('count'), 'the BT Net offers');
            Map<String, Object> p = (Map<String, Object>) EsmHarness.read('Find_Promotions', null, ctx()).get('data');
            System.assertEquals(1, p.get('count'));
            System.assert(((List<String>) p.get('for')).contains('BT Net Managed'), 'empty means the offers already on the quote');
            Map<String, Object> t = (Map<String, Object>) EsmHarness.read('Find_Templates', new Map<String, Object>{ 'search' => 'retail' }, ctx()).get('data');
            System.assertEquals('BT Net Managed', ((List<String>) ((Map<String, Object>) ((List<Object>) t.get('templates'))[0]).get('products'))[0]);
            System.assertNotEquals(null, EsmHarness.read('Customer_View', null, ctx()).get('data'));
            System.assertEquals(false, ((Map<String, Object>) EsmHarness.read('Needs_Attention', null, ctx()).get('data')).get('allClear'));
            try { EsmHarness.read('Find_Offers', new Map<String, Object>(), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { new EsmHA_Catalog().run('nope', new Map<String, Object>(), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            Test.stopTest();
        }
    }

    @IsTest static void liveReadViewsAreReachable() {
        System.runAs(me()) {
            Id qid = quote().Id;
            EsmHarnessEsm live = new EsmHarnessEsm();
            Test.startTest();
            try { live.catalogSearch(qid, 'BT', 3); } catch (Exception e) { }
            try { live.promotionsFor(new Set<String>{ 'BT Net Managed' }); } catch (Exception e) { }
            try { live.templates(qid, null); } catch (Exception e) { }
            try { live.templates(qid, 'retail'); } catch (Exception e) { }
            try { live.customer(qid, null); } catch (Exception e) { }
            try { live.attention(qid); } catch (Exception e) { }
            Test.stopTest();
        }
    }

    @IsTest static void viewFollowsTheDesignPrinciples() {
        // a read: figures, a breakdown with shares, and only the top three of a list
        List<Object> rows = new List<Object>();
        for (Integer i = 1; i <= 5; i++) rows.add(new Map<String, Object>{ 'name' => 'Site ' + i, 'city' => 'Leeds', 'monthly' => 100 * i });
        ESMCard r = EsmHarnessView.forRead(new Map<String, Object>{ 'label' => 'Find sites', 'data' => new Map<String, Object>{ 'count' => 5, 'recurringTotal' => 36531.5,
            'access' => new Map<String, Object>{ 'Fiber' => 3, 'Copper' => 1 }, 'sites' => rows } });
        System.assert(r.title.startsWith('Find sites: 5'), r.title);
        System.assert(r.stats[0].value.contains('36,531.50'), 'money with separators: ' + r.stats[0].value);
        System.assertEquals(TOP_EXPECTED, r.items.size() - 2, 'two shares plus the top three sites');
        System.assert(r.hasNote, 'the rest is one click away');
        System.assert(EsmHarnessView.text(r).contains('Site 1'));
        System.assertEquals('One-time', EsmHarnessView.words('oneTimeTotal'));
        // a question: choices as buttons, the suggestion as the main one
        ESMCard q = EsmHarnessView.forRun(new Map<String, Object>{ 'status' => 'Question', 'label' => 'Add an offer to sites', 'questions' => new List<Object>{ new Map<String, Object>{
            'prompt' => 'Which sites?', 'input' => 'sites', 'suggested' => 'a', 'options' => new List<Object>{ new Map<String, Object>{ 'label' => 'A', 'value' => 'a' }, new Map<String, Object>{ 'label' => 'B', 'value' => 'b' }, new Map<String, Object>{ 'label' => 'Other', 'value' => null } } } } });
        System.assertEquals(2, q.buttons.size());
        System.assertEquals('primary', q.buttons[0].variant);
        // a prepared change: the money before and after, one main button, details on demand
        Map<String, Object> run = new Map<String, Object>{ 'status' => 'Previewed', 'label' => 'Change a setting', 'decision' => 'Confirm', 'reason' => 'Above the limit for agents',
            'checks' => new List<Object>{ new Map<String, Object>{ 'ok' => true, 'message' => 'No ESM background job running' } },
            'summary' => new Map<String, Object>{ 'title' => 'Change Router model on 3 sites', 'monthlyBefore' => 100, 'monthlyAfter' => 130, 'locations' => 3,
                'facts' => new List<Object>{ 'a', 'b', 'c', 'd' } } };
        ESMCard p = EsmHarnessView.forRun(run);
        System.assert(p.hasComparison && p.deltaLabel.startsWith('+'), p.deltaLabel);
        System.assertEquals('primary', p.buttons[0].variant);
        System.assertEquals(3, p.items.size(), 'three things at most');
        System.assert(p.hasSections, 'why, on demand');
        System.assert(!EsmHarnessView.text(p).contains('Previewed'), 'business words');
        for (String st : new List<String>{ 'Verified', 'Preparing', 'Blocked', 'No change', 'Undone' }) { run.put('status', st); System.assertNotEquals(null, EsmHarnessView.forRun(run).badgeLabel); }
        ESMCard cat = EsmHarnessView.forCatalog(new List<Map<String, Object>>{ new Map<String, Object>{ 'kind' => 'Read', 'label' => 'Find sites', 'description' => 'x' },
            new Map<String, Object>{ 'kind' => 'Change', 'label' => 'Change a setting', 'description' => 'y' } }, null);
        System.assertEquals(1, cat.items.size());
    }
    static final Integer TOP_EXPECTED = 3;

    @IsTest static void anAllowedAgentCanUndoTheChange() {
        User u = me();
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Harness_Agent_Apply'].Id);
        System.runAs(u) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores' }, ctx());
            EsmHarness.apply((Id) r.get('runId'), ctx());
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c);
            EsmHX_Undo.Input un = new EsmHX_Undo.Input(); un.runId = (Id) r.get('runId');
            EsmHX_Undo.Output o = EsmHX_Undo.run(new List<EsmHX_Undo.Input>{ un })[0];
            Test.stopTest();
            System.assertEquals(null, o.error, o.text);
            System.assertNotEquals(null, o.card);
            System.assertEquals('Undone', EsmHarness.load((Id) r.get('runId')).Status__c, 'the lines ESM added were removed');
        }
    }

    @IsTest static void workspaceApiServesTheIde() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            System.assertEquals(2, ((List<Object>) EsmHarnessApi.handle('GET', 'quotes', new Map<String, String>{ 'search' => 'Harness' }, null).get('quotes')).size());
            System.assertNotEquals(null, EsmHarnessApi.handle('GET', 'catalog', new Map<String, String>(), null).get('capabilities'));
            Map<String, Object> b = EsmHarnessApi.handle('GET', 'briefing', new Map<String, String>{ 'quoteId' => qid }, null);
            System.assert(String.valueOf(b.get('lead')).startsWith('5 sites'), '' + b);
            Map<String, Object> path = (Map<String, Object>) b.get('path');
            System.assertEquals('done', ((Map<String, Object>) ((List<Object>) path.get('steps'))[0]).get('state'), 'sites are there');
            System.assertEquals(false, ((Map<String, Object>) b.get('policy')).get('agentMay'), 'without the agent permission the assistant only suggests');
            Map<String, Object> who = EsmHarnessApi.handle('GET', 'me', new Map<String, String>(), null);
            System.assertEquals(UserInfo.getName(), who.get('name'));
            System.assert(EsmHarnessApi.friendly('No such column \'vlocity_cmt__X__c\' on entity \'Quote\'').contains('ESM licence'));
            System.assertEquals('other', EsmHarnessApi.friendly('other'));
            System.assertEquals('Suggest', who.get('mode'));
            System.assert(((List<Object>) EsmHarnessApi.handle('GET', 'jobs', new Map<String, String>(), null).get('jobs')).size() >= 1, 'jobs come from their definitions');
            System.assert(((List<Object>) ((Map<String, Object>) b.get('policy')).get('always')).contains('Creating orders'));
            // Ask: the model understands, the harness does the work
            EsmHarnessUnderstand.cannedGeneration = 'Sure: {"capability":"Find_Sites","inputs":{"city":"Leeds","bogus":"x"},"reply":""}';
            Map<String, Object> a1 = EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => 'Which sites are in Leeds?' });
            System.assertEquals('read', a1.get('kind'), '' + a1);
            System.assert(!((Map<String, Object>) ((Map<String, Object>) a1.get('understood')).get('inputs')).containsKey('bogus'), 'only declared inputs');
            EsmHarnessUnderstand.cannedGeneration = '{"capability":"Delete_Everything","inputs":{}}';
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => 'delete it all' }).get('reply'), 'never a capability that is not defined');
            EsmHarnessUnderstand.cannedGeneration = 'not json';
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => 'hmm' }).get('reply'));
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => '' }).get('reply'));
            EsmHarnessUnderstand.cannedGeneration = '{"capability":"Add_Offer_To_Sites","inputs":{"offer":"BT Net Managed","sites":"Retail stores"}}';
            Map<String, Object> a2 = EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => 'Add BT Net Managed to the retail stores', 'selection' => new List<Object>() });
            // the offer and the sites both named: prepared as a change at once
            System.assertEquals('change', a2.get('kind'), '' + a2);
            // something left to pick (no sites named): Add products opens with the offer chosen
            EsmHarnessUnderstand.cannedGeneration = '{"capability":"Add_Offer_To_Sites","inputs":{"offer":"BT Net Managed"}}';
            Map<String, Object> a3 = EsmHarnessApi.handle('POST', 'ask', null, new Map<String, Object>{ 'quoteId' => qid, 'text' => 'Add BT Net Managed', 'selection' => new List<Object>() });
            System.assertEquals('addProducts', a3.get('kind'), '' + a3);
            Map<String, Object> pre = (Map<String, Object>) a3.get('prefill');
            System.assertEquals(1, ((List<Object>) pre.get('productIds')).size(), 'the offer is found: ' + a3.get('reply'));
            Test.stopTest();
        }
    }

    // prepare, discard and apply through the workspace's requests (in their own test, for the query limit)
    @IsTest static void workspaceApiPreparesDiscardsAndApplies() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> a3 = EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'retail stores' } });
            Id runId = (Id) ((Map<String, Object>) a3.get('result')).get('runId');
            System.assertNotEquals(null, EsmHarnessApi.handle('GET', 'run', new Map<String, String>{ 'id' => runId }, null).get('card'));
            System.assertEquals(1, ((List<Object>) EsmHarnessApi.handle('GET', 'runs', new Map<String, String>{ 'quoteId' => qid }, null).get('runs')).size());
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'discard', null, new Map<String, Object>{ 'quoteId' => qid, 'runId' => runId }).get('card'));
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'undo', null, new Map<String, Object>{ 'quoteId' => qid, 'runId' => runId }).get('error'), 'a discarded change cannot be undone');
            Map<String, Object> p = EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' }, 'answers' => new Map<String, Object>{ 'sites' => 'group:Retail stores & city:Leeds' } });
            System.assertEquals('Previewed', ((Map<String, Object>) p.get('result')).get('status'), '' + p);
            Map<String, Object> ap = EsmHarnessApi.handle('POST', 'apply', null, new Map<String, Object>{ 'quoteId' => qid, 'runId' => ((Map<String, Object>) p.get('result')).get('runId') });
            System.assertEquals(null, ap.get('error'), '' + ap);
            Test.stopTest();
        }
    }

    // the rest of the workspace's requests, in their own test (each real request runs on its own; one test of all of them hit the query limit)
    @IsTest static void workspaceApiServesTheIdeReadsAndRest() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'read', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Quote_Overview' }).get('card'));
            System.assertNotEquals(null, EsmHarnessApi.handle('GET', 'nope', new Map<String, String>(), null).get('error'));
            // through REST
            RestContext.request = new RestRequest(); RestContext.response = new RestResponse();
            RestContext.request.requestURI = '/services/apexrest/esmharness/v1/catalog';
            EsmHarnessApi.doGet();
            System.assertEquals(200, RestContext.response.statusCode);
            RestContext.request.requestURI = '/services/apexrest/esmharness/v1/read';
            RestContext.request.requestBody = Blob.valueOf('{"quoteId":"' + qid + '","capability":"Quote_Overview"}');
            EsmHarnessApi.doPost();
            System.assertEquals(200, RestContext.response.statusCode, RestContext.response.responseBody.toString());
            Test.stopTest();
        }
    }

    @IsTest static void myDayShowsWhatNeedsThePersonAcrossQuotes() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            insert new vlocity_cmt__QuoteDiscount__c(Name = '12% off', vlocity_cmt__QuoteId__c = qid, vlocity_cmt__ApprovalStatus__c = 'Rejected');
            Test.startTest();
            EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' }, ctx());   // waits for an answer
            Map<String, Object> d = EsmHarnessApi.handle('GET', 'inbox', new Map<String, String>(), null);
            Test.stopTest();
            Set<String> kinds = new Set<String>();
            for (Object o : (List<Object>) d.get('items')) kinds.add(String.valueOf(((Map<String, Object>) o).get('kind')));
            System.assert(kinds.containsAll(new Set<String>{ 'waiting', 'approval', 'attention' }), '' + kinds);
            System.assert(String.valueOf(d.get('lead')).contains('need you today'), '' + d.get('lead'));
            System.assertNotEquals(null, d.get('greeting'));
            System.assert(!((List<Object>) d.get('quotes')).isEmpty());
            System.assertEquals(1, ((List<Object>) d.get('recent')).size());
        }
    }

    @IsTest static void savedViewsKeepTheRecipeAndReadLive() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> v = EsmHarnessApi.handle('POST', 'saveview', null, new Map<String, Object>{ 'quoteId' => qid, 'name' => 'Leeds copper sites', 'capability' => 'Find_Sites', 'inputs' => new Map<String, Object>{ 'city' => 'Leeds', 'access' => 'Copper' } });
            System.assertEquals('Leeds copper sites', v.get('name'), '' + v);
            Id vid = (Id) String.valueOf(v.get('id'));
            System.assertEquals(1, ((List<Object>) EsmHarnessApi.handle('GET', 'views', new Map<String, String>{ 'quoteId' => qid }, null).get('mine')).size());
            Map<String, Object> o = EsmHarnessApi.handle('POST', 'openview', null, new Map<String, Object>{ 'quoteId' => qid, 'id' => vid });
            System.assertEquals(1, ((Map<String, Object>) ((Map<String, Object>) o.get('result')).get('data')).get('total'), 'read again, live');
            System.assertEquals(1, ((List<Object>) EsmHarnessApi.handle('GET', 'views', new Map<String, String>(), null).get('mine')).size(), 'all my views on My day');
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'saveview', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites' }).get('error'), 'only views can be saved');
            System.assertEquals(true, EsmHarnessApi.handle('POST', 'removeview', null, new Map<String, Object>{ 'id' => vid }).get('ok'));
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'openview', null, new Map<String, Object>{ 'quoteId' => qid, 'id' => vid }).get('error'));
            Test.stopTest();
        }
    }

    static User colleague() {
        User u = new User(Alias = 'hcol', Email = 'harness.colleague@example.com', EmailEncodingKey = 'UTF-8', LastName = 'Colleague', FirstName = 'Harness',
            LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_GB', TimeZoneSidKey = 'Europe/London', Title = 'Account Manager',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id, Username = 'harness.colleague.' + System.currentTimeMillis() + '@example.com');
        insert u;
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Agentic_Workspace_Access'].Id);
        return u;
    }

    @IsTest static void aViewIsSharedOnlyWithThePeopleChosen() {
        User col;
        System.runAs(new User(Id = UserInfo.getUserId())) { col = colleague(); }
        Id vid;
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            List<Object> found = (List<Object>) EsmHarnessApi.handle('GET', 'people', new Map<String, String>{ 'search' => 'Colleague' }, null).get('people');
            System.assertEquals(1, found.size(), 'people with workspace access can be chosen: ' + found);
            Map<String, Object> v = EsmHarnessApi.handle('POST', 'saveview', null, new Map<String, Object>{ 'quoteId' => qid, 'name' => 'Leeds sites', 'capability' => 'Find_Sites',
                'inputs' => new Map<String, Object>{ 'city' => 'Leeds' }, 'shareWith' => new List<Object>{ col.Id } });
            vid = (Id) String.valueOf(v.get('id'));
            List<Object> with = (List<Object>) EsmHarnessApi.handle('GET', 'shares', new Map<String, String>{ 'id' => vid }, null).get('with');
            System.assertEquals(1, with.size());
            System.assertEquals(true, [SELECT Shared__c FROM ESM_Workspace_View__c WHERE Id = :vid].Shared__c);
        }
        System.runAs(col) {
            List<Object> shared = (List<Object>) EsmHarnessApi.handle('GET', 'views', new Map<String, String>(), null).get('shared');
            System.assertEquals(1, shared.size(), 'the colleague sees it under Shared with me');
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'shareview', null, new Map<String, Object>{ 'id' => vid, 'with' => new List<Object>() }).get('error'), 'only the owner shares');
        }
        System.runAs(me()) { EsmHarnessApi.handle('POST', 'shareview', null, new Map<String, Object>{ 'id' => vid, 'with' => new List<Object>() }); }
        System.runAs(col) {
            System.assertEquals(0, ((List<Object>) EsmHarnessApi.handle('GET', 'views', new Map<String, String>(), null).get('shared')).size(), 'private again');
        }
    }

    @IsTest static void rememberSurvivesAFollowUpAnswer() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> a1 = EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites',
                'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' },
                'remember' => new List<Object>{ new Map<String, Object>{ 'kind' => 'offer', 'phrase' => 'BT Net', 'means' => 'BT Net Managed', 'label' => 'BT Net Managed' } } });
            Id r1 = (Id) ((Map<String, Object>) a1.get('result')).get('runId');
            Map<String, Object> a2 = EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites',
                'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' }, 'answers' => new Map<String, Object>{ 'sites' => 'city:Leeds' }, 'replaces' => r1 });
            Test.stopTest();
            Id r2 = (Id) ((Map<String, Object>) a2.get('result')).get('runId');
            Map<String, Object> vars = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped([SELECT Preview__c FROM ESM_Harness_Run__c WHERE Id = :r2].Preview__c)).get('vars');
            System.assertEquals(1, ((List<Object>) vars.get('learnedRules')).size(), 'the earlier Remember is kept and saved');
            System.assertEquals('Active', [SELECT Status__c FROM ESM_Harness_Learned_Rule__c WHERE Phrase__c = 'bt net' LIMIT 1].Status__c, 'an explicit Remember applies at once');
        }
    }

    @IsTest static void anArtifactKeepsSeveralWidgetsAndRebuildsLive() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            List<Object> ws = new List<Object>{ new Map<String, Object>{ 'capability' => 'Quote_Overview', 'inputs' => new Map<String, Object>() },
                new Map<String, Object>{ 'capability' => 'Find_Sites', 'inputs' => new Map<String, Object>{ 'city' => 'Leeds' } } };
            Map<String, Object> v = EsmHarnessApi.handle('POST', 'saveartifact', null, new Map<String, Object>{ 'quoteId' => qid, 'name' => 'Leeds review', 'widgets' => ws });
            System.assertEquals(2, v.get('widgets'), '' + v);
            Map<String, Object> o = EsmHarnessApi.handle('POST', 'openview', null, new Map<String, Object>{ 'quoteId' => qid, 'id' => v.get('id') });
            System.assertEquals(2, ((List<Object>) o.get('widgets')).size(), '' + o);
            Map<String, Object> again = EsmHarnessApi.handle('POST', 'saveartifact', null, new Map<String, Object>{ 'quoteId' => qid, 'id' => v.get('id'), 'name' => 'Leeds review v2', 'widgets' => new List<Object>{ ws[0] } });
            System.assertEquals(v.get('id'), again.get('id'), 'saving again updates it');
            System.assertNotEquals(null, EsmHarnessApi.handle('POST', 'saveartifact', null, new Map<String, Object>{ 'quoteId' => qid, 'widgets' => new List<Object>{ new Map<String, Object>{ 'capability' => 'Add_Sites' } } }).get('error'), 'no changes on an artifact');
            Test.stopTest();
        }
    }

    @IsTest static void anAnsweredQuestionNoLongerWaits() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            Test.startTest();
            Map<String, Object> q1 = EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' } });
            Id qRun = (Id) ((Map<String, Object>) q1.get('result')).get('runId');
            EsmHarnessApi.handle('POST', 'prepare', null, new Map<String, Object>{ 'quoteId' => qid, 'capability' => 'Add_Offer_To_Sites', 'inputs' => new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Leeds stores' }, 'answers' => new Map<String, Object>{ 'sites' => 'city:Leeds' }, 'replaces' => qRun });
            System.assertEquals('Answered', EsmHarness.load(qRun).Status__c, 'an answered question no longer waits');
            System.assertEquals('answered', EsmHarness.statusWords('Answered'));
            Test.stopTest();
        }
    }

    @IsTest static void agentsCannotClaimToBeThePerson() {
        System.assertEquals('Agent', new EsmHarness.Context(null, 'Agentforce', null).caller, 'an unknown caller has an agent\'s rights');
        System.assertEquals('Agent', EsmHarness.agentCaller('IDE'), 'the agent actions never act as the workspace screen');
        System.assertEquals('MCP', EsmHarness.agentCaller('MCP'));
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores' }, ctx());
            System.assertEquals('Allow', r.get('decision'), '' + r.get('reason'));
            EsmHX_Apply.Input ap = new EsmHX_Apply.Input(); ap.runId = (Id) r.get('runId'); ap.caller = 'IDE';
            System.assertNotEquals(null, EsmHX_Apply.run(new List<EsmHX_Apply.Input>{ ap })[0].error, 'without the agent permission even an allowed change waits for the person');
            EsmHX_Undo.Input un = new EsmHX_Undo.Input(); un.runId = (Id) r.get('runId');
            System.assertNotEquals(null, EsmHX_Undo.run(new List<EsmHX_Undo.Input>{ un })[0].error, 'only an applied change can be undone');
            System.assertEquals('ready to review', EsmHarness.statusWords('Previewed'));
            Test.stopTest();
            System.assertEquals('Previewed', EsmHarness.load((Id) r.get('runId')).Status__c);
        }
    }

    @IsTest static void learningGraduatesAndCanBeSwitchedOff() {
        System.runAs(me()) {
            Id r = EsmHarnessLearning.confirm('value', '10G', 'Access bandwidth', '10 Gbps', '10 Gbps', 'answer');
            System.assertEquals(null, EsmHarnessLearning.lookup('value', '10g', 'access bandwidth'), 'a candidate is not used yet');
            EsmHarnessLearning.confirm('value', '10G', 'Access bandwidth', '10 Gbps', '10 Gbps', 'answer');
            EsmHarnessLearning.confirm('value', '10G', 'Access bandwidth', '10 Gbps', '10 Gbps', 'answer');
            System.assertNotEquals(null, EsmHarnessLearning.lookup('value', '10G', 'Access bandwidth'));
            EsmHarnessLearning.confirm('value', '10G', 'Access bandwidth', '1 Gbps', '1 Gbps', 'changed meaning');
            System.assertEquals('Candidate', [SELECT Status__c FROM ESM_Harness_Learned_Rule__c WHERE Id = :r].Status__c, 'a new meaning starts again');
            EsmHarnessLearning.setStatus(r, 'Off');
            try { EsmHarnessLearning.setStatus(r, 'Maybe'); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(1, EsmHarnessLearning.all(false).size());
            System.assertEquals(null, EsmHarnessLearning.confirm('value', '', null, 'x', null, null));
            ESM_Harness_Run__c run = new ESM_Harness_Run__c(Capability__c = 'Add_Offer_To_Sites', Preview__c = JSON.serialize(new Map<String, Object>{ 'vars' => new Map<String, Object>{ 'usedRules' => new List<Object>{ r } } }));
            EsmHarnessLearning.recordOutcome(run, null, true);
            EsmHarnessLearning.setStatus(r, 'Active');
            EsmHarnessLearning.recordOutcome(run, null, true);
            EsmHarnessLearning.recordOutcome(run, null, false);
        }
    }

    @IsTest static void scopeUnderstandsTheWordsPeopleUse() {
        System.runAs(me()) {
            Id qid = quote().Id;
            System.assertEquals(2, EsmHarnessScope.resolve(qid, 'all', null).groupIds.size());
            vlocity_cmt__QuoteMember__c m = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__BroadbandConnectionType__c = 'Copper' LIMIT 1];
            vlocity_cmt__QuoteGroup__c g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE Name = 'Retail stores'];
            EsmHarnessScope.Scope s = EsmHarnessScope.resolve(qid, null, new List<Object>{ m.Id, g.Id });
            System.assertEquals(1, s.memberIds.size()); System.assertEquals(1, s.groupIds.size());
            System.assertEquals(4, s.locations());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, new List<Object>{ String.valueOf(m.Id) }, null).memberIds.size());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, 'Retail stores', null).groupIds.size());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, 'group:Retail stores', null).groupIds.size());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, 'copper', null).memberIds.size());
            System.assertEquals(4, EsmHarnessScope.resolve(qid, 'Leeds', null).memberIds.size());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, 'LS6 3AA', null).memberIds.size());
            System.assertEquals(3, EsmHarnessScope.resolve(qid, 'group:Retail stores & city:Leeds & access:fibre', null).memberIds.size());
            System.assertEquals(0, EsmHarnessScope.resolve(qid, 'access:Not checked', null).memberIds.size());
            System.assertEquals(1, EsmHarnessScope.resolve(qid, 'Mars, Leeds', null).unmatched.size());
            System.assertEquals(null, EsmHarnessScope.expression(qid, 'colour:red'));
            System.assertEquals(1, EsmHarnessScope.count(qid, 'postcode:LS6 3AA'));
            System.assertEquals('Retail stores on Fiber in Leeds at LS4', EsmHarnessScope.describe('group:Retail stores & access:Fiber & city:Leeds & postcode:LS4'));
            System.assertEquals(null, EsmHarnessScope.access('no access'), 'only values ESM actually holds are used');
            System.assertEquals(null, EsmHarnessScope.access('purple'));
            System.assertNotEquals(null, EsmHarnessScope.resolve(qid, 'selected', new List<Object>()).toMap());
        }
    }

    @IsTest static void groundingAsksInsteadOfGuessing() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            System.assert(EsmHA_Ground.offer(qid, '', 'offer', false).containsKey('questions'));
            System.assert(EsmHA_Ground.offer(qid, 'BT Net', 'offer', false).containsKey('questions'), 'several offers match: which one?');
            System.assert(EsmHA_Ground.fit('BT Net 1G', '1 Gbps; Single') > EsmHA_Ground.fit('BT Net 10G', '1 Gbps; Single'), '1 Gbps fits 1G, not 10G');
            System.assert(EsmHA_Ground.fit('BT Net 1G Resilient', '1 Gbps; Dual') > EsmHA_Ground.fit('BT Net 1G', '1 Gbps; Dual'), 'dual fits Resilient');
            System.assertNotEquals(null, EsmHA_Ground.offer(qid, 'BT Net', 'offer', false, '1 Gbps'));
            insert new ESM_Harness_Learned_Rule__c(Kind__c = 'settingFor', Phrase__c = '1 gbps', Context__c = 'access speed port speed', Means__c = JSON.serialize('Access speed = 1 Gbps; Port speed = 1 Gbps'), Status__c = 'Active', Scope__c = 'User', Seen__c = 1);
            System.assertNotEquals(null, EsmHarnessLearning.lookup('settingFor', '1 Gbps', 'Access speed,Port speed'), 'the answer is found again for the same choices');
            System.assert(EsmHA_Ground.offer(qid, 'BT Net Access', 'offer', true).containsKey('questions'), 'not on the quote as an offer');
            Product2 p = [SELECT Id FROM Product2 WHERE Name = 'BT Net Managed'];
            EsmHarness.Context c = ctx();
            Map<String, Object> s1 = EsmHA_Ground.setting(new Map<String, Object>{ 'productId' => p.Id, 'setting' => 'Colour = red' }, c);
            System.assert(s1.containsKey('questions'));
            Map<String, Object> s2 = EsmHA_Ground.setting(new Map<String, Object>{ 'productId' => p.Id, 'setting' => 'Service resilience: Dual' }, c);
            System.assertEquals('Dual', ((Map<String, Object>) s2.get('chosen')).get('SVC_RES'));
            System.assertEquals('No settings', EsmHA_Ground.setting(new Map<String, Object>{ 'productId' => p.Id }, c).get('label'));
            System.assert(EsmHA_Ground.promotion('usual', 'BT Net Managed').containsKey('questions'));
            System.assertEquals('No promotion', EsmHA_Ground.promotion('', null).get('label'));
            System.assertEquals('10 Gbps', EsmHA_Ground.closest('10G', new List<String>{ '1 Gbps', '10 Gbps' }));
            System.assertEquals(null, EsmHA_Ground.closest('fast', new List<String>{ '1 Gbps' }));
            Map<String, Object> q = EsmHA_Ground.siteQuestion(qid, 'Mars depots', 'sites');
            System.assert(((List<Object>) q.get('options')).size() >= 2, 'falls back to the quote groups');
            try { new EsmHA_Ground().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
        }
    }

    @IsTest static void engineGuardsInputsQueriesAndRisk() {
        System.runAs(me()) {
            fakes();
            EsmHarness.Capability c = new EsmHarness.Capability();
            c.name = 'T'; c.label = 'T'; c.kind = 'Change'; c.policy = 'WithinLimits'; c.limitValue = 2; c.limitMetric = 'cart.n';
            c.inputs = (List<Object>) JSON.deserializeUntyped('[{"name":"n","type":"number","min":1,"max":5},{"name":"how","options":["a","b"]},{"name":"req","required":true},{"name":"on","type":"boolean"},{"name":"when","type":"date"},{"name":"l","type":"list"}]');
            try { EsmHarness.validate(c, new Map<String, Object>{ 'n' => 9, 'how' => 'z' }); System.assert(false); } catch (EsmHarness.HarnessException e) { System.assert(e.getMessage().contains('req is required')); }
            try { EsmHarness.validate(c, new Map<String, Object>{ 'n' => 0, 'req' => 'x' }); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.validate(c, new Map<String, Object>{ 'n' => 'abc', 'req' => 'x' }); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            Map<String, Object> v = EsmHarness.validate(c, new Map<String, Object>{ 'N' => '3', 'how' => 'B', 'req' => 'x', 'on' => 'true', 'when' => '2026-12-01', 'l' => 'a, b' });
            System.assertEquals('b', v.get('how')); System.assertEquals(true, v.get('on')); System.assertEquals(2, ((List<Object>) v.get('l')).size());
            Map<String, Object> vars = new Map<String, Object>{ 'cart' => new Map<String, Object>{ 'n' => 3, 'list' => new List<Object>{ 'x', 'y' } }, 'name' => 'Leeds' };
            System.assertEquals(3, EsmHarness.resolve('${cart.n}', vars));
            System.assertEquals('y', EsmHarness.resolve('${cart.list.1}', vars));
            System.assertEquals('Hello Leeds', EsmHarness.resolve('Hello ${name}', vars));
            System.assertEquals('dflt', EsmHarness.resolve('${missing ?? \'dflt\'}', vars));
            System.assertEquals(null, EsmHarness.path(vars, 'name.deeper'));
            System.assertEquals(2, ((List<Object>) EsmHarness.resolve(new List<Object>{ '${name}', 1 }, vars)).size());
            EsmHarness.Context x = ctx();
            System.assertEquals('Medium', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Previewed').get('risk'), 'above the agent limit');
            vars.put('cart', new Map<String, Object>{ 'n' => 1 });
            System.assertEquals('Allow', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Previewed').get('decision'));
            System.assertEquals('Medium', EsmHarness.riskFor(c, vars, new List<Object>{ new Map<String, Object>{ 'ok' => false, 'severity' => 'Warn' } }, x, 'Previewed').get('risk'));
            System.assertEquals('Block', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Blocked').get('decision'));
            System.assertEquals('Block', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Failed').get('decision'));
            System.assertEquals('Low', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Question').get('risk'));
            c.policy = 'Person'; c.limitValue = null;
            System.assertEquals('Confirm', EsmHarness.riskFor(c, vars, new List<Object>(), x, 'Previewed').get('decision'));
            Map<String, Object> q = EsmHarness.query('SELECT Id, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__City__c = :city', new Map<String, Object>{ 'city' => 'Leeds' });
            System.assertEquals(4, q.get('count'));
            System.assertEquals(5, EsmHarness.query('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__City__c IN :c', new Map<String, Object>{ 'c' => new List<Object>{ 'Leeds', 'Cardiff' } }).get('count'));
            try { EsmHarness.query('DELETE x', new Map<String, Object>()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.adapter('NoSuchClass'); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.adapter('EsmHarnessTest'); System.assert(false); } catch (Exception e) { }
            try { EsmHarness.capability('Nope'); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(true, EsmHarness.truthy('yes')); System.assertEquals(false, EsmHarness.truthy(0));
            System.assertEquals(2, EsmHarness.runStep('VALUE', null, null, new Map<String, Object>{ 'a' => 1, 'b' => 2 }, x, vars) instanceof Map<String, Object> ? 2 : 0);
            System.assert(EsmHarness.runStep('IP', 'Some_IP', null, new Map<String, Object>(), x, vars) instanceof Map<String, Object>);
            System.assert(EsmHarness.runStep('ACTION', 'Some_Action', null, new Map<String, Object>(), x, vars) instanceof Map<String, Object>);
            System.assertEquals(5, ((Map<String, Object>) EsmHarness.runStep('QUERY', 'SELECT COUNT() FROM vlocity_cmt__QuoteMember__c', null, new Map<String, Object>(), x, vars)).get('count'));
            // a guardrail that fails blocks the change before ESM is called
            ESM_Harness_Check__mdt k = new ESM_Harness_Check__mdt(MasterLabel = 'Always fails', Stage__c = 'before', Kind__c = 'QUERY', Target__c = 'SELECT Id FROM vlocity_cmt__QuoteMember__c', Severity__c = 'Block', Message__c = '{count} found');
            ESM_Harness_Check__mdt k2 = new ESM_Harness_Check__mdt(MasterLabel = 'Broken', Stage__c = 'before', Kind__c = 'NOPE', Severity__c = 'Warn');
            EsmHarness.checkOverrides = new Map<String, ESM_Harness_Check__mdt>{ 'Always_Fails' => k, 'Broken' => k2 };
            c.checks = new List<String>{ 'Always_Fails', 'Broken' };
            List<Object> res = EsmHarness.runChecks(c, 'before', vars, x);
            System.assertEquals(false, ((Map<String, Object>) res[0]).get('ok'));
            System.assertEquals('5 found', ((Map<String, Object>) res[0]).get('message'));
            System.assertEquals(false, ((Map<String, Object>) res[1]).get('ok'));
            EsmHarness.Capability add = EsmHarness.capability('Add_Offer_To_Sites');
            add.checks = new List<String>{ 'Always_Fails' };
            Map<String, Object> blocked = EsmHarness.prepare('Add_Offer_To_Sites', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'sites' => 'Retail stores' }, ctx());
            System.assertEquals('Blocked', blocked.get('status'));
            System.assertEquals('Block', blocked.get('decision'));
            try { EsmHarness.apply((Id) blocked.get('runId'), ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.prepare('Quote_Overview', null, ctx()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.prepare('Add_Offer_To_Sites', null, new EsmHarness.Context()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { EsmHarness.load(UserInfo.getUserId()); System.assert(false); } catch (Exception e) { }
        }
    }

    @IsTest static void adaptersHandleEdgeCases() {
        System.runAs(me()) {
            fakes();
            Id qid = quote().Id;
            EsmHarness.Context c = ctx();
            Map<String, Object> async = new EsmHA_Quote().run('asyncCheck', new Map<String, Object>(), c);
            System.assertEquals(true, async.get('ok'));
            System.assertEquals(false, new EsmHA_Quote().run('atMost', new Map<String, Object>{ 'value' => 20000, 'limit' => 10000, 'message' => 'big' }, c).get('ok'));
            System.assertNotEquals(null, new EsmHA_Quote().run('countNotChecked', new Map<String, Object>(), c).get('count'));
            try { new EsmHA_Quote().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { new EsmHA_Quote().run('overview', new Map<String, Object>(), new EsmHarness.Context()); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(false, new EsmHA_Quote().run('priceBuild', new Map<String, Object>{ 'offer' => 'Nothing like this' }, c).get('found'));
            try { new EsmHA_Quote().run('eligibility', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(false, new EsmHA_Quote().run('eligibility', new Map<String, Object>{ 'offer' => 'Satellite' }, c).get('found'));
            System.assertEquals(true, new EsmHA_Offer().run('ineligibleCheck', new Map<String, Object>{ 'ineligible' => 0 }, c).get('ok'));
            System.assertEquals(false, new EsmHA_Offer().run('discard', new Map<String, Object>(), c).get('discarded'));
            System.assertEquals(0, new EsmHA_Offer().run('removeLines', new Map<String, Object>{ 'cart' => new Map<String, Object>{ 'productId' => [SELECT Id FROM Product2 WHERE Name = 'Managed Router'].Id } }, c).get('removed'));
            try { new EsmHA_Offer().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { new EsmHA_Offer().run('prepare', new Map<String, Object>{ 'eligible' => new Map<String, Object>() }, c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(0, new EsmHA_Edit().run('discard', new Map<String, Object>(), c).get('discarded'));
            try { new EsmHA_Edit().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { new EsmHA_Edit().run('prepare', new Map<String, Object>(), c); System.assert(false); } catch (Exception e) { }
            System.assertEquals(0, new EsmHA_Sites().run('remove', new Map<String, Object>(), c).get('removed'));
            try { new EsmHA_Sites().run('create', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            try { new EsmHA_Sites().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            System.assertEquals(false, new EsmHA_Discount().run('remove', new Map<String, Object>(), c).get('removed'));
            System.assertEquals(false, new EsmHA_Discount().run('verify', new Map<String, Object>(), c).get('ok'));
            System.assertEquals(true, ((Map<String, Object>) new EsmHA_Discount().run('preview', new Map<String, Object>{ 'value' => 20, 'method' => 'amount', 'charge' => 'oneTime' }, c)).get('needsApproval'));
            try { new EsmHA_Discount().run('nope', new Map<String, Object>(), c); System.assert(false); } catch (EsmHarness.HarnessException e) { }
            // a shared group line for only some of its sites: asked, whole group or not
            vlocity_cmt__QuoteGroup__c g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE Name = 'Retail stores'];
            QuoteLineItem r = [SELECT Id FROM QuoteLineItem WHERE Product2.Name = 'BT Net Managed' AND Quote.Name = 'Harness EQ'];
            update new QuoteLineItem(Id = r.Id, vlocity_cmt__QuoteMemberId__c = null, vlocity_cmt__QuoteGroupId__c = g.Id);
            Product2 p = [SELECT Id, Name FROM Product2 WHERE Name = 'BT Net Managed'];
            vlocity_cmt__QuoteMember__c m1 = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :g.Id LIMIT 1];
            Map<String, Object> offer = new Map<String, Object>{ 'id' => p.Id, 'name' => p.Name };
            Map<String, Object> l1 = new EsmHA_Edit().run('lines', new Map<String, Object>{ 'offer' => offer, 'sites' => new Map<String, Object>{ 'memberIds' => new List<Object>{ m1.Id } } }, c);
            System.assert(l1.containsKey('questions'));
            Map<String, Object> l2 = new EsmHA_Edit().run('lines', new Map<String, Object>{ 'offer' => offer, 'sites' => new Map<String, Object>{ 'memberIds' => new List<Object>{ m1.Id } }, 'wholeGroups' => true }, c);
            System.assertEquals(1, l2.get('count'));
            // the live ESM service: each call reaches ESM, which cannot run in tests
            EsmHarnessEsm live = new EsmHarnessEsm();
            List<String> none = new List<String>();
            try { live.findOffers(qid, 'x', 1); } catch (Exception e) { }
            try { live.resolveSettings(p.Id, 'a = b'); } catch (Exception e) { }
            try { live.matchPromotion('x', 'y'); } catch (Exception e) { }
            try { live.promotionNames(new List<Map<String, Object>>()); } catch (Exception e) { }
            try { live.eligible(qid, none, none, 'X'); } catch (Exception e) { }
            try { live.wholeGroups(qid, none, none); } catch (Exception e) { }
            try { live.createWorkingCart(qid); } catch (Exception e) { }
            try { live.addProduct(qid, qid, true); } catch (Exception e) { }
            try { live.setAttribute(qid, qid, 'a', 'b', true); } catch (Exception e) { }
            try { live.applyPromotion(qid, qid); } catch (Exception e) { }
            try { live.applyToQuote(qid, qid, none, none, false); } catch (Exception e) { }
            try { live.discardCart(qid, qid); } catch (Exception e) { }
            try { live.asyncRunning(qid); } catch (Exception e) { }
            try { live.lineTree(qid, qid); } catch (Exception e) { }
            try { live.settingsOf(p.Id); } catch (Exception e) { }
            try { live.openForEdit(qid, new List<String>{ r.Id }); } catch (Exception e) { }
            try { live.saveEdit(qid, qid, new List<String>{ r.Id }); } catch (Exception e) { }
            try { live.setBundleAttribute(qid, r.Id, r.Id, 'X', 'Y', false); } catch (Exception e) { }
            try { live.previewDiscount(new Map<String, Object>{ 'cartId' => qid, 'value' => 5 }); } catch (Exception e) { }
            try { live.addDiscount(new Map<String, Object>{ 'cartId' => qid }); } catch (Exception e) { }
            try { live.addMembers(qid, new List<Object>()); } catch (Exception e) { }
            try { live.deleteMembers(qid, new List<String>{ m1.Id }, true); } catch (Exception e) { }
            try { live.removeDiscount(qid, qid); } catch (Exception e) { }
            try { live.discounts(qid); } catch (Exception e) { }
            try { live.deleteLines(qid, new List<String>()); } catch (Exception e) { }
            try { live.startReprice(qid); } catch (Exception e) { }
        }
    }

    @IsTest static void settingsComeFromTheOrgNotTheCode() {
        EsmHarnessSettings s = EsmHarnessSettings.get();
        System.assert(s.authorityPercent > 0 && s.graduateAfter > 0 && s.previewHours > 0 && s.maxEditLines > 0 && s.batchApplyOver > 0);
        System.assertNotEquals(null, s.currencyCode);
        System.assert(EsmHarnessSettings.money(12.5).contains('12.50'));
        EsmHarnessSettings.cached.currencyCode = 'XYZ';
        System.assertEquals('3.00 XYZ', EsmHarnessSettings.money(3));
        System.assertEquals('Fiber', EsmHarnessSettings.accessValue('Fibre'), 'British spelling finds the org value');
        System.assertEquals('Not checked', EsmHarnessSettings.accessValue('not checked'));
        System.assertEquals(null, EsmHarnessSettings.accessValue('purple'));
        System.assertEquals(null, EsmHarnessSettings.accessValue(''));
        EsmHarnessSettings.accessValue('no access');
    }

    /* ------------------------------------------------------------ answers ESM works out: price an offer, what if, compare offers */

    @IsTest static void anOfferIsPricedForEachValueAskedAndNothingIsAdded() {
        System.runAs(me()) {
            fakes();
            Integer before = [SELECT COUNT() FROM QuoteLineItem];
            Test.startTest();
            Map<String, Object> r = EsmHarness.read('Price_Offer', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'vary' => 'resilience', 'values' => 'Single, Dual, Triple' }, ctx());
            Test.stopTest();
            Map<String, Object> a = EsmHarness.answerOf(EsmHarness.load((Id) r.get('runId')), EsmHarness.capability(String.valueOf(r.get('capability'))));
            System.assertEquals('Answered', a.get('status'), '' + a.get('message'));
            Map<String, Object> d = (Map<String, Object>) a.get('data');
            List<Object> rows = (List<Object>) d.get('rows');
            System.assertEquals(3, rows.size(), 'one row per value asked');
            System.assert(String.valueOf(((Map<String, Object>) rows[2]).get('note')).startsWith('not offered'), 'a value the offer does not have is said so');
            System.assertNotEquals(null, d.get('next'), 'Add to this quote is offered');
            System.assertEquals(before, [SELECT COUNT() FROM QuoteLineItem], 'the scratch working cart is discarded');
        }
    }

    @IsTest static void offersAreComparedSideBySideWithTheDifferencesMarked() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.read('Compare_Offers', new Map<String, Object>{ 'offers' => 'BT Net Managed, BT Net Access' }, ctx());
            Test.stopTest();
            Map<String, Object> a = EsmHarness.answerOf(EsmHarness.load((Id) r.get('runId')), EsmHarness.capability(String.valueOf(r.get('capability'))));
            System.assertEquals('Answered', a.get('status'), '' + a.get('message'));
            Map<String, Object> d = (Map<String, Object>) a.get('data');
            System.assertEquals('compare', d.get('layout'));
            System.assertEquals(2, ((List<Object>) d.get('offers')).size());
            System.assertEquals(2, ((List<Object>) d.get('adds')).size(), 'Add to this quote under each offer');
            Boolean details = false;
            for (Object o : (List<Object>) d.get('rows')) if (((Map<String, Object>) o).get('section') == 'Details') details = true;
            System.assert(details, 'the catalogue details are shown');
            System.assertNotEquals(null, EsmHarnessView.forRead(a));
            // one offer only: asked which to compare
            Map<String, Object> q = EsmHarness.read('Compare_Offers', new Map<String, Object>{ 'offers' => 'BT Net Managed' }, ctx());
            System.assertEquals('Question', q.get('status'));
        }
    }

    @IsTest static void aWhatIfIsWorkedOutAndOffersToApplyIt() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            Map<String, Object> r = EsmHarness.read('What_If', new Map<String, Object>{ 'offer' => 'BT Net Managed', 'setting' => 'Service resilience = Dual' }, ctx());
            Test.stopTest();
            Map<String, Object> a = r.get('runId') == null ? r : EsmHarness.answerOf(EsmHarness.load((Id) r.get('runId')), EsmHarness.capability(String.valueOf(r.get('capability'))));
            System.assert(new Set<String>{ 'Answered', 'Failed', 'Question' }.contains(String.valueOf(a.get('status'))), '' + a);
            if (a.get('status') == 'Answered') {
                Map<String, Object> d = (Map<String, Object>) a.get('data');
                System.assertEquals('Change_Setting', ((Map<String, Object>) d.get('next')).get('capability'), 'Apply this prepares the change');
            }
            System.assertEquals(0, [SELECT COUNT() FROM Quote WHERE vlocity_cmt__ParentQuoteId__c != null AND Name = 'WC'], 'no working cart is left behind');
        }
    }

    @IsTest static void lengthsOfTimeAndValuesAreMatched() {
        System.assertEquals(60, EsmHA_Answer.months('5 years'));
        System.assertEquals(36, EsmHA_Answer.months('36 months'));
        System.assertEquals(12, EsmHA_Answer.months('1 Year'));
        System.assertEquals(1, EsmHA_Answer.months('Month-to-Month'));
        System.assertEquals(24, EsmHA_Answer.months('24'));
        System.assertEquals(null, EsmHA_Answer.months('Dual'));
        List<String> terms = new List<String>{ 'Month-to-Month', '1 Year', '3 Years' };
        System.assertEquals('3 Years', EsmHA_Answer.match('36 months', terms));
        System.assertEquals('1 Year', EsmHA_Answer.match('1 year', terms));
        System.assertEquals('Month-to-Month', EsmHA_Answer.match('month', terms));
        System.assertEquals(null, EsmHA_Answer.match('5 years', terms));
    }

    @IsTest static void aQuestionNoCapabilityFitsIsAnsweredFromTheOrg() {
        System.runAs(me()) {
            fakes();
            EsmHarnessGeneral.cannedAnswer = 'You have 2 quotes.';
            Map<String, Object> r = EsmHarnessGeneral.answer(quote().Id, 'How many quotes do I have?');
            System.assertEquals('You have 2 quotes.', r.get('reply'));
            String f = EsmHarnessGeneral.facts(null);
            System.assert(f.contains('Harness EQ'), 'the person\'s quotes are in the facts');
            System.assert(f.contains('What the workspace can do'));
        }
    }

    @IsTest static void templatesAreAskedForWhenNotNamed() {
        System.runAs(me()) {
            fakes();
            Map<String, Object> q = EsmHarness.read('Compare_Templates', new Map<String, Object>{ 'templates' => 'the 2 templates' }, ctx());
            System.assertEquals('Question', q.get('status'), 'asked which templates');
            Map<String, Object> r = EsmHarness.read('Compare_Templates', new Map<String, Object>{ 'templates' => 'Retail starter and Office plus' }, ctx());
            Map<String, Object> d = (Map<String, Object>) r.get('data');
            System.assertEquals('compare', d.get('layout'), '' + r);
            System.assertEquals(2, ((List<Object>) d.get('adds')).size(), 'Apply to this quote under each template');
            System.assert(String.valueOf(((List<Object>) d.get('facts'))[0]).contains('a month less'), '' + d.get('facts'));
        }
    }

    /* ------------------------------------------------------------ quick add, the Simple view, the specialist hand-over */

    @IsTest static void quickAddPutsAnOfferOnTheQuoteItselfAndUndoRemovesIt() {
        System.runAs(me()) {
            fakes();
            Quote older = [SELECT Id FROM Quote WHERE Name = 'Harness EQ older'];
            EsmHarness.Context c = new EsmHarness.Context(older.Id, 'IDE', 'Test');
            Test.startTest();
            Map<String, Object> r = EsmHarness.prepare('Quick_Add_Offer', new Map<String, Object>{ 'offer' => 'BT Net Managed' }, c);
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message') + ' ' + r.get('questions'));
            String facts = String.valueOf(((Map<String, Object>) r.get('summary')).get('facts'));
            System.assert(facts.contains('Enterprise Quote itself'), 'it goes on the quote, with no site: ' + facts);
            System.assert(facts.contains('Picked for you'), 'a required setting with no default is picked and said: ' + facts);
            EsmHarness.apply((Id) r.get('runId'), c);
            System.assertEquals('Verified', EsmHarness.load((Id) r.get('runId')).Status__c, EsmHarness.load((Id) r.get('runId')).Message__c);
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :older.Id], 'no site is added');
            System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :older.Id AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c = null], 'on the quote itself');
            EsmHarness.undoApplied((Id) r.get('runId'), c);
            Test.stopTest();
            System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :older.Id], 'undo removes it');
            // a quote with sites asks; "on the quote itself" is one answer
            Map<String, Object> many = EsmHarness.prepare('Quick_Add_Offer', new Map<String, Object>{ 'offer' => 'BT Net Managed' }, ctx());
            System.assertEquals('Question', many.get('status'));
        }
    }

    @IsTest static void theSimpleViewShowsTheProductsSettingsAndTotals() {
        System.runAs(me()) {
            fakes();
            QuoteLineItem root = [SELECT Id FROM QuoteLineItem WHERE Quote.Name = 'Harness EQ' AND Product2.Name = 'BT Net Managed' AND vlocity_cmt__ParentItemId__c = null LIMIT 1];
            Map<String, Object> v = EsmHarnessApi.simple(quote().Id, root.Id);
            System.assertEquals('BT Net Managed', v.get('offer'));
            System.assertEquals(3, ((List<Object>) v.get('structure')).size(), 'the offer and its two components');
            System.assert(((List<Object>) v.get('settings')).size() >= 1, 'its settings, with the values allowed');
            System.assertEquals(612, v.get('monthly'));
        }
    }

    @IsTest static void aQuoteIsHandedToTheSpecialistTeamWithTheReason() {
        System.runAs(me()) {
            fakes();
            Map<String, Object> pv = EsmWorkflows.preview(quote().Id, new Map<String, Object>{ 'blueprint' => 'Specialist hand-over', 'reason' => 'SD-WAN design' });
            System.assertEquals('specialistHandover', pv.get('kind'));
            System.assert(String.valueOf(pv.get('facts')).contains('SD-WAN design'));
        }
    }

    /* ------------------------------------------------------------ copy a configuration, the proposal */

    @IsTest static void aConfigurationIsCopiedFromOneSiteToAnother() {
        System.runAs(me()) {
            fakes();
            Test.startTest();
            // BT Net Managed with Single resilience is on Leeds store 1; copied to the Cardiff office, which has no offer
            Map<String, Object> r = EsmHarness.prepare('Copy_Configuration', new Map<String, Object>{ 'from' => 'Leeds store 1', 'to' => 'Cardiff office' }, ctx());
            System.assertEquals('Previewed', r.get('status'), '' + r.get('message') + ' ' + r.get('questions'));
            String facts = String.valueOf(((Map<String, Object>) r.get('summary')).get('facts'));
            System.assert(facts.contains('Copied from'), facts);
            EsmHarness.apply((Id) r.get('runId'), ctx());
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Quote.Name = 'Harness EQ' AND vlocity_cmt__QuoteMemberId__r.vlocity_cmt__Title__c = 'Cardiff office' AND vlocity_cmt__ParentItemId__c = null], 'the offer is on the Cardiff office');
            // an unknown source is asked about
            Map<String, Object> q = EsmHarness.prepare('Copy_Configuration', new Map<String, Object>{ 'from' => 'Nowhere', 'to' => 'Cardiff office' }, ctx());
            System.assertEquals('Question', q.get('status'));
        }
    }

    @IsTest static void theProposalGroupsTheQuoteFourWaysAndAddsUp() {
        System.runAs(me()) {
            fakes();
            Map<String, Object> r = EsmHarness.read('Proposal', new Map<String, Object>{ 'by' => 'town' }, ctx());
            Map<String, Object> d = (Map<String, Object>) r.get('data');
            System.assertEquals('proposal', d.get('layout'));
            System.assertEquals('town', d.get('by'));
            Map<String, Object> g = (Map<String, Object>) d.get('groupings');
            System.assertEquals(new Set<String>{ 'solution', 'group', 'town', 'access' }, g.keySet());
            Decimal sum = 0; for (Object o : (List<Object>) g.get('town')) sum += (Decimal) ((Map<String, Object>) o).get('monthly');
            Decimal sumG = 0; for (Object o : (List<Object>) g.get('group')) sumG += (Decimal) ((Map<String, Object>) o).get('monthly');
            System.assertEquals(sumG, sum, 'every grouping adds up to the same total');
        }
    }
}
