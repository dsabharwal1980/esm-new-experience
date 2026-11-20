# Install the ESM New Experience for BT

One command installs everything into a sandbox. Each step is safe to run again.

| Step | What `install.sh` does | Time |
|---|---|---|
| 1 Pre-check | Read-only: ESM objects, Enterprise Quote and Working Cart record types, the standard ESM integration procedures (FAIL stops), plus the ones used for address checks, Create Final Orders and removing lines and the MasterOrder/SubOrder record types (WARN) | 1 min |
| 2 BT catalog | Loads the DataPacks in `data/catalog/datapacks` (two passes, promotions and rules linked, verified) | 10–20 min |
| 3 Finish the catalog | Rebuilds caches; offers a repair when the org's own products refer to deleted attributes; **one manual step**: Vlocity CMT Administration > EPC Jobs > Generate Compile Data > B2B Pricelist > Start, wait for Completed | 5 min |
| 4 Demo data | `data/seed/seed.py all`: CPQ settings, catalog links, eligibility rows, Northgate Retail account and opportunity, the two Enterprise Quotes with 1,240 locations in 3 quote groups (plus 2 Leeds stores outside any group on the Estate quote), cart check, 3 cart templates, quote discounts, the Estate's 3 lines | 10 min |
| 5 App | `app/scripts/deploy.sh`: screens `esmWorkingCart`, Apex `EsmCartApi` and `EsmQuoteSetup` with tests, Lightning app, permission sets, discount approval queue and process; assigns access to you; post-check | 5 min |
| 6 Coworker | `coworker/scripts/deploy.sh`: checks Agentforce is on; deploys the object, checks, Apex actions and service (with the 3 coworker test classes), prompt template, screens `esmWorkingCartCoworker` and app; **publishes and activates the Agent Script agent ESM Coworker**; deploys and assigns `ESM_Coworker_Access` and Prompt Template User; schedules the daily clean-up; post-check | 5 min |

```bash
bash install.sh <alias> --validate-only     # saves nothing
bash install.sh <alias>
```
Options: `--skip-catalog`, `--skip-finish`, `--skip-seed`, `--skip-app`, `--skip-coworker`, `--yes` (no questions).
Each part can also be installed on its own: `bash app/scripts/deploy.sh <alias>`, then `bash coworker/scripts/deploy.sh <alias>` (the coworker uses the app's service, so the app goes first).

## Standard Cart APIs (needed for the product rules)
The working cart runs ESM's product rules (for example BT Net Managed: 10 Gbps access sets the 10 Gbps port, the Enterprise HA router and the Advanced licence; Dual resilience adds the Backup 4G router) only when the org uses the Standard Cart APIs. In a new org: Vlocity CMT Administration > Enable Features > enable **Standard Salesforce libraries and cache with the CPQ Cart-Based APIs**, then run **Generate EPC Compile Data** for the B2B Pricelist (EPC Jobs) and wait until it shows Completed. Found on the second install (sfcom7, 20 Nov): without it the rules did not run.

## Site check (address and access per location)
The app checks each new site's address and access with the org's site check (`ESMIntentQualifySites`); without it, new sites stay "access not checked yet" and offers that need a Fibre access (Full Fibre) are not allowed by ESM's eligibility rules. It is not part of this app. If the org does not have it, install the copy from esm264: `bash dependencies/esm-site-check/install.sh <alias>` (mock mode with 7 demo rules; see the script).

## Give users access
| Who | Permission sets |
|---|---|
| Uses ESM New Experience (Preview) | `ESM_Working_Cart_Access` and their normal ESM permissions |
| Uses ESM New Experience + Coworker (Preview) | also `ESM_Coworker_Access` and Salesforce's `Prompt Template User` (to read attached documents) |
| Adds sites (when the site check above is installed) | also `ESM_MCP_User` |
| Approves custom quote discounts | member of the queue ESM Discount Approvals (Setup > Queues) |

## Run the demo
Open either app from the App Launcher. Start with **New deal** (customer Northgate Retail Group, open opportunity or a new one), drop `data/demo-documents/Northgate_site_schedule.xlsx` on the empty Location tab, add products, apply discounts, then **Create Final Orders** and follow the primary order and its suborders on the Orders tab. Or open "Northgate Retail - New Sites (demo)". In the coworker app, attach the same documents (including the RFP PDFs) to the coworker. `data/demo-documents/README.md` lists what each file tests and the expected results.

Reset before each run: `(cd data/seed && ESM_TARGET_ORG=<alias> python3 reset.py)`. It returns both demo quotes to the start (lines, locations, quote groups, discounts), discards open coworker cards and removes draft orders made during a demo. Quotes made with New deal are listed, not deleted.

## Remove
`bash uninstall.sh <alias>` removes the coworker, then the app. Quotes, orders, catalog and demo data stay.

## Troubleshooting
| Symptom | Fix |
|---|---|
| Pre-check FAIL on an integration procedure | Activate the standard ESM procedure named in the line (OmniStudio > Integration Procedures) |
| Cart says "Price Book entry id ... not found" | Run the manual Generate Compile Data step for B2B Pricelist |
| Coworker pre-check: cannot publish Agent Script agents | Setup > Einstein Setup: turn on Einstein; Setup > Agentforce Agents: turn on Agentforce; run `bash coworker/scripts/deploy.sh <alias>` again |
| Coworker publish failed | The Apex actions must be deployed first (step 6 does this); see the printed error, fix, run step 6 again |
| Create Final Orders is greyed out | The checklist in the panel says why (no lines, discounts awaiting approval, orders already created) with a link to fix it |
| Attached PDF is not read | Give the user Prompt Template User; scanned PDFs without text cannot be read (the coworker says so) |
