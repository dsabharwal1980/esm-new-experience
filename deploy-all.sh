#!/usr/bin/env bash
# Deploys the ESM New Experience with the full BT demo data into a sandbox.
#   1 pre-check  2 BT catalog  3 finish the catalog (caches, compiled data)  4 BT demo data  5 the application  6 summary
#
#   bash deploy-all.sh <org-alias> [--skip-catalog] [--skip-finish] [--skip-seed] [--skip-app] [--yes]
#   --yes   do not stop for questions (the repair of stale attribute data is then run automatically when needed)
set -euo pipefail
ORG="${1:?Usage: bash deploy-all.sh <org-alias> [--skip-catalog] [--skip-finish] [--skip-seed] [--skip-app] [--yes]}"; shift || true
SKIP=" $* "
cd "$(dirname "$0")"
export ESM_TARGET_ORG="$ORG"
YES=""; [[ "$SKIP" == *" --yes "* ]] && YES=1
debug_lines() { grep "USER_DEBUG" | grep -oE "$1 .*" | sed "s/^$1 /   /"; }

echo "== 1/6 Pre-check of $ORG (read-only)"
PRE="$(sf apex run --file app/scripts/precheck.apex --target-org "$ORG")"
echo "$PRE" | debug_lines CHECK
echo "$PRE" | grep "USER_DEBUG" | grep -q "CHECK RESULT READY" || { echo "Pre-check failed: fix the FAIL lines, then run again."; exit 1; }

if [[ "$SKIP" != *" --skip-catalog "* ]]; then
  echo "== 2/6 BT catalog: products, attributes, catalogs, price list entries, rules, promotion, quote discounts (10-20 minutes)"
  bash data/catalog/deploy-catalog.sh "$ORG"
fi

if [[ "$SKIP" != *" --skip-finish "* ]]; then
  echo "== 3/6 Finish the catalog: rebuild caches and compiled product data"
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

if [[ "$SKIP" != *" --skip-seed "* ]]; then
  echo "== 4/6 BT demo data: CPQ settings, catalog links, eligibility rows, demo quotes and locations, cart check, templates, discounts, Estate lines"
  (cd data/seed && python3 seed.py all)
fi

if [[ "$SKIP" != *" --skip-app "* ]]; then
  echo "== 5/6 Application"
  bash app/scripts/deploy.sh "$ORG"
fi

echo "== 6/6 Done. Open the App Launcher, search for \"ESM New Experience (Preview)\" and pick \"Northgate Retail - New Sites (demo)\"."
echo "To return the demo quotes to their starting state later:  (cd data/seed && ESM_TARGET_ORG=$ORG python3 reset.py)"
