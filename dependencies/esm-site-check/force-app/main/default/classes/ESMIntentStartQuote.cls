/**
 * Intent tool: start_multisite_quote
 * Blueprint intent: "Price & quote multi-site". Creates the enterprise quote (and opportunity) and
 * optionally loads the site list, in one confirmed step.
 * OOTB actions used: Create a Quote (B2BCmexCreateQuoteInvocable), Create Quote Members.
 */
public with sharing class ESMIntentStartQuote {

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) shows what will be created and changes nothing; commit creates it (in the background); status finds the quote created by an earlier commit (same account and quote name). Always preview first and confirm with the user.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview. Required for mode=commit, with the same inputs as the preview.')
        public String previewToken;
        @InvocableVariable(label='Account' description='Account Id (001...) or account name. Required.' required=true)
        public String account;
        @InvocableVariable(label='Quote Name' description='Name for the new enterprise quote. Required.' required=true)
        public String quoteName;
        @InvocableVariable(label='Price List' description='Price list name or Id. Defaults to "B2B Pricelist".')
        public String priceList;
        @InvocableVariable(label='Opportunity' description='Existing opportunity Id (006...). If blank, a new opportunity is created with the quote name.')
        public String opportunityId;
        @InvocableVariable(label='Sites CSV' description='Optional site list as CSV text with a header row. Recognised headers: name/site, street/address, city, state, zip/postal code, country. Read the user\'s attached spreadsheet and pass its rows here.')
        public String sitesCsv;
    }

    @InvocableMethod(label='start_multisite_quote' description='Start a multi-site enterprise quote for an account: creates the opportunity (if needed) and the enterprise quote, and loads an optional site list (CSV). Use mode=preview first, show the summary, then mode=commit with the previewToken after the user confirms.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('start_multisite_quote', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String mode = String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase();
        try {
            Account acc = resolveAccount(r.account);
            vlocity_cmt__PriceList__c pl = resolvePriceList(String.isBlank(r.priceList) ? 'B2B Pricelist' : r.priceList);
            if (mode == 'status') return status(acc, r.quoteName);
            // ESM Create Quote needs an active customer account; otherwise it creates the opportunity but not the quote (design doc L23)
            List<String> accountIssues = new List<String>();
            if (acc.vlocity_cmt__Status__c != 'Active') accountIssues.add('Status must be "Active" (now: ' + (acc.vlocity_cmt__Status__c == null ? 'blank' : acc.vlocity_cmt__Status__c) + ')');
            if (acc.vlocity_cmt__Active__c != 'Yes') accountIssues.add('Active must be "Yes" (now: ' + (acc.vlocity_cmt__Active__c == null ? 'blank' : acc.vlocity_cmt__Active__c) + ')');
            if (!accountIssues.isEmpty()) {
                throw new ESMIntentCore.ToolException('Account "' + acc.Name + '" is not ready for an enterprise quote: ' + String.join(accountIssues, '; ')
                    + '. Update the account (Business record type recommended), then try again.');
            }
            String accountWarning = acc.RecordType != null && acc.RecordType.DeveloperName != 'Business'
                ? ' Note: the account record type is ' + acc.RecordType.DeveloperName + '; enterprise quotes are normally created on Business accounts.' : '';
            ESMSiteParser.ParseResult parsed = ESMSiteParser.parse(r.sitesCsv, null);
            String payload = acc.Id + '|' + r.quoteName + '|' + pl.Id + '|' + r.opportunityId + '|' + (r.sitesCsv == null ? '' : String.valueOf(r.sitesCsv.length()) + ':' + parsed.valid.size());
            Map<String, Object> details = new Map<String, Object>{
                'account' => new Map<String, Object>{ 'id' => acc.Id, 'name' => acc.Name },
                'quoteName' => r.quoteName,
                'priceList' => new Map<String, Object>{ 'id' => pl.Id, 'name' => pl.Name },
                'opportunity' => String.isBlank(r.opportunityId) ? 'new: ' + r.quoteName : r.opportunityId,
                'sites' => ESMSiteParser.previewSummary(parsed)
            };
            if (mode == 'preview') {
                ESMIntentResult res = ESMIntentResult.ok('preview', null,
                    'Ready to create enterprise quote "' + r.quoteName + '" for ' + acc.Name + ' on price list ' + pl.Name
                    + (parsed.totalRows > 0 ? ' with ' + parsed.valid.size() + ' sites (' + parsed.invalid.size() + ' invalid, ' + parsed.duplicates.size() + ' duplicates skipped)' : '') + '.' + accountWarning + ' Confirm to create.',
                    details);
                res.previewToken = ESMIntentCore.previewToken('start_multisite_quote', acc.Id, payload);
                res.nextStep = 'Ask the user to confirm, then call again with mode=commit and this previewToken.';
                return res;
            }
            ESMIntentCore.verifyToken(r.previewToken, 'start_multisite_quote', acc.Id, payload);
            // ESM Create Quote runs a procedure, which fails in Slack / Claude sessions: create it in the background
            ESMIntentResult deferred = ESMIntentCore.deferToBackground('start_multisite_quote', null, r, 'Creating quote "' + r.quoteName + '" for ' + acc.Name);
            if (deferred != null) {
                deferred.nextStep = 'In about a minute call start_multisite_quote with mode=status, the same account and quoteName to get the quote Id (a notification is also sent).';
                return deferred;
            }
            Map<String, Object> params = new Map<String, Object>{ 'accountId' => acc.Id, 'quoteName' => r.quoteName, 'priceList' => pl.Id };
            if (String.isNotBlank(r.opportunityId)) {
                params.put('opportunityId', r.opportunityId);
            } else {
                params.put('opportunityName', r.quoteName);
                params.put('opportunityStage', 'Qualification');
                params.put('opportunityCloseDate', Date.today().addDays(90));
            }
            Map<String, Object> created = ESMIntentCore.invokeAction('B2BCmexCreateQuoteInvocable', params);
            String err = ESMIntentCore.actionError(created);
            if (err != null) throw new ESMIntentCore.ToolException('Create Quote failed: ' + err);
            String quoteId = String.valueOf(created.get('quoteId'));
            details.put('quoteId', quoteId);
            details.put('opportunityId', created.get('opportunityId'));
            String msg = 'Created enterprise quote "' + r.quoteName + '" (' + quoteId + ').';
            ESMIntentResult res = ESMIntentResult.ok('commit', quoteId, msg, details);
            if (!parsed.valid.isEmpty()) {
                List<Map<String, Object>> members = new List<Map<String, Object>>();
                for (ESMSiteParser.Site s : parsed.valid) members.add(s.toMember('Location'));
                Map<String, Object> load = ESMSiteLoader.load(quoteId, members);
                details.put('siteLoad', load);
                if (load.get('mode') == 'async') {
                    res.jobId = String.valueOf(load.get('jobId'));
                    res.message = msg + ' Loading ' + members.size() + ' sites in the background (' + load.get('chunks') + ' chunks).';
                    res.nextStep = 'Use track_quote_jobs to follow progress, then qualify_sites.';
                } else {
                    res.message = msg + ' Added ' + load.get('created') + ' sites.';
                    res.nextStep = 'Run qualify_sites to validate addresses and check serviceability.';
                }
                res.resultJson = JSON.serialize(details, true);
            } else {
                res.nextStep = 'Add sites with add_sites (attach or paste the site list).';
            }
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, null, e);
        }
    }

    /** Finds the quote created by an earlier (background) commit, or reports the background job's state. */
    public static ESMIntentResult status(Account acc, String quoteName) {
        List<Quote> qs = [SELECT Id, Name, CreatedDate FROM Quote WHERE AccountId = :acc.Id AND Name = :quoteName AND CreatedById = :UserInfo.getUserId()
                          AND CreatedDate = LAST_N_DAYS:2 WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        if (!qs.isEmpty()) {
            Integer sites = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :qs[0].Id WITH USER_MODE];
            ESMIntentResult res = ESMIntentResult.ok('read', qs[0].Id, 'Quote "' + qs[0].Name + '" exists (' + qs[0].Id + ') with ' + sites + ' site(s).',
                new Map<String, Object>{ 'quoteId' => qs[0].Id, 'sites' => sites, 'created' => qs[0].CreatedDate });
            res.nextStep = sites == 0 ? 'Add sites with add_sites.' : 'Run qualify_sites, or track_quote_jobs if sites are still loading.';
            return res;
        }
        List<AsyncApexJob> js = [SELECT Id, Status, ExtendedStatus FROM AsyncApexJob WHERE ApexClass.Name = 'ESMBackgroundRunner' AND CreatedById = :UserInfo.getUserId()
                                 AND CreatedDate = LAST_N_DAYS:1 ORDER BY CreatedDate DESC LIMIT 1];
        String state = js.isEmpty() ? 'No background job found.' : 'Last background job ' + js[0].Id + ' is ' + js[0].Status + (String.isBlank(js[0].ExtendedStatus) ? '.' : ': ' + js[0].ExtendedStatus);
        ESMIntentResult res = ESMIntentResult.ok('read', null, 'Quote "' + quoteName + '" for ' + acc.Name + ' is not there yet. ' + state, null);
        res.nextStep = !js.isEmpty() && (js[0].Status == 'Queued' || js[0].Status == 'Processing' || js[0].Status == 'Preparing') ? 'Check again in a minute.' : 'If the job failed, fix the problem and run the preview again.';
        return res;
    }

    public static Account resolveAccount(String value) {
        if (String.isBlank(value)) throw new ESMIntentCore.ToolException('Account is required (Id or name).');
        List<Account> accs;
        if (value.startsWith('001') && (value.length() == 15 || value.length() == 18)) {
            accs = [SELECT Id, Name, RecordType.DeveloperName, vlocity_cmt__Status__c, vlocity_cmt__Active__c FROM Account WHERE Id = :value WITH USER_MODE LIMIT 1];
        } else {
            String likePattern = '%' + value + '%';
            accs = [SELECT Id, Name, RecordType.DeveloperName, vlocity_cmt__Status__c, vlocity_cmt__Active__c FROM Account WHERE Name LIKE :likePattern WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 5];
        }
        if (accs.isEmpty()) throw new ESMIntentCore.ToolException('No account found for "' + value + '". Check the name or provide the account Id.');
        if (accs.size() > 1 && accs[0].Name != value) {
            List<String> names = new List<String>();
            for (Account a : accs) names.add(a.Name + ' (' + a.Id + ')');
            throw new ESMIntentCore.ToolException('Several accounts match "' + value + '": ' + String.join(names, '; ') + '. Ask the user which one and pass its Id.');
        }
        return accs[0];
    }

    public static vlocity_cmt__PriceList__c resolvePriceList(String value) {
        List<vlocity_cmt__PriceList__c> pls = [
            SELECT Id, Name FROM vlocity_cmt__PriceList__c
            WHERE (Id = :(value.length() >= 15 && value.startsWith('a') ? value : null) OR Name = :value OR vlocity_cmt__Code__c = :value)
            AND vlocity_cmt__IsActive__c = true WITH USER_MODE LIMIT 1
        ];
        if (pls.isEmpty()) throw new ESMIntentCore.ToolException('Price list "' + value + '" not found or inactive.');
        return pls[0];
    }
}