/**
 * Coworker action (read only): the customer around the open quote - its other quotes, the products already installed at its
 * sites (and which locations of this quote have them) and its orders. Changes are only ever made on the open quote.
 * Locations that already have a product are remembered as found, so "add ... to these" works next.
 */
public with sharing class EsmCw_Customer {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='quotes, installed, orders or all (default all).') public String focus;
        @InvocableVariable(description='Installed product or range to look for, for example BT Net or Full Fibre. Empty for every product.') public String productName;
    }
    public class Output {
        @InvocableVariable(description='What the customer has: quotes, installed products by site, orders.') public String customer;
    }

    @InvocableMethod(label='ESM Coworker: Customer View' description='Reads the customer of the open quote: other quotes, installed products at its sites (and which locations on this quote have them), and orders.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try { o.customer = describe(i); } catch (Exception e) { o.customer = 'Could not read the customer: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    public static String describe(Input i) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
        EsmCoworkerStore.status(r.Id, 'Reading the customer…');
        String focus = String.isBlank(i.focus) ? 'all' : i.focus.trim().toLowerCase();
        Map<String, Object> v = EsmQuoteSetup.account(r.Quote__c, null);
        // the products asked about: the ones the agent named and any installed product named in the user's own words
        String asked = ((i.productName == null ? '' : i.productName) + ' ').toLowerCase();
        String said = (r.Request_Text__c == null ? '' : r.Request_Text__c).toLowerCase();
        if (String.isNotBlank(i.productName)) {
            List<Object> keep = new List<Object>();
            for (Object o : (List<Object>) v.get('installed')) {
                String pn = String.valueOf(((Map<String, Object>) o).get('product')).toLowerCase();
                List<String> w = pn.split(' ');
                String family = w.size() >= 2 ? w[0] + ' ' + w[1] : pn;
                Boolean hit = asked.contains(family) || said.contains(family) || pn.contains(asked.trim());
                for (String t : asked.split('\\s*(,|/|&|\\bor\\b|\\band\\b)\\s*')) if (t.trim().length() > 2 && pn.contains(t.trim())) hit = true;
                if (hit) keep.add(o);
            }
            if (!keep.isEmpty()) v.put('installed', keep); else v.put('noMatch', true);
        }
        String acc = (String) ((Map<String, Object>) v.get('account')).get('name');
        List<String> out = new List<String>{ 'Customer: ' + acc + '. Read-only: changes are made only on this quote.' };
        if (focus == 'all' || focus.contains('quote')) {
            List<Object> qs = (List<Object>) v.get('quotes');
            out.add('Quotes (' + qs.size() + '):');
            for (Object o : qs) {
                Map<String, Object> q = (Map<String, Object>) o;
                out.add('- ' + q.get('name') + (q.get('thisQuote') == true ? ' (this quote)' : '') + ': ' + q.get('status') + ', ' + q.get('lines') + ' lines, '
                    + q.get('locations') + ' locations, ' + EsmCoworkerStore.money(q.get('monthly')) + ' a month');
            }
        }
        if (focus == 'all' || focus.contains('install') || focus.contains('asset') || String.isNotBlank(i.productName)) {
            List<Object> inst = (List<Object>) v.get('installed');
            if (inst.isEmpty()) out.add(String.isBlank(i.productName) ? 'Installed products: none recorded for this customer.' : 'Installed products: no ' + i.productName + ' installed at any site of this customer.');
            else {
                out.add((v.get('noMatch') == true ? 'No installed product matches "' + i.productName + '". Everything installed for this customer: ' : 'Installed products (in service today, from past orders):'));
                List<String> ids = new List<String>(); List<String> names = new List<String>();
                for (Object o : inst) {
                    Map<String, Object> e = (Map<String, Object>) o;
                    out.add('- ' + e.get('product') + ': ' + e.get('sites') + ' sites, ' + EsmCoworkerStore.money(e.get('monthly')) + ' a month; ' + e.get('onThisQuote')
                        + ' of them are locations on this quote' + (((List<Object>) e.get('examples')).isEmpty() ? '' : ' (for example ' + String.join((List<String>) toStrs(e.get('examples')), ', ') + ')'));
                    if ((Integer) e.get('onThisQuote') > 0) { ids.addAll(toStrs(e.get('memberIds'))); names.add((String) e.get('product')); }
                }
                if (!ids.isEmpty()) {
                    ids = new List<String>(new Set<String>(ids));
                    String label = ids.size() + ' locations that already have ' + String.join(names, ' or ');
                    EsmCoworkerStore.mergeContext(r, new Map<String, Object>{ 'foundNow' => true, 'foundIds' => ids, 'foundLabel' => label });
                    EsmCw_OpenScreen.card(r, 'Show the ' + label, new List<String>{ 'On the Location tab of this quote', 'Matched by service account or street and postcode' },
                        new Map<String, Object>{ 'screen' => 'locations', 'memberIds' => ids, 'label' => label });
                    out.add('These ' + ids.size() + ' locations are now the found locations: "these" in the next request means them. A card shows them on the Location tab.');
                }
            }
        }
        if (focus == 'all' || focus.contains('order')) {
            List<Object> os = (List<Object>) v.get('orders');
            if (os.isEmpty()) out.add('Orders: none yet.');
            else {
                out.add('Orders (' + os.size() + '):');
                for (Object o : os) {
                    Map<String, Object> e = (Map<String, Object>) o;
                    out.add('- ' + e.get('number') + ' ' + e.get('name') + (e.get('quote') == null ? '' : ' (from quote ' + e.get('quote') + ')') + ': ' + e.get('status') + ', '
                        + e.get('suborders') + ' suborders ' + JSON.serialize(e.get('byStatus')) + ', ' + EsmCoworkerStore.money(e.get('monthly')) + ' a month, dated ' + e.get('date'));
                }
            }
        }
        return String.join(out, '\n');
    }

    static List<String> toStrs(Object o) { List<String> s = new List<String>(); if (o instanceof List<Object>) for (Object x : (List<Object>) o) s.add(String.valueOf(x)); return s; }
}