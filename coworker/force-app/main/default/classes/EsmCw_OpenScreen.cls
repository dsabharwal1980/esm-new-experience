/**
 * Coworker action: puts a card in the conversation with a button that opens a screen of the app - Create Final Orders, the Orders tab,
 * Add sites, Discounts or New deal (optionally filled in). Nothing changes until the user acts in that screen.
 */
public with sharing class EsmCw_OpenScreen {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(required=true description='finalOrders, orders, addSites, discounts or newDeal.') public String screen;
        @InvocableVariable(description='One sentence for the card: why this screen.') public String note;
    }
    public class Output { @InvocableVariable(description='What the card offers.') public String result; }

    static final Map<String, String> TITLES = new Map<String, String>{ 'finalorders' => 'Create final orders', 'orders' => 'Open the Orders tab', 'addsites' => 'Add sites',
        'discounts' => 'Open Discounts', 'newdeal' => 'Create Enterprise Quote' };
    static final Map<String, String> KEYS = new Map<String, String>{ 'finalorders' => 'finalOrders', 'orders' => 'orders', 'addsites' => 'addSites', 'discounts' => 'discounts', 'newdeal' => 'newDeal' };

    @InvocableMethod(label='ESM Coworker: Open Screen' description='Offers a button that opens Create Final Orders, the Orders tab, Add sites, Discounts or New deal.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                String k = (i.screen == null ? '' : i.screen.replaceAll('[^A-Za-z]', '').toLowerCase());
                if (!KEYS.containsKey(k)) throw new IllegalArgumentException('Unknown screen ' + i.screen);
                ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
                card(r, TITLES.get(k), String.isBlank(i.note) ? new List<String>() : new List<String>{ i.note }, new Map<String, Object>{ 'screen' => KEYS.get(k) });
                o.result = 'A card with a button "' + TITLES.get(k) + '" is shown; the user continues there.';
            } catch (Exception e) { o.result = 'Could not offer the screen: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    /** An information card with a button that opens a screen (kind screen, never applied). */
    public static String card(ESM_Coworker_Request__c r, String title, List<String> facts, Map<String, Object> payload) {
        return EsmCoworkerStore.addProposal(r, new Map<String, Object>{ 'kind' => 'screen', 'state' => 'Info', 'title' => title, 'facts' => facts, 'payload' => payload });
    }
}