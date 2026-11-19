/**
 * Intent tool: group_sites
 * Proposes and creates quote groups from a rule (state, city, technology, serviceability) or an explicit list.
 * OOTB actions used: Create Group, Add Members to Quote Group.
 */
public with sharing class ESMIntentGroupSites {

    public static final Integer ESM_MAX_PER_GROUP = 1400;

    public class Request {
        @InvocableVariable(label='Mode' description='preview (default) proposes the groups; commit creates them.')
        public String mode;
        @InvocableVariable(label='Preview Token' description='Token from the preview; required for commit with the same inputs.')
        public String previewToken;
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Group By' description='state, city, technology, serviceable, or list (use Member Ids + Group Name). Default technology.')
        public String groupBy;
        @InvocableVariable(label='Group Name' description='For groupBy=list: name of the group to create. For rules: optional prefix, e.g. "Acme".')
        public String groupName;
        @InvocableVariable(label='Member Ids' description='For groupBy=list: comma-separated quote member Ids to put in the group.')
        public String memberIds;
        @InvocableVariable(label='Only Serviceable' description='True = leave out sites that are not serviceable (default true).')
        public Boolean onlyServiceable;
        @InvocableVariable(label='Include Grouped' description='True = also regroup sites already in a group (default false).')
        public Boolean includeGrouped;
    }

    @InvocableMethod(label='group_sites' description='Group the sites on an enterprise quote by state, city, technology or serviceability (or an explicit list) so products can be added per group. Preview shows proposed groups and site counts; commit creates them.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('group_sites', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        String mode = String.isBlank(r.mode) ? 'preview' : r.mode.toLowerCase();
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            String groupByMode = String.isBlank(r.groupBy) ? 'technology' : r.groupBy.toLowerCase();
            Boolean onlyServiceable = r.onlyServiceable == null ? true : r.onlyServiceable;
            Boolean includeGrouped = r.includeGrouped == true;
            List<String> explicitIds = ESMIntentCore.splitIds(r.memberIds);
            Map<String, List<Id>> groups = new Map<String, List<Id>>();
            Integer skippedNotServiceable = 0, skippedGrouped = 0, notChecked = 0;
            for (vlocity_cmt__QuoteMember__c m : [
                SELECT Id, Name, vlocity_cmt__State__c, vlocity_cmt__City__c, vlocity_cmt__BroadbandConnectionType__c, vlocity_cmt__QuoteGroupId__c,
                       vlocity_cmt__ServiceabilityData__c, vlocity_cmt__AddressValidationResult__c, vlocity_cmt__MaxDownloadSpeed__c
                FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE ORDER BY Name LIMIT 10000
            ]) {
                if (groupByMode == 'list' && !explicitIds.contains(String.valueOf(m.Id)) && !explicitIds.contains(String.valueOf(m.Id).left(15))) continue;
                if (!includeGrouped && m.vlocity_cmt__QuoteGroupId__c != null) { skippedGrouped++; continue; }
                Boolean svc = ESMQualifier.isServiceable(m);
                if (svc == null) notChecked++;
                if (onlyServiceable && svc == false) { skippedNotServiceable++; continue; }
                String key;
                if (groupByMode == 'list') key = String.isBlank(r.groupName) ? 'Selected sites' : r.groupName;
                else if (groupByMode == 'state') key = blankTo(m.vlocity_cmt__State__c, 'No state');
                else if (groupByMode == 'city') key = blankTo(m.vlocity_cmt__City__c, 'No city');
                else if (groupByMode == 'serviceable') key = svc == true ? 'Serviceable' : (svc == false ? 'Not serviceable' : 'Not checked');
                else key = blankTo(m.vlocity_cmt__BroadbandConnectionType__c, 'Not checked');
                if (groupByMode != 'list' && String.isNotBlank(r.groupName)) key = r.groupName + ' - ' + key;
                if (!groups.containsKey(key)) groups.put(key, new List<Id>());
                groups.get(key).add(m.Id);
            }
            // split oversized groups to respect the ESM limit
            Map<String, List<Id>> finalGroups = new Map<String, List<Id>>();
            for (String k : groups.keySet()) {
                List<Id> ids = groups.get(k);
                if (ids.size() <= ESM_MAX_PER_GROUP) { finalGroups.put(k, ids); continue; }
                Integer part = 1;
                for (Integer i = 0; i < ids.size(); i += ESM_MAX_PER_GROUP) {
                    List<Id> chunk = new List<Id>();
                    for (Integer j = i; j < Math.min(ids.size(), i + ESM_MAX_PER_GROUP); j++) chunk.add(ids[j]);
                    finalGroups.put(k + ' (' + part++ + ')', chunk);
                }
            }
            List<Object> proposal = new List<Object>();
            for (String k : finalGroups.keySet()) proposal.add(new Map<String, Object>{ 'groupName' => k.left(80), 'sites' => finalGroups.get(k).size() });
            Map<String, Object> details = new Map<String, Object>{
                'groupBy' => groupByMode, 'groups' => proposal, 'skippedNotServiceable' => skippedNotServiceable,
                'skippedAlreadyGrouped' => skippedGrouped, 'notYetQualified' => notChecked
            };
            String payload = groupByMode + '|' + r.groupName + '|' + r.memberIds + '|' + onlyServiceable + '|' + includeGrouped + '|' + JSON.serialize(proposal);
            if (mode == 'preview') {
                ESMIntentResult res = ESMIntentResult.ok('preview', q.Id, finalGroups.size() + ' group(s) proposed by ' + groupByMode
                    + (skippedNotServiceable > 0 ? '; ' + skippedNotServiceable + ' non-serviceable sites left out' : '')
                    + (notChecked > 0 ? '; ' + notChecked + ' sites not yet qualified' : '') + '.', details);
                res.previewToken = ESMIntentCore.previewToken('group_sites', q.Id, payload);
                res.nextStep = finalGroups.isEmpty() ? 'No sites to group.' : 'Confirm the groups with the user, then commit with this previewToken.';
                return res;
            }
            ESMIntentCore.verifyToken(r.previewToken, 'group_sites', q.Id, payload);
            ESMIntentCore.assertNoRunningJob(q.Id);
            ESMIntentResult deferred = ESMIntentCore.deferToBackground('group_sites', q.Id, r, 'Creating ' + finalGroups.size() + ' group(s): ' + String.join(new List<String>(finalGroups.keySet()), ', ').left(120));
            if (deferred != null) { deferred.resultJson = JSON.serialize(details, true); return deferred; }
            List<Object> created = new List<Object>();
            for (String k : finalGroups.keySet()) {
                List<Id> ids = finalGroups.get(k);
                // Same pattern as the proven org wrapper: create the group with its members in one call (member ids as a list, no counts)
                List<String> memberIdList = new List<String>();
                for (Id i : ids) memberIdList.add(String.valueOf(i));
                Map<String, Object> g = ESMIntentCore.invokeAction('B2BCmexCreateGroupInvocable', new Map<String, Object>{
                    'quoteId' => String.valueOf(q.Id), 'groupName' => k.left(80), 'memberType' => 'Location', 'checkAsyncJobStatus' => false,
                    'members' => memberIdList
                });
                String err = ESMIntentCore.actionError(g);
                if (err != null) throw new ESMIntentCore.ToolException('Create Group "' + k + '" failed: ' + err);
                String groupId = groupIdFrom(g.get('quoteGroup'), q.Id, k.left(80));
                // Fallback: if the group came back without members, add them with the OOTB Add Members action
                Integer linked = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :groupId WITH USER_MODE];
                if (linked < ids.size()) {
                    List<Map<String, Object>> memberObjs = new List<Map<String, Object>>();
                    for (Id i : ids) memberObjs.add(new Map<String, Object>{ 'Id' => String.valueOf(i) });
                    Map<String, Object> add = ESMIntentCore.invokeAction('B2BCmexAddMemQGInvocable', new Map<String, Object>{
                        'quoteId' => String.valueOf(q.Id), 'quoteGroupId' => groupId, 'quoteMembers' => JSON.serialize(memberObjs), 'checkAsyncJobStatus' => false
                    });
                    err = ESMIntentCore.actionError(add);
                    if (err != null) throw new ESMIntentCore.ToolException('Group "' + k + '" was created but adding sites failed: ' + err);
                }
                created.add(new Map<String, Object>{ 'groupName' => k.left(80), 'groupId' => groupId, 'sites' => ids.size() });
            }
            details.put('created', created);
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Created ' + created.size() + ' group(s).', details);
            res.nextStep = 'Use configure_offer_for_sites to add products to a group.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail(mode, r.quoteId, e);
        }
    }

    static String blankTo(String v, String d) {
        return String.isBlank(v) ? d : v;
    }

    @TestVisible
    static String groupIdFrom(Object quoteGroup, String quoteId, String name) {
        if (quoteGroup instanceof SObject) return String.valueOf(((SObject) quoteGroup).get('Id'));
        if (quoteGroup instanceof Map<String, Object>) return String.valueOf(((Map<String, Object>) quoteGroup).get('Id'));
        List<vlocity_cmt__QuoteGroup__c> gs = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        if (gs.isEmpty()) throw new ESMIntentCore.ToolException('Group "' + name + '" was not created.');
        return gs[0].Id;
    }
}