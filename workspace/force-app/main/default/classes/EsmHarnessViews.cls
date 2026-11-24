/**
 * Saved views ("My views"): a person pins an answer they want to come back to. A saved view keeps its recipe (the question, and the Read
 * capability with its inputs), not a snapshot: opening it reads the live quote again, with the opener's own access. A view can be shared;
 * shared views are listed for everyone, and are still read with each person's own access. Only reads can be saved.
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
        for (ESM_Workspace_View__c v : new SharedReader().doViews(quoteId)) shared.add(row(v, v.Owner.Name));
        return new Map<String, Object>{ 'mine' => mine, 'shared' => shared };
    }

    public static Map<String, Object> save(String quoteId, String title, String capability, Object inputs, Boolean shared, Boolean allQuotes) {
        EsmHarness.Capability c = EsmHarness.capability(capability);
        if (c.kind != 'Read') throw new EsmHarness.HarnessException('Only views can be saved; a change is prepared again when needed.');
        String name = String.isBlank(title) ? c.label : title.trim();
        ESM_Workspace_View__c v = new ESM_Workspace_View__c(Name = name.left(80), Question__c = name.left(255), Quote__c = allQuotes == true ? null : quoteId,
            Recipe__c = JSON.serialize(new Map<String, Object>{ 'capability' => c.name, 'inputs' => inputs == null ? new Map<String, Object>() : inputs }),
            Shared__c = shared == true, Pinned__c = allQuotes == true);
        insert as user v;
        return row([SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate FROM ESM_Workspace_View__c WHERE Id = :v.Id WITH USER_MODE], null);
    }

    public static void share(Id viewId, Boolean shared) {
        ESM_Workspace_View__c v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved a view can share it.');
        v.Shared__c = shared == true;
        update as user v;
    }

    public static void remove(Id viewId) {
        ESM_Workspace_View__c v = [SELECT Id, OwnerId FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (v.OwnerId != UserInfo.getUserId()) throw new EsmHarness.HarnessException('Only the person who saved a view can remove it.');
        delete as user v;
    }

    /** Opens a saved view: its recipe is read again on the quote, live. A view saved for all quotes is read on the quote that is open. */
    public static Map<String, Object> recipe(Id viewId) {
        List<ESM_Workspace_View__c> vs = [SELECT Id, Name, Recipe__c, Quote__c FROM ESM_Workspace_View__c WHERE Id = :viewId WITH USER_MODE];
        if (vs.isEmpty()) vs = new SharedReader().doById(viewId);
        if (vs.isEmpty()) throw new EsmHarness.HarnessException('That view is no longer there.');
        Map<String, Object> r = (Map<String, Object>) JSON.deserializeUntyped(vs[0].Recipe__c);
        r.put('name', vs[0].Name); r.put('quoteId', vs[0].Quote__c);
        return r;
    }

    static Map<String, Object> row(ESM_Workspace_View__c v, String owner) {
        Map<String, Object> r = String.isBlank(v.Recipe__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(v.Recipe__c);
        return new Map<String, Object>{ 'id' => v.Id, 'name' => v.Name, 'quoteId' => v.Quote__c, 'quoteName' => v.Quote__r?.Name, 'capability' => r.get('capability'),
            'shared' => v.Shared__c, 'allQuotes' => v.Quote__c == null, 'owner' => owner, 'created' => v.CreatedDate };
    }

    /**
     * Views other people chose to share. Views are private records; this reads only the ones marked shared, and only their recipe and
     * name. What a shared view shows is still read with the opener's own access.
     */
    without sharing class SharedReader {
        List<ESM_Workspace_View__c> doViews(String quoteId) {
            Id me = UserInfo.getUserId();
            if (String.isBlank(quoteId)) return [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate, Owner.Name FROM ESM_Workspace_View__c
                    WHERE Shared__c = true AND OwnerId != :me ORDER BY CreatedDate DESC LIMIT 20];
            return [SELECT Id, Name, Question__c, Quote__c, Quote__r.Name, Recipe__c, Shared__c, Pinned__c, CreatedDate, Owner.Name FROM ESM_Workspace_View__c
                    WHERE Shared__c = true AND OwnerId != :me AND (Quote__c = :quoteId OR Quote__c = null) ORDER BY CreatedDate DESC LIMIT 20];
        }
        List<ESM_Workspace_View__c> doById(Id viewId) {
            return [SELECT Id, Name, Recipe__c, Quote__c FROM ESM_Workspace_View__c WHERE Id = :viewId AND Shared__c = true];
        }
    }
}
