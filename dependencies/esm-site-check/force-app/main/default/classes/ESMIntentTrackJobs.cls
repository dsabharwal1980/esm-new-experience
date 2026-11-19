/**
 * Intent tool: track_quote_jobs (read only)
 * Merges every source of background progress for a quote into one answer:
 * OOTB Check Async Job Status, ESM async processes/jobs, Apex jobs (product add batches, site loading,
 * qualification) and the counts of sites / lines created so far.
 */
public with sharing class ESMIntentTrackJobs {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Job Ids' description='Optional comma-separated job ids returned by earlier tools (jobId).')
        public String jobIds;
    }

    @InvocableMethod(label='track_quote_jobs' description='Check progress of background work on an enterprise quote (adding sites, qualifying sites, adding products, bulk pricing, order creation): running or finished, percent done, errors, and what to do next. Read only.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('track_quote_jobs', out);
        return out;
    }

    /** True when the finished job left a trace on this quote while it ran (jobs themselves do not record the quote). */
    @TestVisible
    static Boolean belongsToQuote(AsyncApexJob a, Id quoteId) {
        Datetime fromT = a.CreatedDate.addSeconds(-60), toT = a.CompletedDate.addSeconds(120);
        String cls = a.ApexClass == null ? '' : a.ApexClass.Name;
        if (cls == 'ESMQuoteValidation') {
            return [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId AND CheckedAt__c >= :fromT AND CheckedAt__c <= :toT] > 0;
        }
        if (cls == 'ESMSiteLoader') {
            return [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND CreatedDate >= :fromT AND CreatedDate <= :toT] > 0;
        }
        if (cls == 'ESMQualifier') {
            return [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceabilityLastCheckedDate__c >= :fromT AND vlocity_cmt__ServiceabilityLastCheckedDate__c <= :toT] > 0;
        }
        if (cls.startsWith('B2BCmex') || cls.startsWith('B2B')) {
            return [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND LastModifiedDate >= :fromT AND LastModifiedDate <= :toT] > 0;
        }
        return true;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            ESMIntentCore.JobInfo esm = ESMIntentCore.checkJobs(q.Id);
            List<Object> jobs = new List<Object>();
            Set<Id> apexIds = new Set<Id>();
            for (String s : ESMIntentCore.splitIds(r.jobIds)) if (s.startsWith('707')) apexIds.add(s);
            for (String s : esm.jobIds) if (s != null && s.startsWith('707')) apexIds.add(s);

            // ESM async processes for this quote (bulk add, pricing, adjustments, deletes, clone)
            String likePattern = '%' + String.valueOf(q.Id).left(15) + '%';
            for (vlocity_cmt__AsyncProcess__c p : [
                SELECT Id, Name, vlocity_cmt__Status__c, vlocity_cmt__StepName__c, vlocity_cmt__Message__c, vlocity_cmt__TotalNumberOfSteps__c, CreatedDate, LastModifiedDate
                FROM vlocity_cmt__AsyncProcess__c WHERE (vlocity_cmt__ReferenceId__c LIKE :likePattern OR Name LIKE :likePattern) AND CreatedDate = LAST_N_DAYS:2
                WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 10
            ]) {
                jobs.add(new Map<String, Object>{ 'type' => 'ESM process', 'name' => p.Name, 'status' => p.vlocity_cmt__Status__c, 'step' => p.vlocity_cmt__StepName__c,
                    'message' => p.vlocity_cmt__Message__c, 'started' => p.CreatedDate, 'updated' => p.LastModifiedDate });
            }
            // our own background jobs (site loading / qualification / confirmed ESM changes) and ESM product/pricing batches started in the last 2 hours by this user
            for (AsyncApexJob a : [
                SELECT Id, ApexClass.Name, Status, JobItemsProcessed, TotalJobItems, NumberOfErrors, ExtendedStatus, CreatedDate, CompletedDate
                FROM AsyncApexJob WHERE (Id IN :apexIds OR (ApexClass.Name IN ('ESMSiteLoader', 'ESMQualifier', 'ESMBackgroundRunner', 'ESMQuoteValidation') AND CreatedById = :UserInfo.getUserId() AND CreatedDate = LAST_N_DAYS:1)
                       OR (ApexClass.NamespacePrefix = 'vlocity_cmt' AND JobType = 'BatchApex' AND CreatedById = :UserInfo.getUserId() AND CreatedDate = LAST_N_DAYS:1))
                ORDER BY CreatedDate DESC LIMIT 20
            ]) {
                // ESM batches and our validation batches carry no quote reference: a finished one is kept only when THIS quote
                // shows its footprint (lines written / validation results saved) while it ran, so other quotes' jobs are not shown.
                if (!apexIds.contains(a.Id) && a.CompletedDate != null && !belongsToQuote(a, q.Id)) continue;
                Integer pct = a.TotalJobItems == null || a.TotalJobItems == 0 ? (a.Status == 'Completed' ? 100 : 0) : (Integer) Math.round(100.0 * a.JobItemsProcessed / a.TotalJobItems);
                jobs.add(new Map<String, Object>{ 'type' => a.ApexClass == null ? 'Batch' : a.ApexClass.Name, 'id' => a.Id, 'status' => a.Status, 'percent' => pct,
                    'errors' => a.NumberOfErrors, 'detail' => a.ExtendedStatus, 'started' => a.CreatedDate, 'completed' => a.CompletedDate });
            }
            Integer members = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE];
            Integer checked = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND vlocity_cmt__ServiceabilityLastCheckedDate__c != null WITH USER_MODE];
            Integer lines = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :q.Id WITH USER_MODE];
            Boolean anyRunning = esm.running;
            for (Object o : jobs) {
                String st = String.valueOf(((Map<String, Object>) o).get('status'));
                if (st == 'Queued' || st == 'Processing' || st == 'Preparing' || st == 'Holding' || st == 'In Progress' || st == 'InProgress' || st == 'Running') anyRunning = true;
            }
            Map<String, Object> details = new Map<String, Object>{
                'running' => anyRunning, 'esmJobRunning' => esm.running, 'jobs' => jobs,
                'progress' => new Map<String, Object>{ 'sites' => members, 'sitesQualified' => checked, 'quoteLines' => lines }
            };
            ESMIntentResult res = ESMIntentResult.ok('read', q.Id, (anyRunning ? 'Background work is still running on this quote.' : 'No background work is running on this quote.')
                + ' So far: ' + members + ' sites (' + checked + ' qualified), ' + lines + ' quote lines.', details);
            res.nextStep = anyRunning ? 'Check again in a minute or two; avoid other changes to this quote until it finishes.' : 'Continue with the next step (get_multisite_quote_summary shows what is left).';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('read', r.quoteId, e);
        }
    }
}