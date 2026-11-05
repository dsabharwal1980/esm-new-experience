---
inclusion: always
---
# Tech

- Salesforce org with Enterprise Sales Management (Industries CPQ, managed package namespace `vlocity_cmt`) and Multi-Framework UI bundles enabled.
- Screens: React + TypeScript + Vite in a UI bundle (`uiBundles/esmWorkingCart`, target CustomApplication, output `dist`). Rebuild only when `src/` changes: `npm ci && npm run build` (Node.js 22+).
- Server: Apex REST class `EsmCartApi` (`/services/apexrest/esmcart/*`) plus the standard CPQ cart REST API (`/services/apexrest/vlocity_cmt/v2/cpq/carts/...`).
- Standard ESM integration procedures the app calls (must be active): create_WorkingCart, AddQMQGToWC_CopyToEQ, AddQMQGToWC_CopyToEQBatch, CloneSalesQToWC_Discounts, CloneModifyTo_SalesQLIs, ESM_LinkProducts, ESM_DelinkRelatedItemFromCart. Quote discounts use CPQ_ApplyDiscount.
- Tools: Salesforce CLI (sf) 2.x, bash, Python 3.9+ (data package only), Node.js only for rebuilding screens or the Vlocity Build Tool (data package).
- Deploy only through the scripts; they run the Apex tests (`EsmCartApiTest`, RunSpecifiedTests) and the pre/post checks.

## Rules for changes
- Never hard-code record Ids, product codes, catalog codes or org URLs in the app; everything is read from the quote, its price list and catalogs at run time.
- Keep to what standard ESM supports: no custom objects, no changes to managed package records from the app; quote lines are written only by the standard integration procedures and cart API.
- Attribute changes: attributes with rules call the cart attribute API at once (rules only, no pricing); other attributes are staged and saved together with one update and one pricing call.
- Use the in-page confirm dialog (`useConfirm`), never `window.confirm`.
- Avoid Apex reserved words as variable names (`by`, `where`, `like`, ...).
- After changing Apex, keep coverage above 75% and run `bash scripts/deploy.sh <org> --validate-only` before deploying.

## Learned from deployments
- The app is served from the org's app domain (`https://<my-domain>--c.my.salesforce.app/app/c__esmWorkingCart`); open it from the App Launcher. `/lightning/app/c__esmWorkingCart` shows an empty Lightning page.
- Some orgs do not give admins access to `vlocity_cmt__SalesConfigTemplate__c.vlocity_cmt__TemplateQuoteId__c`; deploy.sh first deploys and assigns the small permission set ESM_Working_Cart_Deploy so the Apex tests can run, and ESM_Working_Cart_Access grants the same field to users.
- Summary and Location search must stay fast: only indexed lookups and grouped counts on the quote's records; do not filter on long text such as attribute values or pricing logs. Price changes come from vlocity_cmt__QuotePricingAdjustment__c (Source Promotion, Discount, Agent).
- Save as quote group only takes locations not in a group (a location belongs to one group; moving it would take it out of that group's lines). It uses create_NewGroupAssignMembers, which creates the group without lines.
- New products only become available to the cart after the CMT Administration jobs (clear cache, refresh price book, product hierarchy) and EPC Jobs > Generate Compile Data for the price list.
