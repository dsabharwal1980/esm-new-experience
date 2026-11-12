// Pre-check for the ESM Coworker. Read-only.
List<String> out = new List<String>(); Boolean ok = true;
Integer cls = [SELECT COUNT() FROM ApexClass WHERE NamespacePrefix = null AND Name IN ('EsmCartApi', 'EsmQuoteSetup')];
out.add((cls == 2 ? 'PASS ' : 'FAIL ') + 'ESM New Experience app installed first (EsmCartApi and EsmQuoteSetup: ' + cls + ' of 2)'); ok = ok && cls == 2;
Integer ps = [SELECT COUNT() FROM PermissionSet WHERE Name = 'ESM_Working_Cart_Access'];
out.add((ps == 1 ? 'PASS ' : 'FAIL ') + 'permission set ESM_Working_Cart_Access'); ok = ok && ps == 1;
Boolean bots = Schema.getGlobalDescribe().containsKey('botdefinition');
out.add((bots ? 'PASS ' : 'FAIL ') + 'agents available in this org (BotDefinition)'); ok = ok && bots;
Integer tpl = 0; try { tpl = Database.countQuery('SELECT COUNT() FROM PermissionSet WHERE Name = \'EinsteinGPTPromptTemplateUser\''); } catch (Exception e) { }
out.add((tpl == 1 ? 'PASS ' : 'WARN ') + 'Prompt Template User permission set ' + (tpl == 1 ? 'found' : 'not found: turn on Einstein generative AI to read PDFs'));
for (String l : out) System.debug('CHECK ' + l);
System.debug('CHECK RESULT ' + (ok ? 'READY' : 'NOT READY: fix the FAIL lines above first'));
