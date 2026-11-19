/**
 * Validates an enterprise quote site by site and stores the results (ESM_Validation_Result__c).
 *
 * Why site by site: ESM "Get Cart Items" with validation returns full attribute and price detail (~36 KB per line), so a
 * large quote cannot be read in one call. Reading one offer line (CPQ getCartsItemsById, validate=true) returns only that
 * site's messages and scales by chunking.
 *
 * Runs as Batch Apex (10 offer lines per batch): no limit on chained jobs (trial orgs stop queueable chains after 5),
 * so it scales to very large quotes (50,000 lines = 5,000 batches).
 * Waits until ESM is idle before validating: ESM Add Products runs a SECOND batch (B2BCmexMoveQLIsWcToEC) after the job
 * it returns, and validating while that runs causes row-lock failures that silently drop sites (seen 18 Oct, load test).
 * While ESM is busy the batch validates nothing and re-schedules itself a minute later.
 * After an add, every requested site without an offer line gets its own NO_LINES_CREATED error (ESM can finish
 * "Completed" with some sites missing), so the summary shows it and orders stay blocked.
 */
public with sharing class ESMQuoteValidation implements Database.Batchable<SObject>, Database.AllowsCallouts, Database.Stateful {

    public interface ItemReader {
        Map<String, Object> read(String cartId, String rootLineId);
    }

    /** OOTB CPQ read of one offer line with validation (no wrapper). */
    public class CpqItemReader implements ItemReader {
        public Map<String, Object> read(String cartId, String rootLineId) {
            Map<String, Object> output = new Map<String, Object>();
            new vlocity_cmt.CpqAppHandler().invokeMethod('getCartsItemsById',
                new Map<String, Object>{ 'cartId' => cartId, 'id' => rootLineId, 'validate' => true, 'price' => false },
                output, new Map<String, Object>());
            return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(output));
        }
    }

    @TestVisible
    static ItemReader reader = new CpqItemReader();
    @TestVisible
    static Boolean busyOverride;

    public static final Integer LINES_PER_JOB = 10;
    public static final Integer MAX_WAIT_ATTEMPTS = 60;      // one per minute
    public static final Integer ESM_GRACE_SECONDS = 90;      // ESM starts its follow-up batch a few seconds after the first ends

    public Id quoteId;
    public List<Id> rootIds;      // offer lines to validate (null = resolve from memberIds or the whole quote)
    public List<Id> memberIds;    // optional: validate these sites' offer lines once they exist
    public String waitForJobId;   // optional: ESM job that must finish first
    public String runId;
    public Integer attempt = 0;
    public Integer total = 0;
    Boolean deferred = false;

    public ESMQuoteValidation(Id quoteId, List<Id> rootIds, List<Id> memberIds, String waitForJobId) {
        this.quoteId = quoteId;
        this.rootIds = rootIds;
        this.memberIds = memberIds;
        this.waitForJobId = waitForJobId;
        this.runId = String.valueOf(Datetime.now().getTime());
    }

    /** Starts validation in the background and returns the batch job id. */
    public static Id start(Id quoteId, List<Id> rootIds, List<Id> memberIds, String waitForJobId) {
        return Database.executeBatch(new ESMQuoteValidation(quoteId, rootIds, memberIds, waitForJobId), LINES_PER_JOB);
    }

    public Database.QueryLocator start(Database.BatchableContext ctx) {
        ESMIntentCore.inBackground = true;
        deferred = attempt < MAX_WAIT_ATTEMPTS && esmBusy(quoteId, waitForJobId);
        if (deferred) return Database.getQueryLocator([SELECT Id FROM QuoteLineItem WHERE Id = null]);
        markRunning(quoteId, runId, true);
        Set<Id> groupIds = new Set<Id>();
        if (rootIds == null && memberIds != null && !memberIds.isEmpty()) {
            for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds AND vlocity_cmt__QuoteGroupId__c != null]) groupIds.add(m.vlocity_cmt__QuoteGroupId__c);
        }
        List<Id> roots = rootIds == null ? new List<Id>() : rootIds;
        List<Id> members = memberIds == null ? new List<Id>() : memberIds;
        Id qid = quoteId;
        String q = 'SELECT Id FROM QuoteLineItem WHERE QuoteId = :qid AND vlocity_cmt__ParentItemId__c = null'
            + (rootIds != null ? ' AND Id IN :roots'
               : (members.isEmpty() ? '' : ' AND (vlocity_cmt__QuoteMemberId__c IN :members OR (vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c IN :groupIds))'))
            + ' ORDER BY vlocity_cmt__LineNumber__c';
        return Database.getQueryLocator(q);
    }

    public void execute(Database.BatchableContext ctx, List<SObject> scope) {
        ESMIntentCore.inBackground = true;
        List<Id> ids = new List<Id>();
        for (SObject o : scope) ids.add(o.Id);
        validateLines(quoteId, ids, runId);
        total += ids.size();
    }

    public void finish(Database.BatchableContext ctx) {
        if (deferred) {
            ESMQuoteValidation next = new ESMQuoteValidation(quoteId, rootIds, memberIds, waitForJobId);
            next.runId = runId;
            next.attempt = attempt + 1;
            if (!Test.isRunningTest()) System.scheduleBatch(next, 'ESM validation ' + quoteId + ' ' + runId + ' #' + next.attempt, 1, LINES_PER_JOB);
            return;
        }
        markRunning(quoteId, runId, false);
        Integer missing = 0;
        if (String.isNotBlank(waitForJobId) && memberIds != null && !memberIds.isEmpty()) missing = recordMissingSites(quoteId, memberIds, waitForJobId, runId);
        Map<String, Object> s = summary(quoteId);
        if (missing > 0) {
            ESMIntentCore.notify('Products missing on ' + missing + ' site(s)', 'ESM finished, but ' + missing + ' of the ' + memberIds.size()
                + ' selected site(s) have no offer. Add the offer to those sites again; orders stay blocked until then.', quoteId);
        } else {
            ESMIntentCore.notify('Validation finished: ' + s.get('errors') + ' error(s) on ' + s.get('sitesWithErrors') + ' site(s)',
                'Checked ' + total + ' offer line(s). Ask for the quote errors to see them per site.', quoteId);
        }
    }

    /** One RUNNING row per quote while a validation pass runs, so a second request does not start a parallel pass. */
    public static void markRunning(Id quoteId, String runId, Boolean isOn) {
        delete [SELECT Id FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId AND Severity__c = 'RUNNING' AND (RunId__c = :runId OR CheckedAt__c < :Datetime.now().addHours(-3))];
        if (isOn) insert new ESM_Validation_Result__c(Quote__c = quoteId, RootLineId__c = 'RUNNING', Severity__c = 'RUNNING', RunId__c = runId, CheckedAt__c = Datetime.now());
    }

    /** True if a validation pass for the quote is running or waiting to restart. */
    public static Boolean isRunning(Id quoteId) {
        Integer marks = [SELECT COUNT() FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId AND Severity__c = 'RUNNING' AND CheckedAt__c > :Datetime.now().addHours(-3)];
        String pattern = 'ESM validation ' + quoteId + '%';
        Integer waiting = [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :pattern AND State IN ('WAITING', 'ACQUIRED', 'EXECUTING')];
        return marks + waiting > 0;
    }

    /** True while ESM is still working: the given job, any ESM Enterprise Sales batch/queueable, or one that ended moments ago. */
    public static Boolean esmBusy(Id quoteId, String waitForJobId) {
        if (busyOverride != null) return busyOverride;
        Set<String> active = new Set<String>{ 'Queued', 'Preparing', 'Processing', 'Holding' };
        if (String.isNotBlank(waitForJobId)) {
            if (waitForJobId.startsWith('707')) {
                List<AsyncApexJob> js = [SELECT Status FROM AsyncApexJob WHERE Id = :waitForJobId LIMIT 1];
                if (!js.isEmpty() && active.contains(js[0].Status)) return true;
            } else {
                List<vlocity_cmt__AsyncProcess__c> ps;
                try { ps = [SELECT vlocity_cmt__Status__c FROM vlocity_cmt__AsyncProcess__c WHERE Id = :waitForJobId LIMIT 1]; } catch (Exception e) { ps = new List<vlocity_cmt__AsyncProcess__c>(); }
                if (!ps.isEmpty() && !new Set<String>{ 'Success', 'Succeeded', 'Completed', 'Complete', 'Failed', 'Error', 'Aborted', 'Cancelled' }.contains(ps[0].vlocity_cmt__Status__c)) return true;
            }
        }
        Datetime recent = Datetime.now().addSeconds(-ESM_GRACE_SECONDS);
        Integer esmJobs = [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.NamespacePrefix = 'vlocity_cmt' AND ApexClass.Name LIKE 'B2BCmex%'
                           AND JobType IN ('BatchApex', 'Queueable') AND (Status IN :active OR CompletedDate > :recent)];
        return esmJobs > 0;
    }

    /** One NO_LINES_CREATED error per requested site that has no offer line (own line or its group's line). */
    public static Integer recordMissingSites(Id quoteId, List<Id> memberIds, String jobId, String runId) {
        Set<Id> covered = new Set<Id>();
        Set<Id> groupsWithLines = new Set<Id>();
        for (QuoteLineItem l : [SELECT vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteGroupId__c FROM QuoteLineItem
                                WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null LIMIT 50000]) {
            if (l.vlocity_cmt__QuoteMemberId__c != null) covered.add(l.vlocity_cmt__QuoteMemberId__c);
            else if (l.vlocity_cmt__QuoteGroupId__c != null) groupsWithLines.add(l.vlocity_cmt__QuoteGroupId__c);
        }
        List<ESM_Validation_Result__c> rows = new List<ESM_Validation_Result__c>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, Name, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds]) {
            if (covered.contains(m.Id) || (m.vlocity_cmt__QuoteGroupId__c != null && groupsWithLines.contains(m.vlocity_cmt__QuoteGroupId__c))) continue;
            rows.add(new ESM_Validation_Result__c(Quote__c = quoteId, RootLineId__c = 'NL:' + String.valueOf(m.Id).left(15), Site__c = m.Id, SiteName__c = m.Name,
                CheckedAt__c = Datetime.now(), RunId__c = runId, Severity__c = 'ERROR', Code__c = 'NO_LINES_CREATED',
                Message__c = 'ESM finished job ' + jobId + ' but this site has no offer line. Add the offer to this site again.'));
        }
        delete [SELECT Id FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId AND (RootLineId__c LIKE 'NL:%' OR RootLineId__c = 'NO_LINES') AND (Site__c IN :memberIds OR Site__c = null)];
        insert rows;
        return rows.size();
    }

    /** Validates the given offer lines and replaces their stored results. */
    public static void validateLines(Id quoteId, List<Id> rootLineIds, String runId) {
        Map<Id, QuoteLineItem> roots = new Map<Id, QuoteLineItem>([
            SELECT Id, Product2.Name, vlocity_cmt__QuoteMemberId__c, vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteGroupId__r.Name
            FROM QuoteLineItem WHERE Id IN :rootLineIds WITH USER_MODE
        ]);
        Set<String> childIds = new Set<String>();
        List<ESM_Validation_Result__c> rows = new List<ESM_Validation_Result__c>();
        Map<String, List<Map<String, Object>>> messagesByRoot = new Map<String, List<Map<String, Object>>>();
        for (Id rid : rootLineIds) {
            List<Map<String, Object>> msgs = new List<Map<String, Object>>();
            try {
                Map<String, Object> out;
                try {
                    out = reader.read(String.valueOf(quoteId), String.valueOf(rid));
                } catch (Exception first) {
                    out = reader.read(String.valueOf(quoteId), String.valueOf(rid)); // one retry: ESM reads can fail transiently under load
                }
                Object res = out.get('result') instanceof Map<String, Object> ? out.get('result') : out;
                Object msgList = ((Map<String, Object>) res).get('messages');
                if (msgList instanceof List<Object>) {
                    for (Object m : (List<Object>) msgList) if (m instanceof Map<String, Object>) msgs.add((Map<String, Object>) m);
                }
            } catch (Exception e) {
                msgs.add(new Map<String, Object>{ 'severity' => 'ERROR', 'code' => 'READ_FAILED', 'message' => ('Could not validate this site: ' + e.getMessage()).left(3900) });
            }
            for (Map<String, Object> m : msgs) {
                String mid = String.valueOf(m.get('messageId'));
                if (String.isNotBlank(mid) && mid != 'null') childIds.add(mid.substringBefore('|'));
            }
            messagesByRoot.put(String.valueOf(rid), msgs);
        }
        Map<String, String> productByLine = new Map<String, String>();
        Set<Id> lineIds = new Set<Id>();
        for (String c : childIds) if (c.length() >= 15 && c.startsWith('0QL')) lineIds.add(c);
        for (QuoteLineItem l : [SELECT Id, Product2.Name FROM QuoteLineItem WHERE Id IN :lineIds WITH USER_MODE]) productByLine.put(String.valueOf(l.Id).left(15), l.Product2.Name);
        Datetime now = Datetime.now();
        for (Id rid : rootLineIds) {
            QuoteLineItem root = roots.get(rid);
            List<Map<String, Object>> msgs = messagesByRoot.get(String.valueOf(rid));
            ESM_Validation_Result__c base = new ESM_Validation_Result__c(Quote__c = quoteId, RootLineId__c = rid, CheckedAt__c = now, RunId__c = runId,
                Site__c = root == null ? null : root.vlocity_cmt__QuoteMemberId__c,
                SiteName__c = root == null ? null : (root.vlocity_cmt__QuoteMemberId__r != null ? root.vlocity_cmt__QuoteMemberId__r.Name
                    : (root.vlocity_cmt__QuoteGroupId__r != null ? 'Group: ' + root.vlocity_cmt__QuoteGroupId__r.Name : null)));
            if (msgs.isEmpty()) {
                ESM_Validation_Result__c ok = base.clone();
                ok.Severity__c = 'OK';
                ok.Product__c = root == null ? null : root.Product2.Name;
                rows.add(ok);
                continue;
            }
            for (Map<String, Object> m : msgs) {
                ESM_Validation_Result__c r = base.clone();
                String mid = String.valueOf(m.get('messageId'));
                String line = String.isBlank(mid) || mid == 'null' ? String.valueOf(rid) : mid.substringBefore('|');
                r.LineId__c = line.left(18);
                r.Product__c = productByLine.containsKey(line.left(15)) ? productByLine.get(line.left(15)) : (root == null ? null : root.Product2.Name);
                r.Severity__c = String.valueOf(m.get('severity')).left(20);
                r.Code__c = String.valueOf(m.get('code')).left(40);
                r.Message__c = String.valueOf(m.get('message')).left(3900);
                rows.add(r);
            }
        }
        Set<Id> sitesValidated = new Set<Id>();
        for (QuoteLineItem r : roots.values()) if (r.vlocity_cmt__QuoteMemberId__c != null) sitesValidated.add(r.vlocity_cmt__QuoteMemberId__c);
        delete [SELECT Id FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId AND (RootLineId__c IN :rootLineIds OR RootLineId__c = 'NO_LINES'
                OR (RootLineId__c LIKE 'NL:%' AND Site__c IN :sitesValidated))];
        insert rows;
    }

    /** Stored results for a quote: counts, freshness and the first errors (instant, no ESM call). */
    public static Map<String, Object> summary(Id quoteId) {
        Integer errors = 0, warnings = 0, okLines = 0;
        Boolean running = false;
        Set<String> sitesWithErrors = new Set<String>(), checkedRoots = new Set<String>();
        Datetime lastChecked;
        List<Object> sample = new List<Object>();
        // only results for offer lines that are on the quote now (lines replaced by ESM leave old results behind)
        Set<String> currentRoots = new Set<String>();
        for (QuoteLineItem l : [SELECT Id FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 50000]) currentRoots.add(String.valueOf(l.Id));
        for (ESM_Validation_Result__c r : [SELECT RootLineId__c, SiteName__c, Product__c, Severity__c, Code__c, Message__c, CheckedAt__c
                                           FROM ESM_Validation_Result__c WHERE Quote__c = :quoteId WITH USER_MODE ORDER BY Severity__c, SiteName__c LIMIT 50000]) {
            if (r.Severity__c == 'RUNNING') { running = true; continue; }
            Boolean marker = r.RootLineId__c.startsWith('NL:') || r.RootLineId__c == 'NO_LINES';
            if (!marker && !currentRoots.contains(r.RootLineId__c)) continue;
            if (!r.RootLineId__c.startsWith('NO_LINES') && !r.RootLineId__c.startsWith('NL:')) checkedRoots.add(r.RootLineId__c);
            if (lastChecked == null || r.CheckedAt__c > lastChecked) lastChecked = r.CheckedAt__c;
            if (r.Severity__c == 'OK') { okLines++; continue; }
            if (r.Severity__c == 'ERROR') { errors++; sitesWithErrors.add(r.SiteName__c); } else warnings++;
            if (sample.size() < 20) sample.add(new Map<String, Object>{ 'site' => r.SiteName__c, 'product' => r.Product__c, 'severity' => r.Severity__c, 'code' => r.Code__c, 'message' => r.Message__c });
        }
        Integer rootCount = currentRoots.size();
        Datetime lastChange;
        for (AggregateResult ar : [SELECT MAX(LastModifiedDate) m FROM QuoteLineItem WHERE QuoteId = :quoteId WITH USER_MODE]) lastChange = (Datetime) ar.get('m');
        Boolean stale = lastChecked == null || (lastChange != null && lastChange > lastChecked.addSeconds(60)) || checkedRoots.size() < rootCount;
        return new Map<String, Object>{
            'validated' => lastChecked != null, 'lastChecked' => lastChecked, 'upToDate' => !stale && !running, 'running' => running,
            'offerLines' => rootCount, 'offerLinesChecked' => checkedRoots.size(),
            'errors' => errors, 'warnings' => warnings, 'sitesWithErrors' => sitesWithErrors.size(), 'firstMessages' => sample
        };
    }
}