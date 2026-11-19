#!/usr/bin/env bash
# Installs the ESM Coworker and the app "ESM New Experience + Coworker (Preview)". Needs the ESM New Experience app first (app/).
#
#   bash coworker/scripts/deploy.sh <org-alias> [--validate-only]
#
#   1 pre-check  2 Apex, object, settings, prompt template, screens (with the coworker tests)  3 publish and activate the agent
#   4 permission set, user access, daily clean-up  5 post-check
set -euo pipefail
ORG="${1:?Usage: bash coworker/scripts/deploy.sh <org-alias> [--validate-only]}"; shift || true
VALIDATE=""; for a in "$@"; do [ "$a" = "--validate-only" ] && VALIDATE="--dry-run"; done
cd "$(dirname "$0")/.."
D=force-app/main/default
debug_lines() { grep "USER_DEBUG" | grep -oE "$1 .*" | sed "s/^$1 /   /"; }

echo "== 1/5 Pre-check of $ORG (read-only)"
PRE="$(sf apex run --file scripts/precheck.apex --target-org "$ORG")"
echo "$PRE" | debug_lines CHECK
if sf org list metadata-types --target-org "$ORG" --json 2>/dev/null | grep -q '"AiAuthoringBundle"'; then echo "   PASS Agent Script agents (AiAuthoringBundle) supported";
else echo "   FAIL this org cannot publish Agent Script agents: turn on Agentforce and Einstein generative AI (Setup > Einstein Setup, Setup > Agentforce Agents)"; exit 1; fi
echo "$PRE" | grep "USER_DEBUG" | grep -q "CHECK RESULT READY" || { echo "Pre-check failed: fix the FAIL lines, then run again."; exit 1; }

echo "== 2/5 Deploy ${VALIDATE:+(validate only) }the coworker service, object, settings, prompt template and screens, with the coworker tests"
# the tests run as a user with ESM_Coworker_Access; on a new org it does not exist yet, so it goes in with this step, without the
# agent (published in step 3); step 4 deploys the full permission set
BOOT=force-app/esm-bootstrap
rm -rf "$BOOT"; mkdir -p "$BOOT/permissionsets"; trap 'rm -rf "$BOOT"' EXIT
python3 -c "import re,sys;s=open('$D/permissionsets/ESM_Coworker_Access.permissionset-meta.xml').read();open('$BOOT/permissionsets/ESM_Coworker_Access.permissionset-meta.xml','w').write(re.sub(r'\s*<agentAccesses>.*?</agentAccesses>','',s,flags=re.S))"
sf project deploy start --source-dir $D/objects $D/customMetadata $D/classes $D/genAiPromptTemplates $D/uiBundles $D/applications "$BOOT" \
  --target-org "$ORG" --test-level RunSpecifiedTests --tests EsmCoworkerTest --tests EsmCoworkerProposalTest --tests EsmCoworkerDocTest --tests EsmCwCustomerTest --tests EsmCwMatchTest --tests EsmCwPromotionTest --wait 30 $VALIDATE \
  || { echo "Deployment failed: nothing was saved. See the errors above."; exit 1; }
rm -rf "$BOOT"
if [ -n "$VALIDATE" ]; then echo "Validation passed. Run again without --validate-only to install."; exit 0; fi

echo "== 3/5 Publish and activate the agent ESM Coworker (Agent Script)"
sf agent validate authoring-bundle --api-name ESM_Coworker --target-org "$ORG" >/dev/null 2>&1 || echo "   (validation reported warnings; publishing anyway)"
sf agent publish authoring-bundle --api-name ESM_Coworker --target-org "$ORG" --json > /tmp/esm_cw_publish.json 2>/dev/null || true
grep -q '"status": 0' /tmp/esm_cw_publish.json || { echo "   Publish failed:"; head -c 800 /tmp/esm_cw_publish.json; echo; exit 1; }
VER="$(sf data query --target-org "$ORG" -q "SELECT VersionNumber FROM BotVersion WHERE BotDefinition.DeveloperName = 'ESM_Coworker' ORDER BY VersionNumber DESC LIMIT 1" --json | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["records"][0]["VersionNumber"])')"
sf agent activate --api-name ESM_Coworker --version "$VER" --target-org "$ORG" >/dev/null 2>&1 || sf agent activate --api-name ESM_Coworker --target-org "$ORG" >/dev/null
echo "   ESM Coworker version $VER published and active"

echo "== 4/5 Permission set, user access and the daily clean-up"
sf project deploy start --source-dir $D/permissionsets --target-org "$ORG" --wait 10 >/dev/null
sf org assign permset --name ESM_Coworker_Access --target-org "$ORG" >/dev/null 2>&1 || true
# the document reader runs a prompt template as the user: standard permission set Prompt Template User
sf org assign permset --name EinsteinGPTPromptTemplateUser --target-org "$ORG" >/dev/null 2>&1 || echo "   Assign Salesforce's 'Prompt Template User' permission set to users who attach documents."
sf apex run --file scripts/schedule-cleanup.apex --target-org "$ORG" | debug_lines SCHEDULE || true

echo "== 5/5 Post-check"
sf apex run --file scripts/postcheck.apex --target-org "$ORG" | debug_lines CHECK
echo
echo "Installed. App Launcher > \"ESM New Experience + Coworker (Preview)\". Give users ESM_Working_Cart_Access, ESM_Coworker_Access and Prompt Template User:"
echo "  sf org assign permset --name ESM_Coworker_Access --on-behalf-of <username> --target-org $ORG"
