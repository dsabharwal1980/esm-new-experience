/**
 * Learning loop 1 (in the moment): what people's words mean, learned from their own answers and corrections.
 *   - A remembered answer becomes a Candidate rule; each further confirmation (an answer, or a change applied with it) adds one.
 *   - After GRADUATE confirmations it becomes Active and grounding uses it without asking. Rules can be switched Off at any time.
 *   - Rules never set prices or skip checks: they only say which real record or allowed value a phrase means, and grounding still
 *     checks that record or value exists.
 */
public with sharing class EsmHarnessLearning {
    static Integer GRADUATE { get { return EsmHarnessSettings.get().graduateAfter; } }

    public static String norm(String s) { return s == null ? '' : s.toLowerCase().replaceAll('[^a-z0-9 ]', ' ').normalizeSpace(); }

    /** The active rule for a phrase (this user's or the org's), or null. */
    public static ESM_Harness_Learned_Rule__c lookup(String kind, String phrase, String context) {
        String p = norm(phrase);
        if (String.isBlank(p)) return null;
        String ctxKey = context == null ? '' : norm(context);
        for (ESM_Harness_Learned_Rule__c r : [SELECT Id, Phrase__c, Kind__c, Context__c, Means__c, Means_Label__c, Seen__c, Status__c, Scope__c, OwnerId
                                              FROM ESM_Harness_Learned_Rule__c WHERE Kind__c = :kind AND Phrase__c = :p AND Status__c = 'Active' WITH USER_MODE
                                              ORDER BY Seen__c DESC LIMIT 10]) {
            if ((r.Context__c == null ? '' : r.Context__c) != ctxKey) continue;
            if (r.Scope__c == 'User' && r.OwnerId != UserInfo.getUserId()) continue;
            return r;
        }
        return null;
    }

    /** Saves the answers the person asked the harness to remember (vars.remember: [{kind, phrase, context, means, label}]). */
    public static void rememberAnswers(Map<String, Object> vars) {
        Object rem = vars.get('remember');
        if (!(rem instanceof List<Object>) || ((List<Object>) rem).isEmpty()) return;
        List<Object> used = new List<Object>();
        for (Object o : (List<Object>) rem) {
            if (!(o instanceof Map<String, Object>)) continue;
            Map<String, Object> m = (Map<String, Object>) o;
            // the person asked for it: it applies to them from now on (still checked against real records every time)
            Id rid = confirm(String.valueOf(m.get('kind')), String.valueOf(m.get('phrase')), m.get('context') == null ? null : String.valueOf(m.get('context')),
                             m.get('means'), m.get('label') == null ? null : String.valueOf(m.get('label')), 'Remembered at the person\'s request', true);
            if (rid != null) used.add(rid);
        }
        vars.put('learnedRules', used);
        vars.put('remember', new List<Object>());
    }

    /** Adds one confirmation to the rule for a phrase (creating a Candidate), graduating it after GRADUATE confirmations. */
    public static Id confirm(String kind, String phrase, String context, Object means, String label, String evidence) { return confirm(kind, phrase, context, means, label, evidence, false); }
    /** explicit: the person ticked "Remember", so their own rule is active at once; otherwise it graduates after GRADUATE confirmations */
    public static Id confirm(String kind, String phrase, String context, Object means, String label, String evidence, Boolean explicit) {
        String p = norm(phrase);
        if (String.isBlank(p) || String.isBlank(kind) || means == null) return null;
        String ctxKey = context == null ? null : norm(context);
        String meansJson = JSON.serialize(means);
        List<ESM_Harness_Learned_Rule__c> ex = [SELECT Id, Seen__c, Status__c, Means__c, Evidence__c FROM ESM_Harness_Learned_Rule__c
                                                WHERE Kind__c = :kind AND Phrase__c = :p AND Context__c = :ctxKey AND OwnerId = :UserInfo.getUserId() WITH USER_MODE LIMIT 1];
        String line = System.now().format('yyyy-MM-dd HH:mm') + ' · ' + (evidence == null ? 'confirmed' : evidence);
        if (ex.isEmpty()) {
            ESM_Harness_Learned_Rule__c r = new ESM_Harness_Learned_Rule__c(Kind__c = kind, Phrase__c = p, Context__c = ctxKey, Means__c = meansJson,
                Means_Label__c = label == null ? null : label.left(255), Seen__c = 1, Status__c = explicit || GRADUATE <= 1 ? 'Active' : 'Candidate', Scope__c = 'User', Evidence__c = line);
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            insert as user r;
            return r.Id;
        }
        ESM_Harness_Learned_Rule__c r = ex[0];
        if (r.Means__c != meansJson) { r.Means__c = meansJson; r.Seen__c = 1; r.Status__c = explicit ? 'Active' : 'Candidate'; r.Means_Label__c = label == null ? null : label.left(255); }
        else if (explicit && r.Status__c == 'Candidate') { r.Seen__c = (r.Seen__c == null ? 0 : r.Seen__c) + 1; r.Status__c = 'Active'; }
        else r.Seen__c = (r.Seen__c == null ? 0 : r.Seen__c) + 1;
        if (r.Status__c == 'Candidate' && r.Seen__c >= GRADUATE) r.Status__c = 'Active';
        r.Evidence__c = ((r.Evidence__c == null ? '' : r.Evidence__c + '\n') + line).right(30000);
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user r;
        return r.Id;
    }

    /** Outcome of a run: a change applied and read back confirms the rules it relied on once more. */
    public static void recordOutcome(ESM_Harness_Run__c run, EsmHarness.Capability c, Boolean applied) {
        if (!applied || String.isBlank(run.Preview__c)) return;
        Map<String, Object> pv = (Map<String, Object>) JSON.deserializeUntyped(run.Preview__c);
        Map<String, Object> vars = pv.get('vars') instanceof Map<String, Object> ? (Map<String, Object>) pv.get('vars') : new Map<String, Object>();
        Set<Id> ids = new Set<Id>();
        for (String k : new List<String>{ 'learnedRules', 'usedRules' }) if (vars.get(k) instanceof List<Object>) for (Object o : (List<Object>) vars.get(k)) { try { ids.add((Id) String.valueOf(o)); } catch (Exception e) { } }
        if (ids.isEmpty()) return;
        List<ESM_Harness_Learned_Rule__c> rs = [SELECT Id, Seen__c, Status__c, Evidence__c FROM ESM_Harness_Learned_Rule__c WHERE Id IN :ids AND Status__c != 'Off' WITH USER_MODE];
        for (ESM_Harness_Learned_Rule__c r : rs) {
            r.Seen__c = (r.Seen__c == null ? 0 : r.Seen__c) + 1;
            if (r.Status__c == 'Candidate' && r.Seen__c >= GRADUATE) r.Status__c = 'Active';
            r.Evidence__c = ((r.Evidence__c == null ? '' : r.Evidence__c + '\n') + System.now().format('yyyy-MM-dd HH:mm') + ' · applied in ' + run.Name).right(30000);
        }
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        if (!rs.isEmpty()) update as user rs;
    }

    /** All rules, for the "Learned from you" and admin pages. */
    public static List<Map<String, Object>> all(Boolean mineOnly) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        Id me = UserInfo.getUserId();
        for (ESM_Harness_Learned_Rule__c r : [SELECT Id, Name, Phrase__c, Kind__c, Context__c, Means_Label__c, Seen__c, Status__c, Scope__c, OwnerId, Owner.Name, Evidence__c, LastModifiedDate
                                              FROM ESM_Harness_Learned_Rule__c WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT 200]) {
            if (mineOnly && r.OwnerId != me) continue;
            out.add(new Map<String, Object>{ 'id' => r.Id, 'name' => r.Name, 'phrase' => r.Phrase__c, 'kind' => r.Kind__c, 'context' => r.Context__c, 'means' => r.Means_Label__c,
                'seen' => r.Seen__c, 'status' => r.Status__c, 'scope' => r.Scope__c, 'owner' => r.Owner.Name, 'evidence' => r.Evidence__c, 'updated' => r.LastModifiedDate });
        }
        return out;
    }

    /** Switches a rule on or off (a person can always demote a learned rule). */
    public static void setStatus(Id ruleId, String status) {
        if (status != 'Active' && status != 'Off' && status != 'Candidate') throw new EsmHarness.HarnessException('Status must be Active, Candidate or Off.');
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user new ESM_Harness_Learned_Rule__c(Id = ruleId, Status__c = status);
    }
}
