# ESM New Experience – full package (application and BT demo data)

The ESM New Experience application plus the BT demo data it was built and tested with: 38 BT products with attributes, 3 catalogs, price list entries, 6 rules, 2 quote discounts, 1 promotion, 3 cart templates, 15 eligibility rows, and the Northgate Retail demo account with two Enterprise Quotes of 1,240 locations and 3 groups each. Scenarios A–M of the BT document run as documented.

> Built with AI-assisted tools as an exploration for BT. Not a product commitment and not on the roadmap. Review with Product, Engineering and UX before wider use. Sandboxes only.

Full guide: `docs/ESM_New_Experience_Deployment_Guide_Full_Package.docx`

## Quick start
```bash
sf org login web --alias bt-sandbox --instance-url https://test.salesforce.com
bash app/scripts/deploy.sh bt-sandbox --validate-only                          # check the org, saves nothing
(cd data/seed && ESM_TARGET_ORG=bt-sandbox ESM_DRY_RUN=1 python3 seed.py all)  # preview the data
bash deploy-all.sh bt-sandbox                                                  # catalog, data, application
```
deploy-all stops once for a 2-minute manual step: Vlocity CMT Administration > EPC Jobs > Generate Compile Data for the B2B Pricelist (section 4.5 of the guide). Without it the cart cannot add the new products.
Reset the demo quotes before each run: `(cd data/seed && ESM_TARGET_ORG=bt-sandbox python3 reset.py)`

Check `data/seed/config.json` first (price list, price book, root catalog, eligibility matrix, demo names).
Needs: ESM / Industries CPQ set up (checked by the pre-check), Multi-Framework UI bundles, Salesforce CLI 2.x, bash, Node.js 18+ (Vlocity Build Tool via npx), Python 3.9+.

Layout: `app/` the application (same as the application package), `data/catalog/` BT catalog DataPacks, `data/seed/` seed and reset scripts. AI assistants (Kiro): `AGENTS.md` and `.kiro/`.
