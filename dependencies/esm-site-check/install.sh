#!/usr/bin/env bash
# Installs the site check that ESM New Experience calls when sites are added (address and access per location, the
# "ESMIntentQualifySites" action). It is not part of this app: it is the ESM toolkit used in esm264, copied as-is, in mock mode
# (the 7 demo rules in ESM_Mock_Qualification_Rule; default: address valid, Fiber 500/100 Mbps).
# Skip it when the org already has ESMIntentQualifySites.
#
#   bash dependencies/esm-site-check/install.sh <org-alias>
#
# Two steps, because the tests need field access before the classes exist:
#   1 settings types and their records, the results object, two fields, the notification type, and the permission set
#     ESM_MCP_User without its class access (no code, so no tests); assigned to you
#   2 the classes and the full permission set, with the toolkit's tests
# The copy here has the preview salt redacted (ESMIntentCore.previewSalt = 'SET-ME'); set PreviewSecret__c in the setting
# record if the toolkit's preview links are used. Slack is switched on as in esm264 but does nothing without its connection.
set -euo pipefail
ORG="${1:?Usage: bash dependencies/esm-site-check/install.sh <org-alias>}"
cd "$(dirname "$0")"
D=force-app/main/default
if sf data query -o "$ORG" -q "SELECT Id FROM ApexClass WHERE Name = 'ESMIntentQualifySites' AND NamespacePrefix = null" --json 2>/dev/null | grep -q '"totalSize": 1'; then
  echo "The org already has the site check (ESMIntentQualifySites): nothing to do."; exit 0
fi
BOOT=$(mktemp -d); trap 'rm -rf "$BOOT"' EXIT
mkdir -p "$BOOT/force-app/main/default/permissionsets"; cp sfdx-project.json "$BOOT/"
cp -r $D/objects $D/customMetadata $D/notificationtypes "$BOOT/force-app/main/default/"
python3 -c "import re;s=open('$D/permissionsets/ESM_MCP_User.permissionset-meta.xml').read();open('$BOOT/force-app/main/default/permissionsets/ESM_MCP_User.permissionset-meta.xml','w').write(re.sub(r'\s*<classAccesses>.*?</classAccesses>','',s,flags=re.S))"
echo "== 1/2 Settings, rules, results object, fields, notification type, access"
(cd "$BOOT" && sf project deploy start -o "$ORG" --source-dir force-app -w 20)
sf org assign permset --name ESM_MCP_User -o "$ORG" >/dev/null 2>&1 || true
echo "== 2/2 Classes and the full permission set, with the toolkit's tests"
sf project deploy start -o "$ORG" --source-dir force-app --test-level RunSpecifiedTests $(cat tests.txt) -w 30
echo "Done. New sites are checked when they are added; give ESM_MCP_User to the users of the app."
