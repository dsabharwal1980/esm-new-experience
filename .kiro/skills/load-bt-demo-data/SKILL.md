---
name: load-bt-demo-data
description: Load the BT demo catalog (products, attributes, catalogs, rules, promotion, quote discounts) and the Northgate Retail demo quotes, locations, groups, templates and eligibility rows into a sandbox. Use when asked to set up BT demo data or the full ESM New Experience package.
---
# Load the BT demo data

Only into a sandbox or demo org that already has ESM. The catalog adds BT products (codes `BT_`) and catalogs (`BT_CAT_*`); nothing is deleted.

1. Prerequisites: `sf org list`, `node -v` (18+, the Vlocity Build Tool runs with `npx --yes vlocity`), `python3 --version` (3.9+).
2. Review `data/seed/config.json` with the user (price list, price book, root catalog, eligibility matrix, CPQ settings, demo names).
3. Preview: `bash app/scripts/deploy.sh <alias> --validate-only` and `cd data/seed && ESM_TARGET_ORG=<alias> ESM_DRY_RUN=1 python3 seed.py all`.
4. Run `bash deploy-all.sh <alias>`. It stops once for a manual step (see 6). Use `--yes` only when the user agreed to the attribute repair (see 5).
5. Catalog load (`data/catalog/deploy-catalog.sh`): two passes plus `link_promotions.py` and `link_rules.py`, because the price list and promotions point at each other, and so do six BT Net products and their rules. `verify_catalog.py` must print `RESULT COMPLETE`; the script repeats the load up to 3 times. Then `post-load.apex` rebuilds caches. If it reports products that refer to deleted attributes, the org's own data blocks the price book refresh: with the user's agreement run `repair-attributes.apex`, then `post-load.apex` again.
6. Manual step (cannot be scripted): App Launcher > Vlocity CMT Administration > EPC Jobs > Generate Compile Data > pick B2B Pricelist > Start; wait for Completed. Without it the cart answers "Price Book entry id ... not found" for every new product.
7. The seed step `cart-ready` checks that a BT product can be added to a cart and stops with instructions if not. Every seed step is idempotent: fix and run `python3 seed.py all` again.
8. Confirm: "Northgate Retail Estate" (3 lines: 54.72, 49.46, 425.00 + 500.00 one-time) and "Northgate Retail - New Sites (demo)" (no lines), 1,240 locations in 3 groups each, 3 approved cart templates.
