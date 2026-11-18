# ESM New Experience – user guide

Every feature of ESM New Experience and its coworker, step by step, with screenshots from the live apps in esm264.

## 1. Before you start

Two apps run on the same quotes in esm264. Everything runs as you, with your access; prices, rules, eligibility, approvals and orders are ESM's own.

1. Your user needs the permission set ESM Working Cart Access; for the coworker also ESM Coworker Access and Prompt Template User.
2. Open ESM New Experience (Preview) for the quoting screens, or ESM New Experience + Coworker (Preview) for the same screens with the coworker panel.
3. Direct links: https://esm264--c.my.salesforce.app/app/c__esmWorkingCart and …/app/c__esmWorkingCartCoworker.

## 2. Open or create an Enterprise Quote

The start page lists recent Enterprise Quotes with their customer, status and number of locations.


![Start page](user-guide/01-start.png)

1. Search by quote or customer, then click a quote to open it.

### Create a quote

1. Click Create Enterprise Quote.
2. 1 Customer: type the customer's name and pick it (each shows its quotes and open opportunities).
3. 2 Opportunity: pick an open opportunity or name a new one. 3 Quote name; the price list defaults to B2B Pricelist.
4. Click Create quote. ESM's own create-quote action creates the quote (and the opportunity when new); it takes about 20 seconds and the quote opens ready for its sites.

![Create Enterprise Quote](user-guide/02-create-quote.png)


## 3. The quote page

The header shows the quote, the customer line (other quotes, sites with products installed, orders — hover it for details), the totals and the actions: Add Assets, Add Products, Configure Enterprise Guided Quote, Discounts and Create Final Orders. The tabs are Summary, Location, Subscriber and Orders.


## 4. Locations and quote groups

The Location tab lists every location with its group, address, access type and address check.


![Location tab](user-guide/03-location.png)

1. Search name, address, city or postcode, or click Paste a list and paste names, postcodes or addresses copied from Excel.
2. Filter by added date, quote group, city, address status, access, quoted, already has (installed products) or offer on the quote; quick views give common filters (not quoted yet, address needs checking, not in a group, copper access).
3. Group by and Displaying change the view; tick locations to act on them (Add Products, Save as quote group).

### Add sites

1. Click Add sites. From a file: drop the customer's Excel or CSV site list (columns are found by their headings: site name, address, town, postcode, site type). One by one: type each site.
2. ESM creates the locations and skips any address already on the quote. Locations are kept as ESM keeps them: named after the street, with the house number in the first address line and the street name in Street; the site name you gave is kept in Title, and the screens show and search that name and the full street line ("21 Briggate"). Sites go into the quote group of their type through ESM's group procedures, which also keep the member counts; ESM checks the addresses in the background.

![Add sites](user-guide/03b-add-sites.png)


## 5. Add products

Select the locations first, then add products for them.


![Locations selected](user-guide/03c-selected.png)

1. Tick the locations (or a group view) on the Location tab and click Add Products.
2. The catalog shows the products ESM offers for this quote, by catalog. Each card shows the monthly and one-time list price from the quote's price list; ESM prices the product when it is added.
3. Eligible / Not eligible / All: the line under the tabs says "Checked by ESM eligibility matrix ProductEligibilityMatrix v2" and how many locations were checked. A product some locations cannot take shows how many and why (for example copper access where fibre is needed).
4. Narrow with the catalog tree, the filters on the left (built from the products' settings, with counts) or the search box; sort by price.

![Add products with ESM eligibility and list prices](user-guide/04-add-products.png)

5. Cart Templates tab: approved templates with their products, totals and tags; Apply Template adds them to the same working cart.

![Cart templates](user-guide/04b-templates.png)

6. Click Add on each product; the Preview cart shows what will go into the working cart and an indicative total at list price. Click Add to working cart.

![Preview cart](user-guide/04c-preview-cart.png)


## 6. Working cart

ESM creates the working cart, adds the products and templates and prices it, with the quote discounts already included.


![Working cart](user-guide/05-working-cart.png)

1. Bundles: the bundle's lines are shown by level; Add-ons lists the products ESM allows in the bundle that are not added yet, with their price, limits and any rule that blocks them (for example not available when another setting has a value).
2. Configure: change the offer's settings; settings with a rule symbol apply ESM's rules straight away and show what else changed; everything is saved and priced once on Save.

![Configure](user-guide/05b-configure.png)

3. Adjust: lower or raise this line's price by percentage or amount (monthly or one-time); each adjustment becomes its own price step and can be removed. Price shows the line's price steps.

![Adjust price](user-guide/05c-adjust.png)

4. Applied to a quote group, the line carries one unit per location in the group, as with ESM's own apply: the working cart's quantity is set to the group's size before it is copied, and totals cover the whole group.
5. One cart can go to a whole quote group plus extra locations, or to several groups at once: ESM copies it to the first target, and each further target gets a fresh cart that ESM clones from the lines just added (settings, adjustments and discounts kept), so each group line carries its own number of locations and single locations get 1.
6. Apply to N locations: first the eligibility check runs; locations ESM's eligibility matrix rejects for these products are left out and the result says how many and why (ESM's own apply does not check this). More than 200 locations are applied in the background.
7. Cancel discards the working cart; nothing is added to the quote.

