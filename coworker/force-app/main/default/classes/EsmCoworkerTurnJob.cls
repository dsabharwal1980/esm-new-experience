/** Runs one coworker request in the background as the user: sends the tagged message to the agent and stores the reply. */
public with sharing class EsmCoworkerTurnJob implements Queueable, Database.AllowsCallouts {
    final Id requestId;
    public EsmCoworkerTurnJob(Id requestId) { this.requestId = requestId; }

    public void execute(QueueableContext qc) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(requestId);
        String msg = message(r);
        try {
            EsmCoworkerGateway.Reply rep = EsmCoworkerGateway.send(r.Agent_Session_Id__c, msg);
            // the start page always ends with the Create Enterprise Quote card for the customer named in the words or the document
            if (r.Quote__c == null) { try { String made = EsmCw_StartDeal.ensureCard(r.Id); if (made != null) rep.text = made; } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); } }
            update new ESM_Coworker_Request__c(Id = r.Id, Reply__c = rep.text, Agent_Session_Id__c = rep.sessionId, Status__c = 'Done', Status_Text__c = null, Ms__c = rep.ms);
        } catch (Exception e) {
            update new ESM_Coworker_Request__c(Id = r.Id, Status__c = 'Failed', Status_Text__c = null,
                Reply__c = 'Something went wrong on my side. Nothing on the quote changed; try again.', Result__c = JSON.serialize(new Map<String, Object>{ 'error' => e.getMessage() }));
        }
    }

    /** "[request CWR-000012] Quote … · tab … · 40 locations selected · no working cart open\nUser: …" */
    @TestVisible static String message(ESM_Coworker_Request__c r) {
        Map<String, Object> ctx = EsmCoworkerStore.context(r);
        if (r.Quote__c == null) {
            String doc = ctx.get('documentText') == null ? '' : '\nWhat the user attached (' + ctx.get('fileName') + '), as read in the browser:\n' + ctx.get('documentText');
            return '[request ' + r.Name + '] Start page: no quote is open yet; the user wants to create an Enterprise Quote'
                + (ctx.get('fileName') == null ? '' : ' · attached file: ' + ctx.get('fileName') + ' (its sites are added to the new quote as soon as it is created)')
                + doc + '\nUser: ' + r.Request_Text__c;
        }
        Map<String, Object> sel = ctx.get('selection') == null ? new Map<String, Object>() : (Map<String, Object>) ctx.get('selection');
        Integer members = EsmCoworkerStore.strs(sel.get('memberIds')).size(), groups = EsmCoworkerStore.strs(sel.get('groupIds')).size();
        List<String> parts = new List<String>{ 'Quote ' + r.Quote__r.Name };
        if (ctx.get('tab') != null) parts.add('tab ' + ctx.get('tab'));
        String label = sel.get('label') == null ? null : String.valueOf(sel.get('label'));
        Boolean line = !EsmCoworkerStore.strs(sel.get('lineIds')).isEmpty() && sel.get('source') == 'summary';
        Boolean discPanel = sel.get('source') == 'discounts';
        if (discPanel) parts.add('the Discounts panel is open' + (label == null ? '' : ': ' + label)
            + (!EsmCoworkerStore.strs(sel.get('discountIds')).isEmpty() ? ' ("this discount" means the selected one)' : '')
            + (sel.get('discountDraft') != null ? ' (a new discount is being drafted, not saved)' : ''));
        else if (members + groups == 0) parts.add('nothing selected');
        else if (line) parts.add('selected on the Summary tab: the quote line ' + label + ' ("this line", "this price" and "these locations" mean it)');
        else if (label != null) parts.add('selected: ' + label + ' ("these" means them)');
        else parts.add((members > 0 ? members + ' locations selected' : '') + (groups > 0 ? (members > 0 ? ', ' : '') + groups + ' groups selected' : ''));
        parts.add(ctx.get('cartId') == null ? 'no working cart open' : 'working cart open');
        if (ctx.get('foundLabel') != null) parts.add(members + groups > 0
            ? 'the selection replaces what was found earlier (' + ctx.get('foundLabel') + '); "these" means the selected locations, and earlier list entries not found no longer matter'
            : 'earlier in this conversation: ' + ctx.get('foundLabel'));
        if (ctx.get('fileName') != null) parts.add('attached file: ' + ctx.get('fileName'));
        // discount questions: the figures are read from ESM here, so the answer always has them
        String facts = '';
        if (discPanel || Pattern.compile('(?i)discount|money off|% off|approv').matcher(r.Request_Text__c == null ? '' : r.Request_Text__c).find()) {
            try {
                EsmCw_QuoteDiscounts.Input di = new EsmCw_QuoteDiscounts.Input(); di.requestId = r.Id;
                EsmCoworkerStore.quiet = true;
                facts = '\nDiscount facts from ESM (quote these figures exactly; they are current. Questions about the working cart are answered from the working cart part, questions about the quote from the quote part):\n' + EsmCw_QuoteDiscounts.describe(di);
            } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
            finally { EsmCoworkerStore.quiet = false; }
        }
        // questions about what needs attention, readiness or totals: the checks run here, so the answer always has the real figures
        if (r.Quote__c != null && Pattern.compile('(?i)attention|to check|needs? (checking|looking)|issues?|problems?|ready|totals?|wrong|missing').matcher(r.Request_Text__c == null ? '' : r.Request_Text__c).find()) {
            try {
                EsmCoworkerStore.quiet = true;
                facts += '\nQuote check facts for this quote (quote these figures exactly; they are current):\n' + EsmCw_QuoteCheck.describe(r.Quote__c);
            } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
            finally { EsmCoworkerStore.quiet = false; }
        }
        return '[request ' + r.Name + '] ' + String.join(parts, ' · ') + facts + '\nUser: ' + r.Request_Text__c;
    }
}
