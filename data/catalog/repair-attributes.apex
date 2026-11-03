// Optional repair, only needed when the pre-check reports "products refer to deleted attributes".
// Some orgs have products whose compiled attribute data still points at attributes that were deleted. The price book
// refresh then stops on them and the cart caches are not built for any product, so new products cannot be added to a cart
// ("Price Book entry id ... not found"). This runs the standard attribute compile job on just those products, which
// rebuilds their compiled data from their current attribute assignments. Then run post-load.apex again.
Set<String> live = new Set<String>();
for (vlocity_cmt__Attribute__c a : [SELECT Id FROM vlocity_cmt__Attribute__c]) live.add(String.valueOf(a.Id).left(15));
List<Id> ids = new List<Id>();
Pattern p = Pattern.compile('a0Z[A-Za-z0-9]{12}');
for (Product2 pr : [SELECT Id, vlocity_cmt__JSONAttribute__c FROM Product2 WHERE IsActive = true]) {
    if (pr.vlocity_cmt__JSONAttribute__c == null) continue;
    Matcher m = p.matcher(pr.vlocity_cmt__JSONAttribute__c);
    while (m.find()) { if (!live.contains(m.group())) { ids.add(pr.Id); break; } }
}
System.debug('REPAIR ' + ids.size() + ' products to recompile' + (ids.isEmpty() ? '' : ', job ' + Database.executeBatch(new vlocity_cmt.EPCProductAttribJSONBatchJob(ids), 1)));
