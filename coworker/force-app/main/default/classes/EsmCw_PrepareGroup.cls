/** Coworker action: proposes a new quote group for the locations found that are not in a group yet. Nothing is created until the user applies it. */
public with sharing class EsmCw_PrepareGroup {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Name for the new quote group. Leave empty to use a name from the request.') public String groupName;
    }
    public class Output {
        @InvocableVariable(description='What was prepared, or why not.') public String result;
        @InvocableVariable(description='True when a proposal card was prepared.') public Boolean prepared;
    }

    @InvocableMethod(label='ESM Coworker: Prepare Quote Group' description='Proposes a new quote group with the locations found that are not in a group yet.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            o.prepared = false;
            try {
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                Map<String, Object> ctx = EsmCoworkerStore.context(r);
                List<String> ungrouped = EsmCoworkerStore.strs(ctx.get('foundUngroupedIds'));
                Integer found = EsmCoworkerStore.strs(ctx.get('foundIds')).size();
                if (found == 0) { o.result = 'Find the locations first.'; outs.add(o); continue; }
                if (ungrouped.isEmpty()) { o.result = 'All ' + found + ' locations found are already in a quote group; a location belongs to one group.'; outs.add(o); continue; }
                String name = String.isNotBlank(i.groupName) ? i.groupName.trim().left(80) : 'Sites ' + System.today().format();
                if ([SELECT COUNT() FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :r.Quote__c AND Name = :name] > 0) { o.result = 'There is already a quote group called "' + name + '"; choose another name.'; outs.add(o); continue; }
                List<Object> facts = new List<Object>{ ungrouped.size() + ' locations not in a group yet' };
                if (found > ungrouped.size()) facts.add('Left out: ' + (found - ungrouped.size()) + ' already in a group (a location belongs to one group)');
                List<String> unmatched = EsmCoworkerStore.strs(ctx.get('foundUnmatched'));
                if (!unmatched.isEmpty()) facts.add('Not found on the quote: ' + unmatched.size());
                facts.add('The new group starts without products');
                Map<String, Object> prop = new Map<String, Object>{ 'kind' => 'group', 'title' => 'New quote group · "' + name + '"', 'facts' => facts,
                    'payload' => new Map<String, Object>{ 'name' => name, 'memberIds' => ungrouped }, 'primary' => 'Create group with ' + ungrouped.size() + ' locations' };
                prop.putAll(EsmCoworkerApi.stamp(r.Quote__c));
                EsmCoworkerStore.addProposal(r, prop);
                o.prepared = true;
                o.result = 'Prepared a quote group proposal card: ' + String.join(facts, '. ') + '.';
            } catch (Exception e) { o.result = 'Could not prepare the group: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
}