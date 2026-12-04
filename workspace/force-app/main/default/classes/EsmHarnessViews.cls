/**
 * Saved views ("My views"): a person pins an answer they want to come back to. A saved view keeps its recipe (the question, and the Read
 * capability with its inputs), not a snapshot: opening it reads the live quote again, with the opener's own access. Views are private;
 * the owner shares one with chosen people or public groups through Salesforce sharing (read only), so Salesforce decides who sees it.
 * What a shared view shows is still read with each person's own access. Only reads can be saved.
 */
public with sharing class EsmHarnessViews {

    public static Map<String, Object> all(String quoteId) {
        List<Object> mine = new List<Object>(), shared = new List<Object>();
        Id me = UserInfo.getUserId();
        List<ESM_Workspace_View__c> own = String.isBlank(quoteId)
            ? [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate FROM ESM_Workspace_View__c WHERE OwnerId = :me WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 30]
            : [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate FROM ESM_Workspace_View__c WHERE OwnerId = :me AND (Quote__c = :quoteId OR Quote__c = null) WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 30];
        for (ESM_Workspace_View__c v : own)
            mine.add(row(v, null));
        // views others shared with me (or with a group I am in): Salesforce sharing decides which ones I can see
        List<ESM_Workspace_View__c> others = String.isBlank(quoteId)
            ? [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate, Owner.Name FROM ESM_Workspace_View__c WHERE OwnerId != :me WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20]
            : [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate, Owner.Name FROM ESM_Workspace_View__c WHERE OwnerId != :me AND (Quote__c = :quoteId OR Quote__c = null) WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 20];
        for (ESM_Workspace_View__c v : others) shared.add(row(v, v.Owner.Name));
        return new Map<String, Object>{ 'mine' => mine, 'shared' => shared };
    }

    /**
     * An artifact: several widgets (views) composed on one canvas and saved together. Each widget keeps its recipe, so the artifact is
     * rebuilt from the live quote every time it is opened. Saving again with an id updates the owner's artifact.
     */
    public static Map<String, Object> saveArtifact(String quoteId, Id viewId, String title, Object widgets, Boolean allQuotes) {
        List<Object> clean = new List<Object>();
        if (widgets instanceof List<Object>) for (Object o : (List<Object>) widgets) {
            Map<String, Object> w = (Map<String, Object>) o;
            // a written answer (a question about your quotes, how to): kept as the question, asked again when the artifact opens
            if (w.get('capability') == null && w.get('question') != null) { clean.add(new Map<String, Object>{ 'question' => String.valueOf(w.get('question')).left(2000) }); continue; }
            EsmHarness.Capability c = EsmHarness.capability(String.valueOf(w.get('capability')));
            if (c.kind != 'Read') throw new EsmHarness.HarnessException('Only views can go on an artifact; ' + c.label + ' changes the quote.');
            clean.add(new Map<String, Object>{ 'capability' => c.name, 'inputs' => w.get('inputs') == null ? new Map<String, Object>() : w.get('inputs') });
        }
        if (clean.isEmpty()) throw new EsmHarness.HarnessException('Add at least one widget before saving.');
        String name = String.isBlank(title) ? 'Untitled artifact' : title.trim();
        Object first = ((Map<String, Object>) clean[0]).get('capability');
        String recipe = JSON.serialize(new Map<String, Object>{ 'capability' => first == null ? 'Question' : first, 'widgets' => clean });
        ESM_Workspace_View__c v;
        if (viewId != null) {
            v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
            if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved it can change it; save a copy instead.');
            v.Name = name.left(80); v.Question__c = name.left(255); v.Recipe__c = recipe;
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            update as user v;
        } else {
            v = new ESM_Workspace_View__c(Name = name.left(80), Question__c = name.left(255), Quote__c = allQuotes == true || String.isBlank(quoteId) ? null : quoteId, Recipe__c = recipe, Shared__c = false, Pinned__c = allQuotes == true || String.isBlank(quoteId));
            // ESM-DEVIATION N-06: the workspace's own records, not ESM data
            insert as user v;
        }
        return row([SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate FROM ESM_Workspace_View__c WHERE Id = :v.Id WITH USER_MODE], null);
    }

    /**
     * Adds answers to an artifact the person already has (a single saved view becomes an artifact with several widgets). Keeps its name,
     * its quote and its sharing; an answer already on it is not added twice.
     */
    public static Map<String, Object> addToArtifact(Id viewId, Object widgets) {
        ESM_Workspace_View__c v = [SELECT Id, Name, OwnerId, Quote__c, Recipe__c FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved it can change it; save a copy instead.');
        Map<String, Object> r = String.isBlank(v.Recipe__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(v.Recipe__c);
        List<Object> have = r.get('widgets') instanceof List<Object> ? (List<Object>) r.get('widgets')
            : (r.get('capability') != null ? new List<Object>{ new Map<String, Object>{ 'capability' => r.get('capability'), 'inputs' => r.get('inputs') == null ? new Map<String, Object>() : r.get('inputs') } } : new List<Object>());
        Set<String> seen = new Set<String>();
        for (Object o : have) seen.add(widgetKey((Map<String, Object>) o));
        List<Object> all = new List<Object>(have);
        if (widgets instanceof List<Object>) for (Object o : (List<Object>) widgets) {
            Map<String, Object> w = (Map<String, Object>) o;
            Map<String, Object> clean;
            if (w.get('capability') == null && w.get('question') != null) clean = new Map<String, Object>{ 'question' => String.valueOf(w.get('question')).left(2000) };
            else {
                EsmHarness.Capability c = EsmHarness.capability(String.valueOf(w.get('capability')));
                if (c.kind != 'Read') throw new EsmHarness.HarnessException('Only views can go on an artifact; ' + c.label + ' changes the quote.');
                clean = new Map<String, Object>{ 'capability' => c.name, 'inputs' => w.get('inputs') == null ? new Map<String, Object>() : w.get('inputs') };
            }
            if (seen.add(widgetKey(clean))) all.add(clean);
        }
        return saveArtifact(v.Quote__c, v.Id, v.Name, all, v.Quote__c == null);
    }

    /** The same widget whatever the order its inputs were written in. */
    static String widgetKey(Map<String, Object> w) {
        if (w.get('question') != null) return 'question|' + String.valueOf(w.get('question')).trim().toLowerCase();
        Map<String, Object> inputs = w.get('inputs') instanceof Map<String, Object> ? (Map<String, Object>) w.get('inputs') : new Map<String, Object>();
        List<String> keys = new List<String>(inputs.keySet()); keys.sort();
        List<String> parts = new List<String>{ String.valueOf(w.get('capability')) };
        for (String k : keys) if (inputs.get(k) != null && String.isNotBlank(String.valueOf(inputs.get(k)))) parts.add(k + '=' + String.valueOf(inputs.get(k)));
        return String.join(parts, '|');
    }

    public static Map<String, Object> save(String quoteId, String title, String capability, Object inputs, Object shareWith, Boolean allQuotes) {
        EsmHarness.Capability c = EsmHarness.capability(capability);
        if (c.kind != 'Read') throw new EsmHarness.HarnessException('Only views can be saved; a change is prepared again when needed.');
        String name = String.isBlank(title) ? c.label : title.trim();
        ESM_Workspace_View__c v = new ESM_Workspace_View__c(Name = name.left(80), Question__c = name.left(255), Quote__c = allQuotes == true ? null : quoteId,
            Recipe__c = JSON.serialize(new Map<String, Object>{ 'capability' => c.name, 'inputs' => inputs == null ? new Map<String, Object>() : inputs }),
            Shared__c = false, Pinned__c = allQuotes == true);
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        insert as user v;
        List<String> withIds = ids(shareWith);
        if (!withIds.isEmpty()) shareWith(v.Id, withIds);
        return row([SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate FROM ESM_Workspace_View__c WHERE Id = :v.Id WITH USER_MODE], null);
    }

    /** Shares a view with exactly these people and public groups (read only); an empty list makes it private again. Owner only. */
    public static Map<String, Object> shareWith(Id viewId, List<String> userOrGroupIds) {
        ESM_Workspace_View__c v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved a view can share it.');
        Set<String> want = new Set<String>(userOrGroupIds);
        want.remove(UserInfo.getUserId());
        List<ESM_Workspace_View__Share> drop = new List<ESM_Workspace_View__Share>();
        Set<String> have = new Set<String>();
        for (ESM_Workspace_View__Share sh : [SELECT Id, UserOrGroupId FROM ESM_Workspace_View__Share WHERE ParentId = :viewId AND RowCause = 'Manual']) {
            if (want.contains(sh.UserOrGroupId)) have.add(sh.UserOrGroupId); else drop.add(sh);
        }
        List<ESM_Workspace_View__Share> add = new List<ESM_Workspace_View__Share>();
        for (String id : want) if (!have.contains(id)) add.add(new ESM_Workspace_View__Share(ParentId = viewId, UserOrGroupId = id, AccessLevel = 'Read', RowCause = 'Manual'));
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        if (!drop.isEmpty()) delete drop;
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        if (!add.isEmpty()) insert add;
        v.Shared__c = !want.isEmpty();
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        update as user v;
        return sharesOf(viewId);
    }

    /** Who a view is shared with: names of the people and groups. Owner only. */
    public static Map<String, Object> sharesOf(Id viewId) {
        ESM_Workspace_View__c v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved a view can see who it is shared with.');
        Set<Id> ids = new Set<Id>();
        for (ESM_Workspace_View__Share sh : [SELECT UserOrGroupId FROM ESM_Workspace_View__Share WHERE ParentId = :viewId AND RowCause = 'Manual']) ids.add(sh.UserOrGroupId);
        List<Object> out = new List<Object>();
        for (User u : [SELECT Id, Name, Title FROM User WHERE Id IN :ids]) out.add(new Map<String, Object>{ 'id' => u.Id, 'name' => u.Name, 'detail' => u.Title, 'kind' => 'person' });
        for (Group g : [SELECT Id, Name FROM Group WHERE Id IN :ids]) out.add(new Map<String, Object>{ 'id' => g.Id, 'name' => g.Name, 'detail' => 'Group', 'kind' => 'group' });
        return new Map<String, Object>{ 'with' => out };
    }

    /** People who can use the workspace, and public groups, to share with. */
    public static Map<String, Object> people(String words) {
        String w = '%' + (words == null ? '' : words.trim()) + '%';
        Id me = UserInfo.getUserId();
        Set<Id> withAccess = new Set<Id>();
        for (PermissionSetAssignment a : [SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSet.Name = 'ESM_Agentic_Workspace_Access' LIMIT 2000]) withAccess.add(a.AssigneeId);
        List<Object> out = new List<Object>();
        for (User u : [SELECT Id, Name, Title FROM User WHERE IsActive = true AND UserType = 'Standard' AND Id != :me AND Id IN :withAccess AND Name LIKE :w ORDER BY Name LIMIT 15])
            out.add(new Map<String, Object>{ 'id' => u.Id, 'name' => u.Name, 'detail' => u.Title, 'kind' => 'person' });
        for (Group g : [SELECT Id, Name FROM Group WHERE Type = 'Regular' AND Name LIKE :w ORDER BY Name LIMIT 10])
            out.add(new Map<String, Object>{ 'id' => g.Id, 'name' => g.Name, 'detail' => 'Group', 'kind' => 'group' });
        return new Map<String, Object>{ 'people' => out };
    }

    static List<String> ids(Object o) { List<String> out = new List<String>(); if (o instanceof List<Object>) for (Object x : (List<Object>) o) if (x != null) out.add(String.valueOf(x)); return out; }

    public static void remove(Id viewId) {
        ESM_Workspace_View__c v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved a view can remove it.');
        // ESM-DEVIATION N-06: the workspace's own records, not ESM data
        delete as user v;
    }

    /** Opens a saved view: its recipe is read again on the quote, live. A view saved for all quotes is read on the quote that is open. */
    public static Map<String, Object> recipe(Id viewId) {
        List<ESM_Workspace_View__c> vs = [SELECT Id, Name, Recipe__c, Quote__c FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (vs.isEmpty()) throw new EsmHarness.HarnessException('That view is no longer there.');
        Map<String, Object> r = (Map<String, Object>) JSON.deserializeUntyped(vs[0].Recipe__c);
        r.put('name', vs[0].Name); r.put('quoteId', vs[0].Quote__c);
        return r;
    }

    static Map<String, Object> row(ESM_Workspace_View__c v, String owner) {
        Map<String, Object> r = String.isBlank(v.Recipe__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(v.Recipe__c);
        return new Map<String, Object>{ 'id' => v.Id, 'name' => v.Name, 'quoteId' => v.Quote__c, 'quoteName' => v.Quote__r?.Name, 'capability' => r.get('capability'),
            'shared' => v.Shared__c, 'allQuotes' => v.Quote__c == null, 'owner' => owner, 'created' => v.CreatedDate,
            'widgets' => r.get('widgets') instanceof List<Object> ? ((List<Object>) r.get('widgets')).size() : 1 };
    }

}
