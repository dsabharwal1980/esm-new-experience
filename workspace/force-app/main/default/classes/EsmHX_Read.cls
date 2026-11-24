/** ESM Harness: Read. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Read {
    public class Input {
        @InvocableVariable(description='The Enterprise Quote Id.') public String quoteId;
        @InvocableVariable(description='Who is calling: Agent (default), MCP or IDE.') public String caller;
        @InvocableVariable(description='The model or surface, for example Agentforce, Claude, ChatGPT.') public String surface;
        @InvocableVariable(description='The person\'s request in their own words, kept on the record.') public String request;
        @InvocableVariable(required=true description='The capability name, exactly as listed by Find capabilities.') public String capability;
        @InvocableVariable(description='The inputs as JSON, for example {"city":"<city>","access":"<access value>"}.') public String inputsJson;
        @InvocableVariable(description='Ids selected on screen (sites or groups), comma separated.') public String selection;
    }
    public class Output {
        @InvocableVariable(description='What happened, in plain words, for the model to relay.') public String text;
        @InvocableVariable(description='The full result as JSON (for screens and tools).') public String json;
        @InvocableVariable(description='The run id, for changes.') public String runId;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }

    static EsmHarness.Context ctx(String quoteId, String caller, String surface, String request, String selection) {
        EsmHarness.Context c = new EsmHarness.Context(quoteId, EsmHarness.agentCaller(caller), surface);
        c.request = request;
        if (String.isNotBlank(selection)) { List<Object> sel = new List<Object>(); for (String x : EsmHarness.splitList(selection)) sel.add(x); c.vars.put('selection', sel); }
        return c;
    }
    static Map<String, Object> parse(String s) { return String.isBlank(s) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(s); }
    public static String questionsText(Object qs) {
        List<String> out = new List<String>();
        if (qs instanceof List<Object>) for (Object q : (List<Object>) qs) {
            Map<String, Object> m = (Map<String, Object>) q;
            List<String> opts = new List<String>();
            if (m.get('options') instanceof List<Object>) for (Object op : (List<Object>) m.get('options')) opts.add(String.valueOf(((Map<String, Object>) op).get('label')) + ' [' + String.valueOf(((Map<String, Object>) op).get('value')) + ']');
            out.add(m.get('prompt') + ' (answer input "' + m.get('input') + '"' + (opts.isEmpty() ? '' : '; choices: ' + String.join(opts, ' | ')) + ')');
        }
        return String.join(out, ' ');
    }
    public static String summary(Map<String, Object> r) {
        if (r.get('status') == 'Question') return 'Needs an answer before preparing: ' + questionsText(r.get('questions'));
        Map<String, Object> s = r.get('summary') instanceof Map<String, Object> ? (Map<String, Object>) r.get('summary') : new Map<String, Object>();
        List<String> facts = new List<String>();
        if (s.get('facts') instanceof List<Object>) for (Object f : (List<Object>) s.get('facts')) facts.add(String.valueOf(f));
        return r.get('status') + ': ' + (s.get('title') == null ? r.get('label') : s.get('title')) + '. ' + String.join(facts, '. ') + '. Risk ' + r.get('risk') + ', ' + r.get('decision') + ': ' + r.get('reason') + (r.get('message') == null ? '' : ' (' + r.get('message') + ')');
    }

    @InvocableMethod(label='ESM Harness: Read' description='Reads from the quote through a Read capability (sites, lines, prices, discounts, eligibility, readiness, similar quotes, history). Returns data and the widget to show it. If it returns questions, ask the person.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            EsmHarness.Context ctx = ctx(i.quoteId, i.caller, i.surface, i.request, i.selection);
            Map<String, Object> r = EsmHarness.read(i.capability, parse(i.inputsJson), ctx);
            o.json = JSON.serialize(r);
            o.card = EsmHarnessView.forRead(r);
            o.text = r.get('status') == 'Question' ? 'Needs an answer: ' + questionsText(r.get('questions')) : EsmHarnessView.text(o.card);
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
