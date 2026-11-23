/** ESM Harness: Discard a prepared change. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Discard {
    public class Input {
        @InvocableVariable(required=true description='The run id returned by Prepare.') public String runId;
        @InvocableVariable(description='Who is calling: Agent (default), MCP or IDE.') public String caller;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id, for changes.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
    }

    @InvocableMethod(label='ESM Harness: Discard a prepared change' description='Throws away a prepared change; the working cart ESM built for it is removed. The quote was never changed.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            Map<String, Object> r = EsmHarness.discard((Id) i.runId, new EsmHarness.Context(null, String.isBlank(i.caller) ? 'Agent' : i.caller, null));
            o.json = JSON.serialize(r);
            o.runId = i.runId;
            o.text = 'Discarded ' + r.get('name') + '. Nothing changed on the quote.';
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
