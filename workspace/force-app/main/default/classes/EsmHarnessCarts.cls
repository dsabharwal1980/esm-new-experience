/**
 * Working carts that nobody will come back to. A working cart that was left (the tab closed, the session ended) is never brought back:
 * the quote may have changed since, so a new cart is always built from the quote as it is. These carts are removed instead:
 *  - when the person opens the quote again: their own carts on it, idle for a few minutes (the workspace says what was not kept);
 *  - every night: any working cart idle for a day.
 * Carts a prepared change still needs (until its preview expires) and the copies an applied change keeps for undo (for a week) stay.
 * Only quotes of the Working Cart record type are ever removed.
 */
public without sharing class EsmHarnessCarts implements Schedulable, Database.Batchable<SObject>, Database.AllowsCallouts {
    public static final Integer IDLE_MINUTES = 15, NIGHTLY_IDLE_HOURS = 24, UNDO_DAYS = 7, PER_OPEN = 3;
    public static final String JOB_NAME = 'ESM workspace: remove unused working carts';
    static final Pattern CART_ID = Pattern.compile('0Q0[A-Za-z0-9]{12}');

    /** The carts (15-character ids) that prepared or applied changes still need. */
    @TestVisible static Set<String> kept() {
        Set<String> ids = new Set<String>();
        Datetime previewFrom = System.now().addHours(-EsmHarnessSettings.get().previewHours - 1), undoFrom = System.now().addDays(-UNDO_DAYS);
        for (ESM_Harness_Run__c r : [SELECT Status__c, CreatedDate, Working_Cart__c, Preview__c, Result__c, Undo__c FROM ESM_Harness_Run__c
                                     WHERE CreatedDate >= :undoFrom AND Status__c IN ('Preparing', 'Question', 'Previewed', 'Applying', 'Undoing', 'Verified', 'Mismatch')]) {
            if ((r.Status__c == 'Previewed' || r.Status__c == 'Question') && r.CreatedDate < previewFrom) continue;   // can no longer be applied
            Matcher m = CART_ID.matcher(s(r.Working_Cart__c) + ' ' + s(r.Preview__c) + ' ' + s(r.Result__c) + ' ' + s(r.Undo__c));
            while (m.find()) ids.add(m.group());
        }
        return ids;
    }
    static String s(String v) { return v == null ? '' : v; }

    /** Working carts not touched (the cart or its lines) since `before`, and not kept. */
    @TestVisible static List<Quote> idle(Id quoteId, Id createdBy, Datetime before, Integer max) {
        String q = 'SELECT Id, vlocity_cmt__ParentQuoteId__c, CreatedDate, SystemModstamp FROM Quote WHERE RecordType.DeveloperName = \'WorkingCart\' AND SystemModstamp < :before'
            + (quoteId != null ? ' AND vlocity_cmt__ParentQuoteId__c = :quoteId' : '') + (createdBy != null ? ' AND CreatedById = :createdBy' : '') + ' ORDER BY CreatedDate LIMIT 200';
        return unused((List<Quote>) Database.queryWithBinds(q, new Map<String, Object>{ 'before' => before, 'quoteId' => quoteId, 'createdBy' => createdBy }, AccessLevel.SYSTEM_MODE), before, max);
    }
    /** The carts no change still needs and whose lines were not touched since `before`. */
    static List<Quote> unused(List<Quote> carts, Datetime before, Integer max) {
        if (carts.isEmpty()) return carts;
        Set<String> keep = kept();
        Set<Id> busy = new Set<Id>();
        for (AggregateResult a : [SELECT QuoteId q FROM QuoteLineItem WHERE QuoteId IN :carts AND SystemModstamp >= :before GROUP BY QuoteId]) busy.add((Id) a.get('q'));
        List<Quote> out = new List<Quote>();
        for (Quote c : carts) {
            if (keep.contains(String.valueOf(c.Id).left(15)) || busy.contains(c.Id)) continue;
            out.add(c);
            if (out.size() == max) break;
        }
        return out;
    }

    /** Removes one working cart the way the workspace does (ESM's own clean-up of the cart and its lines). */
    static Boolean remove(Quote c) {
        try {
            if (c.vlocity_cmt__ParentQuoteId__c != null) EsmHarnessEsm.svc.discardCart(c.vlocity_cmt__ParentQuoteId__c, c.Id);
            else delete [SELECT Id FROM Quote WHERE Id = :c.Id AND RecordType.DeveloperName = 'WorkingCart'];
            return true;
        } catch (Exception e) { return false; }
    }

    /** On opening a quote: the person's own carts on it that were left, removed, with what they held. */
    public static Map<String, Object> tidy(Id quoteId) { return tidy(quoteId, IDLE_MINUTES); }
    @TestVisible static Map<String, Object> tidy(Id quoteId, Integer idleMinutes) {
        List<Object> removed = new List<Object>();
        if (quoteId == null) return new Map<String, Object>{ 'removed' => removed };
        List<Quote> carts = idle(quoteId, UserInfo.getUserId(), System.now().addMinutes(-idleMinutes), PER_OPEN + 1);
        Map<Id, List<String>> offers = new Map<Id, List<String>>();
        for (QuoteLineItem l : [SELECT QuoteId, Product2.Name FROM QuoteLineItem WHERE QuoteId IN :carts AND vlocity_cmt__ParentItemId__c = null ORDER BY CreatedDate LIMIT 200]) {
            if (!offers.containsKey(l.QuoteId)) offers.put(l.QuoteId, new List<String>());
            if (!offers.get(l.QuoteId).contains(l.Product2.Name)) offers.get(l.QuoteId).add(l.Product2.Name);
        }
        Integer n = 0;
        for (Quote c : carts) {
            if (n == PER_OPEN) break;
            List<String> names = offers.containsKey(c.Id) ? offers.get(c.Id) : new List<String>();
            if (remove(c)) removed.add(new Map<String, Object>{ 'offers' => names.isEmpty() ? 'an empty working cart' : String.join(names, ', '), 'started' => c.CreatedDate.format('d MMM, HH:mm') });
            n++;
        }
        return new Map<String, Object>{ 'removed' => removed, 'more' => carts.size() > PER_OPEN };
    }

    /* ---------------------------------------------------------------- every night */
    public void execute(SchedulableContext sc) { Database.executeBatch(new EsmHarnessCarts(), 1); }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime before = System.now().addHours(-NIGHTLY_IDLE_HOURS);
        return Database.getQueryLocator([SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'WorkingCart' AND SystemModstamp < :before]);
    }
    public void execute(Database.BatchableContext bc, List<Quote> scope) {
        List<Quote> carts = [SELECT Id, vlocity_cmt__ParentQuoteId__c, CreatedDate, SystemModstamp FROM Quote WHERE Id IN :scope AND RecordType.DeveloperName = 'WorkingCart'];
        for (Quote c : unused(carts, System.now().addHours(-NIGHTLY_IDLE_HOURS), 200)) remove(c);
    }
    public void finish(Database.BatchableContext bc) { }

    /** Schedules the nightly clean-up once (02:17 every night); returns the job id, or null if it is already scheduled. */
    public static Id schedule() {
        if (![SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :JOB_NAME AND State != 'DELETED'].isEmpty()) return null;
        return System.schedule(JOB_NAME, '0 17 2 * * ?', new EsmHarnessCarts());
    }
}
