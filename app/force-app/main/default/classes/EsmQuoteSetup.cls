/**
 * Starting a deal in the new ESM experience, as the signed-in user:
 *   GET  /esmquote/v1/accounts?search=        business accounts with their number of quotes
 *   GET  /esmquote/v1/opportunities?accountId= open opportunities of the account
 *   GET  /esmquote/v1/pricelists               active price lists (B2B Pricelist first)
 *   POST /esmquote/v1/createquote              {accountId, opportunityId | newOpportunity{name, closeDate, stage}, quoteName, priceListId}
*   GET  /esmquote/v1/orderpreview?quoteId=    what Create Final Orders will create, and what blocks it
 *   POST /esmquote/v1/createfinalorders        {quoteId}: ESM's standard final-order procedure (primary order, then suborders in the background)
 *   GET  /esmquote/v1/orders?quoteId=&page=&search=&statuses=&kinds=&cities=&products=&sort=&pageSize=   the primary order and its suborders (one per location,
 *        open slot or the independent items), filtered and sorted, with counts per status, kind, city and product
 *   GET  /esmquote/v1/account?quoteId=&product=   the customer around the quote: its other quotes, installed products (and which of
 *        this quote's locations already have them, matched by service account or street and postcode) and orders; read-only
 *   GET  /esmquote/v1/suborder?orderId=     one suborder: its facts, products with their items, and the chosen attribute values with ESM's labels
 *   POST /esmquote/v1/submitsuborders         {quoteId, orderIds?}: submits suborders with ESM's standard procedures (only those Ready To Submit; all of them when no
 *        orderIds): one with b2bExpress_SubmitSubOrder, several as ESM's background job running b2bExpress_BulkSubmitSubOrdersExecuteProcess per suborder
 *   GET  /esmquote/v1/submitstatus?jobId=      progress of that background job
 *   POST /esmquote/v1/addmembers               {quoteId, members:[{name, street, city, postcode, country, state, type, firstName, lastName, email, phone, groupId | groupName}]}
 * Quotes are Enterprise Quotes on the price list's price book, as the existing ones. Locations are created with ESM's standard
 * create-members action (duplicate check on name), put in their quote group (created when new), and ESM's address check is requested.
 */
