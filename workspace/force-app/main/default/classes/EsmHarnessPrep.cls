/**
 * Work prepared in advance for the seller (overnight, or on demand from My day). For each of the person's open Enterprise Quotes, the
 * prep rules (ESM_Harness_Prep__mdt) look for something to do; each finding is prepared as an ordinary harness change, as the agent:
 * built and priced by ESM and previewed, never applied. The seller applies it, or not, from My day. A finding already prepared and still
 * waiting is not prepared again. Runs as the person who scheduled it, with their access.
 */
public with sharing class EsmHarnessPrep implements Schedulable {
    public static final String SURFACE = 'Overnight prep';
    static final Integer MAX_QUOTES = 10, MAX_PREPARED = 20;
    @TestVisible static List<ESM_Harness_Prep__mdt> rulesOverride;

    public void execute(SchedulableContext sc) { run(null); }

    /** Schedules the nightly prep for the current user (05:00 every day). */
    public static String schedule() {
        String name = 'ESM workspace prep – ' + UserInfo.getUserName();
        for (CronTrigger t : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :name]) System.abortJob(t.Id);
        return System.schedule(name, '0 0 5 * * ?', new EsmHarnessPrep());
    }

    static List<ESM_Harness_Prep__mdt> rules() {
        if (rulesOverride != null) return rulesOverride;
        return [SELECT DeveloperName, MasterLabel, Target__c, Op__c, Capability__c, Sort__c FROM ESM_Harness_Prep__mdt WHERE Active__c = true ORDER BY Sort__c];
    }

    /** Prepares what the rules find on the person's open quotes (or on one quote). Returns what was prepared. */
    /** One finding: the same change for the same offer on the same sites (groups counted by their sites), however the sites were worded. */
    @TestVisible static String keyOf(Id quoteId, String capability, Map<String, Object> inputs, Set<String> sites) {
        Object offer = inputs == null ? null : inputs.get('offer');
        List<String> ids = new List<String>(sites == null ? new Set<String>() : sites); ids.sort();
        return quoteId + '|' + capability + '|' + (offer == null ? '' : String.valueOf(offer).trim().toLowerCase()) + '|' + String.join(ids, ',');
    }
    /** The sites behind group and site ids. */
    @TestVisible static Set<String> sitesOf(List<String> memberIds, List<String> groupIds) {
        Set<String> out = new Set<String>(memberIds == null ? new List<String>() : memberIds);
        if (groupIds != null && !groupIds.isEmpty())
            for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :groupIds WITH USER_MODE LIMIT 5000]) out.add(m.Id);
        return out;
    }
    /** The sites a prepared change covers, from what it recorded when ESM built it (the first group and site ids in its preview). */
    @TestVisible static Set<String> sitesInPreview(String preview) {
        if (String.isBlank(preview)) return new Set<String>();
        Map<String, Object> found = firstWithSites(JSON.deserializeUntyped(preview));
        return found == null ? new Set<String>() : sitesOf(strs(found.get('memberIds')), strs(found.get('groupIds')));
    }
    static Map<String, Object> firstWithSites(Object node) {
        if (node instanceof Map<String, Object>) {
            Map<String, Object> m = (Map<String, Object>) node;
            if (m.containsKey('memberIds') || m.containsKey('groupIds')) return m;
            for (Object v : m.values()) { Map<String, Object> r = firstWithSites(v); if (r != null) return r; }
        } else if (node instanceof List<Object>) for (Object v : (List<Object>) node) { Map<String, Object> r = firstWithSites(v); if (r != null) return r; }
        return null;
    }
    static List<String> strs(Object o) { List<String> out = new List<String>(); if (o instanceof List<Object>) for (Object x : (List<Object>) o) out.add(String.valueOf(x)); return out; }

    public static Map<String, Object> run(Id onlyQuote) {
        Id me = UserInfo.getUserId();
        List<Quote> quotes = onlyQuote != null ? [SELECT Id, Name FROM Quote WHERE Id = :onlyQuote WITH USER_MODE]
            : [SELECT Id, Name FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote' AND vlocity_cmt__ParentQuoteId__c = null AND OwnerId = :me AND LastModifiedDate = LAST_N_DAYS:30 WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT :MAX_QUOTES];
        // what already waits, so a finding is prepared once
        Set<String> waiting = new Set<String>();
        // the same change on the same quote for the same offer counts as waiting, however the sites were worded
        for (ESM_Harness_Run__c r : [SELECT Quote__c, Capability__c, Inputs__c, Request_Text__c, Preview__c FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Status__c IN ('Question', 'Previewed', 'Preparing') AND CreatedDate = LAST_N_DAYS:7 WITH USER_MODE]) {
            waiting.add(r.Quote__c + '|' + r.Capability__c + '|' + r.Request_Text__c);   // the same finding, worded the same
            Set<String> covered = sitesInPreview(r.Preview__c);
            if (!covered.isEmpty()) waiting.add(keyOf(r.Quote__c, r.Capability__c, String.isBlank(r.Inputs__c) ? null : (Map<String, Object>) JSON.deserializeUntyped(r.Inputs__c), covered));
        }
        List<Object> prepared = new List<Object>(); Integer skipped = 0;
        for (Quote q : quotes) {
            for (ESM_Harness_Prep__mdt rule : rules()) {
                if (prepared.size() >= MAX_PREPARED) break;
                // prepared work never risks the transaction's limits: the rest waits for the next run
                if (Limits.getQueries() > Limits.getLimitQueries() - 25) break;
                List<Object> found;
                try {
                    EsmHarness.Adapter a = (EsmHarness.Adapter) Type.forName(rule.Target__c).newInstance();
                    Map<String, Object> out = a.run(rule.Op__c, new Map<String, Object>{ 'quoteId' => q.Id }, new EsmHarness.Context(q.Id, 'Agent', SURFACE));
                    found = out.get('suggestions') instanceof List<Object> ? (List<Object>) out.get('suggestions') : new List<Object>();
                } catch (Exception e) { continue; }
                for (Object o : found) {
                    Map<String, Object> s = (Map<String, Object>) o;
                    Map<String, Object> inputs = (Map<String, Object>) s.get('inputs');
                    String request = ('Prepared for you: ' + String.valueOf(s.get('why'))).left(255);
                    // the sites this finding covers, so a change already waiting for them (worded differently) is not prepared again
                    Set<String> covered = new Set<String>();
                    try {
                        EsmHarnessScope.Scope sc = EsmHarnessScope.resolve(q.Id, inputs == null ? null : inputs.get('sites'), s.get('selection'));
                        covered = sitesOf(sc.memberIds, sc.groupIds);
                    } catch (Exception e) { }
                    String key = keyOf(q.Id, rule.Capability__c, inputs, covered);
                    String worded = q.Id + '|' + rule.Capability__c + '|' + request;
                    if (waiting.contains(worded) || (!covered.isEmpty() && waiting.contains(key))) { skipped++; continue; }
                    EsmHarness.Context ctx = new EsmHarness.Context(q.Id, 'Agent', SURFACE);
                    ctx.request = request;
                    if (s.get('selection') instanceof List<Object>) ctx.vars.put('selection', s.get('selection'));
                    try {
                        Map<String, Object> v = EsmHarness.prepare(rule.Capability__c, inputs, ctx);
                        waiting.add(key); waiting.add(worded);
                        prepared.add(new Map<String, Object>{ 'quoteId' => q.Id, 'quoteName' => q.Name, 'runId' => v.get('runId'), 'rule' => rule.MasterLabel, 'why' => s.get('why') });
                    } catch (Exception e) { }
                }
            }
        }
        return new Map<String, Object>{ 'prepared' => prepared, 'alreadyWaiting' => skipped, 'quotes' => quotes.size() };
    }

}
