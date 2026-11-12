---
inclusion: always
---
# Structure
App under `app/`, coworker under `coworker/`, BT data under `data/`. `install.sh` installs everything; `uninstall.sh` removes both apps.

| Path | What it is |
|---|---|
| `app/force-app/main/default/uiBundles/esmWorkingCart/` | The screens (React, Multi-Framework UI bundle). `src/` is the source, `dist/` the built screens that are deployed |
| `app/force-app/main/default/classes/EsmCartApi.cls` | Apex REST service `/esmcart/*` used by the screens: quotes, context, quote lines, summary lines, member ids, finish edit |
| `app/force-app/main/default/classes/EsmCartApiTest.cls` | Apex tests (run on every deployment) |
| `app/force-app/main/default/classes/EsmQuoteSetup.cls` | Apex REST service `/esmquote/v1/*`: New deal (accounts, opportunities, create quote), Add sites, final-order preview and creation (ESM's b2bExpress_SalesOrder), Orders tab. Test: `EsmQuoteSetupTest` |
| `app/force-app/main/default/applications/esmWorkingCart.app-meta.xml` | Lightning app "ESM New Experience (Preview)" |
| `app/force-app/main/default/permissionsets/ESM_Working_Cart_Access.permissionset-meta.xml` | Access to the app and the Apex service |
| `app/manifest/package.xml` | Exactly what is deployed |
| `app/scripts/precheck.apex` | Read-only check that the org has ESM / Industries CPQ, record types and the standard integration procedures |
| `app/scripts/postcheck.apex` | Read-only check after deployment |
| `app/scripts/deploy.sh` | Pre-check, deploy with tests, assign permission set, post-check |

| Path | What it is |
|---|---|
| `install.sh` | Everything in order: pre-check, BT catalog, BT demo data, app, coworker, summary |
| `coworker/force-app/` | ESM Coworker: Agent Script bundle `ESM_Coworker`, Apex actions and service (`EsmCoworker*`, `EsmCw*`), object `ESM_Coworker_Request__c`, checks `ESM_Coworker_Check__mdt`, prompt template `ESM_Parse_Site_Document`, permission set `ESM_Coworker_Access`, app and screens `esmWorkingCartCoworker` |
| `coworker/scripts/deploy.sh` | Pre-check (Agentforce), deploy with tests, publish and activate the agent, permission sets, daily clean-up, post-check |
| `data/demo-documents/` | Site sheets, CSVs and RFP PDFs for the demo journeys (see its README) |
| `data/catalog/datapacks/` | BT catalog as Vlocity DataPacks: 38 products, attribute categories, 3 catalogs, price list entries, 6 rules, 1 promotion, 2 quote discount templates, picklists, layouts |
| `data/catalog/deploy-job.yaml` | Vlocity Build Tool job used to load the DataPacks |
| `data/catalog/export-job.yaml` | Job used to export them from the source org (for refreshing the package) |
| `data/seed/seed.py` | Loads what DataPacks do not carry: catalog links, eligibility rows, demo account, opportunity, 2 Enterprise Quotes with 1,240 locations and 3 groups each, 3 cart templates, quote discounts, 3 existing Estate lines |
| `data/seed/reset.py` | Returns the demo quotes to their starting state |
| `data/seed/config.json` | Names and codes the seed uses (price list, price book, root catalog, quote names, groups) |
| `data/seed/eligibility_rows.json` | The 15 BT eligibility matrix rows |
| `data/seed/sfapi.py` | Small helper; `ESM_DRY_RUN=1` previews without changing anything |

