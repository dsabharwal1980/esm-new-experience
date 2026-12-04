/**
 * Options to compare (the Revenue IDE's "three ways to quote", for ESM): one change prepared two or three ways, varying one input
 * (for example the offer, or a setting). Each option is an ordinary harness change, built and priced by ESM and previewed. They are
 * shown side by side with the assistant's pick: under a budget, the fullest option that fits; without one, the cheapest. Choosing one
 * applies it and discards the others.
 */
public with sharing class EsmHarnessOptions {
    public static Map<String, Object> prepare(String quoteId, String capability, Map<String, Object> inputs, String vary, List<Object> values, EsmHarness.Context ctxTemplate) {
        if (String.isBlank(vary) || values == null || values.size() < 2 || values.size() > 3) throw new EsmHarness.HarnessException('Give two or three options for one input.');
        String groupKey = 'opt-' + EncodingUtil.convertToHex(Crypto.generateDigest('MD5', Blob.valueOf(quoteId + capability + System.now().getTime() + Math.random()))).left(20);
        List<ESM_Harness_Run__c> runs = new List<ESM_Harness_Run__c>();
        for (Object v : values) {
            Map<String, Object> in2 = new Map<String, Object>(inputs == null ? new Map<String, Object>() : inputs);
            in2.put(vary, v);
            EsmHarness.Context c = new EsmHarness.Context(quoteId, ctxTemplate.caller, ctxTemplate.surface);
            c.request = ('Option: ' + String.valueOf(v)).left(255);
            c.vars.putAll(ctxTemplate.vars);
            Map<String, Object> r = EsmHarness.prepare(capability, in2, c);
            runs.add(new ESM_Harness_Run__c(Id = (Id) String.valueOf(r.get('runId')), Option_Group__c = groupKey, Option_Label__c = String.valueOf(v).left(80)));
        }
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user runs;
        return view(groupKey, null);
    }

    /** The options as they are now, each with its card, and the assistant's pick once all are priced. */
    public static Map<String, Object> view(String groupKey, Decimal budget) {
        List<Object> options = new List<Object>();
        Integer ready = 0; Id pick = null; String pickWhy = null; Decimal pickAfter = null, cheapest = null; Id cheapestId = null;
        List<ESM_Harness_Run__c> runs = [SELECT Id, Option_Label__c, Status__c FROM ESM_Harness_Run__c WHERE Option_Group__c = :groupKey WITH USER_MODE ORDER BY CreatedDate];
        if (runs.isEmpty()) throw new EsmHarness.HarnessException('Those options are no longer there.');
        for (ESM_Harness_Run__c r : runs) {
            Map<String, Object> v = EsmHarness.view(EsmHarness.load(r.Id), EsmHarness.capability(EsmHarness.load(r.Id).Capability__c));
            Map<String, Object> s = v.get('summary') instanceof Map<String, Object> ? (Map<String, Object>) v.get('summary') : new Map<String, Object>();
            Decimal after = EsmHarness.toDecimal(s.get('monthlyAfter'));
            if (after == null && s.get('recurringTotal') != null) after = EsmHarness.toDecimal(s.get('recurringTotal'));
            // a discount says what it takes off rather than the total after: compare on that
            Decimal cost = after != null ? after : (s.get('takesOff') != null ? -EsmHarness.toDecimal(s.get('takesOff')) : null);
            if (r.Status__c == 'Previewed' && cost != null) {
                ready++;
                if (cheapest == null || cost < cheapest) { cheapest = cost; cheapestId = r.Id; }
                if (budget != null && after <= budget && (pickAfter == null || after > pickAfter)) { pickAfter = after; pick = r.Id; }
            }
            options.add(new Map<String, Object>{ 'runId' => r.Id, 'label' => r.Option_Label__c, 'status' => r.Status__c, 'monthlyAfter' => after, 'result' => v, 'card' => EsmHarnessView.forRun(v) });
        }
        Boolean allReady = ready == runs.size();
        if (allReady && pick == null && cheapestId != null) { pick = cheapestId; pickWhy = budget == null ? 'The lowest monthly price.' : 'None fits the budget; this is the lowest monthly price.'; }
        else if (pick != null) pickWhy = 'The fullest option under ' + EsmHarnessSettings.money(budget) + ' a month.';
        return new Map<String, Object>{ 'group' => groupKey, 'options' => options, 'ready' => allReady, 'pick' => allReady ? pick : null, 'pickWhy' => allReady ? pickWhy : null, 'budget' => budget };
    }

    /** Applies the chosen option and discards the others. */
    /**
     * Choosing an option keeps it: it becomes an ordinary prepared change (Apply, Change, Open in working cart, Discard, as any other)
     * and the other options are discarded. Nothing is applied by choosing; the person applies it, as every change.
     */
    public static Map<String, Object> choose(String groupKey, Id runId, EsmHarness.Context ctx) {
        ESM_Harness_Run__c chosen = null;
        for (ESM_Harness_Run__c r : [SELECT Id, Status__c FROM ESM_Harness_Run__c WHERE Option_Group__c = :groupKey WITH USER_MODE]) {
            if (r.Id == runId) chosen = r;
            else if (r.Status__c == 'Previewed' || r.Status__c == 'Question') { try { EsmHarness.discard(r.Id, ctx); } catch (Exception e) { } }
        }
        if (chosen == null) throw new EsmHarness.HarnessException('That option is not in this set.');
        if (chosen.Status__c != 'Previewed') throw new EsmHarness.HarnessException('That option is ' + chosen.Status__c.toLowerCase() + ' and cannot be chosen.');
        chosen.Option_Group__c = null;   // no longer one of several: it waits for the person like any prepared change
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user chosen;
        ESM_Harness_Run__c run = EsmHarness.load(chosen.Id);
        Map<String, Object> v = EsmHarness.view(run, EsmHarness.capabilities().get(run.Capability__c));
        return new Map<String, Object>{ 'kind' => 'change', 'result' => v, 'card' => EsmHarnessView.forRun(v) };
    }
}
