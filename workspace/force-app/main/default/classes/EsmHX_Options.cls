/** ESM Harness: options to compare. Two or three versions of one change, each prepared and priced by ESM; then the chosen one stays and the others go. */
public with sharing class EsmHX_Options {
    public class Input {
        @InvocableVariable(required=true description='prepare (make the options), view (see them, with the pick within a budget) or choose (keep one).') public String mode;
        @InvocableVariable(description='The Enterprise Quote Id.') public String quoteId;
        @InvocableVariable(description='prepare: the Change capability, as listed by Find capabilities.') public String capability;
        @InvocableVariable(description='prepare: the inputs shared by all options, as JSON.') public String inputsJson;
        @InvocableVariable(description='prepare: the input that differs between options, for example "offer" or "settings".') public String vary;
        @InvocableVariable(description='prepare: two or three values for that input, separated by |, for example "BT Net 1G|BT Net 500M".') public String values;
        @InvocableVariable(description='view and choose: the options group from prepare.') public String optionGroup;
        @InvocableVariable(description='view: optional monthly budget for the pick.') public Decimal budget;
        @InvocableVariable(description='choose: the run Id of the option to keep.') public String runId;
        @InvocableVariable(description='Who is calling: Agent (default) or MCP.') public String caller;
        @InvocableVariable(description='The model or surface, for example Claude, Slack.') public String surface;
    }
    public class Output {
        @InvocableVariable(description='The options in plain words: each with its monthly price after, its status and run Id, and the pick.') public String text;
        @InvocableVariable(description='The full result as JSON.') public String json;
        @InvocableVariable(description='The options group, to view or choose later.') public String optionGroup;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
    }
    @InvocableMethod(label='ESM Harness: Options to compare' description='Prepares two or three versions of one change (for example two offers, or two speeds) so the person can compare them priced by ESM; nothing on the quote changes. view shows them with the pick (within a budget if given); choose keeps one and discards the others. The kept one is applied like any prepared change.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                EsmHarness.Context c = new EsmHarness.Context(i.quoteId, EsmHarness.agentCaller(i.caller), String.isBlank(i.surface) ? 'Assistant' : i.surface);
                Map<String, Object> r;
                if (i.mode == 'prepare') {
                    List<Object> vals = new List<Object>(); for (String v : (i.values == null ? '' : i.values).split('\\|')) if (String.isNotBlank(v)) vals.add(v.trim());
                    r = EsmHarnessOptions.prepare(i.quoteId, i.capability, String.isBlank(i.inputsJson) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(i.inputsJson), i.vary, vals, c);
                } else if (i.mode == 'choose') r = EsmHarnessOptions.choose(i.optionGroup, (Id) i.runId, c);
                else r = EsmHarnessOptions.view(i.optionGroup, i.budget);
                o.json = JSON.serialize(r);
                o.optionGroup = r.get('group') == null ? i.optionGroup : String.valueOf(r.get('group'));
                o.text = describe(r);
            } catch (Exception e) { o.error = e.getMessage(); o.text = 'Could not do that: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
    static String describe(Map<String, Object> r) {
        if (!(r.get('options') instanceof List<Object>)) return 'Done: ' + JSON.serialize(r).left(500);
        List<String> lines = new List<String>();
        for (Object x : (List<Object>) r.get('options')) { Map<String, Object> m = (Map<String, Object>) x;
            lines.add(m.get('label') + ': ' + m.get('status') + (m.get('monthlyAfter') == null ? '' : ', ' + EsmHarnessSettings.money(EsmHarness.toDecimal(m.get('monthlyAfter'))) + ' a month after') + ' (runId ' + m.get('runId') + ')'); }
        return (r.get('ready') == true ? 'All options are priced. ' : 'ESM is still pricing some options; view again in a few seconds. ') + String.join(lines, '; ') + '.'
            + (r.get('pick') == null ? '' : ' Pick: ' + r.get('pickWhy')) + ' Options group ' + r.get('group') + '.';
    }
}
