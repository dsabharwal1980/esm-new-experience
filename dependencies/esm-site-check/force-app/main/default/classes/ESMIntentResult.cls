/**
 * Common output for every UC-8 intent tool, so all tools answer in the same shape.
 */
public class ESMIntentResult {
    @InvocableVariable(label='Success' description='True when the request worked. A preview that found problems still returns true with the problems listed.')
    public Boolean success;

    @InvocableVariable(label='Mode' description='preview, commit or read')
    public String mode;

    @InvocableVariable(label='Message' description='Plain-language summary to show the user')
    public String message;

    @InvocableVariable(label='Preview Token' description='Returned by a preview. Pass it back with mode=commit, together with the exact same inputs, after the user confirms.')
    public String previewToken;

    @InvocableVariable(label='Result JSON' description='Structured details (sites, groups, prices, errors) as JSON for building tables')
    public String resultJson;

    @InvocableVariable(label='Job Id' description='Background job id when work continues asynchronously. Check progress with track_quote_jobs.')
    public String jobId;

    @InvocableVariable(label='Quote Id' description='Enterprise quote id the result relates to')
    public String quoteId;

    @InvocableVariable(label='Next Step' description='Suggested next action for the user')
    public String nextStep;

    @InvocableVariable(label='Fix' description='How to resolve the problem when success is false')
    public String fix;

    @InvocableVariable(label='Card' description='Display card for clients that show HXL cards (same information as the message).')
    public ESMCard card;

    public static ESMIntentResult ok(String mode, String quoteId, String message, Object details) {
        ESMIntentResult r = new ESMIntentResult();
        r.success = true;
        r.mode = mode;
        r.quoteId = quoteId;
        r.message = message;
        r.resultJson = details == null ? null : JSON.serialize(details, true);
        return r;
    }

    public static ESMIntentResult fail(String mode, String quoteId, Exception e) {
        return fail(mode, quoteId, e.getMessage());
    }

    public static ESMIntentResult fail(String mode, String quoteId, String message) {
        ESMIntentResult r = new ESMIntentResult();
        r.success = false;
        r.mode = mode;
        r.quoteId = quoteId;
        r.message = message;
        r.fix = ESMIntentCore.suggestFix(message);
        return r;
    }
}