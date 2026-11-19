/**
 * Intent tool: get_quote_errors (read only)
 * Returns the stored ESM validation messages per site and line, plus whether the results are up to date.
 */
public with sharing class ESMIntentQuoteErrors {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Include Warnings' description='True = also list warnings (default: errors only).')
        public Boolean includeWarnings;
    }

    @InvocableMethod(label='get_quote_errors' description='Read-only: the validation errors (and optionally warnings) found on an enterprise quote, per site and line, with when it was last validated and whether that is up to date. Run validate_quote first if it was never validated or is out of date.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('get_quote_errors', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            Map<String, Object> s = ESMQuoteValidation.summary(q.Id);
            List<String> sev = r.includeWarnings == true ? new List<String>{ 'ERROR', 'WARNING', 'INFO' } : new List<String>{ 'ERROR' };
            List<Object> rows = new List<Object>();
            Set<String> currentRoots = new Set<String>{ 'NO_LINES' };
            for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 50000]) currentRoots.add(String.valueOf(l.Id));
            for (ESM_Validation_Result__c v : [SELECT SiteName__c, Product__c, Severity__c, Code__c, Message__c, CheckedAt__c, RootLineId__c, LineId__c
                                               FROM ESM_Validation_Result__c WHERE Quote__c = :q.Id AND Severity__c IN :sev WITH USER_MODE ORDER BY SiteName__c, Severity__c LIMIT 500]) {
                if (!currentRoots.contains(v.RootLineId__c) && !v.RootLineId__c.startsWith('NL:')) continue; // result of a line that was replaced
                rows.add(new Map<String, Object>{ 'site' => v.SiteName__c, 'product' => v.Product__c, 'severity' => v.Severity__c, 'code' => v.Code__c, 'message' => v.Message__c, 'line' => v.LineId__c, 'checked' => v.CheckedAt__c });
            }
            s.put('messages', rows);
            s.remove('firstMessages');
            String msg = s.get('validated') != true ? 'This quote has not been validated yet.'
                : (s.get('errors') + ' error(s) on ' + s.get('sitesWithErrors') + ' site(s)' + (r.includeWarnings == true ? ', ' + s.get('warnings') + ' warning(s)' : '')
                   + '; checked ' + s.get('offerLinesChecked') + ' of ' + s.get('offerLines') + ' offer lines' + (s.get('upToDate') == true ? '.' : ' - results are out of date (quote changed since).'));
            ESMIntentResult res = ESMIntentResult.ok('read', q.Id, msg, s);
            res.nextStep = s.get('validated') != true || s.get('upToDate') != true ? 'Run validate_quote to check the current quote.'
                : ((Integer) s.get('errors') > 0 ? 'Fix the errors (e.g. provide missing attribute values with price_multisite_quote action=attribute), then validate again.' : 'No errors - the quote is ready for orders.');
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('read', r.quoteId, e);
        }
    }
}