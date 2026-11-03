#!/usr/bin/env bash
# Removes the ESM New Experience application components (screens, Apex service and test, Lightning app, permission set).
# Quotes, quote lines, catalog and other data are not touched.
#   bash scripts/uninstall.sh <org-alias>
set -euo pipefail
ORG="${1:?Usage: bash scripts/uninstall.sh <org-alias>}"
cd "$(dirname "$0")/.."
read -r -p "Remove the ESM New Experience (Preview) app from $ORG? Type yes to continue: " OK
[ "$OK" = "yes" ] || { echo "Cancelled."; exit 0; }
sf project deploy start --manifest manifest/uninstall/package.xml --post-destructive-changes manifest/uninstall/destructiveChanges.xml --target-org "$ORG" --wait 30
echo "Removed. Users keep their quotes; the permission set assignments were removed with the permission set."
