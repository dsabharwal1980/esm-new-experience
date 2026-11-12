#!/usr/bin/env bash
# Removes the ESM Coworker: agent, app and screens, Apex, object (with its request records), checks, prompt template, permission set,
# and the daily clean-up job. Quotes and everything the user applied stay. The ESM New Experience app is not touched.
#   bash coworker/scripts/uninstall.sh <org-alias> [--yes]
set -euo pipefail
ORG="${1:?Usage: bash coworker/scripts/uninstall.sh <org-alias> [--yes]}"
cd "$(dirname "$0")/.."
if [ "${2:-}" != "--yes" ]; then read -r -p "Remove the ESM Coworker from $ORG? Type yes to continue: " OK; [ "$OK" = "yes" ] || { echo "Cancelled."; exit 0; }; fi
TMP="$(mktemp -d)"
echo "for (CronTrigger c : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = 'ESM Coworker clean-up']) System.abortJob(c.Id);" > "$TMP/stop.apex"
sf apex run --file "$TMP/stop.apex" --target-org "$ORG" >/dev/null 2>&1 || true
sf agent deactivate --api-name ESM_Coworker --target-org "$ORG" >/dev/null 2>&1 || true
# the removal list is built from this folder, so it always matches what was installed
python3 - "$TMP" <<'PY'
import os, sys, glob
t = sys.argv[1]; D = 'force-app/main/default'; names = {}
add = lambda k, v: names.setdefault(k, []).append(v)
for f in glob.glob(f'{D}/classes/*.cls'): add('ApexClass', os.path.basename(f)[:-4])
for f in glob.glob(f'{D}/customMetadata/*.md-meta.xml'): add('CustomMetadata', os.path.basename(f)[:-len('.md-meta.xml')])
for o in os.listdir(f'{D}/objects'): add('CustomObject', o)
for f in glob.glob(f'{D}/genAiPromptTemplates/*.xml'): add('GenAiPromptTemplate', os.path.basename(f).split('.')[0])
for f in glob.glob(f'{D}/permissionsets/*.xml'): add('PermissionSet', os.path.basename(f).split('.')[0])
for f in glob.glob(f'{D}/applications/*.xml'): add('CustomApplication', os.path.basename(f).split('.')[0])
for b in os.listdir(f'{D}/uiBundles'): add('UIBundle', b)
for b in os.listdir(f'{D}/aiAuthoringBundles'): add('AiAuthoringBundle', b)
add('Bot', 'ESM_Coworker')
x = ['<?xml version="1.0" encoding="UTF-8"?>', '<Package xmlns="http://soap.sforce.com/2006/04/metadata">']
for k in sorted(names): x.append('    <types>' + ''.join(f'<members>{m}</members>' for m in sorted(names[k])) + f'<name>{k}</name></types>')
open(f'{t}/destructiveChanges.xml', 'w').write('\n'.join(x + ['    <version>68.0</version>', '</Package>']))
open(f'{t}/package.xml', 'w').write('<?xml version="1.0" encoding="UTF-8"?>\n<Package xmlns="http://soap.sforce.com/2006/04/metadata"><version>68.0</version></Package>')
PY
sf project deploy start --manifest "$TMP/package.xml" --post-destructive-changes "$TMP/destructiveChanges.xml" --target-org "$ORG" --wait 30 \
  || echo "Some parts could not be removed (see above). An agent that has conversations may need to be deleted in Setup > Agentforce Agents."
echo "ESM Coworker removed."
