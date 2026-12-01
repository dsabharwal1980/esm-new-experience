/**
 * A question none of the capabilities fits (other quotes, customers, the catalogue, templates, promotions, approvals, orders, how to):
 * answered from facts read from the org for the person (their quotes and what is around them), by the prompt template
 * ESM_Harness_Answer. It only answers: nothing is prepared or changed, and an answer the facts do not hold is said so.
 */
public with sharing class EsmHarnessGeneral {
    public static final String TEMPLATE = 'ESM_Harness_Answer';
    @TestVisible static String cannedAnswer;

    public static Map<String, Object> answer(String quoteId, String question) {
        String facts = facts(quoteId);
        String reply;
        try { reply = generate(question.left(2000), facts.left(28000)); }
        catch (Exception e) { reply = null; }
        if (String.isBlank(reply)) reply = 'I could not work that out just now. Ask about a quote (open it first), compare offers or templates, or ask what is waiting for you.';
        return new Map<String, Object>{ 'reply' => reply.trim().left(2000), 'answered' => true };
    }

    /** What the answer may use, as plain lines: the person's quotes, customers, approvals, orders, the catalogue, templates, promotions, the open quote, and what the workspace does. */
    @TestVisible static String facts(String quoteId) {
        List<String> out = new List<String>();
        out.add('Today: ' + Date.today().format() + '. The person: ' + UserInfo.getName() + '.');
        Boolean esm = Schema.getGlobalDescribe().containsKey('vlocity_cmt__QuoteMember__c');
        // the person's enterprise quotes
        try {
            String f = 'Id, Name, Status, Opportunity.Account.Name, Opportunity.CloseDate, ExpirationDate, LastModifiedDate' + (esm ? ', vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c' : '');
            List<Quote> qs = Database.query('SELECT ' + f + ' FROM Quote WHERE RecordType.DeveloperName = \'EnterpriseQuote\' AND (OwnerId = \'' + UserInfo.getUserId() + '\' OR CreatedById = \'' + UserInfo.getUserId() + '\') WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 40');
            Set<Id> ids = new Map<Id, Quote>(qs).keySet();
            Map<Id, Integer> sites = new Map<Id, Integer>(), orders = new Map<Id, Integer>(), pending = new Map<Id, Integer>();
            if (esm && !ids.isEmpty()) {
                for (AggregateResult a : Database.query('SELECT vlocity_cmt__QuoteId__c q, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c IN :ids WITH USER_MODE GROUP BY vlocity_cmt__QuoteId__c')) sites.put((Id) a.get('q'), (Integer) a.get('n'));
                for (AggregateResult a : Database.query('SELECT vlocity_cmt__QuoteId__c q, COUNT(Id) n FROM Order WHERE vlocity_cmt__QuoteId__c IN :ids WITH USER_MODE GROUP BY vlocity_cmt__QuoteId__c')) orders.put((Id) a.get('q'), (Integer) a.get('n'));
                for (AggregateResult a : Database.query('SELECT vlocity_cmt__QuoteId__c q, COUNT(Id) n FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c IN :ids AND vlocity_cmt__ApprovalStatus__c IN (\'Pending\', \'Submitted\') WITH USER_MODE GROUP BY vlocity_cmt__QuoteId__c')) pending.put((Id) a.get('q'), (Integer) a.get('n'));
            }
            // the figures worked out here, so the answer does not have to add up or read the table
            Decimal tm = 0, to = 0; List<String> waiting = new List<String>(), ordered = new List<String>();
            for (Quote q : qs) {
                if (esm) { tm += num(q.get('vlocity_cmt__EffectiveRecurringTotal__c')); to += num(q.get('vlocity_cmt__EffectiveOneTimeTotal__c')); }
                if (pending.containsKey(q.Id)) waiting.add(q.Name + ' (' + pending.get(q.Id) + ')');
                if (orders.containsKey(q.Id)) ordered.add(q.Name);
            }
            out.add('');
            out.add('Summary of their ' + qs.size() + ' quotes: total monthly ' + EsmHA_Offer.money(tm) + ', total one-time ' + EsmHA_Offer.money(to) + '.');
            out.add('Quotes with discounts awaiting approval: ' + (waiting.isEmpty() ? 'none' : String.join(waiting, ', ')) + '. Every other quote has none.');
            out.add('Quotes with orders created: ' + (ordered.isEmpty() ? 'none' : String.join(ordered, ', ')) + '.');
            out.add('');
            out.add('Their enterprise quotes (' + qs.size() + ', latest first): name | customer | status | monthly | one-time | sites | orders | discounts awaiting approval | close date | expires');
            for (Quote q : qs) out.add('- ' + q.Name + ' | ' + (q.Opportunity?.Account?.Name) + ' | ' + q.Status + ' | ' + (esm ? EsmHA_Offer.money(num(q.get('vlocity_cmt__EffectiveRecurringTotal__c'))) : '') + ' | ' + (esm ? EsmHA_Offer.money(num(q.get('vlocity_cmt__EffectiveOneTimeTotal__c'))) : '')
                + ' | ' + (sites.containsKey(q.Id) ? sites.get(q.Id) : 0) + ' | ' + (orders.containsKey(q.Id) ? orders.get(q.Id) : 0) + ' | ' + (pending.containsKey(q.Id) ? pending.get(q.Id) : 0)
                + ' | ' + (q.Opportunity?.CloseDate == null ? '' : q.Opportunity.CloseDate.format()) + ' | ' + (q.ExpirationDate == null ? '' : q.ExpirationDate.format()));
        } catch (Exception e) { out.add('(Quotes could not be read.)'); }
        // discounts waiting for the person to decide
        if (esm) try {
            List<vlocity_cmt__QuoteDiscount__c> ds = Database.query('SELECT Name, vlocity_cmt__QuoteId__r.Name FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__ApprovalStatus__c IN (\'Pending\', \'Submitted\') WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20');
            if (!ds.isEmpty()) { out.add(''); out.add('Discounts awaiting approval (all quotes they can see):'); for (vlocity_cmt__QuoteDiscount__c d : ds) out.add('- ' + d.Name + ' on ' + d.vlocity_cmt__QuoteId__r.Name); }
        } catch (Exception e) { }
        // the catalogue: offers
        try {
            List<Product2> ps = Database.query('SELECT Name, ProductCode, Family, Description FROM Product2 WHERE IsActive = true' + (esm ? ' AND vlocity_cmt__SpecificationType__c = \'Offer\'' : '') + ' WITH USER_MODE ORDER BY Name LIMIT 80');
            out.add(''); out.add('Offers in the catalogue (' + ps.size() + '): name | family | description');
            for (Product2 p : ps) out.add('- ' + p.Name + ' | ' + (p.Family == null ? '' : p.Family) + ' | ' + (p.Description == null ? '' : p.Description.abbreviate(140)));
        } catch (Exception e) { }
        String hostId = null;
        try { hostId = EsmHA_Answer.host(quoteId); } catch (Exception e) { }
        // approved cart templates and promotions
        if (hostId != null) try {
            List<Map<String, Object>> ts = EsmHarnessEsm.svc.templates(hostId, null);
            out.add(''); out.add('Approved cart templates (' + ts.size() + '): name | category | products | monthly | one-time (template prices per location)');
            for (Map<String, Object> t : ts) {
                List<String> names = new List<String>();
                if (t.get('products') instanceof List<Object>) for (Object p : (List<Object>) t.get('products')) names.add(String.valueOf(((Map<String, Object>) p).get('name')));
                out.add('- ' + t.get('name') + ' | ' + t.get('category') + ' | ' + String.join(names, ', ') + ' | ' + EsmHA_Offer.money(num(t.get('recurring'))) + ' | ' + EsmHA_Offer.money(num(t.get('oneTime'))));
            }
        } catch (Exception e) { }
        if (esm) try {
            Datetime now = Datetime.now();
            List<vlocity_cmt__Promotion__c> pr = Database.query('SELECT Name, vlocity_cmt__Description__c, vlocity_cmt__EffectiveEndDate__c FROM vlocity_cmt__Promotion__c WHERE vlocity_cmt__IsActive__c = true AND RecordType.DeveloperName = \'Promotion\' AND (vlocity_cmt__EffectiveEndDate__c = null OR vlocity_cmt__EffectiveEndDate__c >= :now) WITH USER_MODE ORDER BY Name LIMIT 30');
            out.add(''); out.add('Promotions in date (' + pr.size() + '):');
            for (vlocity_cmt__Promotion__c p : pr) out.add('- ' + p.Name + (p.vlocity_cmt__Description__c == null ? '' : ': ' + p.vlocity_cmt__Description__c.abbreviate(120)) + (p.vlocity_cmt__EffectiveEndDate__c == null ? '' : ' (until ' + p.vlocity_cmt__EffectiveEndDate__c.date().format() + ')'));
        } catch (Exception e) { }
        // the quote that is open, if any
        if (String.isNotBlank(quoteId)) try {
            Quote q = [SELECT Name, Status, Opportunity.Account.Name FROM Quote WHERE Id = :quoteId WITH USER_MODE];
            out.add(''); out.add('Open on screen: ' + q.Name + ' for ' + q.Opportunity?.Account?.Name + ' (' + q.Status + ').');
        } catch (Exception e) { }
        // what the workspace can do (for "how do I")
        List<String> can = new List<String>();
        for (EsmHarness.Capability c : EsmHarness.capabilities().values()) can.add(c.label);
        out.add(''); out.add('What the workspace can do (ask in the assistant on a quote, or use the buttons on the quote): ' + String.join(can, '; ') + '. New quotes start from My day (ask for a new quote, or New quote from a document: an RFP, Excel or CSV site list, Word or PDF). Changes are prepared, shown with their price effect, and applied by the person; discounts above the limit go to a manager for approval.');
        return String.join(out, '\n');
    }

    static Decimal num(Object o) { return o == null ? 0 : (Decimal) o; }

    static String generate(String question, String facts) {
        if (Test.isRunningTest()) return cannedAnswer == null ? 'An answer.' : cannedAnswer;
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.isPreview = false;
        ConnectApi.WrappedValue q = new ConnectApi.WrappedValue(); q.value = question;
        ConnectApi.WrappedValue f = new ConnectApi.WrappedValue(); f.value = facts;
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ 'Input:Question' => q, 'Input:Facts' => f };
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        return ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(TEMPLATE, input).generations[0].text;
    }
}
