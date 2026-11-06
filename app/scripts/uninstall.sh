#!/usr/bin/env bash
# Removes the ESM New Experience application components (screens, Apex service and test, Lightning app, permission sets, discount approval process and queue).
# Quotes, quote lines, catalog and other data are not touched.
#   bash scripts/uninstall.sh <org-alias>
set -euo pipefail
ORG="${1:?Usage: bash scripts/uninstall.sh <org-alias>}"
cd "$(dirname "$0")/.."
read -r -p "Remove the ESM New Experience (Preview) app from $ORG? Type yes to continue: " OK
[ "$OK" = "yes" ] || { echo "Cancelled."; exit 0; }
# an active approval process can't be deleted: deactivate it first (pending approvals are recalled by Salesforce)
TMP="$(mktemp -d)"; mkdir -p "$TMP/approvalProcesses"
sed 's#<active>true</active>#<active>false</active>#' force-app/main/default/approvalProcesses/*.approvalProcess-meta.xml > "$TMP/approvalProcesses/vlocity_cmt__QuoteDiscount__c.ESM_Custom_Discount_Approval.approvalProcess-meta.xml"
sf project deploy start --metadata-dir "$TMP" --target-org "$ORG" --wait 10 >/dev/null 2>&1 || sf project deploy start --source-dir "$TMP/approvalProcesses" --target-org "$ORG" --wait 10 >/dev/null 2>&1 || true
sf project deploy start --manifest manifest/uninstall/package.xml --post-destructive-changes manifest/uninstall/destructiveChanges.xml --target-org "$ORG" --wait 30
echo "Removed. Users keep their quotes; the permission set assignments were removed with the permission set."
