/**
 * Starts the nightly working-cart clean-up. It loads the clean-up by name, so the scheduled job does not lock the harness classes
 * (Salesforce refuses to deploy classes a scheduled job depends on).
 */
public with sharing class EsmHarnessCartsNightly implements Schedulable {
    public void execute(SchedulableContext sc) {
        Database.executeBatch((Database.Batchable<SObject>) Type.forName('EsmHarnessCarts').newInstance(), 1);
    }
}
