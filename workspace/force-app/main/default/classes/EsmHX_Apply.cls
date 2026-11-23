/** ESM Harness: Apply a prepared change. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Apply {
    public class Input {
        @InvocableVariable(required=true description='The run id returned by Prepare.') public String runId;
        @InvocableVariable(description='Who is calling: Agent (default), MCP or IDE.') public String caller;
        @InvocableVariable(description='The model or surface.') public String surface;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id, for changes.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
    }

    @InvocableMethod(label='ESM Harness: Apply a prepared change' description='Applies a change prepared earlier, through ESM, then reads the quote back to check it. An agent may only apply when the decision is Allow and the person allows agents to apply; otherwise tell the person to apply it in the workspace.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            EsmHarness.Context ctx = new EsmHarness.Context(null, String.isBlank(i.caller) ? 'Agent' : i.caller, i.surface);
            Map<String, Object> r = EsmHarness.apply((Id) i.runId, ctx);
            o.json = JSON.serialize(r);
            o.runId = i.runId;
            o.text = 'Applying through ESM in the background (' + r.get('name') + '). The quote is read back when it finishes; the status shows Verified or Mismatch.';
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
