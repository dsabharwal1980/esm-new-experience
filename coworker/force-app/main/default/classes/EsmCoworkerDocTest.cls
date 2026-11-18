@IsTest
private class EsmCoworkerDocTest {
    /** Record types as in the org: customer accounts are Billing, site accounts Service; Enterprise Quote, Working Cart, Template Quote. */
    static Id rtId(String obj, String dev) {
        Schema.RecordTypeInfo i = Schema.getGlobalDescribe().get(obj).getDescribe().getRecordTypeInfosByDeveloperName().get(dev);
        return i != null && i.isAvailable() ? i.getRecordTypeId() : null;   // a record type the running profile does not have is left to the default
    }
    @IsTest
    static void narrowedFromTheDocumentLine() {
        String text = '--- page 1 ---\n2. Requirements\nAll sites\nDigital voice for 2 lines at each regional office\n36 months';
        List<Map<String, Object>> sites = new List<Map<String, Object>>{ new Map<String, Object>{ 'name' => 'Office 1', 'type' => 'Regional office', 'source' => 'page 1' },
            new Map<String, Object>{ 'name' => 'Store 1', 'type' => 'Retail store', 'source' => 'page 1' } };
        List<Object> reqs = new List<Object>{ new Map<String, Object>{ 'site_type' => 'All sites', 'service' => 'Digital voice for 2 lines', 'source' => 'section 2' } };
        EsmCwDocument.placeFromText(text, sites, reqs);
        System.assertEquals('Regional office', ((Map<String, Object>) reqs[0]).get('site_type'));
    }

    /** wording configuration used by these tests (the org's own records are not relied on) */
    static void wording() {
        EsmCwMatch.wordingOverride = new List<ESM_Coworker_Wording__mdt>{
            new ESM_Coworker_Wording__mdt(Phrase__c = 'leased line', Means__c = 'BT Net', Kind__c = 'Catalog'),
            new ESM_Coworker_Wording__mdt(Phrase__c = 'full fibre', Means__c = 'Broadband', Kind__c = 'Catalog'),
            new ESM_Coworker_Wording__mdt(Phrase__c = 'diverse', Means__c = 'Dual', Kind__c = 'Setting') };
        EsmCwDocument.defaultCountry = 'United Kingdom';
    }

