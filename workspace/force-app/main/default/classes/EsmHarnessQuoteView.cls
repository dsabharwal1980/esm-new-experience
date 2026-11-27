/**
 * The live quote, read in one go for the workspace's middle area: the header (totals, path to order, the one main button for the
 * quote's stage), the changes waiting for the person, the offer lines, the sites, the discounts and the orders. Every part is read
 * from the quote as it is now, and the same availability rules decide what may be offered on each part, so nothing is shown that
 * cannot be done, and what cannot be done says why.
 */
public with sharing class EsmHarnessQuoteView {

    public static Map<String, Object> build(String quoteId, Map<String, Object> params) {
        Map<String, Object> ov = EsmHA_Quote.overview(quoteId);
        Map<String, Object> lines = EsmHA_Quote.lines(quoteId, null, 100);
        if (params == null) params = new Map<String, Object>();
        Map<String, Object> sites = EsmHA_Quote.sites(quoteId, new Map<String, Object>{ 'search' => params.get('siteSearch'), 'size' => 50,
            'group' => params.get('siteGroup'), 'city' => params.get('siteTown'), 'access' => params.get('siteAccess'), 'offer' => params.get('siteOffer'), 'line' => params.get('siteLine') });
        Map<String, Object> disc = new Map<String, Object>{ 'rows' => new List<Object>() };
        try { disc = EsmHA_Quote.discounts(quoteId); } catch (Exception e) { }
        Integer promotions = 0;
        try { Object ps = EsmCartApi.getAppliedPromotions(quoteId).get('promotions'); if (ps instanceof List<Object>) promotions = ((List<Object>) ps).size(); } catch (Exception e) { }
        // ESM may finish applying in the background between the reads: the lines actually read count too
        Integer shown = lines.get('rows') instanceof List<Object> ? ((List<Object>) lines.get('rows')).size() : 0;
        if (shown > (Integer) ov.get('rootLines')) ov.put('rootLines', shown);
        Map<String, Object> facts = facts(ov, (List<Object>) disc.get('rows'), promotions);
        Map<String, Object> can = availability(facts);
        Map<String, Object> nextBtn = next(facts);
        try { EsmWorkflows.knownMonthly((Id) quoteId, EsmHarness.toDecimal(ov.get('recurringTotal'))); } catch (Exception e) { }
        Map<String, Object> wfs = workflows(quoteId);
        Boolean isOrdered = facts.get('stage') == 'ordered';
        put(can, 'Start_Workflow', true, null);
        put(can, 'Cancel_Workflow', true, null);
        put(can, 'Record_Access_Result', !isOrdered, 'The orders have been created, so the quote can no longer be changed.');
        // bid governance: a large quote needs its sign-offs before the orders; the main button starts them, or the quote waits for them
        Map<String, Object> gov = wfs == null ? null : (Map<String, Object>) wfs.get('governance');
        if (gov != null && gov.get('ok') != true && !isOrdered) {
            Map<String, Object> co = (Map<String, Object>) can.get('Create_Orders');
            if (co.get('ok') == true) { put(can, 'Create_Orders', false, String.valueOf(gov.get('message'))); facts.put('stage', 'build'); }
            if (String.valueOf(nextBtn?.get('capability')) == 'Create_Orders' || co.get('ok') == true)
                nextBtn = gov.get('state') == 'Not started' || gov.get('state') == 'Declined'
                    ? new Map<String, Object>{ 'label' => 'Start bid governance', 'capability' => 'Start_Workflow', 'inputs' => new Map<String, Object>{ 'blueprint' => 'Bid governance' } } : null;
        }
        return new Map<String, Object>{
            'quote' => new Map<String, Object>{ 'id' => ov.get('quoteId'), 'name' => ov.get('quoteName'), 'account' => ov.get('account'), 'status' => ov.get('status') },
            'totals' => new Map<String, Object>{ 'monthly' => ov.get('recurringTotal'), 'oneTime' => ov.get('oneTimeTotal'), 'sites' => ov.get('sites'), 'groups' => ((List<Object>) ov.get('groups')).size(), 'discounts' => ov.get('discounts') },
            'path' => EsmHarnessApi.path(ov), 'stage' => facts.get('stage'), 'next' => nextBtn,
            'waiting' => waiting(quoteId),
            'lines' => lines.get('rows'), 'linesTotal' => lines.get('total'),
            'sites' => sites.get('rows'), 'sitesTotal' => sites.get('total'), 'groups' => ov.get('groups'),
            'siteFilters' => EsmHA_Quote.siteFilters(quoteId, (List<Object>) ov.get('groups')),
            'discounts' => disc.get('rows'),
            'orders' => ov.get('masterOrder') == null ? null : new Map<String, Object>{ 'number' => ov.get('masterOrder'), 'status' => ov.get('orderStatus'), 'subOrders' => ov.get('subOrders'), 'subs' => subOrders(quoteId) },
            'can' => can, 'facts' => facts, 'process' => processFindings(quoteId, ov.get('masterOrder') != null), 'workflows' => wfs };
    }

    /** The workflows around the quote (an escalation whose approval was decided closes itself first). */
    static Map<String, Object> workflows(String quoteId) {
        try {
            EsmWorkflows.closeDecidedEscalations((Id) quoteId);
            return new Map<String, Object>{ 'items' => EsmWorkflows.listFor((Id) quoteId), 'governance' => EsmWorkflows.governance((Id) quoteId), 'channel' => EsmHarnessSettings.get().workflowChannel };
        } catch (Exception e) { return null; }
    }

    /** What the process monitors found on this quote (approvals waiting, rework, steps out of the usual order). */
    static List<Object> processFindings(String quoteId, Boolean isOrdered) {
        try { return EsmProcessInsights.findings((Id) quoteId, isOrdered); } catch (Exception e) { return new List<Object>(); }
    }

    /** The discounts whose ESM approval is assigned to this person, or to a queue they are in. */
    static Set<Id> assignedToMe(List<Object> discounts) {
        Set<Id> ids = new Set<Id>(), out = new Set<Id>();
        for (Object o : discounts == null ? new List<Object>() : discounts) { Object i = ((Map<String, Object>) o).get('id'); if (i != null) ids.add((Id) String.valueOf(i)); }
        if (ids.isEmpty()) return out;
        try {
            Set<Id> actors = new Set<Id>{ UserInfo.getUserId() };
            for (GroupMember gm : [SELECT GroupId FROM GroupMember WHERE UserOrGroupId = :UserInfo.getUserId() AND Group.Type = 'Queue' LIMIT 50]) actors.add(gm.GroupId);
            for (ProcessInstanceWorkitem w : [SELECT ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :ids AND ActorId IN :actors]) out.add(w.ProcessInstance.TargetObjectId);
        } catch (Exception e) { }
        return out;
    }

    /** The sub-orders ESM made from the quote: one per site, with its offers, prices and where it stands (ready to submit, submitted). */
    @TestVisible static List<Object> subOrders(String quoteId) {
        List<Object> out = new List<Object>();
        try {
            List<Order> subs = [SELECT Id, OrderNumber, Status, vlocity_cmt__OrderStatus__c, vlocity_cmt__FulfilmentStatus__c, vlocity_cmt__DefaultServiceAccountId__c, vlocity_cmt__DefaultServiceAccountId__r.Name,
                                       vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, (SELECT Product2.Name FROM OrderItems WHERE vlocity_cmt__ParentItemId__c = null)
                                FROM Order WHERE vlocity_cmt__QuoteId__c = :quoteId AND RecordType.DeveloperName = 'SubOrder' WITH USER_MODE ORDER BY OrderNumber LIMIT 200];
            // the site each sub-order is for: the quote's site with that service account (its name on the quote), else the account
            Set<Id> accts = new Set<Id>();
            for (Order o : subs) if (o.vlocity_cmt__DefaultServiceAccountId__c != null) accts.add(o.vlocity_cmt__DefaultServiceAccountId__c);
            Map<Id, String> siteOf = new Map<Id, String>(), groupOf = new Map<Id, String>();
            for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__ServiceAccountId__c, Name, vlocity_cmt__Title__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c
                                                  WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceAccountId__c IN :accts WITH USER_MODE]) {
                siteOf.put(m.vlocity_cmt__ServiceAccountId__c, m.vlocity_cmt__Title__c != null ? m.vlocity_cmt__Title__c : m.Name);
                if (m.vlocity_cmt__QuoteGroupId__r != null) groupOf.put(m.vlocity_cmt__ServiceAccountId__c, m.vlocity_cmt__QuoteGroupId__r.Name);
            }
            for (Order o : subs) {
                List<String> offers = new List<String>();
                for (OrderItem i : o.OrderItems) if (i.Product2 != null && !offers.contains(i.Product2.Name)) offers.add(i.Product2.Name);
                Id a = o.vlocity_cmt__DefaultServiceAccountId__c;
                out.add(new Map<String, Object>{ 'id' => o.Id, 'number' => o.OrderNumber,
                    'site' => a == null ? null : (siteOf.containsKey(a) ? siteOf.get(a) : o.vlocity_cmt__DefaultServiceAccountId__r.Name), 'group' => a == null ? null : groupOf.get(a),
                    'offers' => String.join(offers, ', '), 'monthly' => o.vlocity_cmt__EffectiveRecurringTotal__c, 'oneTime' => o.vlocity_cmt__EffectiveOneTimeTotal__c,
                    'status' => o.vlocity_cmt__OrderStatus__c != null ? o.vlocity_cmt__OrderStatus__c : o.Status, 'fulfilment' => o.vlocity_cmt__FulfilmentStatus__c });
            }
        } catch (Exception e) { }
        return out;
    }

    /** What the rules look at, read once. */
    @TestVisible static Map<String, Object> facts(Map<String, Object> ov, List<Object> discounts, Integer promotions) {
        Integer pending = 0, rejected = 0, approvedNotApplied = 0, mineToDecide = 0;
        String me = UserInfo.getName();
        Set<Id> mine = assignedToMe(discounts);
        for (Object o : discounts == null ? new List<Object>() : discounts) {
            Map<String, Object> d = (Map<String, Object>) o; String st = String.valueOf(d.get('status'));
            if (st == 'Waiting for approval') { pending++;
                Boolean isMine = mine.contains(String.valueOf(d.get('id'))) || String.valueOf(d.get('approver')) == me || FeatureManagement.checkPermission('ESM_Harness_Approve_Discounts');
                d.put('mine', isMine); if (isMine) mineToDecide++; }
            else if (st == 'Rejected') rejected++;
            else if (st == 'Approved, not applied yet') approvedNotApplied++;
        }
        Boolean ordered = ov.get('masterOrder') != null;
        Integer lines = (Integer) ov.get('rootLines'), sites = (Integer) ov.get('sites'), waitingChanges = (Integer) ov.get('waitingChanges');
        Boolean readyToOrder = !ordered && lines > 0 && waitingChanges == 0 && pending == 0 && (Integer) ov.get('notChecked') == 0 && ruleCount(ov) == 0;
        return new Map<String, Object>{ 'ordered' => ordered, 'orderStatus' => ov.get('orderStatus'), 'lines' => lines, 'sites' => sites, 'waitingChanges' => waitingChanges,
            'pendingDiscounts' => pending, 'mineToDecide' => mineToDecide, 'rejectedDiscounts' => rejected, 'approvedNotApplied' => approvedNotApplied, 'promotions' => promotions,
            'notChecked' => ov.get('notChecked'), 'ruleMessages' => ruleCount(ov), 'readyToOrder' => readyToOrder,
            'stage' => ordered ? 'ordered' : readyToOrder ? 'ready' : 'build' };
    }
    static Integer ruleCount(Map<String, Object> ov) { Object r = ov.get('ruleMessages'); return r instanceof List<Object> ? ((List<Object>) r).size() : r == null ? 0 : Integer.valueOf(String.valueOf(r)); }

    /**
     * May this be done on the quote now, and if not, why. The same rules drive every place an action is offered (row actions, the
     * header button, the assistant), and preparing a change checks them again.
     */
    public static Map<String, Object> availability(Map<String, Object> f) {
        Boolean ordered = f.get('ordered') == true;
        Integer lines = (Integer) f.get('lines'), sites = (Integer) f.get('sites');
        String locked = 'Orders have been created, so the quote can no longer be changed.';
        Map<String, Object> can = new Map<String, Object>();
        put(can, 'Add_Products', !ordered, locked);
        put(can, 'Add_Sites', !ordered, locked);
        put(can, 'Create_Group', !ordered && sites > 0, ordered ? locked : 'The quote has no sites yet.');
        for (String k : new List<String>{ 'Change_Quantity', 'Adjust_Price', 'Remove_Lines', 'Change_Setting', 'Add_Component', 'Edit_Line' })
            put(can, k, !ordered && lines > 0, ordered ? locked : 'The quote has no offers yet.');
        put(can, 'Remove_Sites', !ordered && sites > 0, ordered ? locked : 'The quote has no sites.');
        put(can, 'Remove_Promotion', !ordered && (Integer) f.get('promotions') > 0, ordered ? locked : 'No promotion is applied on this quote.');
        put(can, 'Draft_Discount', !ordered && lines > 0, ordered ? locked : 'The quote has no offers to discount yet.');
        put(can, 'Remove_Discount', !ordered, locked);
        put(can, 'Decide_Discount', (Integer) f.get('mineToDecide') > 0, (Integer) f.get('pendingDiscounts') > 0 ? 'The discount waiting is not yours to approve.' : 'No discount is waiting for approval.');
        put(can, 'Resubmit_Discount', !ordered && (Integer) f.get('rejectedDiscounts') > 0, ordered ? locked : 'No discount has been rejected.');
        put(can, 'Apply_Approved_Discount', !ordered && (Integer) f.get('approvedNotApplied') > 0, ordered ? locked : 'No approved discount is waiting to be applied.');
        put(can, 'Reprice_Quote', !ordered && lines > 0, ordered ? locked : 'The quote has no offers yet.');
        put(can, 'Create_Orders', f.get('readyToOrder') == true, ordered ? 'The orders have been created.' : blockers(f));
        put(can, 'Submit_Orders', ordered && String.valueOf(f.get('orderStatus')) == 'Draft', !ordered ? 'Create the final orders first.' : 'The orders have been submitted.');
        return can;
    }
    static void put(Map<String, Object> can, String k, Boolean ok, String why) { can.put(k, new Map<String, Object>{ 'ok' => ok, 'why' => ok ? null : why }); }
    static String blockers(Map<String, Object> f) {
        List<String> b = new List<String>();
        if ((Integer) f.get('lines') == 0) b.add('the quote has no offers yet');
        if ((Integer) f.get('waitingChanges') > 0) b.add(f.get('waitingChanges') + ' change' + ((Integer) f.get('waitingChanges') == 1 ? ' is' : 's are') + ' waiting for you to apply or discard');
        if ((Integer) f.get('pendingDiscounts') > 0) b.add(f.get('pendingDiscounts') + ' discount' + ((Integer) f.get('pendingDiscounts') == 1 ? ' is' : 's are') + ' waiting for approval');
        if ((Integer) f.get('notChecked') > 0) b.add(f.get('notChecked') + ' site' + ((Integer) f.get('notChecked') == 1 ? ' has' : 's have') + ' no access check');
        if ((Integer) f.get('ruleMessages') > 0) b.add(f.get('ruleMessages') + ' product rule message' + ((Integer) f.get('ruleMessages') == 1 ? '' : 's') + ' to resolve');
        return b.isEmpty() ? 'The quote is not ready to order.' : 'Not yet: ' + String.join(b, '; ') + '.';
    }

    /** The one main button for the quote's stage. */
    static Map<String, Object> next(Map<String, Object> f) {
        String stage = String.valueOf(f.get('stage'));
        if (stage == 'ordered') return String.valueOf(f.get('orderStatus')) == 'Draft' ? new Map<String, Object>{ 'label' => 'Submit orders', 'capability' => 'Submit_Orders' } : null;
        if (stage == 'ready') return new Map<String, Object>{ 'label' => 'Create orders', 'capability' => 'Create_Orders' };
        return new Map<String, Object>{ 'label' => '+ Add products', 'capability' => 'Add_Products' };
    }

    /**
     * The changes waiting for the person on this quote, each once: what it is, what it does to the quote, and whether it is out of date.
     * Changes ESM is applying or undoing stay here until done, and the person's own change applied in the last 30 minutes stays with
     * Undo, so what was just done is where it was prepared.
     */
    @TestVisible static List<Object> waiting(String quoteId) {
        List<Object> out = new List<Object>();
        Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
        Datetime recent = Datetime.now().addMinutes(-30);
        Id me = UserInfo.getUserId();
        for (ESM_Harness_Run__c r : [SELECT Id, Name, Quote__c, Capability__c, Caller__c, Surface__c, Status__c, Request_Text__c, Inputs__c, Preview__c, Checks__c, Policy__c,
                                     Result__c, Read_Back__c, Working_Cart__c, Message__c, Ms__c, Trace__c, Questions__c, Risk__c, Decision__c, Undo__c, CreatedById, CreatedBy.Name, CreatedDate, LastModifiedDate
                                     FROM ESM_Harness_Run__c WHERE Quote__c = :quoteId AND Option_Group__c = null
                                       AND (Status__c IN ('Previewed', 'Question', 'Preparing', 'Applying', 'Undoing')
                                            OR (Status__c IN ('Verified', 'Mismatch') AND CreatedById = :me AND LastModifiedDate >= :recent))
                                     WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 10]) {
            Map<String, Object> v = EsmHarness.view(r, caps.get(r.Capability__c));
            if ((r.Status__c == 'Verified' || r.Status__c == 'Mismatch') && (v.get('canUndo') == false || v.get('undoAfter') != null)) continue;   // only the latest applied change, the one that can be undone
            if (caps.get(r.Capability__c) != null && caps.get(r.Capability__c).kind == 'Start') continue;   // starting the deal made this quote; it is not a change to it   // done, and nothing more to do with it
            out.add(new Map<String, Object>{ 'result' => v, 'card' => EsmHarnessView.forRun(v) });
        }
        return out;
    }
}
