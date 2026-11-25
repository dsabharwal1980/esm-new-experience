/** ESM Harness: a plan from a customer document. The text (RFP, tender, site schedule, email) becomes ordinary harness steps; nothing is created. */
public with sharing class EsmHX_PlanDocument {
    public class Input {
        @InvocableVariable(description='The Enterprise Quote Id, to add to that quote. Leave empty for a new quote: the first step then starts the deal.') public String quoteId;
        @InvocableVariable(required=true description='The document text, as the person pasted or attached it.') public String text;
        @InvocableVariable(description='The file name, if there is one (it can name the quote).') public String fileName;
        @InvocableVariable(description='Optional: the customer, when the document does not name it.') public String customer;
    }
    public class Output {
        @InvocableVariable(description='The plan in plain words: the steps, each with its capability and inputs.') public String text;
        @InvocableVariable(description='The full plan as JSON: steps with capability, inputs and why.') public String json;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }
    @InvocableMethod(label='ESM Harness: Plan from a document' description='Read-only. Reads the sites and services in a customer document into a plan of ordinary changes: start the deal (for a new quote), add the sites in groups, add the services asked for. Nothing is created. Prepare each step with Prepare a change (capability and inputs as given, quoteId once the deal exists), and let the person apply each.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                Map<String, Object> p = EsmHarnessDocument.plan(String.isBlank(i.quoteId) ? null : i.quoteId, new Map<String, Object>{ 'text' => i.text, 'fileName' => i.fileName, 'customer' => i.customer });
                List<String> steps = new List<String>(); Integer n = 0;
                for (Object x : (List<Object>) p.get('steps')) { Map<String, Object> s = (Map<String, Object>) x; n++;
                    steps.add(n + '. ' + s.get('label') + ' (capability ' + s.get('capability') + ', inputs ' + JSON.serialize(s.get('inputs')).left(300) + ')'); }
                o.card = EsmHarnessView.forPlan(p);
                o.text = EsmHarnessView.text(o.card) + '\n\n**Steps (capability and inputs, to prepare one by one)**\n' + String.join(steps, '\n');
                o.json = JSON.serialize(p);
            } catch (Exception e) { o.error = e.getMessage(); o.text = 'Could not read the document: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
}
