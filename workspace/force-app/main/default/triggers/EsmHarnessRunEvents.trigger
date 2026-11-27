/** Every harness change writes its step to the quote-to-order event log (EsmProcessLog). */
trigger EsmHarnessRunEvents on ESM_Harness_Run__c (after insert, after update) {
    EsmProcessLog.capture(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
}
