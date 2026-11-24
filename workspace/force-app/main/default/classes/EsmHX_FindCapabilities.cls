/** ESM Harness: Find capabilities. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_FindCapabilities {
    public class Input {
        @InvocableVariable(description='Read, Change or Create. Empty for all.') public String kind;
        @InvocableVariable(description='The Enterprise Quote Id, when there is one (for the card).') public String quoteId;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id, for changes.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }

    @InvocableMethod(label='ESM Harness: Find capabilities' description='Lists what the ESM harness can do on an Enterprise Quote: each capability with its inputs, whether it reads or changes, and who may apply it. Always choose a capability from this list; never invent one.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            List<Map<String, Object>> cat = EsmHarness.catalog(String.isBlank(i.kind) ? null : i.kind);
            o.card = EsmHarnessView.forCatalog(cat, i.quoteId);
            o.json = JSON.serialize(cat);
            List<String> lines = new List<String>();
            for (Map<String, Object> c : cat) lines.add(c.get('name') + ' (' + c.get('kind') + '): ' + c.get('description'));
            o.text = String.join(lines, '\n');
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
