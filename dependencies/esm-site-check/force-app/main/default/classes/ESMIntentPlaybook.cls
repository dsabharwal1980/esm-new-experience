/**
 * Intent tool (read-only): get_quoting_playbook
 * The guided end-to-end journey for multi-site quoting, for Slackbot and Claude.
 *
 * Tool descriptions are limited to 1,024 characters, so the full rules (order of steps, confirmations, known ESM
 * behaviours, troubleshooting) live in the editable Static Resource "ESM_Quoting_Playbook" (sections "## key").
 * With a quoteId the tool also works out where that quote is in the journey and suggests the next step.
 */
public with sharing class ESMIntentPlaybook {

    public static final String RESOURCE = 'ESM_Quoting_Playbook';
    public static final List<String> STEPS = new List<String>{ 'start', 'sites', 'qualify', 'group', 'configure', 'price', 'discount', 'validate', 'proposal', 'orders', 'troubleshoot' };

    @TestVisible
    static String testText;

    public class Request {
        @InvocableVariable(label='Topic' description='Optional: overview (default), start, sites, qualify, group, configure, price, discount, validate, proposal, orders, troubleshoot, or all.')
        public String topic;
        @InvocableVariable(label='Quote Id' description='Optional enterprise quote Id (0Q0...): adds where this quote is in the journey and the next step.')
        public String quoteId;
    }

    @InvocableMethod(label='get_quoting_playbook' description='Read-only: the guided multi-site quoting journey (steps, confirmations, known ESM behaviours, troubleshooting) and, for a quote, where it is and the next step.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Map<String, String> sections = sections();
            String topic = String.isBlank(r.topic) ? 'overview' : r.topic.trim().toLowerCase();
            Map<String, Object> details = new Map<String, Object>{ 'topics' => STEPS };
            String quoteId;
            Map<String, Object> position;
            if (String.isNotBlank(r.quoteId)) {
                Quote q = ESMIntentCore.loadQuote(r.quoteId);
                quoteId = q.Id;
                position = position(q);
                details.put('quote', position);
                if (String.isBlank(r.topic)) topic = String.valueOf(position.get('step'));
            }
            List<String> wanted = topic == 'all' ? new List<String>(sections.keySet()) : new List<String>{ topic };
            List<String> parts = new List<String>();
            for (String k : wanted) {
                if (!sections.containsKey(k)) throw new ESMIntentCore.ToolException('Unknown topic "' + topic + '". Use one of: overview, ' + String.join(STEPS, ', ') + ', all.');
                parts.add(sections.get(k));
            }
            if (topic != 'overview' && topic != 'all' && sections.containsKey('overview')) {
                // golden rules always travel with a step
                String ov = sections.get('overview');
                parts.add(ov.contains('Golden rules:') ? ov.substring(ov.indexOf('Golden rules:')) : ov);
            }
            details.put('playbook', String.join(parts, '\n\n'));
            String msg = position == null
                ? 'Playbook: ' + topic + '.'
                : 'Quote "' + position.get('quoteName') + '" is at step "' + position.get('step') + '": ' + position.get('status') + ' Next: ' + position.get('next');
            ESMIntentResult res = ESMIntentResult.ok('read', quoteId, msg, details);
            res.nextStep = position == null ? 'Follow the playbook; ask for the topic you need next.' : String.valueOf(position.get('next'));
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('read', r.quoteId, e);
        }
    }

    /** "## key" sections of the static resource. */
    public static Map<String, String> sections() {
        String text = testText;
        if (text == null) {
            List<StaticResource> srs = [SELECT Body FROM StaticResource WHERE Name = :RESOURCE LIMIT 1];
            if (srs.isEmpty()) throw new ESMIntentCore.ToolException('The playbook (Static Resource ' + RESOURCE + ') is missing.');
            text = srs[0].Body.toString();
        }
        Map<String, String> out = new Map<String, String>();
        String key;
        List<String> buf = new List<String>();
        for (String line : text.split('\n')) {
            if (line.startsWith('## ')) {
                if (key != null) out.put(key, String.join(buf, '\n').trim());
                key = line.substring(3).trim().toLowerCase();
                buf = new List<String>();
            } else {
                buf.add(line);
            }
        }
        if (key != null) out.put(key, String.join(buf, '\n').trim());
        return out;
    }

    /** Where the quote is in the journey (reads only). */
    public static Map<String, Object> position(Quote q) {
        Integer sites = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE];
        Integer qualified = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id AND vlocity_cmt__ServiceabilityLastCheckedDate__c != null WITH USER_MODE];
        Integer groups = [SELECT COUNT() FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE];
        Integer offers = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :q.Id AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE];
        Map<String, Object> v = ESMQuoteValidation.summary(q.Id);
        Order master = ESMIntentOrders.masterOrder(q.Id);
        Integer draftSubOrders = master == null ? 0 : [SELECT COUNT() FROM Order WHERE vlocity_cmt__ParentOrderId__c = :master.Id AND Status = 'Draft' WITH USER_MODE];
        Integer proposals = [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :q.Id];
        String step, status, next, nextUser;
        if (sites == 0) {
            step = 'sites'; status = 'The quote has no sites yet.'; next = 'Add sites with add_sites (a CSV with name, street, city, state, postal code).'; nextUser = 'Add the customer\'s sites (a list with name, street, city, state and postal code).';
        } else if (qualified < sites) {
            step = 'qualify'; status = qualified + ' of ' + sites + ' sites are qualified.'; next = 'Run qualify_sites for the remaining ' + (sites - qualified) + ' site(s).'; nextUser = 'Check addresses and serviceability for the remaining ' + (sites - qualified) + ' site(s).';
        } else if (groups == 0 && offers == 0) {
            step = 'group'; status = sites + ' sites, all qualified, no groups yet.'; next = 'Propose groups with group_sites (e.g. by technology), or configure sites directly.'; nextUser = 'Group the sites (for example by technology), or add an offer to sites directly.';
        } else if (offers == 0) {
            step = 'configure'; status = groups + ' group(s), no offers yet.'; next = 'Check get_configurable_attributes for the offer, then configure_offer_for_sites.'; nextUser = 'Choose the offer and its settings, then add it to the groups.';
        } else if (v.get('validated') != true || v.get('upToDate') != true) {
            step = 'validate'; status = offers + ' offer line(s); validation is ' + (v.get('validated') == true ? 'out of date' : 'not run yet') + '.'; next = 'Run validate_quote, then get_quote_errors.'; nextUser = 'Validate the quote, then review any errors.';
        } else if ((Integer) v.get('errors') > 0) {
            step = 'validate'; status = v.get('errors') + ' error(s) on ' + v.get('sitesWithErrors') + ' site(s).'; next = 'Show get_quote_errors by site and fix them (usually a missing required attribute).'; nextUser = 'Review the errors by site and fix them (usually a missing required setting).';
        } else if (master == null) {
            step = proposals == 0 ? 'proposal' : 'orders';
            status = offers + ' offer line(s), validated with no errors.';
            next = proposals == 0 ? 'Offer pricing changes or a discount if wanted, then generate_proposal; after that generate_orders_for_sites action=create.'
                : 'Create orders with generate_orders_for_sites action=create (preview first).';
            nextUser = proposals == 0 ? 'Adjust pricing or add a discount if needed, then create the customer proposal and the orders.'
                : 'Create the orders for the sites (you will see a preview first).';
        } else if (draftSubOrders > 0) {
            step = 'orders'; status = 'Master order ' + master.OrderNumber + ' with ' + draftSubOrders + ' draft sub-order(s).'; next = 'Submit with generate_orders_for_sites action=submit only after an explicit yes (cannot be undone), or check action=status.'; nextUser = 'Submit the draft orders when you are ready (this cannot be undone), or check the order status.';
        } else {
            step = 'orders'; status = 'Master order ' + master.OrderNumber + ' is created; no draft sub-orders left.'; next = 'Track progress with generate_orders_for_sites action=status.'; nextUser = 'Track the order progress.';
        }
        return new Map<String, Object>{ 'quoteName' => q.Name, 'step' => step, 'status' => status, 'next' => next, 'nextUser' => nextUser,
            'sites' => sites, 'qualified' => qualified, 'groups' => groups, 'offerLines' => offers, 'validation' => v.get('upToDate') == true ? (v.get('errors') + ' error(s)') : 'not up to date',
            'masterOrder' => master == null ? null : master.OrderNumber, 'draftSubOrders' => draftSubOrders };
    }
}