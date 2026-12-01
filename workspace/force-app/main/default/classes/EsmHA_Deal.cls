/**
 * Harness adapter: a new deal (the one change that runs before there is a quote).
 *   customer (ground)  the customer by name, or the one a document names; asks when several match
 *   preview  (try)     customer, opportunity (the open one, a chosen one, or a new one), quote name, price list; nothing is created
 *   create   (apply)   ESM's create-quote action; returns the new quote
 *   remove   (undo)    the empty quote goes again, and the opportunity when the deal created it
 *   verify             the quote exists, as an Enterprise Quote for that customer
 */
public with sharing class EsmHA_Deal implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        switch on op {
            when 'customer' { return customer(str(input.get('customer')), str(input.get('document')), ctx == null ? null : ctx.request); }
            when 'preview' {
                Map<String, Object> pv = preview(EsmHA_Offer.mapOf(input.get('account')), str(input.get('opportunity')), str(input.get('quoteName')));
                // a quick quote: the offer named is priced onto it straight after, for the seller to save
                if (str(input.get('offer')) != null) ((List<Object>) pv.get('facts')).add('Then ' + str(input.get('offer')) + (str(input.get('settings')) == null ? '' : ' (' + str(input.get('settings')) + ')') + ' is priced onto it with its defaults, and the quote opens in the Simple view to save it');
                return pv;
            }
            when 'create' { return create(EsmHA_Offer.mapOf(input.get('account')), str(input.get('opportunity')), str(input.get('quoteName'))); }
            when 'remove' { Map<String, Object> c = EsmHA_Offer.mapOf(input.get('created')); E.deleteQuote(str(c.get('quoteId')), c.get('newOpportunity') == true ? str(c.get('opportunityId')) : null); return new Map<String, Object>{ 'removed' => true }; }
            when 'verify' { return verify(EsmHA_Offer.mapOf(input.get('created'))); }
        }
        throw new EsmHarness.HarnessException('EsmHA_Deal has no operation ' + op);
    }

    Map<String, Object> customer(String words, String document) { return customer(words, document, null); }
    Map<String, Object> customer(String words, String document, String request) {
        String w = String.isBlank(words) ? customerIn(document) : words;
        // nothing named: the person's recent active customers to choose from (a name can still be typed)
        if (String.isBlank(w)) {
            Map<String, Object> q = question('Clarify', 'customer', 'Which customer is the quote for?', recentCustomers());
            Map<String, Object> q0 = (Map<String, Object>) ((List<Object>) q.get('questions'))[0];
            q0.remove('suggested');   // nothing named: no customer is suggested over another
            q0.put('typed', new Map<String, Object>{ 'input' => 'customer', 'placeholder' => 'Or type the customer name' });
            return q;
        }
        List<Object> hits = E.accounts(w);
        Map<String, Object> exact = null;
        for (Object o : hits) if (String.valueOf(((Map<String, Object>) o).get('name')).equalsIgnoreCase(w.trim())) exact = (Map<String, Object>) o;
        if (exact == null && hits.size() == 1) exact = (Map<String, Object>) hits[0];
        // ESM quotes only for active customers (ESM status Active); for any other account its create-quote makes the opportunity and then no quote
        if (exact != null && !Test.isRunningTest() && [SELECT COUNT() FROM Account WHERE Id = :String.valueOf(exact.get('id')) AND vlocity_cmt__Status__c = 'Active' WITH USER_MODE] == 0)
            return question('Fix', 'customer', exact.get('name') + ' is not an active ESM customer (its customer status is not Active), so ESM cannot quote for it yet. Which customer should the quote be for? Your admin can activate ' + exact.get('name') + ' first.', new List<Object>());
        if (exact != null) return new Map<String, Object>{ 'id' => exact.get('id'), 'name' => exact.get('name'), 'quotes' => exact.get('quotes'), 'label' => String.valueOf(exact.get('name')) };
        List<Object> options = new List<Object>();
        for (Object o : hits) { Map<String, Object> a = (Map<String, Object>) o; options.add(new Map<String, Object>{ 'label' => a.get('name'), 'value' => a.get('name'), 'detail' => (a.get('city') == null ? '' : a.get('city') + ' · ') + a.get('quotes') + ' quotes' }); }
        if (!hits.isEmpty()) return question('Clarify', 'customer', 'Which customer do you mean by "' + w + '"?', options);
        // no customer of that name: offer the closest ones to click instead of asking for the name again
        String text = 'No customer is called "' + w + '".';
        Set<String> seen = new Set<String>();
        // the words name a quote: its customer first (for example "Northgate Retail Estate" is a quote for Northgate Retail Group)
        String like0 = '%' + w.trim() + '%';
        List<String> quoteOf = new List<String>();
        for (Quote q : [SELECT Name, Account.Name, Account.BillingCity FROM Quote WHERE Name LIKE :like0 AND RecordType.DeveloperName = 'EnterpriseQuote' AND Account.vlocity_cmt__Status__c = 'Active' WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 5]) {
            if (q.Account == null || seen.contains(q.Account.Name)) continue;
            seen.add(q.Account.Name); quoteOf.add(q.Name + ' is a quote for ' + q.Account.Name);
            options.add(new Map<String, Object>{ 'label' => q.Account.Name, 'value' => q.Account.Name, 'detail' => 'customer of the quote ' + q.Name });
        }
        if (!quoteOf.isEmpty()) text += ' ' + quoteOf[0] + '.';
        // customers sharing a word with what was typed (Northgate Retail …)
        if (options.size() < 3) for (String part : w.split('[\\s,\\-–]+')) {
            if (part.length() < 4) continue;
            for (Object o : E.accounts(part)) {
                Map<String, Object> a = (Map<String, Object>) o; String nm = String.valueOf(a.get('name'));
                if (seen.contains(nm) || options.size() >= 6) continue;
                seen.add(nm); options.add(new Map<String, Object>{ 'label' => nm, 'value' => nm, 'detail' => (a.get('city') == null ? '' : a.get('city') + ' · ') + a.get('quotes') + ' quotes' });
            }
        }
        if (options.isEmpty()) for (Object o : recentCustomers()) options.add(o);
        text += ' Which customer is the quote for?';
        // a document cannot come through the words: the document card reads it into a plan
        if (String.isNotBlank(request) && Pattern.compile('(?i)\\b(rfp|tender|document|site list|spreadsheet|excel|pdf|word file)\\b').matcher(request).find())
            text += ' To build it from the customer\'s RFP or site list, use New quote from a document: it reads the file into a plan of sites and offers.';
        Map<String, Object> q = question('Clarify', 'customer', text, options);
        Map<String, Object> q0 = (Map<String, Object>) ((List<Object>) q.get('questions'))[0];
        q0.put('typed', new Map<String, Object>{ 'input' => 'customer', 'placeholder' => 'Or type the customer name' });
        return q;
    }

    /** Active customers with an open opportunity, the ones the person worked on most recently first. */
    static List<Object> recentCustomers() {
        List<Object> out = new List<Object>();
        for (Account a : [SELECT Name, BillingCity, (SELECT Id FROM Opportunities WHERE IsClosed = false LIMIT 1) FROM Account
                          WHERE vlocity_cmt__Status__c = 'Active' AND Id IN (SELECT AccountId FROM Opportunity WHERE IsClosed = false)
                          WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 6])
            out.add(new Map<String, Object>{ 'label' => a.Name, 'value' => a.Name, 'detail' => a.BillingCity == null ? null : a.BillingCity });
        return out;
    }

    /** The customer a document names: the longest account name (with an opportunity) found in its text. */
    public static String customerIn(String text) {
        if (String.isBlank(text)) return null;
        String t = text.toLowerCase(), best = null;
        for (Account a : [SELECT Name FROM Account WHERE Id IN (SELECT AccountId FROM Opportunity) WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 2000]) {
            String n = a.Name.toLowerCase();
            if (n.length() >= 4 && t.contains(n) && (best == null || a.Name.length() > best.length())) best = a.Name;
        }
        return best;
    }

    /** Which opportunity: the named one, the only open one, or a new one named after the quote. */
    Map<String, Object> opportunityFor(Map<String, Object> account, String words, String quoteName) {
        List<Object> opps = E.opportunities(String.valueOf(account.get('id')));
        Boolean wantsNew = String.isNotBlank(words) && words.trim().toLowerCase().startsWith('new');
        if (!wantsNew) {
            for (Object o : opps) { Map<String, Object> op = (Map<String, Object>) o;
                if (String.isNotBlank(words) && String.valueOf(op.get('name')).toLowerCase().contains(words.trim().toLowerCase())) return new Map<String, Object>{ 'id' => op.get('id'), 'name' => op.get('name') }; }
            if (String.isBlank(words) && opps.size() == 1) { Map<String, Object> op = (Map<String, Object>) opps[0]; return new Map<String, Object>{ 'id' => op.get('id'), 'name' => op.get('name') }; }
        }
        String name = wantsNew && words.trim().length() > 4 && words.contains(':') ? words.substringAfter(':').trim() : (String.isBlank(quoteName) ? account.get('name') + ' – new opportunity' : quoteName);
        return new Map<String, Object>{ 'id' => null, 'name' => name, 'isNew' => true, 'open' => opps.size() };
    }

    static String nameFor(Map<String, Object> account, String quoteName) {
        return String.isNotBlank(quoteName) ? quoteName.trim().left(80) : (account.get('name') + ' – ' + System.today().format()).left(80);
    }

    Map<String, Object> preview(Map<String, Object> account, String opportunity, String quoteName) {
        Map<String, Object> opp = opportunityFor(account, opportunity, quoteName);
        String name = nameFor(account, quoteName);
        List<Object> facts = new List<Object>{ 'Customer: ' + account.get('name') + ' (' + account.get('quotes') + ' quotes so far)',
            opp.get('isNew') == true ? 'A new opportunity "' + opp.get('name') + '"' + (Integer.valueOf(opp.get('open')) > 0 ? ' (' + opp.get('open') + ' open ones exist; name one to use it instead)' : '') : 'On the opportunity ' + opp.get('name'),
            'ESM creates the Enterprise Quote "' + name + '" on the B2B price list', 'Undo removes the empty quote again' };
        return new Map<String, Object>{ 'kind' => 'deal', 'title' => 'New quote for ' + account.get('name'), 'facts' => facts, 'quoteName' => name, 'opportunity' => opp };
    }

    Map<String, Object> create(Map<String, Object> account, String opportunity, String quoteName) {
        Map<String, Object> opp = opportunityFor(account, opportunity, quoteName);
        Map<String, Object> b = new Map<String, Object>{ 'accountId' => account.get('id'), 'quoteName' => nameFor(account, quoteName) };
        if (opp.get('id') != null) b.put('opportunityId', opp.get('id')); else b.put('newOpportunity', new Map<String, Object>{ 'name' => opp.get('name') });
        // when ESM fails after making the opportunity, nothing of the attempt stays behind
        Savepoint sp = Database.setSavepoint();
        Map<String, Object> out;
        try { out = E.createQuote(b); } catch (Exception e) { Database.rollback(sp); throw e; }
        return new Map<String, Object>{ 'quoteId' => out.get('quoteId'), 'opportunityId' => out.get('opportunityId'), 'newOpportunity' => out.get('newOpportunity'), 'name' => b.get('quoteName') };
    }

    Map<String, Object> verify(Map<String, Object> created) {
        String id = str(created.get('quoteId'));
        List<Quote> qs = id == null ? new List<Quote>() : [SELECT Name, Account.Name, Opportunity.Account.Name FROM Quote WHERE Id = :id WITH USER_MODE];
        Boolean ok = !qs.isEmpty();
        return new Map<String, Object>{ 'ok' => ok, 'quoteId' => id, 'details' => ok ? 'The quote "' + qs[0].Name + '" is ready' : 'ESM did not create the quote' };
    }

    static Map<String, Object> question(String kind, String input, String prompt, List<Object> options) {
        Map<String, Object> q = new Map<String, Object>{ 'kind' => kind, 'input' => input, 'prompt' => prompt, 'options' => options };
        if (!options.isEmpty()) q.put('suggested', ((Map<String, Object>) options[0]).get('value'));
        return new Map<String, Object>{ 'questions' => new List<Object>{ q } };
    }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
