/** Coworker action: what needs attention on the quote (same counts as the badge in the screens), plus the totals. Read-only. */
public with sharing class EsmCw_QuoteCheck {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
    }
    public class Output {
        @InvocableVariable(description='Totals and the things that need attention, one per line.') public String check;
    }
    @InvocableMethod(label='ESM Coworker: Quote Check' description='Lists what needs attention on the quote and its totals.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                EsmCoworkerStore.status(r.Id, 'Checking the quote…');
                Map<String, Object> ins = EsmCoworkerApi.insights(r.Quote__c);
                Map<String, Object> sum = EsmCartApi.getSummaryLines(r.Quote__c, '1', '1', null, null);
                List<String> lines = new List<String>{ 'Quote totals: ' + EsmCoworkerStore.money(sum.get('recurringTotal')) + ' a month, ' + EsmCoworkerStore.money(sum.get('oneTimeTotal')) + ' one-time, ' + sum.get('total') + ' quote lines.' };
                for (Object x : (List<Object>) ins.get('items')) lines.add('- ' + ((Map<String, Object>) x).get('title'));
                if (((List<Object>) ins.get('items')).isEmpty()) lines.add('Nothing needs attention.');
                o.check = String.join(lines, '\n');
            } catch (Exception e) { o.check = 'Could not check the quote: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
}