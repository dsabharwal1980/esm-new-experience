/**
 * Interim workaround (UC-8): runs a confirmed intent-tool commit in a background job.
 *
 * Why: the CME Integration Procedure engine (vlocity_cmt.VlocityTrackingService) calls UserInfo.getSessionId(),
 * which throws in Salesforce Hosted MCP sessions (Slack / Claude). Background jobs have no session, which the engine
 * handles, so the SAME OOTB ESM invocable actions succeed here. This class is not a wrapper: it re-runs our own
 * intent tool's commit (which calls the OOTB action) with the request the user already confirmed.
 *
 * Behaviour:
 *  - success  -> job Completed, bell notification with the result
 *  - failure  -> job Failed with the error (track_quote_jobs shows it); the whole job rolls back, so no half-done data
 *  - dryRun   -> runs everything, then rolls back on purpose and reports the outcome as the job error text
 */
public with sharing class ESMBackgroundRunner implements Queueable, Database.AllowsCallouts {

    public class BackgroundException extends Exception {}

    public String intent;
    public String quoteId;
    public String requestJson;
    public String what;
    public Boolean dryRun = false;

    public ESMBackgroundRunner(String intent, String quoteId, String requestJson, String what) {
        this.intent = intent;
        this.quoteId = quoteId;
        this.requestJson = requestJson;
        this.what = what;
    }

    public void execute(QueueableContext ctx) {
        ESMIntentCore.inBackground = true;
        if (!Test.isRunningTest()) System.attachFinalizer(new FailureNotice(what, quoteId, dryRun));
        ESMIntentResult res = dispatch(intent, requestJson);
        if (res == null || res.success != true) {
            // throwing marks the job Failed (error visible in track_quote_jobs) and rolls back all work in this job
            throw new BackgroundException(('FAILED: ' + what + ': ' + (res == null ? 'no result' : res.message)).left(250));
        }
        if (dryRun == true) {
            throw new BackgroundException(('DRYRUN OK (rolled back): ' + res.message + ' ' + String.valueOf(res.resultJson)).left(250));
        }
        if (String.isNotBlank(res.quoteId)) quoteId = res.quoteId;
        notifyUser('Done: ' + what, res.message);
    }

    public static ESMIntentResult dispatch(String intent, String requestJson) {
        switch on intent {
            when 'start_multisite_quote' {
                return ESMIntentStartQuote.handle((ESMIntentStartQuote.Request) JSON.deserialize(requestJson, ESMIntentStartQuote.Request.class));
            }
            when 'group_sites' {
                return ESMIntentGroupSites.handle((ESMIntentGroupSites.Request) JSON.deserialize(requestJson, ESMIntentGroupSites.Request.class));
            }
            when 'configure_offer_for_sites' {
                return ESMIntentConfigureOffer.handle((ESMIntentConfigureOffer.Request) JSON.deserialize(requestJson, ESMIntentConfigureOffer.Request.class));
            }
            when 'price_multisite_quote' {
                return ESMIntentPriceQuote.handle((ESMIntentPriceQuote.Request) JSON.deserialize(requestJson, ESMIntentPriceQuote.Request.class));
            }
            when 'generate_orders_for_sites' {
                return ESMIntentOrders.handle((ESMIntentOrders.Request) JSON.deserialize(requestJson, ESMIntentOrders.Request.class));
            }
            when else {
                return ESMIntentResult.fail('commit', null, 'Unknown background intent ' + intent);
            }
        }
    }

    void notifyUser(String title, String body) {
        ESMIntentCore.notify(title, body, String.isBlank(quoteId) ? null : Id.valueOf(quoteId));
    }

    /** Runs after the job; if it failed (and was rolled back), tells the user - bell and Slack - instead of failing silently. */
    public class FailureNotice implements Finalizer {
        String what;
        String quoteId;
        Boolean dryRun;
        public FailureNotice(String what, String quoteId, Boolean dryRun) { this.what = what; this.quoteId = quoteId; this.dryRun = dryRun; }
        public void execute(FinalizerContext ctx) {
            if (ctx.getResult() != ParentJobResult.UNHANDLED_EXCEPTION || dryRun == true) return;
            String err = ctx.getException() == null ? 'unknown error' : ctx.getException().getMessage();
            ESMIntentCore.notify('Failed: ' + what, 'Nothing was changed (the job was rolled back). ' + err.removeStart('FAILED: ').left(600), String.isBlank(quoteId) ? null : Id.valueOf(quoteId));
        }
    }
}