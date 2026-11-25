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
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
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
                if (r.get('options') instanceof List<Object>) o.card = EsmHarnessView.forOptions(r);
            } catch (Exception e) { o.error = e.getMessage(); o.text = 'Could not do that: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
    static String describe(Map<String, Object> r) {
        if (!(r.get('options') instanceof List<Object>)) return 'Done.';
        List<String> lines = new List<String>{ '**' + ((List<Object>) r.get('options')).size() + ' ways to do it**' + (r.get('ready') == true ? '' : ' · _ESM is still pricing some; view again in a few seconds_') };
        Integer n = 0;
        for (Object x : (List<Object>) r.get('options')) { Map<String, Object> m = (Map<String, Object>) x; n++;
            Decimal after = EsmHarness.toDecimal(m.get('monthlyAfter'));
            lines.add('- **Option ' + n + ': ' + m.get('label') + '**' + (after == null ? '' : ' — ' + EsmHarnessSettings.money(after) + ' a month after') + ' · ' + EsmHarness.statusWords(String.valueOf(m.get('status')))
                + (r.get('pick') != null && String.valueOf(r.get('pick')) == String.valueOf(m.get('runId')) ? ' · **pick**' : '') + ' _(runId ' + m.get('runId') + ')_'); }
        if (r.get('pick') != null && r.get('pickWhy') != null) lines.add('> **Assistant’s pick:** ' + r.get('pickWhy'));
        lines.add('_Options group ' + r.get('group') + '. Choosing one applies it and discards the others._');
        return String.join(lines, '\n');
    }
}
