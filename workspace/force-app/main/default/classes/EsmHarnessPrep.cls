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
    public static Map<String, Object> run(Id onlyQuote) {
        Id me = UserInfo.getUserId();
        List<Quote> quotes = onlyQuote != null ? [SELECT Id, Name FROM Quote WHERE Id = :onlyQuote WITH USER_MODE]
            : [SELECT Id, Name FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote' AND OwnerId = :me AND LastModifiedDate = LAST_N_DAYS:30 WITH USER_MODE ORDER BY LastModifiedDate DESC LIMIT :MAX_QUOTES];
        // what already waits, so a finding is prepared once
        Set<String> waiting = new Set<String>();
        for (ESM_Harness_Run__c r : [SELECT Quote__c, Capability__c, Request_Text__c FROM ESM_Harness_Run__c WHERE CreatedById = :me AND Status__c IN ('Question', 'Previewed', 'Preparing') AND CreatedDate = LAST_N_DAYS:7 WITH USER_MODE])
            waiting.add(r.Quote__c + '|' + r.Capability__c + '|' + r.Request_Text__c);
        List<Object> prepared = new List<Object>(); Integer skipped = 0;
        for (Quote q : quotes) {
            for (ESM_Harness_Prep__mdt rule : rules()) {
                if (prepared.size() >= MAX_PREPARED) break;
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
                    String key = q.Id + '|' + rule.Capability__c + '|' + request;
                    if (waiting.contains(key)) { skipped++; continue; }
                    EsmHarness.Context ctx = new EsmHarness.Context(q.Id, 'Agent', SURFACE);
                    ctx.request = request;
                    if (s.get('selection') instanceof List<Object>) ctx.vars.put('selection', s.get('selection'));
                    try {
                        Map<String, Object> v = EsmHarness.prepare(rule.Capability__c, inputs, ctx);
                        waiting.add(key);
                        prepared.add(new Map<String, Object>{ 'quoteId' => q.Id, 'quoteName' => q.Name, 'runId' => v.get('runId'), 'rule' => rule.MasterLabel, 'why' => s.get('why') });
                    } catch (Exception e) { }
                }
            }
        }
        return new Map<String, Object>{ 'prepared' => prepared, 'alreadyWaiting' => skipped, 'quotes' => quotes.size() };
    }

}
