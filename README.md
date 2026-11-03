# ESM New Experience

A new Add Products and Working Cart experience for Enterprise Sales Management (ESM) Enterprise Quotes, built on Salesforce Multi-Framework (React UI bundle) using only the standard ESM integration procedures and cart API.

> Built with AI-assisted tools as an exploration of what a good Add Products and Working Cart journey could look like for BT. It is **not a Salesforce product commitment and not on the roadmap**, and it needs review by Product, Engineering and UX before any wider use. Deploy to **sandboxes only**.

## Two ways to install

| | Application only | Application + BT demo data |
|---|---|---|
| For | A sandbox with its own products, attributes, catalogs, rules, discounts, promotions, templates and eligibility | A demo sandbox that should match the BT demo (scenarios A–M) |
| Run from | `app/` | repository root |
| Command | `bash scripts/deploy.sh <alias>` | `bash deploy-all.sh <alias>` |
| Guide | `docs/ESM_New_Experience_Deployment_Guide_Application.docx` | `docs/ESM_New_Experience_Deployment_Guide_Full_Package.docx` |
| Time | 5–10 minutes | about 45 minutes, plus one 2-minute manual step |

## Quick start

```bash
git clone https://github.com/dsabharwal1980/esm-new-experience.git
cd esm-new-experience
sf org login web --alias bt-sandbox --instance-url https://test.salesforce.com

# Application only
(cd app && bash scripts/deploy.sh bt-sandbox --validate-only && bash scripts/deploy.sh bt-sandbox)

# Or: application + BT demo data
bash deploy-all.sh bt-sandbox
```

`deploy-all.sh` stops once for a manual step that cannot be scripted: App Launcher > Vlocity CMT Administration > EPC Jobs > Generate Compile Data, pick **B2B Pricelist**, Start. Without it the cart cannot add newly loaded products ("Price Book entry id ... not found").

Open the app from the App Launcher ("ESM New Experience (Preview)"). It runs on `https://<my-domain>--c.my.salesforce.app/app/c__esmWorkingCart`.

## Requirements

- ESM / Industries CPQ (namespace `vlocity_cmt`) with the EnterpriseQuote and WorkingCart record types and the standard ESM integration procedures active. The read-only pre-check (`app/scripts/precheck.apex`) reports everything.
- Multi-Framework UI bundles (API 68.0), Salesforce CLI 2.x, bash.
- For the BT demo data: Node.js 18+ (Vlocity Build Tool, run with `npx`) and Python 3.9+.

## Layout

| Path | What it is |
|---|---|
| `app/` | The application: screens (`force-app/.../uiBundles/esmWorkingCart`), Apex REST service `EsmCartApi` and tests, Lightning app, permission sets, manifests, and the pre-check, deploy, post-check and uninstall scripts |
| `data/catalog/` | BT catalog as Vlocity DataPacks, the two-pass loader, link steps, record-by-record check, post-load jobs and the optional attribute repair |
| `data/seed/` | Demo data seed (CPQ settings, catalog links, eligibility rows, demo quotes and 1,240 locations each, cart check, templates, quote discounts, Estate lines) and reset |
| `deploy-all.sh` | Everything in order |
| `docs/` | Deployment guides (Word) |
| `AGENTS.md`, `.kiro/` | Guidance and skills for AI coding assistants such as Kiro |

## Tested

Deployed end to end into a fresh ESM trial org in November 2026: catalog check COMPLETE, 9/9 Apex tests, scenario A run in the browser (eligibility, working cart with quote discounts and promotion, apply to 780 locations, Summary), bundle prices identical to the source org, reset. The fixes found there are built into the scripts; see section 8 of the full guide.
