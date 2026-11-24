/** ESM Harness: Undo an applied change. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Undo {
    public class Input {
        @InvocableVariable(required=true description='The run id of a change that was applied.') public String runId;
        @InvocableVariable(description='Who is calling: Agent (default) or MCP.') public String caller;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }

    @InvocableMethod(label='ESM Harness: Undo an applied change' description='Reverses a change that was applied: each step is undone through ESM in reverse order, in the background. Only the person who made the change can undo it; an agent only when the person allows agents to apply changes. Check progress with Status.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                Map<String, Object> r = EsmHarness.undoApplied((Id) i.runId, new EsmHarness.Context(null, EsmHarness.agentCaller(i.caller), null));
                o.card = EsmHarnessView.forRun(r);
                o.json = JSON.serialize(r);
                o.runId = i.runId;
                o.text = 'Undoing "' + r.get('label') + '" through ESM. Check its status in a few seconds; it becomes Undone when every step is reversed.';
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
