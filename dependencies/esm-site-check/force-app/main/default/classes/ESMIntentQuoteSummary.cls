/**
 * Intent tool: get_multisite_quote_summary (read only)
 * One call returns the whole picture of a multi-site quote: sites and qualification, groups, products,
 * recurring / one-time totals, cart errors and background jobs.
 * OOTB actions used: Has Cart Errors, Check Async Job Status.
 */
public with sharing class ESMIntentQuoteSummary {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Include Sites' description='True = include the per-site table (first 200 sites). Default false.')
        public Boolean includeSites;
    }

    @InvocableMethod(label='get_multisite_quote_summary' description='Summarise an enterprise quote: site count and qualification results, groups with site counts and totals, products, recurring and one-time totals, cart errors and running background jobs. Read only.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Map<String, Object> s = build(r.quoteId, r.includeSites == true);
            Map<String, Object> sites = (Map<String, Object>) s.get('sites');
            Map<String, Object> totals = (Map<String, Object>) s.get('totals');
            Map<String, Object> jobs = (Map<String, Object>) s.get('jobs');
            String msg = s.get('quoteName') + ': ' + sites.get('total') + ' sites (' + sites.get('serviceable') + ' serviceable, '
                + sites.get('notServiceable') + ' not, ' + sites.get('notChecked') + ' not checked), ' + ((List<Object>) s.get('groups')).size() + ' groups, '
                + s.get('rootLines') + ' product lines. Recurring ' + totals.get('recurringPerMonth') + ', ' + totals.get('oneTimeCharges') + '.'
                + (jobs.get('running') == true ? ' A background job is still running.' : '')
                + validationText((Map<String, Object>) s.get('validation'));
            ESMIntentResult res = ESMIntentResult.ok('read', r.quoteId, msg, s);
            res.nextStep = nextStep(s);
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('read', r.quoteId, e);
        }
    }

    public static Map<String, Object> build(String quoteId, Boolean includeSites) {
        Quote q = ESMIntentCore.loadQuote(quoteId);
        Integer total = 0, served = 0, notServed = 0, notChecked = 0, addrBad = 0;
        List<Object> siteRows = new List<Object>();
        for (vlocity_cmt__QuoteMember__c m : [
            SELECT Id, Name, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__State__c, vlocity_cmt__PostalCode__c,
                   vlocity_cmt__AddressValidationResult__c, vlocity_cmt__AddressValidationMessage__c, vlocity_cmt__ServiceabilityData__c,
                   vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__MaxUploadSpeed__c, vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__QuoteGroupId__r.Name
            FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE ORDER BY Name LIMIT 10000
        ]) {
            total++;
            Boolean svc = ESMQualifier.isServiceable(m);
            if (svc == true) served++; else if (svc == false) notServed++; else notChecked++;
            if (m.vlocity_cmt__AddressValidationResult__c != null && m.vlocity_cmt__AddressValidationResult__c != 'Valid' && m.vlocity_cmt__AddressValidationResult__c != 'Success') addrBad++;
            if (includeSites && siteRows.size() < 200) {
                ESMMockQualificationService.SiteResult sr = ESMQualifier.toResult(m);
                siteRows.add(new Map<String, Object>{ 'id' => m.Id, 'name' => m.Name, 'address' => sr.address, 'group' => m.vlocity_cmt__QuoteGroupId__r == null ? null : m.vlocity_cmt__QuoteGroupId__r.Name,
                    'addressResult' => sr.addressResult, 'serviceable' => sr.serviceable, 'technology' => sr.technology, 'maxDownload' => sr.maxDownload, 'reason' => sr.reason });
            }
        }
        // group totals are calculated from the offer lines (ESM leaves the group total fields at 0 - design doc L24)
        Map<Id, Decimal[]> groupTotals = new Map<Id, Decimal[]>();
        Map<Id, Id> groupOfMember = new Map<Id, Id>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c
                                              WHERE vlocity_cmt__QuoteId__c = :q.Id AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE LIMIT 50000]) groupOfMember.put(m.Id, m.vlocity_cmt__QuoteGroupId__c);
        for (QuoteLineItem l : [SELECT vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__RecurringTotal__c,
                                       vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__OneTimeTotal__c
                                FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 50000]) {
            Id gid = l.vlocity_cmt__QuoteGroupId__c != null ? l.vlocity_cmt__QuoteGroupId__c : groupOfMember.get(l.vlocity_cmt__QuoteMemberId__c);
            if (gid == null) continue;
            if (!groupTotals.containsKey(gid)) groupTotals.put(gid, new Decimal[]{ 0, 0 });
            Decimal rec = l.vlocity_cmt__EffectiveRecurringTotal__c != null ? l.vlocity_cmt__EffectiveRecurringTotal__c : l.vlocity_cmt__RecurringTotal__c;
            Decimal ot = l.vlocity_cmt__EffectiveOneTimeTotal__c != null ? l.vlocity_cmt__EffectiveOneTimeTotal__c : l.vlocity_cmt__OneTimeTotal__c;
            groupTotals.get(gid)[0] += rec == null ? 0 : rec;
            groupTotals.get(gid)[1] += ot == null ? 0 : ot;
        }
        List<Object> groups = new List<Object>();
        for (vlocity_cmt__QuoteGroup__c g : [SELECT Id, Name, vlocity_cmt__MemberCount__c
                                             FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE ORDER BY Name LIMIT 500]) {
            Decimal[] t = groupTotals.containsKey(g.Id) ? groupTotals.get(g.Id) : new Decimal[]{ 0, 0 };
            groups.add(new Map<String, Object>{ 'id' => g.Id, 'name' => g.Name, 'sites' => g.vlocity_cmt__MemberCount__c,
                'recurringPerMonth' => ESMIntentCore.money(t[0]) + ' per month', 'oneTimeCharges' => ESMIntentCore.money(t[1]) + ' one-time' });
        }
        Integer rootLines = 0;
        Map<String, Map<String, Object>> products = new Map<String, Map<String, Object>>();
        for (AggregateResult ar : [SELECT Product2.Name pn, COUNT(Id) c, SUM(vlocity_cmt__EffectiveRecurringTotal__c) rec, SUM(vlocity_cmt__EffectiveOneTimeTotal__c) ot
                                   FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE GROUP BY Product2.Name LIMIT 200]) {
            Integer c = (Integer) ar.get('c');
            rootLines += c;
            products.put(String.valueOf(ar.get('pn')), new Map<String, Object>{ 'product' => ar.get('pn'), 'lines' => c,
                'recurringPerMonth' => ESMIntentCore.money((Decimal) ar.get('rec')) + ' per month', 'oneTimeCharges' => ESMIntentCore.money((Decimal) ar.get('ot')) + ' one-time' });
        }
        // stored ESM validation results (written site by site by validate_quote / after changes)
        Map<String, Object> validation = ESMQuoteValidation.summary(q.Id);
        Boolean hasErrors = (Integer) validation.get('errors') > 0;
        ESMIntentCore.JobInfo j = ESMIntentCore.checkJobs(q.Id);
        List<Order> orders = [SELECT Id, OrderNumber, Status FROM Order WHERE vlocity_cmt__QuoteId__c = :q.Id AND RecordType.DeveloperName = 'MasterOrder' WITH USER_MODE LIMIT 1];
        return new Map<String, Object>{
            'quoteId' => q.Id,
            'quoteName' => q.Name,
            'status' => q.Status,
            'priceList' => q.vlocity_cmt__PriceListId__r == null ? null : q.vlocity_cmt__PriceListId__r.Name,
            'sites' => new Map<String, Object>{ 'total' => total, 'serviceable' => served, 'notServiceable' => notServed, 'notChecked' => notChecked, 'addressIssues' => addrBad },
            'siteTable' => includeSites ? siteRows : null,
            'groups' => groups,
            'rootLines' => rootLines,
            'products' => products.values(),
            'totals' => labelledTotals(q.Id),
            'hasErrors' => hasErrors,
            'validation' => validation,
            'jobs' => new Map<String, Object>{ 'running' => j.running, 'jobIds' => j.jobIds },
            'masterOrder' => orders.isEmpty() ? null : new Map<String, Object>{ 'id' => orders[0].Id, 'number' => orders[0].OrderNumber, 'status' => orders[0].Status }
        };
    }

    /** Quote totals with explicit labels: recurring per month and one-time, in the user's currency (no grand total: ESM leaves it at 0). */
    public static Map<String, Object> labelledTotals(Id quoteId) {
        Map<String, Object> t = ESMIntentPriceQuote.totals(quoteId);
        return new Map<String, Object>{
            'recurringPerMonth' => ESMIntentCore.money((Decimal) t.get('recurringTotal')) + ' per month',
            'oneTimeCharges' => ESMIntentCore.money((Decimal) t.get('oneTimeTotal')) + ' one-time',
            'currency' => UserInfo.getDefaultCurrency()
        };
    }

    static String nextStep(Map<String, Object> s) {
        Map<String, Object> sites = (Map<String, Object>) s.get('sites');
        if (((Map<String, Object>) s.get('jobs')).get('running') == true) return 'Wait for the background job (track_quote_jobs).';
        if ((Integer) sites.get('total') == 0) return 'Add sites with add_sites.';
        if ((Integer) sites.get('notChecked') > 0) return 'Run qualify_sites for the unchecked sites.';
        if (((List<Object>) s.get('groups')).isEmpty()) return 'Group the sites with group_sites.';
        if ((Integer) s.get('rootLines') == 0) return 'Add products with configure_offer_for_sites.';
        if (s.get('hasErrors') == true) return 'Fix the validation errors (get_quote_errors shows them per site), then validate_quote again.';
        Map<String, Object> v = (Map<String, Object>) s.get('validation');
        if (v != null && v.get('upToDate') != true) return 'Run validate_quote so the quote is checked before orders.';
        if (s.get('masterOrder') == null) return 'Adjust pricing (price_multisite_quote), create the proposal (generate_proposal) or create orders (generate_orders_for_sites).';
        return 'Track or submit the orders with generate_orders_for_sites (action=status or submit).';
    }

    static String validationText(Map<String, Object> v) {
        if (v == null || (Integer) v.get('offerLines') == 0) return '';
        if (v.get('validated') != true) return ' Not validated yet.';
        return ' Validation: ' + v.get('errors') + ' error(s) on ' + v.get('sitesWithErrors') + ' site(s)' + (v.get('upToDate') == true ? '.' : ' (out of date - validate again).');
    }
}