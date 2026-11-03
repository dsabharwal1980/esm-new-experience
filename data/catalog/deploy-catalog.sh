#!/usr/bin/env bash
# Loads the BT catalog DataPacks and checks the result record by record. Safe to run again: records are matched by global key.
#   bash deploy-catalog.sh <org-alias>
#
# Why two passes and two link steps: the price list and the promotions point at each other, and six BT Net products and
# their rules point at each other, so no single load order works (details in stage.py). Pass 1 loads everything else,
# pass 2 loads rules, promotions, catalogs and the price list, then link_promotions.py and link_rules.py set the links left
# out. The load is repeated (up to 3 times) until verify_catalog.py reports COMPLETE.
set -uo pipefail
ORG="${1:?Usage: bash deploy-catalog.sh <org-alias>}"
cd "$(dirname "$0")"
python3 stage.py
for ATTEMPT in 1 2 3; do
  for P in pass1 pass2; do
    echo "== Catalog attempt $ATTEMPT, $P"
    sed "s#projectPath: ./datapacks#projectPath: ./staging/$P#" deploy-job.yaml > staging/$P.yaml
    npx --yes vlocity -sfdx.username "$ORG" -job staging/$P.yaml packDeploy > staging/$P-$ATTEMPT.log 2>&1
    sed 's/\x1b\[[0-9;]*m//g' staging/$P-$ATTEMPT.log | grep -E "^ *(Success|Error) >> [0-9]+" | tail -2 | tr -s ' ' | tr '\n' ' '; echo
  done
  echo "== Promotion links and rule assignments"
  python3 link_promotions.py "$ORG"
  python3 link_rules.py "$ORG"
  echo "== Check the catalog"
  if python3 verify_catalog.py "$ORG"; then exit 0; fi
  echo "   Some records are still missing; loading again (attempt $((ATTEMPT + 1)) of 3)."
done
echo "The catalog is still incomplete after 3 attempts. See data/catalog/staging/*.log and the Troubleshooting section of the guide."
exit 1
