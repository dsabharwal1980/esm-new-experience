/**
 * Nightly tidy-up of the coworker's short-term memory: open proposals older than 24 hours are discarded with their scratch
 * working carts; requests older than 30 days are deleted (applied changes stay on the quote, only the notes go).
 * Schedule: System.schedule('ESM Coworker clean-up', '0 15 2 * * ?', new EsmCoworkerCleanup());
 */
public with sharing class EsmCoworkerCleanup implements Schedulable {
    @TestVisible static Integer keepDays = 30;
    public void execute(SchedulableContext sc) { System.enqueueJob(new Job()); }

    /** The work runs as a background job so it may call the ESM operations. */
    public class Job implements Queueable, Database.AllowsCallouts {
        public void execute(QueueableContext qc) { run(); }
    }

    public static void run() {
        Datetime dayAgo = System.now().addHours(-24);
        Integer carts = 0;
        for (ESM_Coworker_Request__c r : [SELECT Id, Quote__c, Proposals__c FROM ESM_Coworker_Request__c WHERE CreatedDate < :dayAgo AND CreatedDate = LAST_N_DAYS:3 LIMIT 200]) {
            if (String.isBlank(r.Proposals__c)) continue;
            List<Object> ps = (List<Object>) JSON.deserializeUntyped(r.Proposals__c);
            Boolean changed = false;
            for (Object o : ps) {
                Map<String, Object> p = (Map<String, Object>) o;
                if (p.get('state') != 'Open' && p.get('state') != 'Failed') continue;
                Map<String, Object> pl = (Map<String, Object>) p.get('payload');
                if (p.get('kind') == 'cart' && pl != null && pl.get('cartId') != null && pl.get('inOpenCart') != true && carts < 20) {
                    try { EsmCwEsm.discardCart(r.Quote__c, String.valueOf(pl.get('cartId'))); carts++; } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
                }
                p.put('state', 'Discarded'); p.put('expired', true); changed = true;
            }
            if (changed) update new ESM_Coworker_Request__c(Id = r.Id, Proposals__c = JSON.serialize(ps));
        }
        Datetime old = System.now().addDays(-keepDays);
        delete [SELECT Id FROM ESM_Coworker_Request__c WHERE CreatedDate < :old LIMIT 5000];
    }
}
