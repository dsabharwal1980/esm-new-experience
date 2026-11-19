/**
 * Shared core for the UC-8 multi-site quoting intent tools.
 * - Calls OOTB vlocity_cmt invocable actions (no wrappers) through Invocable.Action
 * - Runs ESM Integration Procedures
 * - Issues and verifies preview tokens (preview -> confirm -> commit)
 * - Guards against concurrent ESM async jobs on a quote
 * - Normalises errors into a message plus a suggested fix
 */
public with sharing class ESMIntentCore {

    public class ToolException extends Exception {}

    public interface ActionInvoker {
        Map<String, Object> invoke(String actionName, Map<String, Object> params);
    }

    public interface IpRunner {
        Map<String, Object> run(String ipName, Map<String, Object> input);
    }

    @TestVisible
    static ActionInvoker invoker = new ManagedActionInvoker();

    @TestVisible
    static IpRunner ipRunner = new OmniIpRunner();

    // ---------------------------------------------------------------- settings
    public class Settings {
        public Boolean useMockQualification = true;
        public Integer siteChunkSize = 200;
        public Integer qualifyChunkSize = 100;
        public Integer syncSiteLimit = 200;
        public String serviceSpecificationName = 'InternetAccess';
        public String previewSalt = 'SET-ME';   // redacted in this copy: set your own value (or PreviewSecret__c in ESM Intent Setting)
        public Boolean runEsmActionsInBackground = false;
        public Boolean slackBotEnabled = false;
        public Boolean slackDirectMessages = true;
        public Boolean slackChannelThreads = true;
        public String slackChannel = '#esm-quoting-demo';
    }

    @TestVisible
    static Settings cachedSettings;

    public static Settings settings() {
        if (cachedSettings != null) {
            return cachedSettings;
        }
        Settings s = new Settings();
        ESM_Intent_Setting__mdt rec = ESM_Intent_Setting__mdt.getInstance('Default');
        if (rec != null) {
            s.useMockQualification = rec.UseMockQualification__c == true;
            if (rec.SiteChunkSize__c != null) s.siteChunkSize = rec.SiteChunkSize__c.intValue();
            if (rec.QualifyChunkSize__c != null) s.qualifyChunkSize = rec.QualifyChunkSize__c.intValue();
            if (rec.SyncSiteLimit__c != null) s.syncSiteLimit = rec.SyncSiteLimit__c.intValue();
            if (String.isNotBlank(rec.ServiceSpecificationName__c)) s.serviceSpecificationName = rec.ServiceSpecificationName__c;
            if (String.isNotBlank(rec.PreviewSecret__c)) s.previewSalt = rec.PreviewSecret__c;
            s.runEsmActionsInBackground = rec.RunEsmActionsInBackground__c == true;
            s.slackBotEnabled = rec.SlackBotEnabled__c == true;
            s.slackDirectMessages = rec.SlackDirectMessages__c != false;
            s.slackChannelThreads = rec.SlackChannelThreads__c != false;
            if (String.isNotBlank(rec.SlackChannel__c)) s.slackChannel = rec.SlackChannel__c;
        }
        cachedSettings = s;
        return s;
    }

    // ---------------------------------------------------------------- OOTB actions
    public static Map<String, Object> invokeAction(String actionName, Map<String, Object> params) {
        Map<String, Object> out = invoker.invoke(actionName, params == null ? new Map<String, Object>() : params);
        return out == null ? new Map<String, Object>() : out;
    }

    /** Returns the business error reported by an OOTB action (they report errors inside a successful envelope). */
    public static String actionError(Map<String, Object> out) {
        for (String key : new List<String>{ 'error', 'errorMessage', '_error' }) {
            Object v = out.get(key);
            if (v != null && String.isNotBlank(String.valueOf(v)) && String.valueOf(v) != 'null') {
                return String.valueOf(v);
            }
        }
        return null;
    }

    public class ManagedActionInvoker implements ActionInvoker {
        public Map<String, Object> invoke(String actionName, Map<String, Object> params) {
            Invocable.Action action = Invocable.Action.createCustomAction('apex', 'vlocity_cmt', actionName);
            for (String key : params.keySet()) {
                Object v = params.get(key);
                if (v != null) {
                    // OOTB ESM actions declare ids as String inputs; Apex Id values are rejected ("can't convert to string")
                    if (v instanceof Id) v = String.valueOf(v);
                    action.setInvocationParameter(key, v);
                }
            }
            List<Invocable.Action.Result> results = action.invoke();
            Invocable.Action.Result r = results[0];
            if (!r.isSuccess()) {
                throw new ToolException(actionName + ' failed: ' + String.valueOf(r.getErrors()));
            }
            Map<String, Object> out = new Map<String, Object>();
            if (r.getOutputParameters() != null) {
                out.putAll(r.getOutputParameters());
            }
            return out;
        }
    }

    // ---------------------------------------------------------------- Integration Procedures
    public static Map<String, Object> runIp(String ipName, Map<String, Object> input) {
        Map<String, Object> out = ipRunner.run(ipName, input == null ? new Map<String, Object>() : input);
        out = out == null ? new Map<String, Object>() : out;
        if (out.containsKey('success') && out.get('success') == false) {
            Object res = out.get('result');
            String msg = ipName + ' failed';
            if (res instanceof Map<String, Object>) {
                Object e = ((Map<String, Object>) res).get('error');
                if (e != null) msg = String.valueOf(e);
            }
            throw new ToolException(msg);
        }
        return out;
    }

    public class OmniIpRunner implements IpRunner {
        public Map<String, Object> run(String ipName, Map<String, Object> input) {
            Object result = vlocity_cmt.IntegrationProcedureService.runIntegrationService(ipName, input, new Map<String, Object>());
            if (result == null) {
                return new Map<String, Object>();
            }
            if (result instanceof Map<String, Object>) {
                return (Map<String, Object>) result;
            }
            return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(result));
        }
    }

    // ---------------------------------------------------------------- async job guard
    public class JobInfo {
        public Boolean running = false;
        public String status;
        public List<String> jobIds = new List<String>();
        public String message;
    }

    public static JobInfo checkJobs(String quoteId) {
        JobInfo info = new JobInfo();
        Map<String, Object> out;
        try {
            out = invokeAction('B2BCmexAsyncJobStatusInvocable', new Map<String, Object>{ 'quoteId' => quoteId });
        } catch (Exception e) {
            // The OOTB job-status action can fail in some session types (e.g. MCP/JWT sessions);
            // fall back to reading ESM async process records and Apex batch jobs directly.
            return fallbackJobs(quoteId);
        }
        // In Slack / Claude sessions the OOTB action can come back with an error or an empty answer instead of throwing
        // (session bug E1). That is "unknown", not "running": read the job records directly instead.
        if (out == null || actionError(out) != null || out.get('status') == null) return fallbackJobs(quoteId);
        info.status = String.valueOf(out.get('status'));
        Object found = out.get('asyncJobFound');
        info.running = found == true || (found == null && info.status != 'success');
        for (String k : new List<String>{ 'esmAsyncJobIds', 'quoteCloneJobIds', 'apexBatchJobIds' }) {
            Object v = out.get(k);
            if (v instanceof List<Object>) {
                for (Object o : (List<Object>) v) info.jobIds.add(String.valueOf(o));
            } else if (v != null && String.isNotBlank(String.valueOf(v))) {
                info.jobIds.add(String.valueOf(v));
            }
        }
        // "running" without any job id cannot be shown to the user or tracked: confirm against the job records
        if (info.running && info.jobIds.isEmpty()) return fallbackJobs(quoteId);
        info.message = info.running
            ? 'A background job is still running on this quote (' + String.join(info.jobIds, ', ') + '). Wait for it to finish, then try again. Use track_quote_jobs to see progress.'
            : 'No background job running.';
        return info;
    }

    /** Job check without the OOTB action: running ESM async processes for the quote + running ESM Apex batches. */
    @TestVisible
    static JobInfo fallbackJobs(String quoteId) {
        JobInfo info = new JobInfo();
        info.status = 'fallback';
        String likeQuote = '%' + String.valueOf(quoteId).left(15) + '%';
        Set<String> doneStates = new Set<String>{ 'Completed', 'Complete', 'Failed', 'Succeeded', 'Success', 'Aborted', 'Cancelled', 'Error' };
        for (vlocity_cmt__AsyncProcess__c p : [
            SELECT Id, Name, vlocity_cmt__Status__c FROM vlocity_cmt__AsyncProcess__c
            WHERE (vlocity_cmt__ReferenceId__c LIKE :likeQuote OR Name LIKE :likeQuote) AND CreatedDate = LAST_N_DAYS:1
            ORDER BY CreatedDate DESC LIMIT 20
        ]) {
            if (!doneStates.contains(p.vlocity_cmt__Status__c)) {
                info.running = true;
                info.jobIds.add(p.Id);
            }
        }
        // ESM Add Products runs follow-up batches (e.g. moving lines to the quote) after the job it returns
        for (AsyncApexJob ej : [SELECT Id FROM AsyncApexJob WHERE ApexClass.NamespacePrefix = 'vlocity_cmt' AND ApexClass.Name LIKE 'B2BCmex%'
                                AND JobType IN ('BatchApex', 'Queueable') AND Status IN ('Queued', 'Preparing', 'Processing', 'Holding') LIMIT 5]) {
            info.running = true;
            info.jobIds.add(ej.Id);
        }
        for (vlocity_cmt__QuoteGroup__c g : [SELECT vlocity_cmt__AsyncJobId__c FROM vlocity_cmt__QuoteGroup__c
                                             WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__AsyncJobId__c != null LIMIT 50]) {
            String jid = g.vlocity_cmt__AsyncJobId__c;
            if (jid.startsWith('707')) {
                List<AsyncApexJob> js = [SELECT Status FROM AsyncApexJob WHERE Id = :jid LIMIT 1];
                if (!js.isEmpty() && (js[0].Status == 'Queued' || js[0].Status == 'Processing' || js[0].Status == 'Preparing' || js[0].Status == 'Holding')) {
                    info.running = true;
                    info.jobIds.add(jid);
                }
            }
        }
        info.message = info.running
            ? 'A background job is still running on this quote (' + String.join(info.jobIds, ', ') + '). Wait for it to finish, then try again. Use track_quote_jobs to see progress.'
            : 'No background job running.';
        return info;
    }

    // ---------------------------------------------------------------- background execution (interim workaround)
    /** True while ESMBackgroundRunner is re-running a confirmed commit inside a background job. */
    public static Boolean inBackground = false;

    @TestVisible
    static Boolean testAllowBackground = false;

    /**
     * Interim workaround for the CME Integration Procedure engine failing in Hosted MCP (Slack/Claude) sessions:
     * when enabled, a confirmed commit is handed to a background job that calls the SAME OOTB ESM action
     * (background jobs have no session, which the engine handles). Returns the "started" result, or null to run inline.
     */
    public static ESMIntentResult deferToBackground(String intent, String quoteId, Object request, String what) {
        if (inBackground || !settings().runEsmActionsInBackground) return null;
        if (Test.isRunningTest() && !testAllowBackground) return null; // org setting must not change other tests' behaviour
        Id jobId = System.enqueueJob(new ESMBackgroundRunner(intent, quoteId, JSON.serialize(request), what));
        ESMIntentResult res = ESMIntentResult.ok('commit', quoteId, what + ' - confirmed and started in the background (job ' + jobId + '). This usually takes under a minute.', new Map<String, Object>{ 'backgroundJobId' => jobId, 'intent' => intent });
        res.jobId = jobId;
        res.nextStep = 'Use track_quote_jobs with this jobId to see when it finishes (a notification is also sent), then get_multisite_quote_summary.';
        return res;
    }

    /** Bell notification to the signed-in user (ESM Quote Job Update). Never fails the caller. */
    public static void notify(String title, String body, Id targetId) {
        try {
            List<CustomNotificationType> t = [SELECT Id FROM CustomNotificationType WHERE DeveloperName = 'ESM_Quote_Job_Update' LIMIT 1];
            if (t.isEmpty()) return;
            Messaging.CustomNotification n = new Messaging.CustomNotification();
            n.setNotificationTypeId(t[0].Id);
            n.setTitle(String.isBlank(title) ? 'ESM quote update' : title.left(250));
            n.setBody(String.isBlank(body) ? title : body.left(750));
            n.setTargetId(targetId);
            n.send(new Set<String>{ UserInfo.getUserId() });
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'ESM notification not sent: ' + e.getMessage());
        }
        ESMSlackNotifier.post(title, body, targetId); // channel message, only once the webhook is set up
    }

    /** Throws if a job is running, so write intents never collide with ESM async work. */
    public static void assertNoRunningJob(String quoteId) {
        if (inBackground) return; // already checked in the conversation before the job was queued
        List<AsyncApexJob> mine = [SELECT Id FROM AsyncApexJob WHERE ApexClass.Name = 'ESMBackgroundRunner' AND CreatedById = :UserInfo.getUserId()
                                   AND Status IN ('Queued', 'Preparing', 'Processing', 'Holding') LIMIT 1];
        if (!mine.isEmpty()) {
            throw new ToolException('BLOCKED: A background change you confirmed is still running (job ' + mine[0].Id + '). Wait for it to finish, then try again. Use track_quote_jobs to see progress.');
        }
        JobInfo info = checkJobs(quoteId);
        if (info.running) {
            throw new ToolException('BLOCKED: ' + info.message);
        }
    }

    // ---------------------------------------------------------------- preview tokens
    /** Stateless signature: the commit must repeat the same intent, quote and payload as the preview. */
    public static String previewToken(String intent, String quoteId, String payload) {
        String raw = UserInfo.getUserId() + '|' + intent + '|' + quoteId + '|' + (payload == null ? '' : payload)
            + '|' + settings().previewSalt + '|' + String.valueOf(Date.today());
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(raw))).left(24);
    }

    public static void verifyToken(String token, String intent, String quoteId, String payload) {
        if (String.isBlank(token)) {
            throw new ToolException('Run this tool with mode=preview first, show the preview to the user, then call again with mode=commit and the previewToken.');
        }
        if (token != previewToken(intent, quoteId, payload)) {
            throw new ToolException('The previewToken does not match this request (inputs changed or the preview expired). Run mode=preview again.');
        }
    }

    // ---------------------------------------------------------------- errors
    public static String suggestFix(String message) {
        if (message == null) return null;
        String m = message.toLowerCase();
        if (m.contains('blocked')) return 'Wait for the running job to finish (track_quote_jobs), then retry.';
        if (m.contains('previewtoken') || m.contains('mode=preview')) return 'Call the tool with mode=preview, confirm with the user, then commit with the returned previewToken.';
        if (m.contains('pricebook') || m.contains('price list')) return 'Check the price list name and that the offer has an active price list entry in it.';
        if (m.contains('required')) return 'Provide the missing required input and try again.';
        if (m.contains('insufficient') || m.contains('access')) return 'The signed-in user lacks access; assign the ESM_MCP_User and ESM runtime permission sets.';
        return 'Review the message, correct the input, and run the preview again.';
    }

    // ---------------------------------------------------------------- helpers
    public static List<String> splitIds(String csv) {
        List<String> ids = new List<String>();
        if (String.isBlank(csv)) return ids;
        for (String p : csv.split('[,;\\s]+')) {
            if (String.isNotBlank(p)) ids.add(p.trim());
        }
        return ids;
    }

    /** "€3,760.00" in the user's currency (symbol for common currencies, else the ISO code). */
    public static String money(Decimal amount) {
        Map<String, String> symbols = new Map<String, String>{ 'EUR' => '€', 'USD' => '$', 'GBP' => '£', 'JPY' => '¥', 'INR' => '₹' };
        String code = UserInfo.getDefaultCurrency();
        String sym = symbols.containsKey(code) ? symbols.get(code) : code + ' ';
        return sym + (amount == null ? 0 : amount).setScale(2).format();
    }

    /** Loads an enterprise quote by Id, or by name (exact first, then partial) so users can say "the Acme Retail 60 sites quote". */
    public static Quote loadQuote(String quoteId) {
        if (String.isBlank(quoteId)) throw new ToolException('Give the quote Id (0Q0...) or the quote name.');
        String key = quoteId.trim();
        Boolean looksLikeId = (key.length() == 15 || key.length() == 18) && key.startsWith('0Q0') && key.isAlphanumeric();
        List<Quote> qs;
        if (looksLikeId) {
            qs = [SELECT Id, Name, AccountId, OpportunityId, Status, vlocity_cmt__PriceListId__c, vlocity_cmt__PriceListId__r.Name,
                         vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultBillingAccountId__c
                  FROM Quote WHERE Id = :key WITH USER_MODE LIMIT 1];
            if (qs.isEmpty()) throw new ToolException('Quote ' + key + ' was not found or you do not have access to it.');
            return qs[0];
        }
        String cleaned = key.removeEndIgnoreCase(' quote').trim();
        String likeKey = '%' + cleaned.replace('%', '').replace('_', '\\_') + '%';
        qs = [SELECT Id, Name, AccountId, OpportunityId, Status, vlocity_cmt__PriceListId__c, vlocity_cmt__PriceListId__r.Name,
                     vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultBillingAccountId__c, Account.Name, LastModifiedDate
              FROM Quote WHERE Name LIKE :likeKey WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 10];
        List<Quote> exact = new List<Quote>();
        for (Quote q : qs) if (q.Name.equalsIgnoreCase(key) || q.Name.equalsIgnoreCase(cleaned)) exact.add(q);
        if (exact.size() == 1) return exact[0];
        if (qs.size() == 1) return qs[0];
        if (qs.isEmpty()) throw new ToolException('No quote named like "' + key + '" was found (or you do not have access). Give the quote Id (0Q0...) or a more exact name.');
        List<String> options = new List<String>();
        for (Quote q : (exact.isEmpty() ? qs : exact)) options.add(q.Name + ' (' + q.Id + (q.Account == null ? '' : ', ' + q.Account.Name) + ')');
        throw new ToolException('Several quotes match "' + key + '": ' + String.join(options, '; ') + '. Ask the user which one and use its Id.');
    }
}