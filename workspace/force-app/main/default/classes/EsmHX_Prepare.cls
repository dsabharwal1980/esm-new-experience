/** ESM Harness: Prepare a change. One of the few generic actions every surface (the workspace agent, Hosted MCP for other models) uses for every capability. */
public with sharing class EsmHX_Prepare {
    public class Input {
        @InvocableVariable(description='The Enterprise Quote Id.') public String quoteId;
        @InvocableVariable(description='Who is calling: Agent (default), MCP or IDE.') public String caller;
        @InvocableVariable(description='The model or surface, for example Agentforce, Claude, ChatGPT.') public String surface;
        @InvocableVariable(description='The person\'s request in their own words, kept on the record.') public String request;
        @InvocableVariable(required=true description='The capability name, exactly as listed by Find capabilities.') public String capability;
        @InvocableVariable(description='The inputs as JSON, for example {"offer":"<offer name>","sites":"<which sites: a city, a quote group, selected>","setting":"<Setting> = <value>"}.') public String inputsJson;
        @InvocableVariable(description='Answers to earlier questions as JSON: {"inputName":"chosen value"}.') public String answersJson;
        @InvocableVariable(description='Answers the person asked to remember, as JSON list: [{"kind":"sites","phrase":"<words the person used>","means":"group:<group> & city:<city>"}].') public String rememberJson;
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
    /** The change in the ESM workspace (the org's app domain), where the person reviews and applies it. */
    public static String workspaceLink(String quoteId, String runId) {
        String host = System.DomainCreator.getOrgMyDomainHostname();
        String app = host.substringBefore('.my.salesforce.com') + '--c.my.salesforce.app';
        return 'https://' + app + '/app/c__ESM_Agentic_Workspace' + (String.isBlank(quoteId) || quoteId == 'null' ? '' : '?quoteId=' + quoteId + (String.isBlank(runId) ? '' : '&run=' + runId));
    }
    public static String summary(Map<String, Object> r) {
        if (r.get('status') == 'Question') return 'Needs an answer before preparing: ' + questionsText(r.get('questions'));
        if (r.get('status') == 'Preparing') return 'Preparing (' + r.get('name') + '): ESM is building and pricing it in a working cart. Check the status of run ' + r.get('runId') + ' in a few seconds; it becomes Previewed with the price and checks.';
        Map<String, Object> s = r.get('summary') instanceof Map<String, Object> ? (Map<String, Object>) r.get('summary') : new Map<String, Object>();
        List<String> facts = new List<String>();
        if (s.get('facts') instanceof List<Object>) for (Object f : (List<Object>) s.get('facts')) facts.add(String.valueOf(f));
        String link = r.get('runId') == null ? '' : ' Open it in the ESM workspace: ' + workspaceLink(String.valueOf(r.get('quoteId')), String.valueOf(r.get('runId')));
        return r.get('status') + ': ' + (s.get('title') == null ? r.get('label') : s.get('title')) + '. ' + String.join(facts, '. ') + '. Risk ' + r.get('risk') + ', ' + r.get('decision') + ': ' + r.get('reason') + (r.get('message') == null ? '' : ' (' + r.get('message') + ')') + link;
    }

    @InvocableMethod(label='ESM Harness: Prepare a change' description='Prepares a change (add an offer to sites, change a setting, add sites, draft a discount). ESM tries it in a working cart and prices it; nothing is on the quote yet. Returns a proposal with checks, risk and who must apply it, or questions to ask the person. To answer questions, call again with answersJson.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
            EsmHarness.Context ctx = ctx(i.quoteId, i.caller, i.surface, i.request, i.selection);
            Map<String, Object> inp = parse(i.inputsJson);
            if (String.isNotBlank(i.answersJson)) inp.put('answers', JSON.deserializeUntyped(i.answersJson));
            if (String.isNotBlank(i.rememberJson)) inp.put('remember', JSON.deserializeUntyped(i.rememberJson));
            Map<String, Object> r = EsmHarness.prepare(i.capability, inp, ctx);
            o.json = JSON.serialize(r);
            o.runId = String.valueOf(r.get('runId'));
            o.card = EsmHarnessView.forRun(r);
            o.text = r.get('status') == 'Question' || r.get('status') == 'Preparing' ? summary(r) : EsmHarnessView.text(o.card) + (r.get('runId') == null ? '' : ' Review and apply it in the ESM workspace: ' + workspaceLink(String.valueOf(r.get('quoteId')), String.valueOf(r.get('runId'))));
            } catch (Exception e) {
                o.error = e.getMessage();
                o.text = 'Not done: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}
