# ESM New Experience for BT – one installer

Everything in one repository, installed with one command:

| Part | What it gives you |
|---|---|
| `app/` – **ESM New Experience (Preview)** | The new screens on Enterprise Quotes: **New deal** (customer, open or new opportunity, quote), **Add sites** (drop an Excel/CSV with preview and fix-in-place, or one by one), Summary and Location tabs with filters, Add Products and the working cart, Discounts with approval, **Create Final Orders** (checklist and exact suborder count) and the **Orders** tab (primary order and suborders by quote group and location). Apex services `EsmCartApi` and `EsmQuoteSetup` with tests, permission sets, discount approval queue and process. |
| `coworker/` – **ESM Coworker** | The Agentforce coworker (Agent Script, runs as the user) and the app **ESM New Experience + Coworker (Preview)**: the same screens with the coworker beside them. It finds, checks and explains, reads site sheets and PDFs, and prepares every change as a card the user applies. Apex actions and service with tests, request object, configurable checks, prompt template, permission set, daily clean-up. |
| `data/` | BT catalog DataPacks (38 products, catalogs, rules, promotion, quote discounts), demo data seed (Northgate Retail: two Enterprise Quotes, 1,240 locations, groups, templates, eligibility), the reset script, and the demo documents to attach or drop. |

> Built with AI-assisted tools as an exploration for BT. Not a product commitment and not on the roadmap. Review with Product, Engineering and UX before wider use. Sandboxes only.

## Install
Log the Salesforce CLI in to the sandbox under an alias (for example `bt-sandbox`), then:
```bash
bash install.sh bt-sandbox --validate-only       # checks the org and the app deployment with its tests, saves nothing
(cd data/seed && ESM_TARGET_ORG=bt-sandbox ESM_DRY_RUN=1 python3 seed.py all)   # preview the demo data
bash install.sh bt-sandbox                       # catalog, demo data, app, coworker
```
The installer stops once for a 2-minute manual step: Vlocity CMT Administration > EPC Jobs > Generate Compile Data for the B2B Pricelist. Without it the cart cannot add the new products.
Parts can be skipped: `--skip-catalog --skip-finish --skip-seed --skip-app --skip-coworker` (for example `bash install.sh bt-sandbox --skip-catalog --skip-finish --skip-seed` installs only the two apps into an org that already has its own catalog).

Then give users access: `ESM_Working_Cart_Access` (both apps), `ESM_Coworker_Access` and Salesforce's `Prompt Template User` (coworker app).

Reset the demo before each run: `(cd data/seed && ESM_TARGET_ORG=bt-sandbox python3 reset.py)`
Remove both apps (data stays): `bash uninstall.sh bt-sandbox`

## Needs
ESM / Industries CPQ with Enterprise Quotes (checked by the pre-check), Multi-Framework UI bundles, **Agentforce and Einstein generative AI turned on** for the coworker (checked before it is installed), Salesforce CLI 2.x, bash, Python 3.9+, Node.js 18+ (catalog load). Check `data/seed/config.json` first (price list, price book, root catalog, eligibility matrix, demo names).

Full steps and troubleshooting: `docs/INSTALL.md`. AI assistants (Kiro): `AGENTS.md` and `.kiro/`.
