/**
 * Intent tool: add_sites
 * Adds sites (locations) to an existing enterprise quote from CSV text or from a CSV file attached to the quote.
 * De-duplicates against sites already on the quote. Uses the OOTB "Create Quote Members" action.
 */
public with sharing class ESMIntentAddSites {

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) shows column mapping, sample rows, invalid rows and duplicates; commit loads the sites.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview; required for commit with the same inputs.')
        public String previewToken;
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Sites CSV' description='Site list as CSV text with a header row (name/site, street/address, city, state, zip/postal code, country). Use for up to about 2,500 rows.')
        public String sitesCsv;
        @InvocableVariable(label='File Id' description='Alternative to Sites CSV for big files: ContentDocument Id (069...) of a CSV file attached to the quote in Salesforce.')
        public String contentDocumentId;
        @InvocableVariable(label='Member Type' description='Location (default), ServiceAccount, Premises, ServicePoint or SubscriberAccount.')
        public String memberType;
    }

    @InvocableMethod(label='add_sites' description='Add sites/locations to an enterprise quote from a CSV (pasted text or a CSV file attached to the quote). Previews the column mapping, invalid rows and duplicates first; commit loads them (large lists load in the background and return a jobId).')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('add_sites', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String mode = String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase();
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            String csv = r.sitesCsv;
            if (String.isBlank(csv) && String.isNotBlank(r.contentDocumentId)) {
                List<ContentVersion> cv = [SELECT VersionData, FileExtension FROM ContentVersion WHERE ContentDocumentId = :r.contentDocumentId AND IsLatest = true WITH USER_MODE LIMIT 1];
                if (cv.isEmpty()) throw new ESMIntentCore.ToolException('File ' + r.contentDocumentId + ' not found.');
                if (cv[0].FileExtension != null && cv[0].FileExtension.toLowerCase().startsWith('xls')) {
                    throw new ESMIntentCore.ToolException('Excel files cannot be read on the server; save the sheet as CSV or paste its rows as CSV text.');
                }
                csv = cv[0].VersionData.toString();
            }
            if (String.isBlank(csv)) throw new ESMIntentCore.ToolException('Provide the sites as CSV text (sitesCsv) or a CSV file Id (contentDocumentId).');
            ESMSiteParser.ParseResult parsed = ESMSiteParser.parse(csv, ESMSiteParser.existingKeys(q.Id));
            Map<String, Object> details = ESMSiteParser.previewSummary(parsed);
            String payload = String.valueOf(csv.length()) + ':' + parsed.valid.size() + ':' + r.memberType;
            if (mode == 'preview') {
                ESMIntentResult res = ESMIntentResult.ok('preview', q.Id,
                    parsed.valid.size() + ' new sites ready to add to "' + q.Name + '" (' + parsed.invalid.size() + ' invalid rows, '
                    + parsed.duplicates.size() + ' duplicates of existing sites will be skipped).', details);
                res.previewToken = ESMIntentCore.previewToken('add_sites', q.Id, payload);
                res.nextStep = parsed.valid.isEmpty() ? 'Nothing to add — fix the invalid rows or check the column headers.' : 'Confirm with the user, then commit with this previewToken.';
                return res;
            }
            ESMIntentCore.verifyToken(r.previewToken, 'add_sites', q.Id, payload);
            ESMIntentCore.assertNoRunningJob(q.Id);
            List<Map<String, Object>> members = new List<Map<String, Object>>();
            for (ESMSiteParser.Site s : parsed.valid) members.add(s.toMember(r.memberType));
            Map<String, Object> load = ESMSiteLoader.load(q.Id, members);
            details.put('load', load);
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, null, details);
            if (load.get('mode') == 'async') {
                res.jobId = String.valueOf(load.get('jobId'));
                res.message = 'Loading ' + members.size() + ' sites in the background (' + load.get('chunks') + ' chunks).';
                res.nextStep = 'Use track_quote_jobs to follow progress; when done run qualify_sites.';
            } else {
                res.message = 'Added ' + load.get('created') + ' sites to "' + q.Name + '".';
                res.nextStep = 'Run qualify_sites to validate addresses and check serviceability.';
            }
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, r.quoteId, e);
        }
    }
}