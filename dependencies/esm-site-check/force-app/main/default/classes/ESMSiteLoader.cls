/**
 * Loads parsed sites as quote members using the OOTB "Create Quote Members" action.
 * Small lists load synchronously; larger lists load as Batch Apex (one chunk per batch), which has no chained-job
 * depth limit (trial orgs stop queueable chains after 5 jobs - seen in the 18 Oct load test).
 */
public with sharing class ESMSiteLoader implements Database.Batchable<Object>, Database.AllowsCallouts {

    public static final Integer ESM_MAX_PER_UPLOAD = 2500;

    private String quoteId;
    private List<Map<String, Object>> members;
    private Integer chunkSize;
    private Integer offset;

    public ESMSiteLoader(String quoteId, List<Map<String, Object>> members, Integer chunkSize, Integer offset) {
        this.quoteId = quoteId;
        this.members = members;
        this.chunkSize = chunkSize;
        this.offset = offset;
    }

    /** Creates one chunk of members through the OOTB action (called exactly once per chunk, never retried). */
    public static Integer createChunk(String quoteId, List<Map<String, Object>> chunk) {
        if (chunk.isEmpty()) return 0;
        Map<String, Object> out = ESMIntentCore.invokeAction('B2BCmexCreateQuoteMembersInvocable', new Map<String, Object>{
            'quoteId' => quoteId,
            'members' => JSON.serialize(chunk),
            'checkAsyncJobStatus' => false,
            'checkDuplicate' => false
        });
        String err = ESMIntentCore.actionError(out);
        if (err != null) {
            throw new ESMIntentCore.ToolException('Create Quote Members failed: ' + err);
        }
        return chunk.size();
    }

    /** Loads members: synchronously when small, otherwise enqueues chained chunks and returns the job id. */
    public static Map<String, Object> load(String quoteId, List<Map<String, Object>> members) {
        ESMIntentCore.Settings s = ESMIntentCore.settings();
        if (members.size() > ESM_MAX_PER_UPLOAD) {
            throw new ESMIntentCore.ToolException('This upload has ' + members.size() + ' new sites; ESM allows up to ' + ESM_MAX_PER_UPLOAD
                + ' per upload. Split the file and load it in parts.');
        }
        if (members.size() <= s.syncSiteLimit) {
            Integer created = 0;
            for (Integer i = 0; i < members.size(); i += s.siteChunkSize) {
                created += createChunk(quoteId, slice(members, i, s.siteChunkSize));
            }
            return new Map<String, Object>{ 'mode' => 'sync', 'created' => created };
        }
        Id jobId = Database.executeBatch(new ESMSiteLoader(quoteId, members, s.siteChunkSize, 0), s.siteChunkSize);
        return new Map<String, Object>{
            'mode' => 'async',
            'jobId' => jobId,
            'chunks' => (Integer) Math.ceil(members.size() / (Decimal) s.siteChunkSize),
            'queued' => members.size()
        };
    }

    public Iterable<Object> start(Database.BatchableContext ctx) {
        List<Object> items = new List<Object>();
        for (Map<String, Object> m : members) items.add(m);
        return items;
    }

    public void execute(Database.BatchableContext ctx, List<Object> scope) {
        List<Map<String, Object>> chunk = new List<Map<String, Object>>();
        for (Object o : scope) chunk.add((Map<String, Object>) o);
        createChunk(quoteId, chunk);
    }

    public void finish(Database.BatchableContext ctx) {
        Integer n = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId];
        ESMIntentCore.notify('Sites loaded', 'The quote now has ' + n + ' site(s). Next: qualify the sites.', quoteId);
    }

    public static List<Map<String, Object>> slice(List<Map<String, Object>> src, Integer start, Integer size) {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Integer i = start; i < Math.min(src.size(), start + size); i++) out.add(src[i]);
        return out;
    }
}