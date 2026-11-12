/**
 * Runs one step of a proposal card (EsmCoworkerApplyJob) as a batch transaction. Used for undo and for waiting on ESM, so a card
 * is not limited by how many background jobs may be chained. A step started from inside it is launched when the batch finishes.
 */
public with sharing class EsmCoworkerStepBatch implements Database.Batchable<String>, Database.AllowsCallouts, Database.Stateful {
    final Id requestId; final String pid; final String op; final Integer attempt;
    EsmCoworkerApplyJob nextJob; Integer nextDelay = 0;
    public EsmCoworkerStepBatch(Id requestId, String pid, String op, Integer attempt) { this.requestId = requestId; this.pid = pid; this.op = op; this.attempt = attempt; }

    public Iterable<String> start(Database.BatchableContext bc) { return new List<String>{ op }; }

    public void execute(Database.BatchableContext bc, List<String> scope) {
        EsmCoworkerApplyJob.inBatch = true;
        EsmCoworkerApplyJob.pending = null;
        new EsmCoworkerApplyJob(requestId, pid, op, attempt).execute(null);
        nextJob = EsmCoworkerApplyJob.pending; nextDelay = EsmCoworkerApplyJob.pendingDelay;
    }

    public void finish(Database.BatchableContext bc) {
        if (nextJob != null) run(nextJob.asBatch(), nextDelay);
    }

    @TestVisible static Boolean chain = true;
    public static void run(EsmCoworkerStepBatch b, Integer delayMinutes) {
        if (!chain) return;
        if (delayMinutes > 0 && !Test.isRunningTest()) System.scheduleBatch(b, 'ESM coworker ' + b.op + ' ' + b.pid + ' ' + System.now().getTime(), delayMinutes, 1);
        else Database.executeBatch(b, 1);
    }
}
