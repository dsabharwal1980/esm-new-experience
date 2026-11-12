/** Reads an attached document (rows from a sheet, or text from a PDF) and prepares the plan card, in the background and as the user. */
public with sharing class EsmCoworkerDocJob implements Queueable, Database.AllowsCallouts {
    final Id requestId; final String fileName; final List<Object> rows; final String text;
    public EsmCoworkerDocJob(Id requestId, String fileName, List<Object> rows, String text) { this.requestId = requestId; this.fileName = fileName; this.rows = rows; this.text = text; }

    public void execute(QueueableContext qc) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        Long t0 = System.currentTimeMillis();
        try {
            List<Object> raw = rows; List<Object> reqs = new List<Object>();
            if (String.isNotBlank(text)) {
                EsmCoworkerStore.status(r.Id, 'Reading ' + fileName + ' (about a minute)…');
                Map<String, Object> parsed = EsmCwDocument.parseText(text);
                raw = (List<Object>) parsed.get('rows'); reqs = (List<Object>) parsed.get('requirements');
            }
            List<EsmCwDocument.Row> norm = EsmCwDocument.normalise(raw, reqs);
            if (norm.isEmpty()) throw new EsmCwDocument.DocException('No sites were found in ' + fileName + '.');
            Map<String, Object> prop = EsmCwDocument.plan(r.Id, r.Quote__c, fileName, norm);
            Map<String, Object> pl = (Map<String, Object>) prop.get('payload');
            Integer open = EsmCwDocument.openQuestions(pl);
            pl.put('open', open);
            r = EsmCoworkerStore.load(r.Id);
            EsmCoworkerStore.addProposal(r, prop);
            String reply = 'I read ' + norm.size() + ' sites from ' + fileName + ': ' + pl.get('onQuote') + ' are on the quote, ' + ((List<Object>) pl.get('newSites')).size() + ' are new and '
                + ((List<Object>) pl.get('needInput')).size() + ' need your input. '
                + (open == 0 ? 'Review the plan and apply it when ready.' : 'Answer ' + open + ' choice' + (open == 1 ? '' : 's') + ' on the card, then apply.');
            update new ESM_Coworker_Request__c(Id = r.Id, Status__c = 'Done', Status_Text__c = null, Reply__c = reply, Ms__c = System.currentTimeMillis() - t0);
        } catch (Exception e) {
            update new ESM_Coworker_Request__c(Id = r.Id, Status__c = 'Failed', Status_Text__c = null, Reply__c = e instanceof EsmCwDocument.DocException ? e.getMessage() : 'I could not read ' + fileName + '. Nothing on the quote changed.',
                Result__c = JSON.serialize(new Map<String, Object>{ 'error' => e.getMessage() + ' ' + e.getStackTraceString().left(500) }));
        }
    }
}
