// Pre-check for the ESM New Experience app. Read-only: it changes nothing.
// Run: sf apex run --file scripts/precheck.apex --target-org <alias>   and read the lines starting with CHECK.
List<String> out = new List<String>();
Boolean ok = true;

// 1. Industries CPQ / ESM managed package objects
for (String o : new List<String>{ 'vlocity_cmt__QuoteMember__c', 'vlocity_cmt__QuoteGroup__c', 'vlocity_cmt__Promotion__c', 'vlocity_cmt__SalesConfigTemplate__c', 'vlocity_cmt__CalculationMatrixVersion__c' }) {
    Boolean has = Schema.getGlobalDescribe().containsKey(o.toLowerCase());
    out.add((has ? 'PASS ' : 'FAIL ') + 'object ' + o); ok = ok && has;
}
// 2. Enterprise Quote record type
Integer rt = [SELECT COUNT() FROM RecordType WHERE SobjectType = 'Quote' AND DeveloperName IN ('EnterpriseQuote', 'WorkingCart')];
out.add((rt == 2 ? 'PASS ' : 'FAIL ') + 'Quote record types EnterpriseQuote and WorkingCart (' + rt + ' of 2)'); ok = ok && rt == 2;

// 3. Standard ESM integration procedures used by the app (active)
Set<String> need = new Set<String>{ 'create_WorkingCart', 'AddQMQGToWC_CopyToEQ', 'AddQMQGToWC_CopyToEQBatch', 'CloneSalesQToWC_Discounts',
    'CloneModifyTo_SalesQLIs', 'ESM_LinkProducts', 'ESM_DelinkRelatedItemFromCart' };
Set<String> found = new Set<String>();
try {
    for (SObject p : Database.query('SELECT Type, SubType FROM OmniProcess WHERE IsIntegrationProcedure = true AND IsActive = true LIMIT 5000'))
        found.add((String) p.get('Type') + '_' + (String) p.get('SubType'));
} catch (Exception e) { out.add('INFO OmniProcess not readable: ' + e.getMessage()); }
try {
    for (SObject p : Database.query('SELECT vlocity_cmt__Type__c, vlocity_cmt__SubType__c FROM vlocity_cmt__OmniScript__c WHERE vlocity_cmt__IsProcedure__c = true AND vlocity_cmt__IsActive__c = true LIMIT 5000'))
        found.add((String) p.get('vlocity_cmt__Type__c') + '_' + (String) p.get('vlocity_cmt__SubType__c'));
} catch (Exception e) { }
for (String n : need) { Boolean has = found.contains(n); out.add((has ? 'PASS ' : 'FAIL ') + 'integration procedure ' + n + ' active'); ok = ok && has; }
// used by New deal / Add sites (address check) and Create Final Orders; the rest of the app works without them
for (String n : new List<String>{ 'ESM_AddressValidation', 'b2bExpress_SalesOrder', 'ESM_BulkDeleteQuoteLineItems' }) out.add((found.contains(n) ? 'PASS ' : 'WARN ') + 'integration procedure ' + n + ' active' + (found.contains(n) ? '' : ' (needed for address checks / Create Final Orders / removing lines)'));
Integer eqRt = [SELECT COUNT() FROM RecordType WHERE SobjectType = 'Order' AND DeveloperName IN ('MasterOrder', 'SubOrder')];
out.add((eqRt == 2 ? 'PASS ' : 'WARN ') + 'Order record types MasterOrder and SubOrder (' + eqRt + ' of 2; needed for Create Final Orders)');

// 4. Field access the app needs (granted by its permission sets if missing)
for (String f : new List<String>{ 'vlocity_cmt__SalesConfigTemplate__c.vlocity_cmt__TemplateQuoteId__c' }) {
    List<String> p = f.split('\\.');
    Schema.DescribeSObjectResult d = Schema.getGlobalDescribe().get(p[0].toLowerCase()).getDescribe();
    Schema.SObjectField sf = d.fields.getMap().get(p[1].toLowerCase());
    Boolean can = sf != null && sf.getDescribe().isAccessible();
    out.add((can ? 'PASS ' : 'INFO ') + 'field access ' + f + (can ? '' : ' (not visible to you yet; the deployment grants it through its permission sets)'));
}

// 5. Optional features (the app works without them; they enable eligibility and templates)
for (vlocity_cmt__CpqConfigurationSetup__c s : [SELECT Name, vlocity_cmt__SetupValue__c FROM vlocity_cmt__CpqConfigurationSetup__c WHERE Name IN ('B2BCmexEligibilityMatrixName', 'ContextRulesEnabled')])
    out.add('INFO CPQ setting ' + s.Name + ' = ' + s.vlocity_cmt__SetupValue__c);
out.add('INFO approved cart templates: ' + [SELECT COUNT() FROM vlocity_cmt__SalesConfigTemplate__c WHERE vlocity_cmt__Status__c = 'Approved']);
out.add('INFO Enterprise Quotes: ' + [SELECT COUNT() FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote']);

// 6. Things that stop the cart from finding products (reported only; see the guide's Troubleshooting section)
Set<String> liveAttrs = new Set<String>();
for (vlocity_cmt__Attribute__c a : [SELECT Id FROM vlocity_cmt__Attribute__c]) liveAttrs.add(String.valueOf(a.Id).left(15));
Integer staleProducts = 0;
Pattern attrId = Pattern.compile('a0Z[A-Za-z0-9]{12}');
for (Product2 pr : [SELECT vlocity_cmt__JSONAttribute__c FROM Product2 WHERE IsActive = true LIMIT 5000]) {
    if (pr.vlocity_cmt__JSONAttribute__c == null) continue;
    Matcher m = attrId.matcher(pr.vlocity_cmt__JSONAttribute__c);
    while (m.find()) { if (!liveAttrs.contains(m.group())) { staleProducts++; break; } }
}
out.add((staleProducts == 0 ? 'PASS ' : 'WARN ') + 'products whose attribute data refers to deleted attributes: ' + staleProducts + (staleProducts == 0 ? '' : ' (the price book refresh stops on them; see Troubleshooting)'));
Map<String, String> want = new Map<String, String>{ 'ResetUserValueForPCP' => 'true' };
for (vlocity_cmt__CpqConfigurationSetup__c s : [SELECT Name, vlocity_cmt__SetupValue__c FROM vlocity_cmt__CpqConfigurationSetup__c WHERE Name IN :want.keySet()]) want.remove(s.Name + (String.valueOf(s.vlocity_cmt__SetupValue__c).equalsIgnoreCase('true') ? '' : '#'));
for (String n : want.keySet()) out.add('INFO recommended CPQ setting ' + n.remove('#') + ' = true is not set (attribute rules reset user values as tested)');

for (String l : out) System.debug('CHECK ' + l);
System.debug('CHECK RESULT ' + (ok ? 'READY: the org has everything the app needs' : 'NOT READY: fix the FAIL lines above first'));
