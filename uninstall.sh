#!/usr/bin/env bash
# Removes both apps from a sandbox: first the ESM Coworker, then ESM New Experience. Quotes, orders, catalog and demo data stay.
#   bash uninstall.sh <org-alias>
set -euo pipefail
ORG="${1:?Usage: bash uninstall.sh <org-alias>}"
cd "$(dirname "$0")"
read -r -p "Remove the ESM Coworker and ESM New Experience (Preview) from $ORG? Type yes to continue: " OK
[ "$OK" = "yes" ] || { echo "Cancelled."; exit 0; }
bash coworker/scripts/uninstall.sh "$ORG" --yes
yes yes | bash app/scripts/uninstall.sh "$ORG"
