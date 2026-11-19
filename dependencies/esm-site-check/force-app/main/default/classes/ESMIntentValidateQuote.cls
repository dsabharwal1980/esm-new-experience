/**
 * Intent tool: validate_quote
 * Checks the quote with ESM's own validation, one site at a time in the background, and stores the
 * messages per site and line. Does not change the quote itself.
 */
public with sharing class ESMIntentValidateQuote {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Group Names' description='Optional comma-separated group names: validate only these groups\' sites.')
        public String groupNames;
        @InvocableVariable(label='Member Ids' description='Optional comma-separated quote member (site) Ids to validate.')
        public String memberIds;
    }

    @InvocableMethod(label='validate_quote' description='Validate an enterprise quote with ESM validation (all sites, or chosen groups / sites), one site at a time in the background. Stores errors and warnings per site and line; read them with get_quote_errors. Does not change the quote.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            List<Id> members = new List<Id>();
            for (String s : ESMIntentCore.splitIds(r.memberIds)) members.add(s);
            List<String> names = ESMIntentConfigureOffer.splitList(r.groupNames);
            if (!names.isEmpty()) {
                for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND vlocity_cmt__QuoteGroupId__r.Name IN :names WITH USER_MODE LIMIT 10000]) members.add(m.Id);
                if (members.isEmpty()) throw new ESMIntentCore.ToolException('No sites found in group(s) ' + String.join(names, ', ') + '.');
            }
            // site-level offer lines plus group-level offer lines of those sites' groups (ESM adds one line per group)
            Set<Id> groupIds = new Set<Id>();
            if (!members.isEmpty()) {
                for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :members AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE]) groupIds.add(m.vlocity_cmt__QuoteGroupId__c);
            }
            String q2 = 'SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = \'' + q.Id + '\' AND vlocity_cmt__ParentItemId__c = null'
                + (members.isEmpty() ? '' : ' AND (vlocity_cmt__QuoteMemberId__c IN :members OR (vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c IN :groupIds))');
            Integer lines = Database.countQuery(q2);
            if (lines == 0) throw new ESMIntentCore.ToolException('There are no products on ' + (members.isEmpty() ? 'the quote' : 'those sites') + ' yet, so there is nothing to validate.');
            if (ESMQuoteValidation.isRunning(q.Id)) {
                ESMIntentResult busy = ESMIntentResult.ok('commit', q.Id, 'A validation of this quote is already running or waiting for ESM to finish; a second one was not started. A notification is sent when it ends.', new Map<String, Object>{ 'offerLines' => lines, 'alreadyRunning' => true });
                busy.nextStep = 'Wait for the notification (or use track_quote_jobs), then get_quote_errors.';
                return busy;
            }
            Id jobId = ESMQuoteValidation.start(q.Id, null, members.isEmpty() ? null : members, null);
            Integer minutes = Math.max(1, (Integer) Math.ceil(lines / 95.0)); // measured 18 Oct: 1,670 offer lines (10,020 lines) in 17 minutes
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Validating ' + lines + ' offer line(s) site by site in the background (job ' + jobId + '). Rough time: about ' + minutes + ' minute(s).',
                new Map<String, Object>{ 'offerLines' => lines, 'jobId' => jobId });
            res.jobId = jobId;
            res.nextStep = 'Use track_quote_jobs to follow progress (a notification is sent at the end), then get_quote_errors.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('commit', r.quoteId, e);
        }
    }
}