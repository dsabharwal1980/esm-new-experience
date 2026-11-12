#!/usr/bin/env bash
# Installs everything into a sandbox: the BT catalog, the BT demo data, the app "ESM New Experience (Preview)" with its quote,
# sites and final-order service, and the ESM Coworker with the app "ESM New Experience + Coworker (Preview)".
#
#   bash install.sh <org-alias> [--validate-only] [--skip-catalog] [--skip-finish] [--skip-seed] [--skip-app] [--skip-coworker] [--yes]
#
#   1 pre-check  2 BT catalog  3 finish the catalog (caches, compiled data)  4 BT demo data  5 the app  6 the coworker  7 summary
#   --validate-only  checks the org and both deployments with their Apex tests; saves nothing (catalog and data are skipped)
#   --yes            do not stop for questions (the stale attribute repair is then run automatically when needed)
set -euo pipefail
ORG="${1:?Usage: bash install.sh <org-alias> [--validate-only] [--skip-catalog] [--skip-finish] [--skip-seed] [--skip-app] [--skip-coworker] [--yes]}"; shift || true
OPT=" $* "
cd "$(dirname "$0")"
export ESM_TARGET_ORG="$ORG"
YES=""; [[ "$OPT" == *" --yes "* ]] && YES=1
debug_lines() { grep "USER_DEBUG" | grep -oE "$1 .*" | sed "s/^$1 /   /"; }
command -v sf >/dev/null || { echo "Salesforce CLI (sf) not found: install it first (https://developer.salesforce.com/tools/salesforcecli)."; exit 1; }
command -v python3 >/dev/null || { echo "Python 3.9+ not found."; exit 1; }

if [[ "$OPT" == *" --validate-only "* ]]; then
  echo "== Validate only: nothing is saved"
  bash app/scripts/deploy.sh "$ORG" --validate-only
  echo "   The coworker is validated after the app is installed (it uses the app's service)."
  if sf data query --target-org "$ORG" -q "SELECT Id FROM ApexClass WHERE Name = 'EsmQuoteSetup'" --json 2>/dev/null | grep -q '"totalSize": 1'; then
    bash coworker/scripts/deploy.sh "$ORG" --validate-only
  fi
  exit 0
fi

echo "== 1/7 Pre-check of $ORG (read-only)"
PRE="$(sf apex run --file app/scripts/precheck.apex --target-org "$ORG")"
echo "$PRE" | debug_lines CHECK
echo "$PRE" | grep "USER_DEBUG" | grep -q "CHECK RESULT READY" || { echo "Pre-check failed: fix the FAIL lines, then run again."; exit 1; }

if [[ "$OPT" != *" --skip-catalog "* ]]; then
  echo "== 2/7 BT catalog: products, attributes, catalogs, price list entries, rules, promotion, quote discounts (10-20 minutes)"
  bash data/catalog/deploy-catalog.sh "$ORG"
fi

if [[ "$OPT" != *" --skip-finish "* ]]; then
  echo "== 3/7 Finish the catalog: rebuild caches and compiled product data"
  OUT="$(sf apex run --file data/catalog/post-load.apex --target-org "$ORG")"
  echo "$OUT" | debug_lines POSTLOAD
  STALE="$(echo "$OUT" | grep "USER_DEBUG" | grep -oE "POSTLOAD STALE [0-9]+" | grep -oE "[0-9]+$" || echo 0)"
  if [ "${STALE:-0}" != "0" ]; then
    echo "   $STALE of the org's own products refer to attributes that were deleted. This stops the price book refresh for every product."
    echo "   The repair recompiles just those products' attribute data from their current attribute assignments (standard job)."
    ANS=y; [ -z "$YES" ] && read -r -p "   Run the repair now? [Y/n] " ANS
    if [[ "${ANS:-y}" =~ ^[Yy]?$ ]]; then
      sf apex run --file data/catalog/repair-attributes.apex --target-org "$ORG" | debug_lines REPAIR
      echo "   Waiting 2 minutes for the repair job, then rebuilding the caches again"; sleep 120
      sf apex run --file data/catalog/post-load.apex --target-org "$ORG" | debug_lines POSTLOAD
    fi
  fi
  echo "   Waiting 3 minutes for the cache jobs to finish"; sleep 180
  echo
  echo "   ONE MANUAL STEP (about 2 minutes, it cannot be started from a script):"
  echo "   App Launcher > Vlocity CMT Administration > EPC Jobs > Generate Compile Data > Start,"
  echo "   pick the price list B2B Pricelist, Start, and wait until the job status shows Completed."
  [ -z "$YES" ] && read -r -p "   Press Enter when the job has completed... " _
fi

if [[ "$OPT" != *" --skip-seed "* ]]; then
  echo "== 4/7 BT demo data: CPQ settings, catalog links, eligibility rows, demo quotes and locations, cart check, templates, discounts, Estate lines"
  (cd data/seed && python3 seed.py all)
fi

if [[ "$OPT" != *" --skip-app "* ]]; then
  echo "== 5/7 App ESM New Experience (Preview): screens, quote/sites/orders service, discount approval"
  bash app/scripts/deploy.sh "$ORG"
fi

if [[ "$OPT" != *" --skip-coworker "* ]]; then
  echo "== 6/7 ESM Coworker: agent (Agent Script), service, checks, document reader, app ESM New Experience + Coworker (Preview)"
  bash coworker/scripts/deploy.sh "$ORG"
fi

echo "== 7/7 Done."
echo "   App Launcher > \"ESM New Experience (Preview)\" or \"ESM New Experience + Coworker (Preview)\", quote \"Northgate Retail - New Sites (demo)\"."
echo "   Or start from scratch with New deal in either app. Demo documents to attach or drop: data/demo-documents/"
echo "   Reset the demo before each run:  (cd data/seed && ESM_TARGET_ORG=$ORG python3 reset.py)"
