/**
 * Harness adapter: the quote-to-order process, read from the event log (EsmProcessInsights).
 *   insights   for one quote or all the person's quotes: how many quotes, how many reached orders, median time to order and to
 *              approve a discount, the main routes, steps out of the usual order, the slowest steps, the monitors' findings,
 *              and changes prepared by agents compared with the person's (with the agent-limit what-if)
 *   export     the log as XES (Apromore's import format) or CSV
 */
public with sharing class EsmHA_Process implements EsmHarness.Adapter {
    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String scope = input.get('scope') == null ? '' : String.valueOf(input.get('scope')).toLowerCase();
        Id quoteId = scope.contains('all') ? null : (Id) (input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId);
        if (op == 'insights') return insights(quoteId);
        if (op == 'export') return EsmProcessInsights.export(quoteId, input.get('format') == null ? 'xes' : String.valueOf(input.get('format')), null);
        throw new EsmHarness.HarnessException('EsmHA_Process has no operation ' + op);
    }

    public static Map<String, Object> insights(Id quoteId) {
        Map<String, Object> o = EsmProcessInsights.overview(quoteId);
        List<Object> rows = new List<Object>();
        if (o.get('findings') instanceof List<Object>)
            for (Object f : (List<Object>) o.get('findings')) {
                Map<String, Object> m = (Map<String, Object>) f;
                List<Object> d = (List<Object>) m.get('details');
                rows.add(new Map<String, Object>{ 'name' => m.get('title'), 'detail' => d == null || d.isEmpty() ? null : String.valueOf(d[0]) + (d.size() > 1 ? ' · and ' + (d.size() - 1) + ' more' : '') });
            }
        for (Object r : (List<Object>) o.get('routes')) { Map<String, Object> m = (Map<String, Object>) r; rows.add(new Map<String, Object>{ 'name' => 'Route of ' + m.get('value'), 'detail' => m.get('name') }); }
        if (quoteId == null) for (Object r : (List<Object>) o.get('offPathQuotes')) { Map<String, Object> m = (Map<String, Object>) r; rows.add(new Map<String, Object>{ 'name' => 'Out of order: ' + m.get('name'), 'detail' => m.get('detail') }); }
        for (Object r : (List<Object>) o.get('slowest')) { Map<String, Object> m = (Map<String, Object>) r; rows.add(new Map<String, Object>{ 'name' => 'Slowest: ' + m.get('name'), 'detail' => m.get('value') + ' from prepared to applied' }); }
        Map<String, Object> a = (Map<String, Object>) o.get('autonomy');
        for (Object r : (List<Object>) a.get('rows')) { Map<String, Object> m = (Map<String, Object>) r; rows.add(new Map<String, Object>{ 'name' => 'Changes prepared by ' + (m.get('name') == 'You' ? 'you' : String.valueOf(m.get('name')).toLowerCase()), 'detail' => m.get('detail') }); }
        rows.add(new Map<String, Object>{ 'name' => 'What if agents could apply up to 100 sites?', 'detail' => a.get('whatIf') });
        Map<String, Object> out = new Map<String, Object>();
        out.put('quotes', o.get('quotes'));
        out.put('reachedOrders', o.get('ordered'));
        if (o.get('medianToOrder') != null) out.put('medianTimeToOrders', o.get('medianToOrder'));
        if (o.get('medianApproval') != null) out.put('medianTimeToApprove', o.get('medianApproval'));
        out.put('outOfOrder', o.get('offPath'));
        out.put('rows', rows);
        out.put('note', o.get('note'));
        out.put('raw', o);
        return out;
    }
}
