/**
 * Coworker action (read only): is the quote ready to order, and what will Create Final Orders create - one primary order and one
 * suborder per location (also inside a quote group), one per open slot of a group (expected minus current members) and one for
 * the independent items. When orders exist: how far ESM is and which suborders are not ready. Offers the screen as a card.
 */
public with sharing class EsmCw_OrderReadiness {
    public class Input { @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId; }
    public class Output { @InvocableVariable(description='Readiness, what will be created, or the state of the orders.') public String readiness; }

    @InvocableMethod(label='ESM Coworker: Order Readiness' description='Says whether the quote is ready to order, what Create Final Orders will create, and the state of existing orders.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try { o.readiness = describe(i.requestId); } catch (Exception e) { o.readiness = 'Could not check the orders: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    public static String describe(String requestId) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        EsmCoworkerStore.status(r.Id, 'Checking the orders…');
        Map<String, Object> pv = EsmQuoteSetup.orderPreview(r.Quote__c);
        List<String> out = new List<String>();
        if (pv.get('masterOrderId') != null) {
            Map<String, Object> ov = EsmQuoteSetup.orders(r.Quote__c, '1', null, null, null);
            Map<String, Object> m = (Map<String, Object>) ov.get('master');
            out.add('Final orders exist: primary order ' + m.get('number') + ' (' + m.get('status') + '), ' + ov.get('all') + ' of ' + ov.get('expected') + ' suborders created.');
            out.add('Suborders by status: ' + JSON.serialize(ov.get('byStatus')) + '; by kind: ' + JSON.serialize(ov.get('byKind')) + '.');
            out.add('Monthly ' + EsmCoworkerStore.money(ov.get('monthly')) + ', one-time ' + EsmCoworkerStore.money(ov.get('oneTime')) + '.');
            Integer notReady = 0;
            Map<String, Object> bs = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(ov.get('byStatus')));
            for (String k : bs.keySet()) if (k != 'Ready To Submit' && k != 'Submitted' && k != 'Complete' && k != 'Activated') notReady += (Integer) bs.get(k);
            if ((Integer) ov.get('all') < (Integer) ov.get('expected')) out.add('ESM is still creating suborders in the background.');
            if (notReady > 0) out.add(notReady + ' suborders are not ready to submit.');
            EsmCw_OpenScreen.card(r, 'Open the Orders tab', new List<String>{ 'Primary order ' + m.get('number') + ', ' + ov.get('all') + ' suborders' }, new Map<String, Object>{ 'screen' => 'orders' });
            return String.join(out, '\n');
        }
        Boolean ready = pv.get('ready') == true;
        out.add(ready ? 'Ready to order.' : 'Not ready to order yet.');
        out.add('Create Final Orders will create 1 primary order and ' + pv.get('suborders') + ' suborders: ' + pv.get('forLocations') + ' for locations (one per location), '
            + pv.get('openSlots') + ' for open slots in quote groups (expected members not added yet), ' + pv.get('independent') + ' for the independent items.');
        for (Object o : (List<Object>) pv.get('openSlotGroups')) {
            Map<String, Object> g = (Map<String, Object>) o;
            out.add('- ' + g.get('group') + ': ' + g.get('locations') + ' of ' + g.get('expected') + ' expected locations, ' + g.get('openSlots') + ' open slots.');
        }
        List<String> facts = new List<String>{ '1 primary order and ' + pv.get('suborders') + ' suborders' };
        for (Object o : (List<Object>) pv.get('checks')) {
            Map<String, Object> c = (Map<String, Object>) o;
            if (c.get('ok') == true) continue;
            out.add((c.get('blocking') == true ? 'Blocks ordering: ' : 'Worth a look first: ') + c.get('text') + '.');
            facts.add((c.get('blocking') == true ? 'To fix: ' : 'Check: ') + c.get('text'));
        }
        EsmCw_OpenScreen.card(r, 'Create final orders', facts, new Map<String, Object>{ 'screen' => 'finalOrders' });
        out.add('A card opens Create Final Orders with this checklist; the user creates the orders there.');
        return String.join(out, '\n');
    }
}