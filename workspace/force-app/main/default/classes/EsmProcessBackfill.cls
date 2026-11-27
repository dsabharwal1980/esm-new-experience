/** Builds the quote-to-order event log from ESM history and the harness runs, over the org's Enterprise Quotes (or one quote). Re-runnable. */
public without sharing class EsmProcessBackfill implements Database.Batchable<SObject>, Database.Stateful {
    Id quoteId; public Integer written = 0;
    public EsmProcessBackfill(Id quoteId) { this.quoteId = quoteId; }
    public Database.QueryLocator start(Database.BatchableContext bc) {
        return quoteId != null ? Database.getQueryLocator([SELECT Id FROM Quote WHERE Id = :quoteId])
            : Database.getQueryLocator([SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote']);
    }
    public void execute(Database.BatchableContext bc, List<Quote> scope) {
        List<Id> ids = new List<Id>(); for (Quote q : scope) ids.add(q.Id);
        written += EsmProcessLog.backfill(ids);
    }
    public void finish(Database.BatchableContext bc) { }
}