@RestResource(urlMapping='/esmquote/v1/*')
global with sharing class EsmQuoteSetup {
    public class SetupException extends Exception {}
    @TestVisible static Boolean useEsm = !Test.isRunningTest();

    @HttpGet
    global static void doGet() {
        RestRequest req = RestContext.request;
        String a = req.requestURI.substringAfterLast('/');
        Map<String, String> p = req.params;
        try {
            Object out;
            if (a == 'accounts') out = accounts(p.get('search'));
            else if (a == 'opportunities') out = opportunities(p.get('accountId'));
            else if (a == 'pricelists') out = priceLists();
            else if (a == 'orderpreview') out = orderPreview(p.get('quoteId'));
            else if (a == 'account') out = account(p.get('quoteId'), p.get('product'));
            else if (a == 'suborder') out = suborder(p.get('orderId'));
            else if (a == 'orders') out = orders(p.get('quoteId'), p);
            else if (a == 'submitstatus') out = EsmCartApi.repriceStatus(p.get('jobId'));
            else throw new SetupException('Unknown request ' + a);
            respond(200, out);
        } catch (Exception e) { respond(400, new Map<String, Object>{ 'error' => e.getMessage() }); }
    }

    @HttpPost
    global static void doPost() {
        RestRequest req = RestContext.request;
        String a = req.requestURI.substringAfterLast('/');
        try {
            Map<String, Object> b = req.requestBody == null || req.requestBody.size() == 0 ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString());
            Object out;
            if (a == 'createquote') out = createQuote(b);
            else if (a == 'addmembers') out = addMembers(b);
            else if (a == 'createfinalorders') out = createFinalOrders(str(b, 'quoteId'));
            else if (a == 'submitsuborders') out = submitSuborders(b);
            else throw new SetupException('Unknown request ' + a);
            respond(200, out);
        } catch (Exception e) { respond(400, new Map<String, Object>{ 'error' => e.getMessage() }); }
    }

    static void respond(Integer code, Object body) {
        RestContext.response.statusCode = code;
        RestContext.response.addHeader('Content-Type', 'application/json');
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(body));
    }

    // ------------------------------------------------------------------ reads
    public static Map<String, Object> accounts(String search) {
        String s = String.isBlank(search) ? null : '%' + search.trim() + '%';
        List<Object> out = new List<Object>();
        List<Account> accs = s == null
            ? [SELECT Id, Name, BillingCity, Type, (SELECT Id FROM Opportunities WHERE IsClosed = false LIMIT 50) FROM Account WHERE Id IN (SELECT AccountId FROM Quote) ORDER BY LastModifiedDate DESC LIMIT 20]
            : [SELECT Id, Name, BillingCity, Type, (SELECT Id FROM Opportunities WHERE IsClosed = false LIMIT 50) FROM Account WHERE Name LIKE :s ORDER BY Name LIMIT 20];
        Map<Id, Integer> quotes = new Map<Id, Integer>();
        Set<Id> ids = new Map<Id, Account>(accs).keySet();
        for (AggregateResult ar : [SELECT AccountId a, COUNT(Id) n FROM Quote WHERE AccountId IN :ids AND RecordType.DeveloperName = 'EnterpriseQuote' GROUP BY AccountId]) quotes.put((Id) ar.get('a'), (Integer) ar.get('n'));
        for (Account a : accs)
            out.add(new Map<String, Object>{ 'id' => a.Id, 'name' => a.Name, 'city' => a.BillingCity, 'type' => a.Type, 'openOpportunities' => a.Opportunities.size(), 'quotes' => quotes.containsKey(a.Id) ? quotes.get(a.Id) : 0 });
        return new Map<String, Object>{ 'accounts' => out };
    }

    public static Map<String, Object> opportunities(String accountId) {
        if (String.isBlank(accountId)) throw new SetupException('Choose an account first.');
        List<Object> out = new List<Object>();
        for (Opportunity o : [SELECT Id, Name, StageName, CloseDate, Amount, (SELECT Id FROM Quotes WHERE RecordType.DeveloperName = 'EnterpriseQuote') FROM Opportunity WHERE AccountId = :accountId AND IsClosed = false ORDER BY CloseDate LIMIT 50])
            out.add(new Map<String, Object>{ 'id' => o.Id, 'name' => o.Name, 'stage' => o.StageName, 'closeDate' => o.CloseDate, 'quotes' => o.Quotes.size() });
        List<String> stages = new List<String>();
        for (Schema.PicklistEntry e : Opportunity.StageName.getDescribe().getPicklistValues()) if (e.isActive()) stages.add(e.getValue());
        return new Map<String, Object>{ 'opportunities' => out, 'stages' => stages };
    }

    public static Map<String, Object> priceLists() {
        List<Object> out = new List<Object>();
        for (vlocity_cmt__PriceList__c pl : [SELECT Id, Name FROM vlocity_cmt__PriceList__c WHERE vlocity_cmt__IsActive__c = true ORDER BY Name LIMIT 50])
            out.add(new Map<String, Object>{ 'id' => pl.Id, 'name' => pl.Name, 'default' => pl.Name == 'B2B Pricelist' });
        return new Map<String, Object>{ 'priceLists' => out };
    }

    // ------------------------------------------------------------------ create the quote
    public static Map<String, Object> createQuote(Map<String, Object> b) {
        String accountId = str(b, 'accountId'), oppId = str(b, 'opportunityId'), name = str(b, 'quoteName'), priceListId = str(b, 'priceListId');
        if (String.isBlank(accountId)) throw new SetupException('Choose an account.');
        if (String.isBlank(name)) throw new SetupException('Give the quote a name.');
        vlocity_cmt__PriceList__c pl;
        if (String.isNotBlank(priceListId)) pl = [SELECT Id, vlocity_cmt__Pricebook2Id__c FROM vlocity_cmt__PriceList__c WHERE Id = :priceListId];
        else {
            List<vlocity_cmt__PriceList__c> b2b = [SELECT Id, vlocity_cmt__Pricebook2Id__c FROM vlocity_cmt__PriceList__c WHERE vlocity_cmt__IsActive__c = true AND Name = 'B2B Pricelist' LIMIT 1];
            pl = !b2b.isEmpty() ? b2b[0] : [SELECT Id, vlocity_cmt__Pricebook2Id__c FROM vlocity_cmt__PriceList__c WHERE vlocity_cmt__IsActive__c = true ORDER BY Name LIMIT 1];
        }
        Id pricebook = pl.vlocity_cmt__Pricebook2Id__c != null ? pl.vlocity_cmt__Pricebook2Id__c : (Test.isRunningTest() ? Test.getStandardPricebookId() : [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id);
        Boolean newOpp = false;
        Map<String, Object> no = b.get('newOpportunity') instanceof Map<String, Object> ? (Map<String, Object>) b.get('newOpportunity') : null;
        if (String.isBlank(oppId)) {
            if (no == null || String.isBlank(str(no, 'name'))) throw new SetupException('Choose an opportunity, or give the new one a name.');
        } else {
            Opportunity o = [SELECT Id, AccountId, IsClosed FROM Opportunity WHERE Id = :oppId];
            if (o.AccountId != accountId) throw new SetupException('That opportunity belongs to another account.');
            if (o.IsClosed) throw new SetupException('That opportunity is closed.');
        }
        if (useEsm) {
            // ESM's create-quote action (ESM-DEVIATION D-03 resolved): it creates the opportunity when none is given and the Enterprise Quote
            Invocable.Action a = Invocable.Action.createCustomAction('apex', 'vlocity_cmt__B2BCmexCreateQuoteInvocable');
            a.setInvocationParameter('accountId', accountId);
            a.setInvocationParameter('quoteName', name);
            a.setInvocationParameter('priceList', String.valueOf(pl.Id));
            if (String.isNotBlank(oppId)) a.setInvocationParameter('opportunityId', oppId);
            else {
                newOpp = true;
                a.setInvocationParameter('opportunityName', str(no, 'name'));
                a.setInvocationParameter('opportunityCloseDate', String.isBlank(str(no, 'closeDate')) ? Date.today().addDays(90) : Date.valueOf(str(no, 'closeDate')));
                a.setInvocationParameter('opportunityStage', String.isBlank(str(no, 'stage')) ? 'Prospecting' : str(no, 'stage'));
            }
            Invocable.Action.Result r = a.invoke()[0];
            Map<String, Object> out = r.getOutputParameters() == null ? new Map<String, Object>() : r.getOutputParameters();
            List<String> errs = new List<String>();
            if (!r.isSuccess()) for (Invocable.Action.Error e : r.getErrors()) errs.add(e.getMessage());
            if (out.get('error') != null && String.isNotBlank(String.valueOf(out.get('error')))) errs.add(String.valueOf(out.get('error')));
            String qid = out.get('quoteId') == null ? null : String.valueOf(out.get('quoteId'));
            // these actions can report success after a silent rollback: the quote must really exist
            if (errs.isEmpty() && (String.isBlank(qid) || [SELECT COUNT() FROM Quote WHERE Id = :qid] == 0)) errs.add('ESM did not create the quote.');
            if (!errs.isEmpty()) throw new SetupException(String.join(errs, '; '));
            return new Map<String, Object>{ 'quoteId' => qid, 'opportunityId' => out.get('opportunityId') != null ? out.get('opportunityId') : oppId, 'newOpportunity' => newOpp };
        }
        // unit tests only: the packaged action cannot run in tests
        if (String.isBlank(oppId)) {
            Date close = String.isBlank(str(no, 'closeDate')) ? Date.today().addDays(90) : Date.valueOf(str(no, 'closeDate'));
            Opportunity o = new Opportunity(Name = str(no, 'name'), AccountId = accountId, CloseDate = close, StageName = String.isBlank(str(no, 'stage')) ? 'Prospecting' : str(no, 'stage'), Pricebook2Id = pricebook);
            insert o;
            oppId = o.Id; newOpp = true;
        }
        Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Quote.getRecordTypeInfosByDeveloperName();
        Quote q = new Quote(Name = name, OpportunityId = oppId, Pricebook2Id = pricebook, vlocity_cmt__PriceListId__c = pl.Id, Status = 'Draft');
        if (rts.containsKey('EnterpriseQuote')) q.RecordTypeId = rts.get('EnterpriseQuote').getRecordTypeId();
        insert q;
        return new Map<String, Object>{ 'quoteId' => q.Id, 'opportunityId' => oppId, 'newOpportunity' => newOpp };
    }

    // ------------------------------------------------------------------ locations and subscribers
    public static Map<String, Object> addMembers(Map<String, Object> b) {
        String quoteId = str(b, 'quoteId');
        if (String.isBlank(quoteId)) throw new SetupException('No quote.');
        List<Object> rows = b.get('members') instanceof List<Object> ? (List<Object>) b.get('members') : new List<Object>();
        if (rows.isEmpty()) throw new SetupException('No locations to add.');
        if (rows.size() > 500) throw new SetupException('Add at most 500 locations at a time.');

        // quote groups: existing ones by id or name; new ones are created by ESM (create_NewGroupAssignMembers) once their members exist
        Map<String, Id> groupByName = new Map<String, Id>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId]) groupByName.put(g.Name.toLowerCase(), g.Id);

        // existing names: never add the same location twice
        Set<String> existing = new Set<String>();
        List<String> names = new List<String>();
        for (Object o : rows) if (String.isNotBlank(str((Map<String, Object>) o, 'name'))) names.add(str((Map<String, Object>) o, 'name'));
        for (vlocity_cmt__QuoteMember__c m : [SELECT Name, vlocity_cmt__Title__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND (Name IN :names OR vlocity_cmt__Title__c IN :names)]) existing.add(EsmCartApi.siteName(m).toLowerCase());

        List<Map<String, Object>> toCreate = new List<Map<String, Object>>();
        List<String> groupKeys = new List<String>();
        List<Object> skipped = new List<Object>();
        Set<String> seen = new Set<String>();
        for (Object o : rows) {
            Map<String, Object> r = (Map<String, Object>) o;
            String type = str(r, 'type') == 'Subscriber' ? 'Subscriber' : 'Location';
            String nm = str(r, 'name');
            if (type == 'Subscriber' && String.isBlank(nm)) nm = (str(r, 'firstName') + ' ' + str(r, 'lastName')).trim();
            String why = null;
            if (String.isBlank(nm)) why = 'no name';
            else if (existing.contains(nm.toLowerCase())) why = 'already on the quote';
            else if (!seen.add(nm.toLowerCase())) why = 'listed twice';
            else if (type == 'Location' && (String.isBlank(str(r, 'street')) || String.isBlank(str(r, 'postcode')))) why = 'street and postcode are needed';
            if (why != null) { skipped.add(new Map<String, Object>{ 'name' => String.isBlank(nm) ? '(no name)' : nm, 'why' => why }); continue; }
            // ESM names a location after its street and saves the customer's site name in Title (both create routes, tested 15 Nov)
            Map<String, Object> m = new Map<String, Object>{ 'Name' => nm.left(80), 'vlocity_cmt__MemberType__c' => type };
            if (type != 'Subscriber') m.put('vlocity_cmt__Title__c', nm.left(128));
            // the group goes to ESM's group procedures after creation, not onto the record
            String gkey = String.isNotBlank(str(r, 'groupId')) ? 'id:' + str(r, 'groupId') : (String.isBlank(str(r, 'groupName')) ? null : 'name:' + str(r, 'groupName').left(80));
            if (type == 'Location') {
                List<String> st = splitStreet(str(r, 'street'));   // as ESM: house number in Address1, street name in Street
                m.put('vlocity_cmt__Address1__c', st[0]); m.put('vlocity_cmt__StreetAddress__c', st[1]); m.put('vlocity_cmt__City__c', str(r, 'city'));
                m.put('vlocity_cmt__PostalCode__c', str(r, 'postcode')); m.put('vlocity_cmt__State__c', str(r, 'state'));
                m.put('vlocity_cmt__Country__c', String.isBlank(str(r, 'country')) ? 'United Kingdom' : str(r, 'country'));
            } else {
                m.put('vlocity_cmt__FirstName__c', str(r, 'firstName')); m.put('vlocity_cmt__LastName__c', str(r, 'lastName'));
                m.put('vlocity_cmt__Email__c', str(r, 'email')); m.put('vlocity_cmt__MSISDN__c', str(r, 'phone'));
            }
            toCreate.add(m); groupKeys.add(gkey);
        }
        List<Id> createdIds = create(quoteId, toCreate);
        Integer groupsCreated = assignGroups(quoteId, toCreate, groupKeys, createdIds, groupByName);
        String addressCheck = 'not needed';
        List<Object> locIds = new List<Object>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id IN :createdIds AND Id != null AND vlocity_cmt__MemberType__c = 'Location']) locIds.add(new Map<String, Object>{ 'Id' => m.Id });
        if (!locIds.isEmpty()) {
            if (!useEsm) addressCheck = 'requested';
            else try { vlocity_cmt.IntegrationProcedureService.runIntegrationService('ESM_AddressValidation', new Map<String, Object>{ 'memberIds' => locIds }, new Map<String, Object>()); addressCheck = 'requested'; }
            catch (Exception e) { addressCheck = 'not available: ' + e.getMessage().left(120); }
            // ESM's address check works on order members only: quote sites get the org's site check (address and access), when it has one
            if (useEsm) try {
                List<String> ids = new List<String>(); for (Object o : locIds) ids.add(String.valueOf(((Map<String, Object>) o).get('Id')));
                Invocable.Action a = Invocable.Action.createCustomAction('apex', 'ESMIntentQualifySites');
                a.setInvocationParameter('quoteId', quoteId); a.setInvocationParameter('memberIds', String.join(ids, ','));
                a.setInvocationParameter('checks', 'both'); a.setInvocationParameter('onlyUnchecked', false);
                if (a.invoke()[0].isSuccess()) addressCheck = 'checked';
            } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
        }
        List<Id> made = new List<Id>();
        for (Integer i = 0; i < createdIds.size(); i++) {
            if (createdIds[i] != null) made.add(createdIds[i]);
            else skipped.add(new Map<String, Object>{ 'name' => String.valueOf(toCreate[i].get('Name')), 'why' => 'already on the quote at this address' });
        }
        return new Map<String, Object>{ 'added' => made.size(), 'memberIds' => made, 'skipped' => skipped, 'groupsCreated' => groupsCreated, 'addressCheck' => addressCheck };
    }

    /**
     * ESM's standard create-members action. Locations are de-duplicated by ESM on street and postcode (ESM names a new location after
     * its street, so a check on the name never matches); subscribers on name. Returns the new member ids in the order of toCreate
     * (null where ESM skipped a duplicate or did not create one).
     * The customer's site name goes to ESM in Title (ESM keeps it there and names the location after its street), so nothing is
     * written back (D-05 resolved 15 Nov).
     */
    public static List<Id> create(String quoteId, List<Map<String, Object>> toCreate) {
        List<Id> ids = new List<Id>();
        if (toCreate.isEmpty()) return ids;
        Datetime since = System.now().addSeconds(-5);
        List<Map<String, Object>> locs = new List<Map<String, Object>>(), subs = new List<Map<String, Object>>();
        for (Map<String, Object> m : toCreate) (m.get('vlocity_cmt__MemberType__c') == 'Subscriber' ? subs : locs).add(m);
        if (useEsm) {
            if (!locs.isEmpty()) createAction(quoteId, locs, new List<String>{ 'vlocity_cmt__Address1__c', 'vlocity_cmt__StreetAddress__c', 'vlocity_cmt__PostalCode__c' });
            if (!subs.isEmpty()) createAction(quoteId, subs, new List<String>{ 'Name' });
        } else {
            // unit tests only: the packaged action cannot run in tests
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (Map<String, Object> m : toCreate) {
                vlocity_cmt__QuoteMember__c qm = new vlocity_cmt__QuoteMember__c(vlocity_cmt__QuoteId__c = quoteId);
                for (String k : m.keySet()) qm.put(k, m.get(k));
                if (m.get('vlocity_cmt__MemberType__c') != 'Subscriber') qm.Name = String.valueOf(m.get('vlocity_cmt__StreetAddress__c')).left(80);   // as ESM does (Title keeps the site name)
                ms.add(qm);
            }
            insert ms;
        }
        // match each requested member to what ESM created: locations by street and postcode, subscribers by name
        Map<String, vlocity_cmt__QuoteMember__c> byKey = new Map<String, vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c, vlocity_cmt__MemberType__c FROM vlocity_cmt__QuoteMember__c
                                              WHERE vlocity_cmt__QuoteId__c = :quoteId AND CreatedDate >= :since ORDER BY CreatedDate, Id LIMIT 5000]) {
            String k = memberKey(m.vlocity_cmt__MemberType__c, m.Name, streetLine(m), m.vlocity_cmt__PostalCode__c);
            if (!byKey.containsKey(k)) byKey.put(k, m);
        }
        for (Map<String, Object> m : toCreate) {
            vlocity_cmt__QuoteMember__c found = byKey.get(memberKey(String.valueOf(m.get('vlocity_cmt__MemberType__c')), String.valueOf(m.get('Name')),
                streetLine((String) m.get('vlocity_cmt__Address1__c'), (String) m.get('vlocity_cmt__StreetAddress__c')), String.valueOf(m.get('vlocity_cmt__PostalCode__c'))));
            ids.add(found == null ? null : found.Id);
        }
        return ids;
    }
    static String memberKey(String type, String name, String street, String postcode) {
        return type == 'Subscriber' ? 'n|' + String.valueOf(name).toLowerCase() : (String.valueOf(street) + '|' + String.valueOf(postcode)).toLowerCase().deleteWhitespace();
    }
    static void createAction(String quoteId, List<Map<String, Object>> members, List<String> dupFields) {
        Invocable.Action a = Invocable.Action.createCustomAction('apex', 'vlocity_cmt__B2BCmexCreateQuoteMembersInvocable');
        a.setInvocationParameter('quoteId', quoteId);
        a.setInvocationParameter('members', JSON.serialize(members));
        a.setInvocationParameter('checkDuplicate', true);
        a.setInvocationParameter('duplicateCheckFields', dupFields);
        Invocable.Action.Result r = a.invoke()[0];
        List<String> errs = new List<String>();
        if (!r.isSuccess()) for (Invocable.Action.Error e : r.getErrors()) errs.add(e.getMessage());
        Map<String, Object> out = r.getOutputParameters();
        if (out != null && out.get('error') != null && String.isNotBlank(String.valueOf(out.get('error')))) errs.add(String.valueOf(out.get('error')));
        if (!errs.isEmpty()) throw new SetupException(String.join(errs, '; '));
    }

    /**
     * Puts new members into their quote groups through ESM: an existing group with AddMem_ToQG (which also gives them the group's
     * offers and keeps the member count), a new group with create_NewGroupAssignMembers. Returns how many groups were created.
     */
    public static Integer assignGroups(String quoteId, List<Map<String, Object>> toCreate, List<String> groupKeys, List<Id> createdIds, Map<String, Id> groupByName) {
        Map<String, List<Object>> byGroup = new Map<String, List<Object>>(); Map<String, String> typeOf = new Map<String, String>();
        for (Integer i = 0; i < toCreate.size(); i++) {
            if (groupKeys[i] == null || createdIds[i] == null) continue;
            if (!byGroup.containsKey(groupKeys[i])) { byGroup.put(groupKeys[i], new List<Object>()); typeOf.put(groupKeys[i], String.valueOf(toCreate[i].get('vlocity_cmt__MemberType__c'))); }
            byGroup.get(groupKeys[i]).add(new Map<String, Object>{ 'Id' => createdIds[i] });
        }
        Integer created = 0;
        for (String k : byGroup.keySet()) {
            Id existing = k.startsWith('id:') ? (Id) k.substringAfter('id:') : groupByName.get(k.substringAfter('name:').toLowerCase());
            if (existing != null) ip('AddMem_ToQG', new Map<String, Object>{ 'SalesQuoteId' => quoteId, 'QuoteGroupId' => existing, 'Members' => byGroup.get(k) });
            else {
                Map<String, Object> out = ip('create_NewGroupAssignMembers', new Map<String, Object>{ 'GroupName' => k.substringAfter('name:'), 'MemberType' => typeOf.get(k) == 'Subscriber' ? 'Subscriber' : 'Location',
                    'SalesQuoteId' => quoteId, 'Members' => byGroup.get(k) });
                if (out != null && out.get('QuoteGroupId') != null) groupByName.put(k.substringAfter('name:').toLowerCase(), (Id) String.valueOf(out.get('QuoteGroupId')));
                created++;
            }
        }
        return created;
    }

    /** Runs an ESM integration procedure; in unit tests a stand-in does what the procedure does to the records. */
    @TestVisible static Map<String, Object> ip(String key, Map<String, Object> input) {
        if (useEsm) {
            Object out = vlocity_cmt.IntegrationProcedureService.runIntegrationService(key, input, new Map<String, Object>());
            return out instanceof Map<String, Object> ? (Map<String, Object>) out : new Map<String, Object>{ 'result' => out };
        }
        // unit tests only: a stand-in that does to the records what the ESM procedure does
        List<Id> ids = new List<Id>();
        for (Object o : input.get('Members') instanceof List<Object> ? (List<Object>) input.get('Members') : new List<Object>()) ids.add((Id) String.valueOf(((Map<String, Object>) o).get('Id')));
        Id gid = input.get('QuoteGroupId') == null ? null : (Id) String.valueOf(input.get('QuoteGroupId'));
        if (key == 'create_NewGroupAssignMembers') {
            vlocity_cmt__QuoteGroup__c g = new vlocity_cmt__QuoteGroup__c(Name = String.valueOf(input.get('GroupName')), vlocity_cmt__QuoteId__c = (Id) String.valueOf(input.get('SalesQuoteId')), vlocity_cmt__MemberType__c = String.valueOf(input.get('MemberType')));
            insert g; gid = g.Id;
        }
        if (gid != null && !ids.isEmpty()) {
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (Id i : ids) ms.add(new vlocity_cmt__QuoteMember__c(Id = i, vlocity_cmt__QuoteGroupId__c = gid));
            update ms;
            update new vlocity_cmt__QuoteGroup__c(Id = gid, vlocity_cmt__MemberCount__c = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :gid]);
        }
        return new Map<String, Object>{ 'QuoteGroupId' => gid };
    }

    // ------------------------------------------------------------------ the customer around the quote (read-only)
    static Decimal amt(Decimal effective, Decimal plain) { return effective != null && effective != 0 ? effective : (plain == null ? 0 : plain); }
    /**
     * The address line as ESM keeps it on a location: the house number in Address1 and the street name in Street (ESM then names the
     * location after the street). "10 High Street" -> ["10", "High Street"]; "49-51 Park Road" -> ["49-51", "Park Road"]; a line without
     * a leading number stays whole in Street.
     */
    public static List<String> splitStreet(String line) {
        String t = line == null ? '' : line.trim();
        Matcher mm = Pattern.compile('^(\\d+[A-Za-z]?(?:\\s*[-\u2013/]\\s*\\d+[A-Za-z]?)?)[,\\s]+(.+)$').matcher(t);
        return mm.matches() ? new List<String>{ mm.group(1), mm.group(2).trim() } : new List<String>{ null, t };
    }
    /** The full street line of a location: house number (Address1) and street. */
    public static String streetLine(vlocity_cmt__QuoteMember__c m) {
        return m == null ? null : streetLine(m.vlocity_cmt__Address1__c, m.vlocity_cmt__StreetAddress__c);
    }
    public static String streetLine(String houseNo, String street) {
        return String.isBlank(houseNo) ? street : (houseNo + ' ' + (street == null ? '' : street)).trim();
    }
    static String placeKey(String street, String postcode) { return (street == null ? '' : street.trim().toLowerCase()) + '|' + (postcode == null ? '' : postcode.replace(' ', '').toLowerCase()); }

    public static Map<String, Object> account(String quoteId, String product) {
        if (String.isBlank(quoteId)) throw new SetupException('No quote.');
        Quote q = [SELECT Id, Name, AccountId, Opportunity.AccountId FROM Quote WHERE Id = :quoteId];
        Id acc = q.AccountId != null ? q.AccountId : q.Opportunity.AccountId;
        if (acc == null) throw new SetupException('The quote has no account.');
        Account a = [SELECT Id, Name FROM Account WHERE Id = :acc];

        // quotes of the customer
        Map<Id, Integer> lines = new Map<Id, Integer>(), sites = new Map<Id, Integer>();
        List<Quote> qs = [SELECT Id, Name, Status, LastModifiedDate, Opportunity.Name, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
                          FROM Quote WHERE (AccountId = :acc OR Opportunity.AccountId = :acc) AND RecordType.DeveloperName = 'EnterpriseQuote' ORDER BY LastModifiedDate DESC LIMIT 50];
        Set<Id> qIds = new Map<Id, Quote>(qs).keySet();
        for (AggregateResult r : [SELECT QuoteId qid, COUNT(Id) n FROM QuoteLineItem WHERE QuoteId IN :qIds AND vlocity_cmt__ParentItemId__c = null GROUP BY QuoteId]) lines.put((Id) r.get('qid'), (Integer) r.get('n'));
        for (AggregateResult r : [SELECT vlocity_cmt__QuoteId__c qid, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c IN :qIds GROUP BY vlocity_cmt__QuoteId__c]) sites.put((Id) r.get('qid'), (Integer) r.get('n'));
        List<Object> quotes = new List<Object>();
        for (Quote x : qs) quotes.add(new Map<String, Object>{ 'id' => x.Id, 'name' => x.Name, 'status' => x.Status, 'opportunity' => x.Opportunity.Name, 'thisQuote' => x.Id == q.Id,
            'lines' => lines.containsKey(x.Id) ? lines.get(x.Id) : 0, 'locations' => sites.containsKey(x.Id) ? sites.get(x.Id) : 0,
            'monthly' => x.vlocity_cmt__EffectiveRecurringTotal__c, 'oneTime' => x.vlocity_cmt__EffectiveOneTimeTotal__c, 'modified' => x.LastModifiedDate });

        // installed products, by product, and the locations of this quote that already have them
        Map<Id, String> svcPlace = new Map<Id, String>();
        List<Asset> assets = [SELECT Id, Name, Product2.Name, Status, InstallDate, vlocity_cmt__ServiceAccountId__c, vlocity_cmt__ServiceAccountId__r.Name,
                                     vlocity_cmt__ServiceAccountId__r.ShippingStreet, vlocity_cmt__ServiceAccountId__r.ShippingPostalCode, vlocity_cmt__RecurringTotal__c
                              FROM Asset WHERE AccountId = :acc AND Status NOT IN ('Obsolete') LIMIT 20000];
        Map<String, vlocity_cmt__QuoteMember__c> byPlace = new Map<String, vlocity_cmt__QuoteMember__c>();
        Map<Id, vlocity_cmt__QuoteMember__c> bySvc = new Map<Id, vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c, vlocity_cmt__ServiceAccountId__c, vlocity_cmt__QuoteGroupId__r.Name
                                              FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId LIMIT 20000]) {
            byPlace.put(placeKey(streetLine(m), m.vlocity_cmt__PostalCode__c), m);   // service accounts keep the full street line
            if (m.vlocity_cmt__ServiceAccountId__c != null) bySvc.put(m.vlocity_cmt__ServiceAccountId__c, m);
        }
        Map<String, Map<String, Object>> byProduct = new Map<String, Map<String, Object>>();
        // "BT Net or Full Fibre", "BT Net, Full Fibre": any of the products named
        List<String> want = new List<String>();
        if (String.isNotBlank(product)) for (String w : product.toLowerCase().split('\\s*(,|/|&|\\bor\\b|\\band\\b)\\s*')) if (String.isNotBlank(w)) want.add(w.trim());
        for (Asset x : assets) {
            String pn = x.Product2 != null && x.Product2.Name != null ? x.Product2.Name : x.Name;
            Map<String, Object> e = byProduct.get(pn);
            if (e == null) byProduct.put(pn, e = new Map<String, Object>{ 'product' => pn, 'sites' => 0, 'monthly' => 0.0, 'onThisQuote' => 0, 'memberIds' => new List<String>(), 'examples' => new List<String>(), 'since' => x.InstallDate });
            e.put('sites', (Integer) e.get('sites') + 1);
            e.put('monthly', ((Decimal) e.get('monthly')) + (x.vlocity_cmt__RecurringTotal__c == null ? 0 : x.vlocity_cmt__RecurringTotal__c));
            vlocity_cmt__QuoteMember__c m = x.vlocity_cmt__ServiceAccountId__c == null ? null : bySvc.get(x.vlocity_cmt__ServiceAccountId__c);
            if (m == null && x.vlocity_cmt__ServiceAccountId__r != null) m = byPlace.get(placeKey(x.vlocity_cmt__ServiceAccountId__r.ShippingStreet, x.vlocity_cmt__ServiceAccountId__r.ShippingPostalCode));
            if (m != null) {
                e.put('onThisQuote', (Integer) e.get('onThisQuote') + 1);
                ((List<String>) e.get('memberIds')).add(m.Id);
                List<String> ex = (List<String>) e.get('examples'); if (ex.size() < 6) ex.add(EsmCartApi.siteName(m));
            }
        }
        List<Object> installed = new List<Object>();
        Boolean noMatch = false;
        if (!want.isEmpty()) {
            // the products named; then pairs of words ("bt net full fibre" finds BT Net and Full Fibre); never a wrong "none"
            List<String> pairs = new List<String>();
            List<String> ws = product.toLowerCase().replaceAll('[^a-z0-9 ]', ' ').normalizeSpace().split(' ');
            for (Integer k = 0; k < ws.size() - 1; k++) pairs.add(ws[k] + ' ' + ws[k + 1]);
            for (List<String> terms : new List<List<String>>{ want, pairs }) {
                for (String pn : byProduct.keySet()) { Boolean hit = false; for (String w : terms) if (w.length() > 2 && pn.toLowerCase().contains(w)) hit = true; if (hit) installed.add(byProduct.get(pn)); }
                if (!installed.isEmpty()) break;
            }
            noMatch = installed.isEmpty();
        }
        if (want.isEmpty() || noMatch) for (String pn : byProduct.keySet()) installed.add(byProduct.get(pn));

        // orders of the customer (primary orders with their suborders)
        List<Order> masters = [SELECT Id, OrderNumber, Name, Status, vlocity_cmt__OrderStatus__c, EffectiveDate, CreatedDate, vlocity_cmt__QuoteId__r.Name,
                                      vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__RecurringTotal__c
                               FROM Order WHERE AccountId = :acc AND RecordType.DeveloperName = 'MasterOrder' ORDER BY CreatedDate DESC LIMIT 20];
        Map<Id, Map<String, Object>> om = new Map<Id, Map<String, Object>>();
        List<Object> orders = new List<Object>();
        for (Order o : masters) {
            Map<String, Object> e = new Map<String, Object>{ 'id' => o.Id, 'number' => o.OrderNumber, 'name' => o.Name, 'quote' => o.vlocity_cmt__QuoteId__r == null ? null : o.vlocity_cmt__QuoteId__r.Name,
                'status' => String.isBlank(o.vlocity_cmt__OrderStatus__c) ? o.Status : o.vlocity_cmt__OrderStatus__c, 'date' => o.EffectiveDate, 'suborders' => 0, 'monthly' => 0.0, 'byStatus' => new Map<String, Integer>() };
            om.put(o.Id, e); orders.add(e);
        }
        for (Order s : [SELECT vlocity_cmt__ParentOrderId__c, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__RecurringTotal__c
                        FROM Order WHERE vlocity_cmt__ParentOrderId__c IN :om.keySet() LIMIT 20000]) {
            Map<String, Object> e = om.get(s.vlocity_cmt__ParentOrderId__c);
            e.put('suborders', (Integer) e.get('suborders') + 1);
            e.put('monthly', ((Decimal) e.get('monthly')) + amt(s.vlocity_cmt__EffectiveRecurringTotal__c, s.vlocity_cmt__RecurringTotal__c));
            String st = String.isBlank(s.vlocity_cmt__OrderStatus__c) ? s.Status : s.vlocity_cmt__OrderStatus__c;
            Map<String, Integer> bs = (Map<String, Integer>) e.get('byStatus'); bs.put(st, (bs.containsKey(st) ? bs.get(st) : 0) + 1);
        }
        return new Map<String, Object>{ 'account' => new Map<String, Object>{ 'id' => a.Id, 'name' => a.Name }, 'quotes' => quotes, 'installed' => installed,
            'installedSites' => assets.size(), 'orders' => orders, 'noMatch' => noMatch };
    }


    // ------------------------------------------------------------------ one suborder (Preview Suborder)
    /** Attribute labels and display order from the product's attribute definitions, by attribute code. */
    public static Map<String, List<Object>> attrDefs(String productJson) {
        Map<String, List<Object>> out = new Map<String, List<Object>>();
        if (String.isBlank(productJson)) return out;
        try {
            for (Object cat : ((Map<String, Object>) JSON.deserializeUntyped(productJson)).values())
                for (Object a : (List<Object>) cat) {
                    Map<String, Object> attr = (Map<String, Object>) a;
                    String code = (String) attr.get('attributeuniquecode__c');
                    if (code == null) continue;
                    Object seq = attr.get('attributedisplaysequence__c') != null ? attr.get('attributedisplaysequence__c') : attr.get('displaysequence__c');
                    out.put(code, new List<Object>{ attr.get('attributedisplayname__c') == null ? code : attr.get('attributedisplayname__c'), seq == null ? 999 : Decimal.valueOf(String.valueOf(seq)) });
                }
        } catch (Exception e) { /* fall back to codes */ }
        return out;
    }

    public static List<Object> attributesOf(String selected, String productJson) { return attributesOf(selected, attrDefs(productJson)); }
    /** the same, with the product's setting definitions already read (reused across many lines of the same product) */
    public static List<Object> attributesOf(String selected, Map<String, List<Object>> defs) {
        List<Object> out = new List<Object>();
        if (String.isBlank(selected)) return out;
        Map<String, Object> vals;
        try { vals = (Map<String, Object>) JSON.deserializeUntyped(selected); } catch (Exception e) { return out; }
        List<String> keys = new List<String>();
        for (String k : vals.keySet()) {
            if (vals.get(k) == null || String.valueOf(vals.get(k)) == '') continue;
            Decimal seq = defs.containsKey(k) ? (Decimal) defs.get(k)[1] : 999;
            keys.add(String.valueOf(seq.intValue() + 10000).leftPad(8, '0') + '|' + k);
        }
        keys.sort();
        for (String sk : keys) {
            String k = sk.substringAfter('|');
            out.add(new Map<String, Object>{ 'code' => k, 'label' => defs.containsKey(k) ? String.valueOf(defs.get(k)[0]) : k.removeStart('BT_ATTR_').replace('_', ' '), 'value' => String.valueOf(vals.get(k)) });
        }
        return out;
    }

    public static Map<String, Object> suborder(String orderId) {
        if (String.isBlank(orderId)) throw new SetupException('No order.');
        Order o = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__FulfilmentStatus__c, EffectiveDate, Account.Name, vlocity_cmt__QuoteId__c,
                          vlocity_cmt__ParentOrderId__r.OrderNumber, vlocity_cmt__ParentOrderId__r.vlocity_cmt__QuoteId__c, vlocity_cmt__ParentOrderId__r.vlocity_cmt__QuoteId__r.Name,
                          vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultServiceAccountId__r.Name, vlocity_cmt__DefaultServiceAccountId__r.ShippingStreet,
                          vlocity_cmt__DefaultServiceAccountId__r.ShippingCity, vlocity_cmt__DefaultServiceAccountId__r.ShippingPostalCode,
                          vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringTotal__c, vlocity_cmt__OneTimeTotal__c
                   FROM Order WHERE Id = :orderId];
        // the location on the quote this suborder is for (by its service account)
        String quoteId = o.vlocity_cmt__ParentOrderId__r == null ? o.vlocity_cmt__QuoteId__c : o.vlocity_cmt__ParentOrderId__r.vlocity_cmt__QuoteId__c;
        vlocity_cmt__QuoteMember__c m = null;
        if (quoteId != null && o.vlocity_cmt__DefaultServiceAccountId__c != null)
            for (vlocity_cmt__QuoteMember__c x : [SELECT Name, vlocity_cmt__Title__c, vlocity_cmt__Address1__c, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c FROM vlocity_cmt__QuoteMember__c
                                                  WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceAccountId__c = :o.vlocity_cmt__DefaultServiceAccountId__c LIMIT 1]) m = x;
        // parents are matched as text: ESM keeps an item's parent as the parent's line reference id (vlocity_cmt__AssetReferenceId__c), not a record id
        Map<String, Map<String, Object>> byId = new Map<String, Map<String, Object>>();
        List<Map<String, Object>> roots = new List<Map<String, Object>>();
        List<OrderItem> its = [SELECT Id, vlocity_cmt__AssetReferenceId__c, Product2.Name, Product2.ProductCode, Product2.vlocity_cmt__JSONAttribute__c, Quantity, vlocity_cmt__ParentItemId__c, vlocity_cmt__LineNumber__c,
                                      vlocity_cmt__AttributeSelectedValues__c, vlocity_cmt__Action__c, vlocity_cmt__ProvisioningStatus__c,
                                      vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringTotal__c, vlocity_cmt__OneTimeTotal__c
                               FROM OrderItem WHERE OrderId = :orderId ORDER BY vlocity_cmt__LineNumber__c LIMIT 2000];
        Map<String, Map<String, Object>> byLine = new Map<String, Map<String, Object>>();
        for (OrderItem i : its) {
            Map<String, Object> e = new Map<String, Object>{ 'id' => i.Id, 'name' => i.Product2 == null ? '' : i.Product2.Name, 'code' => i.Product2 == null ? null : i.Product2.ProductCode,
                'quantity' => i.Quantity, 'action' => i.vlocity_cmt__Action__c, 'provisioning' => i.vlocity_cmt__ProvisioningStatus__c, 'line' => i.vlocity_cmt__LineNumber__c,
                'monthly' => amt(i.vlocity_cmt__EffectiveRecurringTotal__c, i.vlocity_cmt__RecurringTotal__c), 'oneTime' => amt(i.vlocity_cmt__EffectiveOneTimeTotal__c, i.vlocity_cmt__OneTimeTotal__c),
                'attributes' => attributesOf(i.vlocity_cmt__AttributeSelectedValues__c, i.Product2 == null ? null : i.Product2.vlocity_cmt__JSONAttribute__c), 'items' => new List<Object>() };
            byId.put(String.valueOf(i.Id), e);
            if (String.isNotBlank(i.vlocity_cmt__AssetReferenceId__c)) byId.put(i.vlocity_cmt__AssetReferenceId__c, e);
            if (i.vlocity_cmt__LineNumber__c != null) byLine.put(i.vlocity_cmt__LineNumber__c, e);
        }
        for (OrderItem i : its) {
            Map<String, Object> e = byId.get(String.valueOf(i.Id));
            Map<String, Object> parent = i.vlocity_cmt__ParentItemId__c == null ? null : byId.get(String.valueOf(i.vlocity_cmt__ParentItemId__c));
            // ESM keeps the parent as a line reference on some orgs: 0001.0002 belongs to 0001
            if (parent == null && i.vlocity_cmt__ParentItemId__c == null && i.vlocity_cmt__LineNumber__c != null && i.vlocity_cmt__LineNumber__c.contains('.'))
                parent = byLine.get(i.vlocity_cmt__LineNumber__c.substringBeforeLast('.'));
            if (parent != null) ((List<Object>) parent.get('items')).add(e); else roots.add(e);
        }
        Decimal mo = amt(o.vlocity_cmt__EffectiveRecurringTotal__c, o.vlocity_cmt__RecurringTotal__c), one = amt(o.vlocity_cmt__EffectiveOneTimeTotal__c, o.vlocity_cmt__OneTimeTotal__c);
        if (mo == 0 && one == 0) for (Map<String, Object> r : roots) { mo += (Decimal) r.get('monthly'); one += (Decimal) r.get('oneTime'); }
        Account sa = o.vlocity_cmt__DefaultServiceAccountId__r;
        return new Map<String, Object>{
            'id' => o.Id, 'number' => o.OrderNumber, 'account' => o.Account == null ? null : o.Account.Name,
            'location' => m != null ? EsmCartApi.siteName(m) : (sa == null ? null : sa.Name),
            'address' => m != null ? String.join(new List<String>{ streetLine(m), m.vlocity_cmt__City__c, m.vlocity_cmt__PostalCode__c }, ', ').replace('null, ', '')
                        : (sa == null ? null : (sa.ShippingStreet + ', ' + sa.ShippingCity + ', ' + sa.ShippingPostalCode).replace('null, ', '').replace(', null', '')),
            'status' => String.isBlank(o.vlocity_cmt__OrderStatus__c) ? o.Status : o.vlocity_cmt__OrderStatus__c, 'fulfilment' => o.vlocity_cmt__FulfilmentStatus__c,
            'startDate' => o.EffectiveDate, 'monthly' => mo.setScale(2), 'oneTime' => one.setScale(2), 'amount' => (mo + one).setScale(2),
            'primaryOrder' => o.vlocity_cmt__ParentOrderId__r == null ? null : o.vlocity_cmt__ParentOrderId__r.OrderNumber,
            'quote' => o.vlocity_cmt__ParentOrderId__r == null || o.vlocity_cmt__ParentOrderId__r.vlocity_cmt__QuoteId__r == null ? null : o.vlocity_cmt__ParentOrderId__r.vlocity_cmt__QuoteId__r.Name,
            'products' => roots, 'productCount' => roots.size(), 'itemCount' => its.size() };
    }

    // ------------------------------------------------------------------ final orders
    /**
     * ESM creates one suborder for the independent items, one per location with its own lines, and for each quote group with lines
     * one per location in the group plus one per open slot (expected locations minus current ones). This works out the same count.
     */
    public static Map<String, Object> orderPreview(String quoteId) {
        if (String.isBlank(quoteId)) throw new SetupException('No quote.');
        Integer independent = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c = null];
        Set<Id> members = new Set<Id>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteMemberId__c m FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c != null GROUP BY vlocity_cmt__QuoteMemberId__c]) members.add((Id) ar.get('m'));
        Set<Id> groupsWithLines = new Set<Id>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c]) groupsWithLines.add((Id) ar.get('g'));
        Map<Id, Integer> groupSize = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupsWithLines GROUP BY vlocity_cmt__QuoteGroupId__c]) groupSize.put((Id) ar.get('g'), (Integer) ar.get('n'));
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupsWithLines]) members.add(m.Id);
        Integer slots = 0; List<Object> openSlots = new List<Object>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name, vlocity_cmt__ExpectedMemberCount__c FROM vlocity_cmt__QuoteGroup__c WHERE Id IN :groupsWithLines]) {
            Integer have = groupSize.containsKey(g.Id) ? groupSize.get(g.Id) : 0;
            Integer expected = g.vlocity_cmt__ExpectedMemberCount__c == null ? 0 : g.vlocity_cmt__ExpectedMemberCount__c.intValue();
            if (expected > have) { slots += expected - have; openSlots.add(new Map<String, Object>{ 'group' => g.Name, 'groupId' => g.Id, 'expected' => expected, 'locations' => have, 'openSlots' => expected - have }); }
        }
        Integer total = members.size() + slots + (independent > 0 ? 1 : 0);
        // what blocks it, and what is worth a look first
        List<Object> checks = new List<Object>();
        Integer lines = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null];
        Integer pending = [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ApprovalStatus__c = 'Pending'];
        Integer notChecked = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c = 'Location' AND (vlocity_cmt__AddressValidationResult__c = null OR vlocity_cmt__AddressValidationResult__c != 'Valid') AND (Id IN :members)];
        List<Order> master = [SELECT Id, OrderNumber, Status FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' ORDER BY CreatedDate DESC LIMIT 1];
        checks.add(new Map<String, Object>{ 'key' => 'lines', 'ok' => lines > 0, 'blocking' => true, 'text' => lines > 0 ? lines + ' lines on the quote' : 'The quote has no lines yet', 'fix' => 'summary' });
        checks.add(new Map<String, Object>{ 'key' => 'approvals', 'ok' => pending == 0, 'blocking' => true, 'text' => pending == 0 ? 'No discount awaiting approval' : pending + ' discount' + (pending == 1 ? ' is' : 's are') + ' awaiting approval', 'fix' => 'discounts' });
        checks.add(new Map<String, Object>{ 'key' => 'orders', 'ok' => master.isEmpty(), 'blocking' => true, 'text' => master.isEmpty() ? 'No final orders yet' : 'Final orders already exist (order ' + master[0].OrderNumber + ')', 'fix' => 'orders' });
        checks.add(new Map<String, Object>{ 'key' => 'addresses', 'ok' => notChecked == 0, 'blocking' => false, 'text' => notChecked == 0 ? 'Addresses checked' : notChecked + ' location' + (notChecked == 1 ? '' : 's') + ' to be ordered without a valid address check', 'fix' => 'locations' });
        checks.add(new Map<String, Object>{ 'key' => 'slots', 'ok' => slots == 0, 'blocking' => false, 'text' => slots == 0 ? 'No open slots in the quote groups' : slots + ' suborder' + (slots == 1 ? '' : 's') + ' for open slots (groups expecting more locations than they have)', 'fix' => 'locations' });
        Boolean ready = true;
        for (Object c : checks) { Map<String, Object> m = (Map<String, Object>) c; if (m.get('blocking') == true && m.get('ok') != true) ready = false; }
        return new Map<String, Object>{ 'suborders' => total, 'forLocations' => members.size(), 'openSlots' => slots, 'independent' => independent > 0 ? 1 : 0,
            'openSlotGroups' => openSlots, 'checks' => checks, 'ready' => ready, 'masterOrderId' => master.isEmpty() ? null : master[0].Id };
    }

    public static Map<String, Object> createFinalOrders(String quoteId) {
        Map<String, Object> pv = orderPreview(quoteId);
        if (pv.get('ready') != true) {
            List<String> why = new List<String>();
            for (Object c : (List<Object>) pv.get('checks')) { Map<String, Object> m = (Map<String, Object>) c; if (m.get('blocking') == true && m.get('ok') != true) why.add(String.valueOf(m.get('text'))); }
            throw new SetupException('Final orders cannot be created yet: ' + String.join(why, '; ') + '.');
        }
        Quote q = [SELECT Id, AccountId, vlocity_cmt__DefaultBillingAccountId__c, vlocity_cmt__DefaultServiceAccountId__c FROM Quote WHERE Id = :quoteId];
        Object out;
        if (useEsm) out = vlocity_cmt.IntegrationProcedureService.runIntegrationService('b2bExpress_SalesOrder', new Map<String, Object>{ 'Quote' => new Map<String, Object>{
            'Id' => q.Id, 'AccountId' => q.AccountId, 'vlocity_cmt__DefaultBillingAccountId__c' => q.vlocity_cmt__DefaultBillingAccountId__c, 'vlocity_cmt__DefaultServiceAccountId__c' => q.vlocity_cmt__DefaultServiceAccountId__c } }, new Map<String, Object>());
        else {
            // unit tests only: b2bExpress_SalesOrder cannot run in tests
            Map<String, Schema.RecordTypeInfo> rts = Schema.SObjectType.Order.getRecordTypeInfosByDeveloperName();
            Order o = new Order(AccountId = q.AccountId, EffectiveDate = Date.today(), Status = 'Draft', vlocity_cmt__QuoteId__c = q.Id);
            if (rts.containsKey('MasterOrder')) o.RecordTypeId = rts.get('MasterOrder').getRecordTypeId();
            insert o;
            out = new Map<String, Object>{ 'MasterOrderId' => o.Id };
        }
        String masterId = out instanceof Map<String, Object> ? (String) ((Map<String, Object>) out).get('MasterOrderId') : null;
        if (String.isBlank(masterId)) throw new SetupException('ESM did not create the primary order: ' + JSON.serialize(out).left(300));
        return new Map<String, Object>{ 'masterOrderId' => masterId, 'expectedSuborders' => pv.get('suborders') };
    }

    // ------------------------------------------------------------------ submit suborders
    @TestVisible static Map<String, Object> mockAsyncStart;
    /** ESM submits only suborders that are Ready To Submit (b2bExpress_subOrderConfigData); the others are left as they are. */
    public static Map<String, Object> submitSuborders(Map<String, Object> b) {
        String quoteId = str(b, 'quoteId');
        List<Order> master = [SELECT Id FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' ORDER BY CreatedDate DESC LIMIT 1];
        if (master.isEmpty()) throw new SetupException('This quote has no final orders yet.');
        Set<String> wanted = new Set<String>();
        if (b.get('orderIds') instanceof List<Object>) for (Object o : (List<Object>) b.get('orderIds')) wanted.add(String.valueOf(o));
        List<String> ids = new List<String>();
        for (Order o : [SELECT Id FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master[0].Id AND vlocity_cmt__OrderStatus__c = 'Ready To Submit' ORDER BY OrderNumber LIMIT 10000])
            if (wanted.isEmpty() || wanted.contains(String.valueOf(o.Id)) || wanted.contains(String.valueOf(o.Id).left(15))) ids.add(o.Id);
        if (ids.isEmpty()) throw new SetupException('No suborders to submit: ESM submits only suborders that are Ready To Submit.');
        if (ids.size() == 1) {
            Map<String, Object> r = ip('b2bExpress_SubmitSubOrder', new Map<String, Object>{ 'ContextId' => ids[0] });
            Order o = [SELECT OrderNumber, Status, vlocity_cmt__OrderStatus__c FROM Order WHERE Id = :ids[0]];
            String st = String.isBlank(o.vlocity_cmt__OrderStatus__c) ? o.Status : o.vlocity_cmt__OrderStatus__c;
            String msg = st == 'Ready To Submit' ? firstMessage(r) : null;
            if (msg != null) msg = 'ESM could not submit order ' + o.OrderNumber + ': ' + msg;
            return new Map<String, Object>{ 'done' => true, 'total' => 1, 'submitted' => st == 'Ready To Submit' ? 0 : 1, 'failed' => st == 'Ready To Submit' ? 1 : 0, 'status' => st,
                'message' => msg == null && st == 'Ready To Submit' ? 'ESM did not submit order ' + o.OrderNumber + '.' : msg };
        }
        Map<String, Object> input = new Map<String, Object>{
            'additionalData' => new Map<String, Object>{ 'cartId' => master[0].Id, 'userID' => UserInfo.getUserId() },
            'asyncProcessName' => 'Submit suborders of ' + master[0].Id, 'itemsToProcessList' => ids,
            'referenceId' => master[0].Id + '_submit_' + String.valueOf(System.currentTimeMillis()),
            'asyncProcessSteps' => new List<Object>{ new Map<String, Object>{ 'stepName' => 'Submit Suborders', 'asyncJobDetails' => new Map<String, Object>{
                'executeProcess' => new Map<String, Object>{ 'asyncJobNumberOfRetriesOnFail' => 0, 'executeAsyncJobsInSequence' => true,
                    'itemsToProcessPerAsyncJob' => 1, 'name' => 'b2bExpress_BulkSubmitSubOrdersExecuteProcess', 'type' => 'Integration Procedure' },
                'finishProcess' => new Map<String, Object>{ 'name' => 'b2bExpress_BulkSubmitSubOrdersAsyncJobFinish', 'type' => 'Integration Procedure' } } } }
        };
        Map<String, Object> out = new Map<String, Object>();
        if (mockAsyncStart != null) out = mockAsyncStart;
        else ((vlocity_cmt.VlocityOpenInterface) Type.forName('vlocity_cmt', 'VOIAsyncProcess').newInstance()).invokeMethod('startAsyncJob', input, out, new Map<String, Object>());
        if (out.get('asyncProcessId') == null) throw new SetupException('ESM did not start submitting the suborders: ' + String.valueOf(out.get('statusMessage')));
        return new Map<String, Object>{ 'done' => false, 'jobId' => out.get('asyncProcessId'), 'total' => ids.size() };
    }
    /** the first error or warning message in an ESM procedure's response, if any */
    static String firstMessage(Object r) {
        String j = JSON.serialize(r);
        Matcher m = Pattern.compile('"(?:message|error)"\\s*:\\s*"([^"]{3,300})"').matcher(j);
        while (m.find()) if (!m.group(1).containsIgnoreCase('success')) return m.group(1);
        return null;
    }

    public static Map<String, Object> orders(String quoteId, String pageText, String search, String groupId, String status) {
        return orders(quoteId, new Map<String, String>{ 'page' => pageText, 'search' => search, 'statuses' => status });
    }

    static Set<String> csv(String v) { Set<String> s = new Set<String>(); if (String.isNotBlank(v)) for (String x : v.split(',')) if (String.isNotBlank(x)) s.add(x.trim()); return s; }
    static void bump(Map<String, Integer> m, String k) { if (k == null) return; m.put(k, (m.containsKey(k) ? m.get(k) : 0) + 1); }

    /** The primary order and its suborders, with counts for the filters (status, kind, city, product) taken over all suborders. */
    public static Map<String, Object> orders(String quoteId, Map<String, String> p) {
        if (String.isBlank(quoteId)) throw new SetupException('No quote.');
        List<Order> master = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, CreatedDate FROM Order
                              WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' ORDER BY CreatedDate DESC LIMIT 1];
        if (master.isEmpty()) return new Map<String, Object>{ 'master' => null, 'suborders' => new List<Object>(), 'total' => 0, 'preview' => orderPreview(quoteId) };
        Map<Id, vlocity_cmt__QuoteMember__c> byAccount = new Map<Id, vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__Title__c, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__ServiceAccountId__c
                                              FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceAccountId__c != null LIMIT 20000])
            byAccount.put(m.vlocity_cmt__ServiceAccountId__c, m);
        List<Order> subs = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__FulfilmentStatus__c, vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultServiceAccountId__r.Name,
                                   vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__RecurringTotal__c, vlocity_cmt__OneTimeTotal__c, CreatedDate
                            FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master[0].Id ORDER BY OrderNumber LIMIT 20000];
        Map<Id, Integer> items = new Map<Id, Integer>();
        Map<Id, Set<String>> prods = new Map<Id, Set<String>>();
        for (OrderItem oi : [SELECT OrderId, Product2.Name FROM OrderItem WHERE Order.vlocity_cmt__ParentOrderId__c = :master[0].Id AND vlocity_cmt__ParentItemId__c = null LIMIT 50000]) {
            items.put(oi.OrderId, (items.containsKey(oi.OrderId) ? items.get(oi.OrderId) : 0) + 1);
            if (!prods.containsKey(oi.OrderId)) prods.put(oi.OrderId, new Set<String>());
            if (oi.Product2 != null) prods.get(oi.OrderId).add(oi.Product2.Name);
        }
        Set<String> fStatus = csv(p.get('statuses')), fKind = csv(p.get('kinds')), fCity = csv(p.get('cities')), fProd = csv(p.get('products'));
        String s = String.isBlank(p.get('search')) ? null : p.get('search').trim().toLowerCase();
        Map<String, Integer> byStatus = new Map<String, Integer>(), byCity = new Map<String, Integer>(), byProduct = new Map<String, Integer>();
        Map<String, Integer> byKind = new Map<String, Integer>{ 'location' => 0, 'openSlot' => 0, 'independent' => 0 };
        Decimal rec = 0, ot = 0, fRec = 0, fOt = 0;
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (Order o : subs) {
            vlocity_cmt__QuoteMember__c m = byAccount.get(o.vlocity_cmt__DefaultServiceAccountId__c);
            String kind = m != null ? 'location' : (items.containsKey(o.Id) && o.vlocity_cmt__DefaultServiceAccountId__r != null && o.vlocity_cmt__DefaultServiceAccountId__r.Name != null && !o.vlocity_cmt__DefaultServiceAccountId__r.Name.startsWith('Open') ? 'independent' : 'openSlot');
            String st = String.isBlank(o.vlocity_cmt__OrderStatus__c) ? o.Status : o.vlocity_cmt__OrderStatus__c;
            String city = m == null ? null : m.vlocity_cmt__City__c;
            List<String> pl = prods.containsKey(o.Id) ? new List<String>(prods.get(o.Id)) : new List<String>();
            pl.sort();
            Decimal mo = amt(o.vlocity_cmt__EffectiveRecurringTotal__c, o.vlocity_cmt__RecurringTotal__c), one = amt(o.vlocity_cmt__EffectiveOneTimeTotal__c, o.vlocity_cmt__OneTimeTotal__c);
            bump(byStatus, st); bump(byKind, kind); bump(byCity, city); for (String x : pl) bump(byProduct, x);
            rec += mo; ot += one;
            String label = m != null ? EsmCartApi.siteName(m) : (o.vlocity_cmt__DefaultServiceAccountId__r == null ? 'Suborder' : o.vlocity_cmt__DefaultServiceAccountId__r.Name);
            if (!fStatus.isEmpty() && !fStatus.contains(st)) continue;
            if (!fKind.isEmpty() && !fKind.contains(kind)) continue;
            if (!fCity.isEmpty() && (city == null || !fCity.contains(city))) continue;
            if (!fProd.isEmpty()) { Boolean hasProd = false; for (String x : pl) if (fProd.contains(x)) hasProd = true; if (!hasProd) continue; }
            if (s != null && !(label + ' ' + o.OrderNumber + ' ' + String.join(pl, ' ') + ' ' + (m == null ? '' : m.vlocity_cmt__City__c + ' ' + m.vlocity_cmt__PostalCode__c)).toLowerCase().contains(s)) continue;
            fRec += mo; fOt += one;
            rows.add(new Map<String, Object>{ 'id' => o.Id, 'number' => o.OrderNumber, 'label' => label, 'kind' => kind, 'city' => city, 'postcode' => m == null ? null : m.vlocity_cmt__PostalCode__c,
                'status' => st, 'fulfilment' => o.vlocity_cmt__FulfilmentStatus__c, 'lines' => items.containsKey(o.Id) ? items.get(o.Id) : 0, 'products' => pl, 'monthly' => mo, 'oneTime' => one });
        }
        String sortBy = String.isBlank(p.get('sort')) ? 'number' : p.get('sort');
        if (sortBy != 'number') {
            List<Map<String, Object>> sorted = new List<Map<String, Object>>();
            List<String> keys = new List<String>(); Map<String, List<Map<String, Object>>> byKey = new Map<String, List<Map<String, Object>>>();
            for (Map<String, Object> r : rows) {
                Object v = sortBy == 'monthly' ? (Object) (1000000000 - ((Decimal) r.get('monthly')).setScale(2)).toPlainString().leftPad(16, '0') : r.get(sortBy == 'city' ? 'city' : sortBy == 'status' ? 'status' : 'label');
                String k = (v == null ? '~' : String.valueOf(v).toLowerCase()) + '|' + r.get('number');
                keys.add(k); byKey.put(k, new List<Map<String, Object>>{ r });
            }
            keys.sort();
            for (String k : keys) sorted.addAll(byKey.get(k));
            rows = sorted;
        }
        Integer size = p.get('pageSize') == 'all' ? 5000 : 50;
        Integer pageNo = String.isBlank(p.get('page')) ? 1 : Integer.valueOf(p.get('page'));
        List<Object> pageRows = new List<Object>();
        for (Integer k = (pageNo - 1) * size; k < Math.min(rows.size(), pageNo * size); k++) pageRows.add(rows[k]);
        Map<String, Object> pv = orderPreview(quoteId);
        return new Map<String, Object>{
            'master' => new Map<String, Object>{ 'id' => master[0].Id, 'number' => master[0].OrderNumber, 'status' => String.isBlank(master[0].vlocity_cmt__OrderStatus__c) ? master[0].Status : master[0].vlocity_cmt__OrderStatus__c, 'created' => master[0].CreatedDate },
            'suborders' => pageRows, 'total' => rows.size(), 'all' => subs.size(), 'expected' => pv.get('suborders'), 'byStatus' => byStatus, 'byKind' => byKind, 'byCity' => byCity, 'byProduct' => byProduct,
            'monthly' => rec.setScale(2), 'oneTime' => ot.setScale(2), 'filteredMonthly' => fRec.setScale(2), 'filteredOneTime' => fOt.setScale(2), 'page' => pageNo, 'pageSize' => size };
    }

    static String str(Map<String, Object> m, String k) { Object v = m == null ? null : m.get(k); return v == null ? '' : String.valueOf(v).trim(); }
}
