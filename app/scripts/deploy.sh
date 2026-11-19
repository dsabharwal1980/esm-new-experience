#!/usr/bin/env bash
# Deploys the ESM New Experience application (UI bundle, Apex services EsmCartApi and EsmQuoteSetup with tests, Lightning app,
# permission sets, discount approval). EsmQuoteSetup serves New deal, Add sites, Create Final Orders and the Orders tab.
#
#   bash scripts/deploy.sh <org-alias> [--validate-only] [--rebuild-ui]
#
#   --validate-only  check the deployment and run the Apex tests without saving anything
#   --rebuild-ui     rebuild the screens from source first (needs Node.js 22+); otherwise the built screens in dist/ are used
set -euo pipefail
ORG="${1:?Usage: bash scripts/deploy.sh <org-alias> [--validate-only] [--rebuild-ui]}"; shift || true
VALIDATE=""; REBUILD=""
for a in "$@"; do case "$a" in --validate-only) VALIDATE="--dry-run";; --rebuild-ui) REBUILD=1;; esac; done
cd "$(dirname "$0")/.."

echo "== 1/4 Pre-check of $ORG (read-only)"
PRE="$(sf apex run --file scripts/precheck.apex --target-org "$ORG")"
echo "$PRE" | grep "USER_DEBUG.*CHECK" | sed 's/.*CHECK /   /'
echo "$PRE" | grep "USER_DEBUG" | grep -q "CHECK RESULT READY" || { echo "Pre-check failed: fix the FAIL lines, then run again."; exit 1; }

if [ -n "$REBUILD" ]; then
  echo "== 2/4 Rebuild the screens from source"
  (cd force-app/main/default/uiBundles/esmWorkingCart && npm ci && npm run build)
else
  echo "== 2/4 Using the built screens in force-app/main/default/uiBundles/esmWorkingCart/dist"
fi

echo "== 3/4 Field access for the deploying user (permission set ESM New Experience (Preview) Deploy)"
sf project deploy start --manifest manifest/bootstrap/package.xml --target-org "$ORG" --wait 10 >/dev/null
sf org assign permset --name ESM_Working_Cart_Deploy --target-org "$ORG" >/dev/null 2>&1 || true   # already assigned is fine
echo "== 3/4 Discount approval queue ESM Discount Approvals (the deploying user is added so approvals can be tested)"
sf apex run --file scripts/add-approver.apex --target-org "$ORG" >/dev/null 2>&1 || echo "   Could not add you to the queue; add the deal desk users in Setup > Queues > ESM Discount Approvals."

echo "== 3/4 Deploy ${VALIDATE:+(validate only) }with Apex tests"
sf project deploy start --manifest manifest/package.xml --target-org "$ORG" \
  --test-level RunSpecifiedTests --tests EsmCartApiTest --tests EsmQuoteSetupTest --tests EsmEligibilityTest --tests EsmEligibilityContractTest --wait 30 $VALIDATE \
  || { echo "Deployment failed: nothing was saved. See the test or component errors above and the Troubleshooting section of the guide."; exit 1; }

if [ -n "$VALIDATE" ]; then echo "Validation passed. Run again without --validate-only to deploy."; exit 0; fi

echo "== 4/4 Give the deploying user access and check the result"
sf org assign permset --name ESM_Working_Cart_Access --target-org "$ORG" || true
echo "== Post-deploy check"
POST="$(sf apex run --file scripts/postcheck.apex --target-org "$ORG")"
echo "$POST" | grep "USER_DEBUG.*CHECK" | sed 's/.*CHECK /   /'
echo
echo "Deployed. Open the App Launcher in $ORG, search for \"ESM New Experience (Preview)\" and pick an Enterprise Quote."
echo "Assign the permission set ESM_Working_Cart_Access to every user who needs the app:"
echo "  sf org assign permset --name ESM_Working_Cart_Access --on-behalf-of <username> --target-org $ORG"
echo "Custom quote discounts go for approval to a member of the queue ESM Discount Approvals (Setup > Queues): add your deal desk users there."
