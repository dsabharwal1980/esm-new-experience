// Post-deploy check for the ESM New Experience app. Read-only.
// Run after deploying and read the lines starting with CHECK.
List<String> out = new List<String>(); Boolean ok = true;
Integer cls = [SELECT COUNT() FROM ApexClass WHERE Name IN ('EsmCartApi', 'EsmCartApiTest', 'EsmQuoteSetup', 'EsmQuoteSetupTest')];
List<PermissionSet> dps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Working_Cart_Deploy'];
out.add((cls == 4 ? 'PASS ' : 'FAIL ') + 'Apex services EsmCartApi and EsmQuoteSetup with their tests (' + cls + ' of 4)'); ok = ok && cls == 4;
List<PermissionSet> ps = [SELECT Id FROM PermissionSet WHERE Name = 'ESM_Working_Cart_Access'];
out.add((ps.size() == 1 ? 'PASS ' : 'FAIL ') + 'permission set ESM_Working_Cart_Access'); ok = ok && ps.size() == 1;
if (ps.size() == 1) {
    Integer users = [SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSetId = :ps[0].Id];
    Integer me = [SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSetId = :ps[0].Id AND AssigneeId = :UserInfo.getUserId()];
    out.add((me == 1 ? 'PASS ' : 'WARN ') + 'permission set assigned to you (' + users + ' users in total)');
}
Integer app = [SELECT COUNT() FROM AppMenuItem WHERE Name = 'esmWorkingCart' OR Label = 'ESM New Experience (Preview)'];
out.add((app > 0 ? 'PASS ' : 'WARN ') + 'Lightning app "ESM New Experience (Preview)" in the App Launcher');
List<Quote> qs = [SELECT Id, Name FROM Quote WHERE RecordType.DeveloperName = 'EnterpriseQuote' ORDER BY LastModifiedDate DESC LIMIT 1];
if (!qs.isEmpty()) {
    // Exercise the service the screens call, on a real quote, without changing anything
    // Calls the service the screens use, on a real quote, without changing anything (run after deploying: needs EsmCartApi)
    try { Map<String, Object> r = EsmCartApi.getSummaryLines(qs[0].Id, '1', '10', ''); out.add('PASS service answers for quote "' + qs[0].Name + '"');
          Map<String, Object> pv = EsmQuoteSetup.orderPreview(qs[0].Id); out.add('PASS final-order preview answers (' + pv.get('suborders') + ' suborders)'); }
    catch (Exception e) { out.add('FAIL service call: ' + e.getMessage()); ok = false; }
}
for (String l : out) System.debug('CHECK ' + l);
System.debug('CHECK RESULT ' + (ok ? 'DEPLOYED' : 'INCOMPLETE: fix the FAIL lines above'));
