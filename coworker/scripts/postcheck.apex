// Post-install check for the ESM Coworker. Read-only.
List<String> out = new List<String>(); Boolean ok = true;
Integer cls = [SELECT COUNT() FROM ApexClass WHERE NamespacePrefix = null AND (Name LIKE 'EsmCoworker%' OR Name LIKE 'EsmCw%')];
out.add((cls >= 30 ? 'PASS ' : 'FAIL ') + 'coworker Apex classes: ' + cls); ok = ok && cls >= 30;
List<BotVersion> v = [SELECT VersionNumber, Status FROM BotVersion WHERE BotDefinition.DeveloperName = 'ESM_Coworker' AND Status = 'Active'];
out.add((v.size() == 1 ? 'PASS ' : 'FAIL ') + 'agent ESM Coworker active' + (v.isEmpty() ? '' : ' (version ' + v[0].VersionNumber + ')')); ok = ok && v.size() == 1;
Integer checks = [SELECT COUNT() FROM ESM_Coworker_Check__mdt WHERE Active__c = true];
out.add((checks > 0 ? 'PASS ' : 'WARN ') + 'coworker checks configured: ' + checks);
Integer me = [SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSet.Name = 'ESM_Coworker_Access' AND AssigneeId = :UserInfo.getUserId()];
out.add((me == 1 ? 'PASS ' : 'WARN ') + 'ESM_Coworker_Access assigned to you');
Integer job = [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = 'ESM Coworker clean-up'];
out.add((job == 1 ? 'PASS ' : 'WARN ') + 'daily clean-up scheduled');
Integer app = [SELECT COUNT() FROM AppMenuItem WHERE Name = 'esmWorkingCartCoworker'];
out.add((app > 0 ? 'PASS ' : 'WARN ') + 'app "ESM New Experience + Coworker (Preview)" in the App Launcher');
for (String l : out) System.debug('CHECK ' + l);
System.debug('CHECK RESULT ' + (ok ? 'INSTALLED' : 'INCOMPLETE: fix the FAIL lines above'));
