/** ESM Harness: Status of a change. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Status {
    public class Input {
        @InvocableVariable(required=true description='The run id returned by Prepare.') public String runId;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id, for changes.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }

    @InvocableMethod(label='ESM Harness: Status of a change' description='Returns the status of a prepared or applied change: Preparing, Previewed, Question, Blocked, Applying, Verified, Mismatch, Failed, Discarded, with the read-back and every stage.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            ESM_Harness_Run__c run = EsmHarness.load((Id) i.runId);
            Map<String, Object> r = EsmHarness.view(run, EsmHarness.capabilities().get(run.Capability__c));
            o.json = JSON.serialize(r);
            o.runId = i.runId;
            o.card = EsmHarnessView.forRun(r);
            o.text = '"' + r.get('label') + '": ' + EsmHarness.statusWords(String.valueOf(r.get('status'))) + (r.get('message') == null ? '' : ' · ' + r.get('message'))
                + ' In the ESM workspace: ' + EsmHX_Prepare.workspaceLink(String.valueOf(r.get('quoteId')), String.valueOf(r.get('runId')));
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
