/**
 * Coworker action (read only): prepares a new deal - finds the customer and its open opportunities and fills in New deal
 * (customer, the opportunity or a new one, the quote name). The user checks it and clicks Create quote.
 */
public with sharing class EsmCw_StartDeal {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Customer name or words of it. Empty for the customer of the open quote.') public String accountName;
        @InvocableVariable(description='Existing opportunity to use, words of its name.') public String opportunityName;
        @InvocableVariable(description='Name for a new opportunity, when the user wants a new one.') public String newOpportunityName;
        @InvocableVariable(description='Quote name, when the user gave one.') public String quoteName;
    }
    public class Output { @InvocableVariable(description='The customer found, its open opportunities, and what New deal is filled in with.') public String deal; }

    @InvocableMethod(label='ESM Coworker: Start New Deal' description='Finds the customer and its open opportunities and offers New deal filled in; the user creates the quote.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try { o.deal = describe(i); } catch (Exception e) { o.deal = 'Could not prepare the deal: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    /** Start page: when the agent did not prepare it, the card is prepared here for the customer named in the request or the attached document. */
    public static String ensureCard(Id requestId) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        for (Object o : EsmCoworkerStore.proposals(r)) if (((Map<String, Object>) o).get('kind') == 'screen') return null;
        Map<String, Object> ctx = EsmCoworkerStore.context(r);
        String text = ((r.Request_Text__c == null ? '' : r.Request_Text__c) + ' ' + (ctx.get('documentText') == null ? '' : String.valueOf(ctx.get('documentText')))).toLowerCase();
        String best = customerIn(text);
        if (best == null) return null;
        Input i = new Input(); i.requestId = r.Id; i.accountName = best;
        return describe(i);
    }

    /** The customer named in a text: the longest account name (with opportunities) found in it, or its first two words. */
    @TestVisible static String customerIn(String text) {
        String best = null;
        for (Account a : [SELECT Name FROM Account WHERE Id IN (SELECT AccountId FROM Opportunity) ORDER BY LastModifiedDate DESC LIMIT 2000]) {
            String n = a.Name.toLowerCase(); List<String> w = n.split('\\s+');
            String two = w.size() >= 2 ? w[0] + ' ' + w[1] : null;
            Boolean hit = n.length() >= 4 && text.contains(n) || (two != null && two.length() >= 8 && text.contains(two));
            if (hit && (best == null || a.Name.length() > best.length())) best = a.Name;
        }
        return best;
    }

    public static String describe(Input i) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
        String name = i.accountName;
        if (String.isBlank(name) && r.Quote__c == null) return 'The customer is not known yet: ask which customer the Enterprise Quote is for.';
        if (String.isBlank(name)) { Quote q = [SELECT Account.Name, Opportunity.Account.Name FROM Quote WHERE Id = :r.Quote__c]; name = q.Account != null ? q.Account.Name : q.Opportunity.Account.Name; }
        List<Object> hits = (List<Object>) EsmQuoteSetup.accounts(name).get('accounts');
        if (hits.isEmpty()) return 'No customer matches "' + name + '". Ask for the customer name as it is in Salesforce.';
        if (hits.size() > 1) {
            Map<String, Object> exact = null;
            for (Object o : hits) if (String.valueOf(((Map<String, Object>) o).get('name')).equalsIgnoreCase(name.trim())) exact = (Map<String, Object>) o;
            if (exact == null) {
                List<String> ns = new List<String>(); for (Object o : hits) ns.add(String.valueOf(((Map<String, Object>) o).get('name')));
                return 'Several customers match "' + name + '": ' + String.join(ns, '; ') + '. Ask which one.';
            }
            hits = new List<Object>{ exact };
        }
        Map<String, Object> a = (Map<String, Object>) hits[0];
        // "on a new opportunity": a new one, named after the request when it gives a name, else after the customer
        if (Pattern.compile('(?i)\\bnew opportunit').matcher(r.Request_Text__c == null ? '' : r.Request_Text__c).find() && String.isBlank(i.newOpportunityName)) {
            Matcher m = Pattern.compile('(?i)new opportunity (?:called|named) ["“]?([^"”.,\\n]{3,80})').matcher(r.Request_Text__c == null ? '' : r.Request_Text__c);
            i.newOpportunityName = m.find() ? m.group(1).trim() : a.get('name') + ' – new opportunity';
        }

        List<Object> opps = (List<Object>) EsmQuoteSetup.opportunities(String.valueOf(a.get('id'))).get('opportunities');
        List<String> oppNames = new List<String>(); String chosen = null;
        for (Object o : opps) {
            Map<String, Object> op = (Map<String, Object>) o; String n = String.valueOf(op.get('name'));
            oppNames.add(n + ' (' + op.get('stage') + ', ' + op.get('quotes') + ' quotes)');
            if (String.isNotBlank(i.opportunityName) && n.toLowerCase().contains(i.opportunityName.trim().toLowerCase())) chosen = n;
        }
        if (chosen == null && opps.size() == 1 && String.isBlank(i.newOpportunityName)) chosen = String.valueOf(((Map<String, Object>) opps[0]).get('name'));
        Map<String, Object> prefill = new Map<String, Object>{ 'accountName' => a.get('name') };
        if (chosen != null) prefill.put('opportunityName', chosen);
        if (String.isNotBlank(i.newOpportunityName)) prefill.put('newOpportunityName', i.newOpportunityName.trim());
        if (String.isNotBlank(i.quoteName)) prefill.put('quoteName', i.quoteName.trim());
        List<String> facts = new List<String>{ 'Customer: ' + a.get('name') };
        facts.add(chosen != null ? 'Opportunity: ' + chosen + (opps.size() == 1 ? ' (or a new one)' : '') : String.isNotBlank(i.newOpportunityName) ? 'New opportunity: ' + i.newOpportunityName.trim() : opps.isEmpty() ? 'New opportunity' : 'Opportunity: pick one of ' + opps.size() + ' open, or a new one');
        if (String.isNotBlank(i.quoteName)) facts.add('Quote: ' + i.quoteName.trim());
        EsmCw_OpenScreen.card(r, 'Create Enterprise Quote', facts, new Map<String, Object>{ 'screen' => 'newDeal', 'prefill' => prefill });
        String file = r.Quote__c == null ? (String) EsmCoworkerStore.context(r).get('fileName') : null;
        return a.get('name') + ' has ' + a.get('quotes') + ' quote' + (a.get('quotes') == 1 ? '' : 's') + ' and ' + (oppNames.isEmpty() ? 'no open opportunity' : 'open opportunit' + (oppNames.size() == 1 ? 'y ' : 'ies ') + String.join(oppNames, '; ')) + '. '
            + 'The card fills in Create Enterprise Quote' + (chosen != null ? ' with ' + chosen : '') + (r.Quote__c == null ? '' : ' on the start page (it leaves this quote)') + ': check it and click Create quote. '
            + 'The new quote opens on the Location tab' + (file != null ? ', and I sort the sites in ' + file + ' into a plan card there for you to apply.' : ', ready for its sites.');
    }
}