/** ESM Harness: My day. What needs the person across their quotes (changes waiting, prepared work, approvals, checks), or the quotes that match a name. */
public with sharing class EsmHX_MyDay {
    public class Input {
        @InvocableVariable(description='Optional: part of a quote name, to find the quote and its Id.') public String search;
    }
    public class Output {
        @InvocableVariable(description='What needs the person, in plain words, with quote Ids and run Ids.') public String text;
        @InvocableVariable(description='The full result as JSON.') public String json;
        @InvocableVariable(description='Set when it could not be done, with the reason.') public String error;
        @InvocableVariable(description='The result as a card, for assistants that show cards (same facts as the text).') public ESMCard card;
    }
    @InvocableMethod(label='ESM Harness: My day' description='Read-only. Without search: what needs the person today across their ESM quotes (changes waiting for an answer or ready to review, work prepared overnight, discounts waiting for approval, quote checks), each with the quote Id and run Id. With search: the Enterprise Quotes whose name matches, with their Ids and the changes waiting on each (with run Ids and the workspace link). Use it first when no quote is named.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try {
                if (String.isNotBlank(i.search)) {
                    Map<String, Object> q = EsmHarnessApi.quotes(i.search);
                    List<String> lines = new List<String>();
                    Set<Id> ids = new Set<Id>();
                    for (Object x : (List<Object>) q.get('quotes')) { Map<String, Object> m = (Map<String, Object>) x; ids.add((Id) m.get('id')); }
                    // the changes waiting on those quotes (for an answer, to review, or still being prepared or applied), with their links
                    Map<Id, List<String>> waiting = new Map<Id, List<String>>();
                    Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
                    for (ESM_Harness_Run__c r : [SELECT Id, Quote__c, Capability__c, Status__c FROM ESM_Harness_Run__c WHERE Quote__c IN :ids AND CreatedById = :UserInfo.getUserId()
                                                 AND Status__c IN ('Question', 'Previewed', 'Preparing', 'Applying', 'Undoing') AND CreatedDate = LAST_N_DAYS:7 WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 30]) {
                        if (!waiting.containsKey(r.Quote__c)) waiting.put(r.Quote__c, new List<String>());
                        EsmHarness.Capability cap = caps.get(r.Capability__c);
                        waiting.get(r.Quote__c).add((cap == null ? r.Capability__c : cap.label) + ', ' + EsmHarness.statusWords(r.Status__c) + ' · [Review and apply in the ESM workspace](' + EsmHX_Prepare.workspaceLink(r.Quote__c, r.Id) + ') _(runId ' + r.Id + ')_');
                    }
                    for (Object x : (List<Object>) q.get('quotes')) { Map<String, Object> m = (Map<String, Object>) x; Id qid = (Id) m.get('id');
                        lines.add('**' + m.get('name') + '** (' + m.get('account') + ', ' + m.get('status') + ') · [Open the quote](' + EsmHarnessSettings.workspaceLink(qid, null) + ') _(quoteId ' + qid + ')_'
                            + (waiting.containsKey(qid) ? '\n  - Waiting: ' + String.join(waiting.get(qid), '\n  - Waiting: ') : '\n  - No change waiting')); }
                    o.text = lines.isEmpty() ? 'No Enterprise Quote matches "' + i.search + '".' : '**' + lines.size() + ' quote' + (lines.size() == 1 ? '' : 's') + '**\n- ' + String.join(lines, '\n- ');
                    o.json = JSON.serialize(q);
                } else {
                    Map<String, Object> d = EsmHarnessApi.inbox();
                    List<String> lines = new List<String>();
                    for (Object x : (List<Object>) d.get('items')) {
                        Map<String, Object> m = (Map<String, Object>) x;
                        lines.add(m.get('quoteName') + ': ' + (m.get('prepared') == true ? 'prepared for you, ' + m.get('title') + (m.get('why') == null ? '' : ' (' + m.get('why') + ')') : m.get('title') + (m.get('detail') == null ? '' : ' (' + m.get('detail') + ')'))
                            + ' [quoteId ' + m.get('quoteId') + (m.get('runId') == null ? '' : ', runId ' + m.get('runId')) + ']');
                        if (lines.size() >= 15) break;
                    }
                    o.text = EsmHarnessView.myDayText(d);
                    o.card = EsmHarnessView.forMyDay(d);
                    o.json = JSON.serialize(d);
                }
            } catch (Exception e) { o.error = e.getMessage(); o.text = 'Could not read your day: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }
}
