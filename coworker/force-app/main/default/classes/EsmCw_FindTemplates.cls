/** Coworker action (read only): the approved cart templates for this quote, with their products. */
public with sharing class EsmCw_FindTemplates {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Words from the user, for example "store" or "voice". Empty for all templates.') public String searchText;
    }
    public class Output {
        @InvocableVariable(description='Templates with their products, monthly template price and promotions, one per line; or none.') public String templates;
    }

    @InvocableMethod(label='ESM Coworker: Find Templates' description='Lists the approved cart templates for this quote, with their products.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                List<Map<String, Object>> ts = EsmCwTemplates.search(r.Quote__c, i.searchText);
                List<String> lines = new List<String>();
                for (Map<String, Object> t : ts) { lines.add(EsmCwTemplates.describe(t)); if (lines.size() == 12) break; }
                o.templates = lines.isEmpty() ? 'No approved template matches' + (String.isBlank(i.searchText) ? '.' : ' "' + i.searchText + '".') : String.join(lines, '\n');
            } catch (Exception e) {
                o.templates = 'Could not read the templates: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}