## 7. Summary tab

All quote lines, grouped or not, with totals across their locations.


![Summary](user-guide/06-summary.png)

1. Search offers, settings, locations or postcodes; filter by added date, offer, includes, setting, applied to, quote group and price changes; quick views and Export.
2. Click a price to see how it was reached: list price, quote discount, promotion, manual adjustments.

![Price steps](user-guide/06b-price-steps.png)

3. All N settings shows the line's settings under it, with a search; select a line (radio button) to edit it in a working cart through ESM.
4. Save after an edit: ESM copies the line back to the quote; the replaced line is then removed, a group line keeps one unit per location, your adjustments in the cart are applied again and ESM reprices the quote (on a large quote this takes a few minutes and the message shows the progress). Lines from different quote groups edited together keep quantity 1; the message says so.

![Settings of a line](user-guide/06c-settings.png)


## 8. Discounts and approval

Quote discounts apply to every eligible line, or only to the products they name, including lines added later.


![Discounts](user-guide/07-discounts.png)

1. Click Discounts in the header. Existing discounts show their status (for example Pre-approved (template)); Remove deletes one through ESM and reprices.
2. New discount: start from a template or a new discount, give the name the customer sees, what it takes off (% or amount, monthly or one-time), what it applies to, and why it is needed (for the approver).
3. Send for approval: the discount goes to the deal desk (ESM Discount Approvals) and changes no price until it is approved; once approved you apply it and the quote and its lines are repriced. This hold is a custom part of the new experience: ESM itself prices a discount as soon as it exists.
4. Inside a working cart: a discount you create while building the cart goes to the quote for approval. In the working cart's Discounts window the approver sees Approve and Reject on its card; once approved, Apply to the quote applies it to the quote and to the open working cart, which is repriced straight away.
5. Where no approval is needed, a custom discount on every eligible line is created by ESM itself, exactly as ESM's own Create Custom Discount does.
6. Repricing: after a discount change the quote is repriced by ESM. Large quotes (more than 20 lines) are priced in the background by ESM; the panel shows how many lines are done, and pricing carries on if you close the screen.

![New discount](user-guide/07b-new-discount.png)


## 9. Orders

Create final orders with ESM's standard final-order procedure.

1. Click Create Final Orders. The panel checks readiness (lines on the quote, discounts awaiting approval, existing orders, locations without a valid address check, open slots) and shows what ESM will create: one primary order and a suborder per location.
2. Click Create N orders to run it, or Cancel.

![Create final orders](user-guide/08-final-orders.png)

3. The Orders tab shows the orders of the quote, or what ordering would create. Click a suborder to see its products, items and settings beside the list.

![Orders tab](user-guide/08b-orders.png)


### Submit suborders

