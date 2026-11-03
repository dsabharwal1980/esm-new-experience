# ESM New Experience – application package

New Add Products and Working Cart experience for Enterprise Sales Management (ESM). This package holds only the application; it uses the products, attributes, catalogs, rules, discounts, promotions, templates and eligibility rules already in the target org.

> Built with AI-assisted tools as an exploration for BT. Not a product commitment and not on the roadmap. Review with Product, Engineering and UX before wider use. Sandboxes only.

Full guide: `docs/ESM_New_Experience_Deployment_Guide_Application.docx`

## Quick start
```bash
sf org login web --alias bt-sandbox --instance-url https://test.salesforce.com
bash scripts/deploy.sh bt-sandbox --validate-only   # pre-check + validate with Apex tests, saves nothing
bash scripts/deploy.sh bt-sandbox                   # deploy, assign permission set, post-check
sf org assign permset --name ESM_Working_Cart_Access --on-behalf-of user@example.com --target-org bt-sandbox
```
Open the App Launcher, search "ESM New Experience (Preview)" and pick an Enterprise Quote (the app runs on https://<my-domain>--c.my.salesforce.app/app/c__esmWorkingCart).

Needs: ESM / Industries CPQ with the EnterpriseQuote and WorkingCart record types and the standard ESM integration procedures active (checked by the pre-check), Multi-Framework UI bundles, Salesforce CLI 2.x, bash. Node.js 22+ only to rebuild the screens (`--rebuild-ui`).

Other scripts: `scripts/postcheck.apex` (read-only check), `scripts/uninstall.sh <alias>` (removes the app components only).
AI assistants (Kiro): see `AGENTS.md` and `.kiro/`.
