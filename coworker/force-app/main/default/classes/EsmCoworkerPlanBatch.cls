/**
 * Drives a document plan's Apply and Undo as batch steps (one step per transaction), so long plans are not limited by
 * how many background jobs may be chained. Waiting for ESM's own background jobs is done with scheduled re-checks.
 *   apply   : members, validate, line:0..n-1   → finish (re-checked every minute until ESM is done)
 *   undo    : undolines                        → undowait (re-checked every minute until the lines are gone)
 */
public with sharing class EsmCoworkerPlanBatch implements Database.Batchable<String>, Database.AllowsCallouts, Database.Stateful {
    final Id requestId; final String pid; final String mode; final Integer attempt;
    public EsmCoworkerPlanBatch(Id requestId, String pid, String mode, Integer attempt) { this.requestId = requestId; this.pid = pid; this.mode = mode; this.attempt = attempt; }

    public Iterable<String> start(Database.BatchableContext bc) {
        if (mode == 'apply') {
            List<String> steps = new List<String>{ 'members', 'validate' };
            Map<String, Object> pl = (Map<String, Object>) EsmCoworkerStore.proposal(EsmCoworkerStore.load(requestId), pid).get('payload');
            Map<Integer, Integer> ch = EsmCoworkerPlanJob.chunks((List<Object>) pl.get('lines'));
            List<Integer> leaders = new List<Integer>(ch.keySet()); leaders.sort();
            for (Integer leader : leaders) for (Integer c = 0; c < ch.get(leader); c++) steps.add('line:' + (leader * 1000 + c));
            return steps;
        }
        if (mode == 'undo') return new List<String>{ 'undolines' };
        return new List<String>{ mode };   // finish, undowait
    }

    public void execute(Database.BatchableContext bc, List<String> scope) {
        EsmCoworkerPlanJob.inBatch = true;
        for (String s : scope) {
            if (stopped()) return;
            String step = s.substringBefore(':');
            Integer i = s.contains(':') ? Integer.valueOf(s.substringAfter(':')) : attempt;
            new EsmCoworkerPlanJob(requestId, pid, step, i).execute(null);
        }
    }

    Boolean stopped() {
        Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(requestId), pid);
        return p.get('state') == 'Failed' || (p.get('error') != null && mode == 'apply');
    }

    public void finish(Database.BatchableContext bc) {
        Map<String, Object> p = EsmCoworkerStore.proposal(EsmCoworkerStore.load(requestId), pid);
        String state = String.valueOf(p.get('state'));
        if (mode == 'apply' && state == 'Applying' && p.get('error') == null) run(new EsmCoworkerPlanBatch(requestId, pid, 'finish', 0), 0);
        else if (mode == 'apply' && p.get('error') != null && state == 'Applying')
            EsmCoworkerStore.updateProposal(requestId, pid, new Map<String, Object>{ 'state' => 'Applied' }, null);   // partly applied: can be undone
        else if (mode == 'finish' && state == 'Applying') { if (attempt < 30) run(new EsmCoworkerPlanBatch(requestId, pid, 'finish', attempt + 1), 1); }
        else if (mode == 'undo' && state == 'Undoing') run(new EsmCoworkerPlanBatch(requestId, pid, 'undowait', 0), 1);
        else if (mode == 'undowait' && state == 'Undoing') { if (attempt < 15) run(new EsmCoworkerPlanBatch(requestId, pid, 'undowait', attempt + 1), 1); }
    }

    @TestVisible static Boolean chain = true;
    static void run(EsmCoworkerPlanBatch b, Integer delayMinutes) {
        if (!chain) return;
        if (delayMinutes > 0 && !Test.isRunningTest()) System.scheduleBatch(b, 'ESM coworker ' + b.mode + ' ' + b.pid + ' ' + System.now().getTime(), delayMinutes, 1);
        else Database.executeBatch(b, 1);
    }

    /** Starts Apply or Undo of a document plan. */
    public static void start(Id requestId, String pid, String op) {
        if (!chain) return;
        Database.executeBatch(new EsmCoworkerPlanBatch(requestId, pid, op == 'undo' ? 'undo' : 'apply', 0), 1);
    }
}
