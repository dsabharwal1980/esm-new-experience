/** ESM Harness: prepare my work now. The same preparation as overnight: changes the defined rules find are prepared and priced, waiting for the person. */
public with sharing class EsmHX_PrepareWork {
    public class Input {
        @InvocableVariable(description='Optional: one Enterprise Quote Id; empty for all the person\'s recent quotes.') public String quoteId;
    }
    public class Output {
        @InvocableVariable(description='What was prepared, in plain words, with quote and run Ids.') public String text;
        @InvocableVariable(description='The full result as JSON.') public String json;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
    }
    @InvocableMethod(label='ESM Harness: Prepare my work now' description='Looks across the person\'s recent quotes (or one quote) with the defined preparation rules, as is done overnight, and prepares the changes they find, priced by ESM. Nothing is applied: each waits for the person to review in My day.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                Map<String, Object> r = EsmHarnessPrep.run(String.isBlank(i.quoteId) ? null : (Id) i.quoteId);
                List<String> lines = new List<String>();
                for (Object x : (List<Object>) r.get('prepared')) { Map<String, Object> m = (Map<String, Object>) x; lines.add(m.get('quoteName') + ': ' + m.get('why') + ' [quoteId ' + m.get('quoteId') + ', runId ' + m.get('runId') + ']'); }
                o.text = (lines.isEmpty() ? 'Nothing new to prepare' : 'Prepared ' + lines.size() + ' change' + (lines.size() == 1 ? '' : 's') + ': ' + String.join(lines, '; ')) + ' (looked at ' + r.get('quotes') + ' quotes; ' + r.get('alreadyWaiting') + ' already waiting).';
                o.json = JSON.serialize(r);
            } catch (Exception e) { o.error = e.getMessage(); o.text = 'Could not prepare: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
}
