/**
 * Starting a deal in the new ESM experience, as the signed-in user:
 *   GET  /esmquote/v1/accounts?search=        business accounts with their number of quotes
 *   GET  /esmquote/v1/opportunities?accountId= open opportunities of the account
 *   GET  /esmquote/v1/pricelists               active price lists (B2B Pricelist first)
 *   POST /esmquote/v1/createquote              {accountId, opportunityId | newOpportunity{name, closeDate, stage}, quoteName, priceListId}
*   GET  /esmquote/v1/orderpreview?quoteId=    what Create Final Orders will create, and what blocks it
 *   POST /esmquote/v1/createfinalorders        {quoteId}: ESM's standard final-order procedure (primary order, then suborders in the background)
 *   GET  /esmquote/v1/orders?quoteId=&page=&search=&groupId=&status=   the primary order and its suborders, by quote group and location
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
            else if (a == 'orders') out = orders(p.get('quoteId'), p.get('page'), p.get('search'), p.get('groupId'), p.get('status'));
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
        for (Opportunity o : [SELECT Id, Name, StageName, CloseDate, Amount, (SELECT Id FROM Quotes) FROM Opportunity WHERE AccountId = :accountId AND IsClosed = false ORDER BY CloseDate LIMIT 50])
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
        if (String.isBlank(oppId)) {
            Map<String, Object> no = b.get('newOpportunity') instanceof Map<String, Object> ? (Map<String, Object>) b.get('newOpportunity') : null;
            if (no == null || String.isBlank(str(no, 'name'))) throw new SetupException('Choose an opportunity, or give the new one a name.');
            Date close = String.isBlank(str(no, 'closeDate')) ? Date.today().addDays(90) : Date.valueOf(str(no, 'closeDate'));
            Opportunity o = new Opportunity(Name = str(no, 'name'), AccountId = accountId, CloseDate = close, StageName = String.isBlank(str(no, 'stage')) ? 'Prospecting' : str(no, 'stage'), Pricebook2Id = pricebook);
            insert o;
            oppId = o.Id; newOpp = true;
        } else {
            Opportunity o = [SELECT Id, AccountId, IsClosed FROM Opportunity WHERE Id = :oppId];
            if (o.AccountId != accountId) throw new SetupException('That opportunity belongs to another account.');
            if (o.IsClosed) throw new SetupException('That opportunity is closed.');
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

        // quote groups: existing ones by id or name, new ones created
        Map<String, Id> groupByName = new Map<String, Id>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId]) groupByName.put(g.Name.toLowerCase(), g.Id);
        List<vlocity_cmt__QuoteGroup__c> newGroups = new List<vlocity_cmt__QuoteGroup__c>();
        Set<String> wanted = new Set<String>();
        for (Object o : rows) {
            Map<String, Object> r = (Map<String, Object>) o;
            String gn = str(r, 'groupName');
            if (String.isBlank(str(r, 'groupId')) && String.isNotBlank(gn) && !groupByName.containsKey(gn.toLowerCase()) && wanted.add(gn.toLowerCase()))
                newGroups.add(new vlocity_cmt__QuoteGroup__c(Name = gn.left(80), vlocity_cmt__QuoteId__c = quoteId, vlocity_cmt__MemberType__c = str(r, 'type') == 'Subscriber' ? 'Subscriber' : 'Location'));
        }
        if (!newGroups.isEmpty()) { insert newGroups; for (vlocity_cmt__QuoteGroup__c g : newGroups) groupByName.put(g.Name.toLowerCase(), g.Id); }

        // existing names: never add the same location twice
        Set<String> existing = new Set<String>();
        List<String> names = new List<String>();
        for (Object o : rows) if (String.isNotBlank(str((Map<String, Object>) o, 'name'))) names.add(str((Map<String, Object>) o, 'name'));
        for (vlocity_cmt__QuoteMember__c m : [SELECT Name FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name IN :names]) existing.add(m.Name.toLowerCase());

        List<Map<String, Object>> toCreate = new List<Map<String, Object>>();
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
            Id gid = String.isNotBlank(str(r, 'groupId')) ? (Id) str(r, 'groupId') : (String.isBlank(str(r, 'groupName')) ? null : groupByName.get(str(r, 'groupName').toLowerCase()));
            Map<String, Object> m = new Map<String, Object>{ 'Name' => nm.left(80), 'vlocity_cmt__MemberType__c' => type };
            if (type == 'Location') {
                m.put('vlocity_cmt__StreetAddress__c', str(r, 'street')); m.put('vlocity_cmt__City__c', str(r, 'city'));
                m.put('vlocity_cmt__PostalCode__c', str(r, 'postcode')); m.put('vlocity_cmt__State__c', str(r, 'state'));
                m.put('vlocity_cmt__Country__c', String.isBlank(str(r, 'country')) ? 'United Kingdom' : str(r, 'country'));
            } else {
                m.put('vlocity_cmt__FirstName__c', str(r, 'firstName')); m.put('vlocity_cmt__LastName__c', str(r, 'lastName'));
                m.put('vlocity_cmt__Email__c', str(r, 'email')); m.put('vlocity_cmt__MSISDN__c', str(r, 'phone'));
            }
            if (gid != null) m.put('vlocity_cmt__QuoteGroupId__c', gid);
            toCreate.add(m);
        }
        List<Id> createdIds = create(quoteId, toCreate);

        // group counts, and ESM's address check on new locations
        Set<Id> touched = new Set<Id>(groupByName.values());
        List<vlocity_cmt__QuoteGroup__c> counts = new List<vlocity_cmt__QuoteGroup__c>();
        for (AggregateResult ar : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :touched GROUP BY vlocity_cmt__QuoteGroupId__c])
            counts.add(new vlocity_cmt__QuoteGroup__c(Id = (Id) ar.get('g'), vlocity_cmt__MemberCount__c = (Integer) ar.get('n')));
        if (!counts.isEmpty()) update counts;
        String addressCheck = 'not needed';
        List<Object> locIds = new List<Object>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE Id IN :createdIds AND vlocity_cmt__MemberType__c = 'Location']) locIds.add(new Map<String, Object>{ 'Id' => m.Id });
        if (!locIds.isEmpty()) {
            if (!useEsm) addressCheck = 'requested';
            else try { vlocity_cmt.IntegrationProcedureService.runIntegrationService('ESM_AddressValidation', new Map<String, Object>{ 'memberIds' => locIds }, new Map<String, Object>()); addressCheck = 'requested'; }
            catch (Exception e) { addressCheck = 'not available: ' + e.getMessage().left(120); }
        }
        return new Map<String, Object>{ 'added' => createdIds.size(), 'memberIds' => createdIds, 'skipped' => skipped, 'groupsCreated' => newGroups.size(), 'addressCheck' => addressCheck };
    }

    /** ESM's standard create-members action (in the org), then each new member is matched back by name or by street and postcode (ESM may name it after the address) and named as given. */
    static List<Id> create(String quoteId, List<Map<String, Object>> toCreate) {
        if (toCreate.isEmpty()) return new List<Id>();
        Datetime since = System.now().addSeconds(-5);
        if (useEsm) {
            Invocable.Action a = Invocable.Action.createCustomAction('apex', 'vlocity_cmt__B2BCmexCreateQuoteMembersInvocable');
            a.setInvocationParameter('quoteId', quoteId);
            a.setInvocationParameter('members', JSON.serialize(toCreate));
            a.setInvocationParameter('checkDuplicate', true);
            a.setInvocationParameter('duplicateCheckFields', new List<String>{ 'Name' });
            Invocable.Action.Result r = a.invoke()[0];
            if (!r.isSuccess()) { List<String> errs = new List<String>(); for (Invocable.Action.Error e : r.getErrors()) errs.add(e.getMessage()); throw new SetupException(String.join(errs, '; ')); }
        } else {
            List<vlocity_cmt__QuoteMember__c> ms = new List<vlocity_cmt__QuoteMember__c>();
            for (Map<String, Object> m : toCreate) {
                vlocity_cmt__QuoteMember__c qm = new vlocity_cmt__QuoteMember__c(vlocity_cmt__QuoteId__c = quoteId);
                for (String k : m.keySet()) qm.put(k, m.get(k));
                ms.add(qm);
            }
            insert ms;
        }
        // match back; remove copies ESM may create for the same address; restore the names given
        Map<String, vlocity_cmt__QuoteMember__c> byName = new Map<String, vlocity_cmt__QuoteMember__c>(), byAddress = new Map<String, vlocity_cmt__QuoteMember__c>();
        List<vlocity_cmt__QuoteMember__c> dupes = new List<vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c, vlocity_cmt__MemberType__c FROM vlocity_cmt__QuoteMember__c
                                              WHERE vlocity_cmt__QuoteId__c = :quoteId AND CreatedDate >= :since ORDER BY CreatedDate, Id LIMIT 2000]) {
            String k = m.vlocity_cmt__MemberType__c == 'Location' ? (m.vlocity_cmt__StreetAddress__c + '|' + m.vlocity_cmt__PostalCode__c).toLowerCase() : 'n|' + m.Name.toLowerCase();
            if (byAddress.containsKey(k)) { dupes.add(m); continue; }
            byAddress.put(k, m); byName.put(m.Name.toLowerCase(), m);
        }
        if (!dupes.isEmpty()) delete dupes;
        List<Id> ids = new List<Id>();
        List<vlocity_cmt__QuoteMember__c> fix = new List<vlocity_cmt__QuoteMember__c>();
        for (Map<String, Object> m : toCreate) {
            String nm = String.valueOf(m.get('Name'));
            vlocity_cmt__QuoteMember__c found = byName.get(nm.toLowerCase());
            if (found == null && m.get('vlocity_cmt__MemberType__c') == 'Location') found = byAddress.get((m.get('vlocity_cmt__StreetAddress__c') + '|' + m.get('vlocity_cmt__PostalCode__c')).toLowerCase());
            if (found == null) continue;
            ids.add(found.Id);
            vlocity_cmt__QuoteMember__c u = new vlocity_cmt__QuoteMember__c(Id = found.Id);
            Boolean change = false;
            if (found.Name != nm) { u.Name = nm; change = true; }
            if (m.containsKey('vlocity_cmt__QuoteGroupId__c')) { u.vlocity_cmt__QuoteGroupId__c = (Id) String.valueOf(m.get('vlocity_cmt__QuoteGroupId__c')); change = true; }
            if (change) fix.add(u);
        }
        if (!fix.isEmpty()) update fix;
        return ids;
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

    public static Map<String, Object> orders(String quoteId, String pageText, String search, String groupId, String status) {
        if (String.isBlank(quoteId)) throw new SetupException('No quote.');
        List<Order> master = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, CreatedDate, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
                              FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'MasterOrder' ORDER BY CreatedDate DESC LIMIT 1];
        if (master.isEmpty()) return new Map<String, Object>{ 'master' => null, 'suborders' => new List<Object>(), 'total' => 0, 'preview' => orderPreview(quoteId) };
        // locations by their service account, and the quote's own service account for independent items
        Map<Id, vlocity_cmt__QuoteMember__c> byAccount = new Map<Id, vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__City__c, vlocity_cmt__PostalCode__c, vlocity_cmt__ServiceAccountId__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name
                                              FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceAccountId__c != null LIMIT 20000])
            byAccount.put(m.vlocity_cmt__ServiceAccountId__c, m);
        List<Order> subs = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__FulfilmentStatus__c, vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultServiceAccountId__r.Name,
                                   vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, CreatedDate
                            FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master[0].Id ORDER BY OrderNumber LIMIT 20000];
        Map<Id, Integer> items = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT OrderId o, COUNT(Id) n FROM OrderItem WHERE Order.vlocity_cmt__ParentOrderId__c = :master[0].Id AND vlocity_cmt__ParentItemId__c = null GROUP BY OrderId]) items.put((Id) ar.get('o'), (Integer) ar.get('n'));
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        Map<String, Integer> byStatus = new Map<String, Integer>(); Map<String, Integer> byKind = new Map<String, Integer>{ 'location' => 0, 'openSlot' => 0, 'independent' => 0 };
        Decimal rec = 0, ot = 0;
        String s = String.isBlank(search) ? null : search.trim().toLowerCase();
        for (Order o : subs) {
            vlocity_cmt__QuoteMember__c m = byAccount.get(o.vlocity_cmt__DefaultServiceAccountId__c);
            String kind = m != null ? 'location' : (items.containsKey(o.Id) && o.vlocity_cmt__DefaultServiceAccountId__r != null && o.vlocity_cmt__DefaultServiceAccountId__r.Name != null && !o.vlocity_cmt__DefaultServiceAccountId__r.Name.startsWith('Open') ? 'independent' : 'openSlot');
            String st = String.isBlank(o.vlocity_cmt__OrderStatus__c) ? o.Status : o.vlocity_cmt__OrderStatus__c;
            byStatus.put(st, (byStatus.containsKey(st) ? byStatus.get(st) : 0) + 1);
            byKind.put(kind, byKind.get(kind) + 1);
            rec += o.vlocity_cmt__EffectiveRecurringTotal__c == null ? 0 : o.vlocity_cmt__EffectiveRecurringTotal__c;
            ot += o.vlocity_cmt__EffectiveOneTimeTotal__c == null ? 0 : o.vlocity_cmt__EffectiveOneTimeTotal__c;
            String label = m != null ? m.Name : (o.vlocity_cmt__DefaultServiceAccountId__r == null ? 'Suborder' : o.vlocity_cmt__DefaultServiceAccountId__r.Name);
            String grp = m != null && m.vlocity_cmt__QuoteGroupId__c != null ? m.vlocity_cmt__QuoteGroupId__r.Name : null;
            if (String.isNotBlank(groupId) && (m == null || String.valueOf(m.vlocity_cmt__QuoteGroupId__c) != groupId)) continue;
            if (String.isNotBlank(status) && st != status) continue;
            if (s != null && !(label + ' ' + o.OrderNumber + ' ' + (grp == null ? '' : grp) + ' ' + (m == null ? '' : m.vlocity_cmt__City__c + ' ' + m.vlocity_cmt__PostalCode__c)).toLowerCase().contains(s)) continue;
            rows.add(new Map<String, Object>{ 'id' => o.Id, 'number' => o.OrderNumber, 'label' => label, 'kind' => kind, 'group' => grp, 'groupId' => m == null ? null : m.vlocity_cmt__QuoteGroupId__c,
                'city' => m == null ? null : m.vlocity_cmt__City__c, 'postcode' => m == null ? null : m.vlocity_cmt__PostalCode__c, 'status' => st, 'fulfilment' => o.vlocity_cmt__FulfilmentStatus__c,
                'lines' => items.containsKey(o.Id) ? items.get(o.Id) : 0, 'monthly' => o.vlocity_cmt__EffectiveRecurringTotal__c, 'oneTime' => o.vlocity_cmt__EffectiveOneTimeTotal__c });
        }
        Integer pageNo = String.isBlank(pageText) ? 1 : Integer.valueOf(pageText), size = 50;
        List<Object> pageRows = new List<Object>();
        for (Integer k = (pageNo - 1) * size; k < Math.min(rows.size(), pageNo * size); k++) pageRows.add(rows[k]);
        Map<String, Object> pv = orderPreview(quoteId);
        return new Map<String, Object>{
            'master' => new Map<String, Object>{ 'id' => master[0].Id, 'number' => master[0].OrderNumber, 'status' => String.isBlank(master[0].vlocity_cmt__OrderStatus__c) ? master[0].Status : master[0].vlocity_cmt__OrderStatus__c, 'created' => master[0].CreatedDate },
            'suborders' => pageRows, 'total' => rows.size(), 'all' => subs.size(), 'expected' => pv.get('suborders'), 'byStatus' => byStatus, 'byKind' => byKind,
            'monthly' => rec.setScale(2), 'oneTime' => ot.setScale(2), 'page' => pageNo, 'pageSize' => size };
    }

    static String str(Map<String, Object> m, String k) { Object v = m == null ? null : m.get(k); return v == null ? '' : String.valueOf(v).trim(); }
}
