/**
 * Intent tool: generate_proposal
 * Creates a PDF proposal from the enterprise quote (sites, groups, products, totals) and attaches it
 * to the quote. Used because no ESM document template is deployed in this org; can be switched to a
 * DocGen template later.
 */
public with sharing class ESMIntentProposal {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Title' description='Optional proposal title. Default: "<Quote name> - Proposal".')
        public String title;
        @InvocableVariable(label='Intro' description='Optional opening paragraph for the customer.')
        public String intro;
    }

    @InvocableMethod(label='generate_proposal' description='Generate a customer proposal PDF for an enterprise quote (summary, site groups, products, recurring and one-time totals, site list) and attach it to the quote. Returns a link to the file.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Map<String, Object> s = ESMIntentQuoteSummary.build(r.quoteId, true);
            Id resolvedId = ESMIntentCore.loadQuote(r.quoteId).Id;
            Quote q = [SELECT Id, Name, Account.Name FROM Quote WHERE Id = :resolvedId WITH USER_MODE];
            String title = String.isNotBlank(r.title) ? r.title : q.Name + ' - Proposal';
            String html = render(q, s, title, r.intro);
            Blob pdf = Test.isRunningTest() ? Blob.valueOf(html) : Blob.toPdf(html);
            ContentVersion cv = new ContentVersion(Title = title, PathOnClient = title.replaceAll('[^A-Za-z0-9 _-]', '') + '.pdf', VersionData = pdf, FirstPublishLocationId = q.Id);
            insert as user cv;
            cv = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH USER_MODE];
            String link = URL.getOrgDomainUrl().toExternalForm() + '/lightning/r/ContentDocument/' + cv.ContentDocumentId + '/view';
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Proposal "' + title + '" created and attached to the quote: ' + link,
                new Map<String, Object>{ 'contentDocumentId' => cv.ContentDocumentId, 'link' => link, 'totals' => s.get('totals') });
            res.nextStep = 'Share the link with the customer; when they accept, run generate_orders_for_sites.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('commit', r.quoteId, e);
        }
    }

    static String esc(Object v) {
        return v == null ? '' : String.valueOf(v).escapeHtml4();
    }


    @TestVisible
    static String render(Quote q, Map<String, Object> s, String title, String intro) {
        Map<String, Object> sites = (Map<String, Object>) s.get('sites');
        Map<String, Object> totals = (Map<String, Object>) s.get('totals');
        String h = '<html><head><style>body{font-family:sans-serif;font-size:11px;color:#222}h1{color:#032D60;font-size:20px}h2{color:#0176D3;font-size:14px;margin-top:18px}'
            + 'table{border-collapse:collapse;width:100%}th{background:#032D60;color:#fff;text-align:left;padding:4px}td{border-bottom:1px solid #ddd;padding:4px}</style></head><body>';
        h += '<h1>' + esc(title) + '</h1><p><b>Customer:</b> ' + esc(q.Account.Name) + '<br/><b>Quote:</b> ' + esc(q.Name) + '<br/><b>Date:</b> ' + esc(Date.today().format()) + '</p>';
        if (String.isNotBlank(intro)) h += '<p>' + esc(intro) + '</p>';
        h += '<h2>Summary</h2><table><tr><th>Sites</th><th>Serviceable</th><th>Product lines</th><th>Recurring (per month)</th><th>One-time charges</th></tr><tr><td>'
            + esc(sites.get('total')) + '</td><td>' + esc(sites.get('serviceable')) + '</td><td>' + esc(s.get('rootLines')) + '</td><td>' + esc(totals.get('recurringPerMonth'))
            + '</td><td>' + esc(totals.get('oneTimeCharges')) + '</td></tr></table>';
        h += '<h2>Products</h2><table><tr><th>Product</th><th>Lines</th><th>Recurring (per month)</th><th>One-time charges</th></tr>';
        for (Object o : (List<Object>) s.get('products')) {
            Map<String, Object> p = (Map<String, Object>) o;
            h += '<tr><td>' + esc(p.get('product')) + '</td><td>' + esc(p.get('lines')) + '</td><td>' + esc(p.get('recurringPerMonth')) + '</td><td>' + esc(p.get('oneTimeCharges')) + '</td></tr>';
        }
        h += '</table><h2>Site groups</h2><table><tr><th>Group</th><th>Sites</th><th>Recurring (per month)</th><th>One-time charges</th></tr>';
        for (Object o : (List<Object>) s.get('groups')) {
            Map<String, Object> g = (Map<String, Object>) o;
            h += '<tr><td>' + esc(g.get('name')) + '</td><td>' + esc(g.get('sites')) + '</td><td>' + esc(g.get('recurringPerMonth')) + '</td><td>' + esc(g.get('oneTimeCharges')) + '</td></tr>';
        }
        h += '</table><h2>Sites</h2><table><tr><th>Site</th><th>Address</th><th>Group</th><th>Service</th></tr>';
        List<Object> rows = (List<Object>) s.get('siteTable');
        if (rows != null) {
            for (Object o : rows) {
                Map<String, Object> m = (Map<String, Object>) o;
                h += '<tr><td>' + esc(m.get('name')) + '</td><td>' + esc(m.get('address')) + '</td><td>' + esc(m.get('group')) + '</td><td>'
                    + (m.get('serviceable') == true ? esc(m.get('technology')) + ' ' + esc(m.get('maxDownload')) : esc(m.get('reason'))) + '</td></tr>';
            }
        }
        h += '</table><p style="margin-top:20px;color:#666">Prices are indicative until the order is confirmed. Generated from Salesforce Enterprise Sales Management.</p></body></html>';
        return h;
    }
}