// Post-load jobs for the BT catalog. The DataPack loader switches the managed package triggers off while it loads,
// so the caches and compiled product data must be rebuilt afterwards (same jobs as CMT Administration > Jobs).
// Run: sf apex run --file data/catalog/post-load.apex --target-org <alias>; the jobs then run in the background (a few minutes).
vlocity_cmt.TelcoAdminConsoleController admin = new vlocity_cmt.TelcoAdminConsoleController();
for (String m : new List<String>{ 'clearPlatformCache', 'refreshPricebook', 'startProductHierarchyJob' }) {
    admin.setParameters('{"methodName":"' + m + '"}');
    admin.invokeMethod();
    System.debug('POSTLOAD started ' + m);
}
List<Id> ids = new List<Id>(new Map<Id, Product2>([SELECT Id FROM Product2 WHERE ProductCode LIKE 'BT_%']).keySet());
System.debug('POSTLOAD attribute compile job ' + Database.executeBatch(new vlocity_cmt.EPCProductAttribJSONBatchJob(ids), 1) + ' for ' + ids.size() + ' products');

// Report products whose compiled attribute data points at deleted attributes (they stop the price book refresh; see repair-attributes.apex)
Set<String> live = new Set<String>();
for (vlocity_cmt__Attribute__c a : [SELECT Id FROM vlocity_cmt__Attribute__c]) live.add(String.valueOf(a.Id).left(15));
Integer stale = 0;
Pattern pat = Pattern.compile('a0Z[A-Za-z0-9]{12}');
for (Product2 pr : [SELECT vlocity_cmt__JSONAttribute__c FROM Product2 WHERE IsActive = true]) {
    if (pr.vlocity_cmt__JSONAttribute__c == null) continue;
    Matcher m = pat.matcher(pr.vlocity_cmt__JSONAttribute__c);
    while (m.find()) { if (!live.contains(m.group())) { stale++; break; } }
}
System.debug('POSTLOAD STALE ' + stale + ' products refer to deleted attributes');