    @TestSetup
    static void setup() {
        Account a = new Account(RecordTypeId = rtId('Account', 'Billing'), Name = 'Test Retail');
        insert a;
        Opportunity o = new Opportunity(Name = 'Test Opp', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Pricebook2Id = Test.getStandardPricebookId());
        insert o;
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName();
        Quote q = new Quote(RecordTypeId = rtId('Quote', 'EnterpriseQuote'), Name = 'Doc EQ', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        if (rts.containsKey('EnterpriseQuote')) q.RecordTypeId = rts.get('EnterpriseQuote').getRecordTypeId();
        insert q;
        String ff = '{"CAT":[{"attributeuniquecode__c":"TERM","attributedisplayname__c":"Contract term","attributeRunTimeInfo":{"values":[{"value":"12 months"},{"value":"24 months"},{"value":"36 months"}],"default":[{"value":"24 months"}]}}]}';
        String bn = '{"CAT":[{"attributeuniquecode__c":"RES","attributedisplayname__c":"Resilience","attributeRunTimeInfo":{"values":[{"value":"Single"},{"value":"Dual"}],"default":[{"value":"Single"}]}}]}';
        List<Product2> ps = new List<Product2>{
            new Product2(Name = 'Full Fibre 500 Pro', ProductCode = 'T_FF500P', IsActive = true, Family = 'Broadband', vlocity_cmt__JSONAttribute__c = ff),
            new Product2(Name = 'Full Fibre 500 Enhanced', ProductCode = 'T_FF500E', IsActive = true, Family = 'Broadband', vlocity_cmt__JSONAttribute__c = ff),
            new Product2(Name = 'BT Net 1G', ProductCode = 'T_BTNET1G', IsActive = true, Family = 'BT Net', vlocity_cmt__JSONAttribute__c = bn) };
        insert ps;
        List<PricebookEntry> pbes = new List<PricebookEntry>();
        for (Product2 p : ps) pbes.add(new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), Product2Id = p.Id, UnitPrice = 0, IsActive = true));
        insert pbes;
        vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = 'Retail stores', vlocity_cmt__QuoteId__c = q.Id);
        insert g;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0001 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__PostalCode__c = 'LS1 1AA'),
            new vlocity_cmt__QuoteMember__c(Name = 'Store 0002 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__QuoteGroupId__c = g.Id, vlocity_cmt__PostalCode__c = 'LS1 2AA'),
            new vlocity_cmt__QuoteMember__c(Name = 'DC 0004 Leeds', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__PostalCode__c = 'LS1 5EB') };
    }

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
            if (key.startsWith('AddQMQGToWC_CopyToEQ')) {
                Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'T_FF500P'];
                PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p.Id LIMIT 1];
                insert new QuoteLineItem(QuoteId = String.valueOf(input.get('SalesQuoteId')), Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0);
            }
            if (key == 'b2bExpress_DeleteMembers') {
                List<Id> ids = new List<Id>();
                for (Object o : (List<Object>) input.get('MemberIds')) ids.add((Id) String.valueOf(((Map<String, Object>) o).get('Id')));
                // as ESM: its delete step takes only the first member (MemberIds|1)
                if (!ids.isEmpty()) delete [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id = :ids[0]];
            }
            if (key == 'AddMem_ToQG') {
                List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
                for (Object o : (List<Object>) input.get('Members')) ms.add(new vlocity_cmt__QuoteMember__c(Id = (Id) String.valueOf(((Map<String, Object>) o).get('Id')), vlocity_cmt__QuoteGroupId__c = (Id) String.valueOf(input.get('QuoteGroupId'))));
                update ms;
            }
            return new Map<String, Object>{ 'code' => 202 };
        }
        public Map<String, Object> action(String name, Map<String, Object> params) {
            calls.add(name);
            if (name == 'vlocity_cmt__B2BCmexCreateQuoteMembersInvocable') {
                List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
                for (Object o : (List<Object>) JSON.deserializeUntyped(String.valueOf(params.get('members')))) {
                    Map<String, Object> m = (Map<String, Object>) o;
                    ms.add(new vlocity_cmt__QuoteMember__c(Name = String.valueOf(m.get('vlocity_cmt__StreetAddress__c')), vlocity_cmt__Title__c = (String) m.get('vlocity_cmt__Title__c'), vlocity_cmt__QuoteId__c = String.valueOf(params.get('quoteId')),
                        vlocity_cmt__Address1__c = (String) m.get('vlocity_cmt__Address1__c'), vlocity_cmt__StreetAddress__c = String.valueOf(m.get('vlocity_cmt__StreetAddress__c')), vlocity_cmt__PostalCode__c = String.valueOf(m.get('vlocity_cmt__PostalCode__c'))));
                }
                insert ms;
            }
            if (name == 'vlocity_cmt__CpqCartAddProductInvocable') {
                Product2 p = [SELECT Id FROM Product2 WHERE ProductCode = 'T_FF500P'];
                PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :p.Id LIMIT 1];
                insert new QuoteLineItem(QuoteId = String.valueOf(params.get('cartId')), Product2Id = p.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 0);
            }
            if (name == 'vlocity_cmt__B2BCmexAsyncJobStatusInvocable') return new Map<String, Object>{ 'asyncJobFound' => false };
            return new Map<String, Object>();
        }
    }

    static User me() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Coworker_Access'];
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetId = :ps.Id] == 0)
            System.runAs(u) { insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id); }
        return u;
    }

    static void catalog() {
        wording();
        List<Object> cat = new List<Object>();
        for (PricebookEntry e : [SELECT Id, Product2Id, Product2.Name, Product2.Family, Product2.ProductCode FROM PricebookEntry WHERE Product2.ProductCode LIKE 'T_%'])
            cat.add(new Map<String, Object>{ 'id' => e.Product2Id, 'name' => e.Product2.Name, 'family' => e.Product2.Family, 'code' => e.Product2.ProductCode, 'pricebookEntryId' => e.Id });
        EsmCwDocument.catalogOverride = cat;
    }

    static List<Object> rows() {
        return new List<Object>{
            new Map<String, Object>{ 'name' => 'Store 0001 Leeds', 'service' => 'Full Fibre 500', 'term' => '48 months' },
            new Map<String, Object>{ 'name' => 'Store 0002', 'service' => 'Full Fibre 500', 'term' => '48 months' },
            new Map<String, Object>{ 'name' => 'DC 0004 Leeds', 'service' => 'BT Net 1G', 'resilience' => 'Dual' },
            new Map<String, Object>{ 'name' => 'Store 1301 York', 'street' => '14 Coney Street', 'town' => 'York', 'postcode' => 'YO1 9QL', 'type' => 'Retail store', 'service' => 'Full Fibre 500', 'term' => '48 months' },
            new Map<String, Object>{ 'name' => 'Store 1311 Coventry', 'street' => '7 Hertford Street', 'town' => 'Coventry', 'postcode' => '', 'service' => 'Full Fibre 500' },
            new Map<String, Object>{ 'name' => 'Store 1312 Hull', 'street' => '9 Whitefriargate', 'town' => 'Hull', 'postcode' => 'HU1 XYZ', 'service' => 'Full Fibre 500' },
            new Map<String, Object>{ 'name' => 'Store 0001 Leeds', 'service' => 'Full Fibre 500' },
            new Map<String, Object>{ 'name' => 'Store', 'service' => 'Full Fibre 500' } };
    }

    @IsTest
    static void sitesThatAlreadyHaveAProduct() {
        Quote q = [SELECT Id FROM Quote WHERE Name = 'Doc EQ'];
        vlocity_cmt__QuoteMember__c s1 = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'Store 0001 Leeds'];
        vlocity_cmt__QuoteMember__c s2 = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Name = 'Store 0002 Leeds'];
        PricebookEntry enh = [SELECT Id, Product2Id FROM PricebookEntry WHERE Product2.ProductCode = 'T_FF500E'];
        PricebookEntry pro = [SELECT Id, Product2Id FROM PricebookEntry WHERE Product2.ProductCode = 'T_FF500P'];
        QuoteLineItem had = new QuoteLineItem(QuoteId = q.Id, Product2Id = enh.Product2Id, PricebookEntryId = enh.Id, Quantity = 1, UnitPrice = 0, vlocity_cmt__QuoteMemberId__c = s1.Id);
        insert had;
        Map<String, Object> line = new Map<String, Object>{ 'key' => 'l1', 'source' => 'row 5', 'productId' => pro.Product2Id, 'productName' => 'Full Fibre 500 Pro',
            'memberIds' => new List<Object>{ s1.Id, s2.Id }, 'newRows' => new List<Object>() };
        Map<String, Object> payload = new Map<String, Object>{ 'quoteId' => q.Id, 'lines' => new List<Object>{ line }, 'questions' => new List<Object>() };
        Test.startTest();
        EsmCwDocument.checkExisting(q.Id, payload);
        List<Object> qs = (List<Object>) payload.get('questions');
        System.assertEquals(1, qs.size(), qs);
        Map<String, Object> x = (Map<String, Object>) qs[0];
        System.assert(String.valueOf(x.get('label')).startsWith('1 of the 2 sites for Full Fibre 500 Pro already has Full Fibre 500 Enhanced'), x);
        System.assertEquals(3, ((List<Object>) x.get('choices')).size());
        EsmCwDocument.answer(payload, new Map<String, Object>{ (String) x.get('id') => 'skip' });
        System.assertEquals(new List<Object>{ s2.Id }, line.get('memberIds'));
        EsmCwDocument.answer(payload, new Map<String, Object>{ (String) x.get('id') => 'replace' });
        System.assertEquals(2, ((List<Object>) line.get('memberIds')).size());
        System.assertEquals(new List<Object>{ had.Id }, line.get('replaceRootIds'));
        EsmCwDocument.answer(payload, new Map<String, Object>{ (String) x.get('id') => 'add' });
        System.assertEquals(null, line.get('replaceRootIds'));
        Test.stopTest();
        System.assertEquals(0, EsmCwDocument.openQuestions(payload));
    }

    @IsTest
    static void planAnswersApplyUndo() {
        System.runAs(me()) {
            FakeEsm fake = new FakeEsm();
            EsmCwEsm.caller = fake;
            EsmCoworkerApi.runInBackground = false;
            EsmCoworkerPlanJob.chain = false;
            EsmCoworkerApplyJob.chain = false;
            EsmCoworkerPlanBatch.chain = false;
            catalog();
            Quote q = [SELECT Id FROM Quote WHERE Name = 'Doc EQ'];
            Map<String, Object> created = EsmCoworkerApi.createDocument(new Map<String, Object>{ 'quoteId' => q.Id, 'fileName' => 'sites.xlsx', 'rows' => rows() });
            Id rid = (Id) String.valueOf(created.get('requestId'));
            new EsmCoworkerDocJob(rid, 'sites.xlsx', rows(), null).execute(null);
            ESM_Coworker_Request__c r = EsmCoworkerStore.load(rid);
            System.assertEquals('Done', r.Status__c, r.Reply__c + ' :: ' + r.Result__c);
            Map<String, Object> p = EsmCoworkerStore.proposal(r, 'p1');
            Map<String, Object> pl = (Map<String, Object>) p.get('payload');
            System.assertEquals(3, pl.get('onQuote'), JSON.serialize(pl.get('needInput')));
            System.assertEquals(1, ((List<Object>) pl.get('newSites')).size());
            System.assertEquals(4, ((List<Object>) pl.get('needInput')).size(), JSON.serialize(pl.get('needInput')));
            List<Object> qs = (List<Object>) pl.get('questions');
            System.assert(qs.size() >= 2, JSON.serialize(qs));   // which Full Fibre 500; 48 months not offered
            // apply is blocked until every choice is made
            Boolean blocked = false;
            try { EsmCoworkerApi.runOp(rid, 'p1', 'apply', new Map<String, Object>()); } catch (Exception e) { blocked = e.getMessage().contains('choices'); }
            System.assert(blocked);
            Map<String, Object> answers = new Map<String, Object>();
            Product2 pro = [SELECT Id FROM Product2 WHERE ProductCode = 'T_FF500P'];
            for (Object o : qs) {
                Map<String, Object> qq = (Map<String, Object>) o;
                answers.put(String.valueOf(qq.get('id')), qq.get('kind') == 'offer' ? String.valueOf(pro.Id) : '36 months');
            }
            Boolean bad = false;
            try { EsmCoworkerApi.saveAnswers(rid, 'p1', new Map<String, Object>{ 'answers' => new Map<String, Object>{ 'q1' => 'nonsense' } }); } catch (Exception e) { bad = true; }
            System.assert(bad);
            Map<String, Object> v = EsmCoworkerApi.saveAnswers(rid, 'p1', new Map<String, Object>{ 'answers' => answers });
            pl = (Map<String, Object>) ((Map<String, Object>) ((List<Object>) v.get('proposals'))[0]).get('payload');
            System.assertEquals(0, EsmCwDocument.openQuestions(pl));
            // apply: new locations, then a working cart per offer line, then finish
            EsmCoworkerApi.runOp(rid, 'p1', 'apply', new Map<String, Object>());
            new EsmCoworkerApplyJob(rid, 'p1', 'apply').execute(null);
            EsmCoworkerPlanBatch b = new EsmCoworkerPlanBatch(rid, 'p1', 'apply', 0);
            List<String> steps = new List<String>();
            for (String st : b.start(null)) steps.add(st);
            System.assertEquals('members', steps[0]);
            for (String st : steps) b.execute(null, new List<String>{ st });
            b.finish(null);
            EsmCoworkerPlanBatch f = new EsmCoworkerPlanBatch(rid, 'p1', 'finish', 0);
            for (String st : f.start(null)) f.execute(null, new List<String>{ st });
            f.finish(null);
            p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(rid), 'p1');
            System.assertEquals('Applied', p.get('state'), JSON.serialize(p.get('result')));
            System.assertEquals(1, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__Title__c = 'Store 1301 York'], 'the customer site name is kept by ESM in Title');
            System.assert(fake.calls.contains('vlocity_cmt__B2BCmexCreateQuoteMembersInvocable'));
            System.assert(fake.calls.contains('AddMem_ToQG'), 'the retail store goes into the Retail stores group through ESM');
            // undo: lines first, then the locations it created (its own limits, as each step runs as its own job in the org)
            Test.startTest();
            EsmCoworkerApi.runOp(rid, 'p1', 'undo', new Map<String, Object>());
            new EsmCoworkerApplyJob(rid, 'p1', 'undo').execute(null);
            EsmCoworkerPlanBatch u = new EsmCoworkerPlanBatch(rid, 'p1', 'undo', 0);
            for (String st : u.start(null)) u.execute(null, new List<String>{ st });
            u.finish(null);
            delete [SELECT Id FROM QuoteLineItem WHERE QuoteId = :q.Id];
            EsmCoworkerPlanBatch w = new EsmCoworkerPlanBatch(rid, 'p1', 'undowait', 0);
            for (String st : w.start(null)) w.execute(null, new List<String>{ st });
            w.finish(null);
            Test.stopTest();
            System.assertEquals('Undone', EsmCoworkerStore.proposal(EsmCoworkerStore.load(rid), 'p1').get('state'));
            System.assertEquals(0, [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__Title__c = 'Store 1301 York']);
            System.assert(fake.calls.contains('b2bExpress_DeleteMembers'), 'undo removes the locations through ESM');
        }
    }

    @IsTest
    static void pdfTextAndProblems() {
        System.runAs(me()) {
            EsmCoworkerApi.runInBackground = false;
            catalog();
            Quote q = [SELECT Id FROM Quote WHERE Name = 'Doc EQ'];
            EsmCwDocument.cannedGeneration = 'Here: {"sites":[{"name":"DC 0004 Leeds","type":"Distribution centre"},{"name":"Unit 7, Thorpe Park","street":"Thorpe Park","type":"Distribution centre"}],'
                + '"requirements":[{"site_type":"Distribution centres","service":"1 Gbps leased line","resilience":"two diverse paths","term":"36 months","source":"section 2"}]}';
            Map<String, Object> c = EsmCoworkerApi.createDocument(new Map<String, Object>{ 'quoteId' => q.Id, 'fileName' => 'rfp.pdf', 'text' => 'Request for proposal text that is long enough to read for the coworker.' });
            Id rid = (Id) String.valueOf(c.get('requestId'));
            Test.startTest();
            new EsmCoworkerDocJob(rid, 'rfp.pdf', new List<Object>(), 'Request for proposal text that is long enough to read for the coworker.').execute(null);
            Test.stopTest();
            ESM_Coworker_Request__c r = EsmCoworkerStore.load(rid);
            System.assertEquals('Done', r.Status__c, r.Reply__c + ' :: ' + r.Result__c);
            Map<String, Object> pl = (Map<String, Object>) EsmCoworkerStore.proposal(r, 'p1').get('payload');
            System.assertEquals(1, pl.get('onQuote'));
            Map<String, Object> line = (Map<String, Object>) ((List<Object>) pl.get('lines'))[0];
            System.assertEquals('BT Net 1G', line.get('productName'), JSON.serialize(line));
            System.assertEquals('Dual', ((Map<String, Object>) line.get('settings')).get('RES'));
            // scanned / empty text
            Boolean thrown = false;
            try { EsmCwDocument.parseText('  '); } catch (EsmCwDocument.DocException e) { thrown = true; }
            System.assert(thrown);
            ESM_Coworker_Request__c r2 = new ESM_Coworker_Request__c(Quote__c = q.Id, Request_Text__c = 'x', Status__c = 'Working');
            insert r2;
            new EsmCoworkerDocJob(r2.Id, 'scan.pdf', new List<Object>(), 'tiny').execute(null);
            System.assertEquals('Failed', [SELECT Status__c FROM ESM_Coworker_Request__c WHERE Id = :r2.Id].Status__c);
            Boolean noInput = false;
            try { EsmCoworkerApi.createDocument(new Map<String, Object>{ 'quoteId' => q.Id }); } catch (Exception e) { noInput = true; }
            System.assert(noInput);
        }
    }
    @IsTest
    static void exactReferences() {
        System.assertEquals('requirement page 1, section 2 · sites page 2, section 4, rows 1–12, 31, 32',
            EsmCwDocument.lineSource('page 1, section 2', new List<Integer>{ 32, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 31 }, 'page 2, section 4', new List<String>{ '1', '2' }));
        System.assertEquals('Site schedule sheet, rows 5–7, 221 · NG-0001, NG-0002 … NG-0217',
            EsmCwDocument.lineSource(null, new List<Integer>{ 5, 6, 7, 221 }, 'Site schedule sheet', new List<String>{ 'NG-0001', 'NG-0002', 'NG-0003', 'NG-0217' }));
        System.assertEquals('page 2, section 4', EsmCwDocument.placeOf('page 2, section 4, row 14'));
        System.assertEquals('Site schedule sheet', EsmCwDocument.placeOf('Site schedule sheet, row 5'));
        List<Object> sites = new List<Object>{
            new Map<String, Object>{ 'ref' => 'NG-0001', 'name' => 'DC 0004', 'postcode' => 'LS1 5EB', 'type' => 'Distribution centre', 'service' => '1G leased line', 'source' => 'Site schedule sheet, row 5' },
            new Map<String, Object>{ 'ref' => '13', 'name' => 'Office 0004 Leeds', 'postcode' => 'LS1 5EB', 'type' => 'Regional office', 'source' => 'page 2, section 4, row 13' } };
        List<Object> reqs = new List<Object>{
            new Map<String, Object>{ 'site_type' => 'Regional offices', 'service' => 'Full fibre broadband', 'source' => 'page 1, section 2' },
            new Map<String, Object>{ 'site_type' => 'All sites', 'service' => 'Digital voice', 'extras' => '2 lines', 'source' => 'page 1, section 2' } };
        List<EsmCwDocument.Row> rows = EsmCwDocument.normalise(sites, reqs);
        System.assertEquals(5, EsmCwDocument.docNumber(rows[0]));
        System.assertEquals(13, EsmCwDocument.docNumber(rows[1]));
        System.assertEquals('1G leased line', rows[0].service);
        System.assertEquals(1, rows[0].also.size(), 'the all-sites requirement also applies');
        System.assertEquals('Full fibre broadband', rows[1].service);
        System.assertEquals('page 1, section 2', rows[1].req);
        System.assertEquals('Digital voice', rows[1].also[0].get('service'));
    }
    @IsTest
    static void longRowListsStayShort() {
        List<Integer> ns = new List<Integer>();
        for (Integer n = 1; n <= 60; n += 2) ns.add(n);
        String s = EsmCwDocument.lineSource(null, ns, 'Site schedule sheet', null);
        System.assertEquals('Site schedule sheet, rows 1, 3, 5, 7, 9, 11, … and 24 more', s);
    }
    @IsTest
    static void placesComeFromTheDocumentText() {
        String text = '--- page 1 ---\n1. Background\nWe refresh sites.\n2. Requirements\nRegional offices: full fibre\nAll sites: Digital voice for 2 lines at each regional office\n' +
                      '--- page 2 ---\n4. Site schedule\n# Site\n13 Office 0004 Leeds 113 Market Street\n5. Contact\nrfp@example';
        List<Map<String, Object>> sites = new List<Map<String, Object>>{ new Map<String, Object>{ 'ref' => '13', 'name' => 'Office 0004 Leeds', 'type' => 'Regional office', 'source' => 'page 2, row 13' } };
        List<Object> reqs = new List<Object>{ new Map<String, Object>{ 'site_type' => 'All sites', 'service' => 'Digital voice for 2 lines at each regional office', 'source' => 'section 2' } };
        EsmCwDocument.placeFromText(text, sites, reqs);
        System.assertEquals('page 2, section 4, row 13', sites[0].get('source'));
        System.assertEquals('page 1, section 2', ((Map<String, Object>) reqs[0]).get('source'));
        System.assertEquals('Regional office', ((Map<String, Object>) reqs[0]).get('site_type'));
    }
}