1. ESM submits only suborders that are Ready To Submit. Submit N ready on the Orders tab submits all of them with ESM's own bulk submit, in the background; the bar shows how many are done or failed and you can leave the screen.
2. To submit one suborder, select it and click Submit order: ESM's own Submit Order runs for that suborder only. If ESM refuses, its own message is shown.
3. Note for esm264: ESM's own Submit Order currently stops in this org's auto-assetize setting, so submitting shows ESM's message and the suborders stay Ready To Submit until that setting is decided.
4. A suborder for a location in a quote group gets quantity 1 and the full price per location: ESM gives a group line one unit per location in the group and splits it into one suborder per location.

## 10. The coworker

In ESM New Experience + Coworker (Preview) the coworker panel sits next to the screens. It prepares; you apply.


![Coworker on the start page](user-guide/10-coworker-start.png)

1. On the start page: attach what the customer sent (RFP, email, site list) or ask for a quote for a customer; the coworker fills in Create Enterprise Quote for you to create.
2. On a quote: ask in your own words, for example "What needs attention on this quote?", "Which Leeds stores can take Full Fibre 500?", "Add BT Net 1G with dual resilience to the Leeds distribution centres", "Why is this price what it is?".
3. To check lists what needs attention (for example locations without an access check); click it to open the screen that shows them. These items are worth a look but do not stop you ordering. Answers about what needs attention, readiness and totals use the same figures as the screens.
4. Changes come as cards (a priced working cart, a promotion, a template, a discount draft, a new quote group); nothing changes until you click the card's button, and every applied card can be undone through ESM. New conversation clears the panel for this quote; the conversation stays cleared after a refresh, also when the app is open more than once in the same browser tab. If a promotion on the lines being undone also covers other lines, ESM removes it and applies it again, so it goes back on the remaining eligible lines. New conversation starts fresh.

![Coworker on a quote](user-guide/10b-coworker-answer.png)


## 11. Quote from a document (RFP, spreadsheet, CSV)

Works for any customer, catalog and country.

1. Click the paperclip (Attach a site list or RFP) or drop the file on the panel: Excel, CSV (comma, semicolon or tab) or a text PDF. Scanned PDFs are refused with a clear message.
2. Spreadsheets are read exactly: the header row is found on any sheet (title rows, cover and notes sheets are skipped). Recognised columns include site / branch / location name, site ID, address lines 1 and 2, city, state, postcode / ZIP, country, service / product, speed / bandwidth, resilience / redundancy, term and notes.
3. The plan card shows rows read, sites on the quote, new sites and sites that need your input, the offers per group of sites with where each comes from (sheet and row, or page and section), and the choices to make.

![Plan from a US branch list (generic test file)](user-guide/11-document-plan.png)

4. Need your input: sites that cannot be used as they are (listed twice, partial address, postcode not valid for the country, several matches).
5. Choices: wording that matches several offers, wording no offer fully covers (the closest offer and "Leave these sites out"), a setting value the offer does not have, and sites that already have that kind of product (add alongside, skip or replace).
6. Review plan lists every offer and site; Apply plan creates the new locations, checks addresses and adds the offers through ESM; locations ESM's eligibility rules reject are left out. Undo removes what the plan added; Discard drops the card.

![Review plan](user-guide/11b-review-plan.png)


## 12. For administrators

1. Customer wording: Setup → Custom Metadata Types → ESM Coworker Wording. Each record maps a phrase as customers write it to a catalog term (Kind Catalog, for example leased line → BT Net) or a setting value (Kind Setting, for example diverse → Dual).
2. Coworker checks: Custom Metadata Type ESM Coworker Check defines the To check list without code.
3. Eligibility rules come from ESM's product eligibility matrix (CPQ setting B2BCmexEligibilityMatrixName); a contract test fails in the pipeline if the matrix gets a rule form the screens cannot evaluate.
4. Optional org cache partition EsmCache (1 MB) speeds up catalog and eligibility.
5. Every deviation from standard ESM is listed in docs/DEVIATIONS.md and marked in the code. The check tools/check_esm_writes.py runs on every pull request (.github/workflows/esm-governance.yml) and fails on any unexplained write to ESM data; the remaining direct writes are the approval hold for custom discounts and removing the replaced lines after an edit (ESM's own edit save fails in this org).
