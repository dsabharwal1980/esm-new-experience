/** Coworker action (read only): the promotions that apply to the offers the user names, with what each gives. */
public with sharing class EsmCw_FindPromotions {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Exact offer names, comma separated, as returned by Find Products. Empty for every promotion.') public String productNames;
    }
    public class Output {
        @InvocableVariable(description='Promotions with what they give and the offers they apply to, one per line; or none.') public String promotions;
    }

    @InvocableMethod(label='ESM Coworker: Find Promotions' description='Lists the promotions that apply to the offers, with what each gives.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                EsmCoworkerStore.load(i.requestId);
                Set<String> offers = new Set<String>();
                if (String.isNotBlank(i.productNames)) for (String n : i.productNames.split(',')) if (String.isNotBlank(n)) offers.add(n.trim());
                List<Map<String, Object>> ps = EsmCwPromotions.available(offers);
                List<String> lines = new List<String>();
                for (Map<String, Object> p : ps) lines.add(EsmCwPromotions.describe(p) + ' · applies to ' + String.join((List<String>) p.get('offers'), ', '));
                o.promotions = lines.isEmpty() ? 'No promotion applies to ' + (offers.isEmpty() ? 'these offers' : String.join(new List<String>(offers), ', ')) + '.' : String.join(lines, '\n');
            } catch (Exception e) {
                o.promotions = 'Could not read the promotions: ' + e.getMessage();
            }
            outs.add(o);
        }
        return outs;
    }
}