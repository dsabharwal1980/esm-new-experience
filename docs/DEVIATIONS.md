# ESM deviation register

Every place the code deviates from standard ESM / CME APIs, integration procedures and actions. Generated with the Word document “ESM_Custom_Deviation_Register.docx”. Mark deviating code with `ESM-DEVIATION <ID>`.

| ID | Deviation | Category | Reason | Decision | Status on 17 November | Where |
|---|---|---|---|---|---|---|
| D-01 | Custom quote discounts – created directly and held until approved | DW + EX | F, B | Accepted | Accepted custom solution (15 Nov): the approval hold stays custom and documented; ESM cannot hold a discount unpriced (it prices a discount as soon as it exists, tested 14 Nov). Without the hold, all-items custom discounts are created by ESM (15 Nov). 17 Nov: approval and Apply work inside a working cart (Approve/Reject on the cart's card, decided on the quote's discount; Apply releases or adds it in the open carts); tested end to end in the live app (cart 16.46 → 13.46 a month for a 3.00 discount). | EsmCartApi.createDiscount, activateApproved, releaseCartCopies, addToOpenCarts, submitForApproval, decideDiscount; approval process ESM_Custom_Discount_Approval, queue ESM_Discount_Approvals, workflow field updates on ApprovalStatus |
| D-02 | Discounts inside the working cart | EX | U | Extension | Kept (required functionality); all writes through ESM handler methods. | Discounts panel in the working cart (UI); EsmCartApi.addDiscount (redirect of custom discounts to the Enterprise Quote), syncDiscounts on Apply |
| D-03 | Create Enterprise Quote | DW | B | Replace | Done: B2BCmexCreateQuoteInvocable; error output and the quote's existence checked. Live test: 23 s (about 2 s before). | EsmQuoteSetup.createQuote |
| D-04 | Quote groups and member counts | DW | B | Replace | Done: create_NewGroupAssignMembers and AddMem_ToQG; member counts kept by ESM. Live tested. | EsmQuoteSetup.addMembers |
| D-05 | Tidy-up after locations are created (screens) | DW | W | Replace | Done (15 Nov): the customer's site name is passed to ESM in Title; both ESM create routes keep it there and name the location after its street (tested). Screens, searches and pasted lists use Title when set; no write-back. | EsmQuoteSetup.addMembers (after B2BCmexCreateQuoteMembersInvocable) |
| D-06 | Same location tidy-up in the coworker document plan | DW | W | Replace | Done (15 Nov): as D-05 in the coworker's document plans; no write-back. | EsmCoworkerPlanJob (create-locations step) |
| D-07 | Coworker Undo removes the locations a plan created | DW | B | Replace | Done; fixed 15 Nov: ESM's b2bExpress_DeleteMembers deletes only the first member it is given (MemberIds|1), so Undo calls it once per location, 100 per run, continuing in a follow-on job. | EsmCoworkerPlanJob.undoWait |
| D-08 | Coworker clears promotion items directly before removing lines | DW + W | W | Replace | Done (15 Nov): ESM removes an applied promotion only as a whole (ESM_DeleteAppliedPromotions and deleteAppliedPromoItems both ignore the lines named, tested) and will not delete a line that still has one. A shared promotion is now removed whole through ESM, the lines are deleted by ESM, and the promotion is applied again through ESM, which puts it back on the remaining eligible lines (tested: Full Fibre 500 Pro back to 62.01). No direct delete. Note: ESM re-decides which lines qualify. | EsmCwEsm.clearPromotions (called by deleteLines before ESM_BulkDeleteQuoteLineItems) |
| D-09 | Clean-up after Edit in working cart | DW | F | Accepted | Reopened and accepted (16 Nov): ESM's edit save fails in this org before its own delete; the replaced records are deleted by record (the copy shares their references), the group quantity, adjustments and quote discounts are restored through ESM. Live tested. | EsmCartApi.prepareEditSave, EsmCartApi.finishEdit (after CloneModifyTo_SalesQLIs); screens: saveEdit in both apps |
| D-10 | Agentic Workspace: Undo of a new deal deletes the empty quote (and the opportunity it created) | DW | B | Accepted | Accepted (4 Dec): ESM has no action that removes a quote; Undo only runs on a quote the workspace created a moment before, with no lines, and deletes its opportunity only when no other quote uses it. | EsmHarnessEsm.deleteQuote (Start_Deal undo) |
| D-11 | Agentic Workspace: site survey results on the location | DW + EX | F | Accepted | Accepted (4 Dec): the survey's access, date and reference are kept on the location (ESM_Survey_* fields); while the survey is recent, the same rule, run as a step of ESM's own site check, keeps it in the location's access field over the supplier's answer. Undo puts the earlier values back. | EsmSiteSurvey.keep; EsmHA_Workflow.recordAccess, restoreAccess |
| R-01 | Catalog in Add products | CR | P, U | Redesign | Done: products from CpqCartGetOffersInvocable (60 offered, 1 price-list product hidden by ESM); list prices added; cached 15 min in the browser. | EsmCartApi.getCatalog; coworker EsmCw_FindProducts, EsmCw_CheckEligibility, EsmCwDocument |
| R-02 | Eligibility per location (custom evaluator) | CL | P, F | Redesign | Done: Bulk Eligibility API; 1,240 locations = 20 contexts, 0.1–0.3 s server time; contract test against the org matrix. | EsmCartApi.getEligibility, eligibilityConditions; coworker EsmCw_CheckEligibility, EsmCw_PrepareCart, EsmCoworkerPlanJob |
| R-03 | Filters in Add products | CL | U | Keep | Kept. | UI (Add products): facets built from each product’s attribute values |
| R-04 | Discount preview (“would take off”) | CL + EX | F, U | Extension | Kept. | EsmCartApi.previewDiscount; coworker EsmCw_DraftDiscount, EsmCw_QuoteDiscounts, EsmCoworkerApplyJob |
| R-05 | Summary lines, facets and totals | CR | P, F | Keep | Kept. | EsmCartApi.getSummaryLines, getSummaryFacets, getRootItems; coworker EsmCw_ExplainPrice, EsmCw_QuoteCheck |
| R-06 | Settings search and display on the Summary tab | CR + EX | U | Keep | Kept. | EsmCartApi.settingIndex, settingText, settingMatches, summarySearch; UI LineSettings |
| R-07 | Location list, filters and select all | CR | U, P | Keep | Kept (read only). Since 15 Nov the name shown, searched and matched is the customer's site name kept by ESM in Title, else Name. | EsmCartApi.getMemberList, getMemberListIds, getMemberFacets, getMembers, getMemberIds; coworker EsmCw_FindLocations |
| R-08 | Bundle tree | CR | U, P | Replace | Done (15 Nov): structure from ESM getCartsItems (same 11 entries, limits and prices as before), fetched once per bundle per session; auto-add/exclude reasons and Relies On definitions stay catalog reads (no ESM read returns them). | EsmCartApi.getLineTree; coworker EsmCw_PrepareCart |
| R-09 | Applied promotions | CR | B | Replace | Done (15 Nov): CPQ_GetPromotionsAppliedToCart for the cart, the quote context and estimates; promotion definition from the catalog; template contents still read their own promotions. Also fixed the context list, which was always empty. | EsmCartApi.getAppliedPromotions |
| R-10 | Repricing large quotes from the screen | CL | P | Replace | Done (15 Nov): ESM background bulk pricing (VOIAsyncProcess with ESM_ExecuteBulkPriceLineItems, items = root asset reference ids); 170 lines in 3.5 min, followed in the screen; carts of up to 20 lines in one priceCart call. | EsmCartApi.repriceStep; UI loop; coworker EsmCwEsm |
| R-11 | Rules run in up to three passes; settings staged until Save | CL | F, P | Keep | Kept. | UI CartTree; esmCart.ts applyBundleRules, setAttributes |
| R-12 | Cart templates list | CR | F | Keep | Kept. | EsmCartApi.getTemplates; coworker EsmCwTemplates |
| R-13 | Orders, suborders and order preview | CR | U | Keep | Kept. | EsmQuoteSetup.orders, suborder, orderPreview; coworker EsmCw_OrderReadiness |
| R-14 | Customer view | CR | F | Keep | Kept. | EsmQuoteSetup.account; coworker EsmCw_Customer |
| R-15 | Address and access check | CL (dependency) | F | Keep | Kept. | EsmQuoteSetup.addMembers; coworker checks and plans |
| R-16 | BT-specific code | CL | B | Remove | Done (15 Nov): overlap warning by product family, icons by generic words, no demo customer in the coworker. | UI warning (Internet, Broadband, BT Net families); unused “needs fibre” rule |
| R-17 | Unused price estimates and old bundle editor | CL | B | Remove | Done (15 Nov): unused estimate, needs-fibre rule and old bundle editor removed. | UI estimateTrail; old bundle editor |
| R-18 | Eligibility gate before applying a working cart | EX | F | Extension | Done (new): both apps. | Both apps: WorkingCart applyConfig; EsmEligibility (bulkeligibility) |
| R-19 | Generic wording matcher for documents | CL | F | Keep | Done (new): generic test pack and regression set pass. | Coworker EsmCwMatch, EsmCwDocument; ESM_Coworker_Wording__mdt |
| N-01 | React UI bundles | NC | U | Keep | Kept. | esmWorkingCart, esmWorkingCartCoworker (Salesforce Multi-Framework) |
| N-02 | Apex REST services | NC | F, P | Keep | Kept. | EsmCartApi (/esmcart), EsmQuoteSetup (/esmquote/v1), EsmCoworkerApi (/esmcoworker/v1) |
| N-03 | Coworker agent and actions | NC | F | Keep | Kept. 15 Nov: location questions about access checks go to Find Locations, and quote-check figures are attached to questions about attention, readiness and totals, so answers carry the screens' figures (they had said three and twelve where the screens show 34). | ESM_Coworker (Agent Script); 18 custom invocable classes EsmCw_* |
| N-04 | Coworker runtime | NC | F | Keep | Kept. | ESM_Coworker_Request__c; turn, document, apply and plan jobs; nightly clean-up; ESM_Coworker_Check__mdt |
| N-05 | Document reading | NC | F | Keep | Made generic: any catalog, country and columns; wording as configuration. | Prompt template ESM_Parse_Site_Document; EsmCwDocument; browser Excel/CSV/PDF reading |
| N-06 | Agentic Workspace records | NC | F | Keep | Kept: the workspace's own records, not ESM data: prepared changes and their history (ESM_Harness_Run__c), saved views and their sharing (ESM_Workspace_View__c), workflows and their tasks (ESM_Workflow__c, ESM_Workflow_Task__c), learned words (ESM_Harness_Learned_Rule__c) and activity events (ESM_Process_Event__c). | EsmHarness, EsmHarnessOptions, EsmHarnessViews, EsmHarnessLearning, EsmWorkflows, EsmProcessLog |

## Reasoning

### D-01 Custom quote discounts – created directly and held until approved

- **Standard ESM:** CPQ_ApplyDiscount → CpqAppHandler.postCartsDiscounts (custom discount payload: Name, DiscountItems, DiscountType, PricingAdjustmentsDefinitions); CPQ_ConfigureDiscount; CPQ_SubmitDiscountsForApproval; CPQ setting “Cart Level Discount Approval Required”; DefaultApprovalStatusImplementation hook. Template discounts and removal already use ESM.
- **Built:** Inserts QuoteDiscount, QuoteDiscountItem and (only after approval) QuoteDiscountPricing directly. While awaiting approval the value is parked in the Description as “[esm-held …]” so no price changes. A platform approval process with a queue approves or rejects; on approval the pricing row is inserted and the quote is repriced. Since 17 Nov, applying an approved discount also covers the quote's open working carts: a held copy the cart took (cart opened while the discount waited) follows the quote's decision and gets its pricing row; a cart opened before the discount existed gets it too (all eligible lines: created by ESM; chosen products: copied with pricing and products); the cart is repriced.
- **Reasoning:** The agreed journey is: a seller proposes a custom discount with a reason; the customer-facing price must not move until the deal desk approves. We tested ESM’s own route on 14 Nov in esm264 (setting switched on for 30 minutes on a scratch quote, then off again). ESM created the discount as Not Submitted / Not Activated, but pricing applied it straight away (Full Fibre 500 Pro 72.95 → 65.66). Submitting returned “submitted for approval” and set it to Approved with no approval request, because no approval process is linked to the standard route. So ESM’s approval controls whether the quote can be submitted, not whether the discount is priced: ESM has no “hold unpriced until approved”. That is the functional reason for the hold. Separately, the creation itself is direct because the custom-discount payload ESM’s handler needs was not captured in time (our first call failed on missing DiscountItems / PricingAdjustmentsDefinitions); a direct insert worked. That part is build speed, not a gap.
- **Evidence:** Controlled test 14 Nov 07:33–08:03 (section 6d of the reuse document); failed handler payload recorded.
- **Risk:** ESM validation and defaults on creation are skipped; the held value sits in a text field other tools do not understand; a second approval mechanism runs next to ESM’s ApprovalStatus.
- **Decision:** Accepted – Keep the custom hold (agreed 15 Nov). A custom discount that needs approval is created on the Enterprise Quote with no pricing row, so no price moves; the value is held on the discount; the platform approval process ESM_Custom_Discount_Approval routes it to the ESM Discount Approvals queue with the seller's reason; on approval the pricing row is added and the quote is repriced by ESM; on rejection nothing is priced. Without the hold, and for every eligible line, custom discounts are created by ESM itself (postCartsDiscounts with the request captured from ESM's Create Custom Discount screen). Raise "hold a discount unpriced until approved" with ESM Product; when ESM supports it, switch to ESM's approval.
- **Proof:** A discount created in the new UI is identical in ESM Pricing Controls; an unapproved discount changes no price; an approved one prices on the next reprice.

### D-02 Discounts inside the working cart

- **Standard ESM:** In ESM, discounts are added only on the Enterprise Quote and Enterprise Order. create_WorkingCart copies them into the cart and CloneModifyTo_SalesQLIs copies them back, but the ESM screens do not allow adding them in the cart.
- **Built:** Template discounts can be applied on the working cart (through ESM’s postCartsDiscounts) and are copied to the Enterprise Quote when the cart is applied; removed ones are deleted there through deleteCartDiscount. Custom discounts are always created on the parent Enterprise Quote.
- **Reasoning:** BT asked for this: sellers want to see and apply the deal discount where they configure the offer. You confirmed it is required functionality, so it stays. Every write uses ESM handler methods; the custom part is only the orchestration that keeps the cart copy and the quote copy in step (syncDiscounts).
- **Evidence:** User decision this week (“required functionality”); 13 discount records on working carts in esm264.
- **Risk:** Two copies of a discount (cart and quote) have to be kept in step; a failure part-way through Apply could leave them different.
- **Decision:** Extension – Keep. Add a check after Apply that compares the cart’s and the quote’s discounts and reports any difference.
- **Proof:** After Apply, the discounts on the quote equal those on the cart (automated check).

### D-03 Create Enterprise Quote

- **Standard ESM:** B2BCmexCreateQuoteInvocable (account + price-list Id); ESM_CreateQuote (ESMCreateOpportunity → ESMCreateQuoteRequestData → CpqAppHandler.createCart → getRootAssetIds → upsertAttachment); MultiSite_CreateMasterQuote.
- **Built:** Inserts the Opportunity (when new) and the Quote with the Enterprise Quote record type, price list and price book.
- **Reasoning:** The start page needed a one-step create. Mapping the procedure’s input contract was not done in the time available, so a direct insert was used. There is no functional gap: ESM can create the quote.
- **Evidence:** Build history; no failed attempt with the standard route recorded.
- **Risk:** createCart initialisation (cart defaults, header pricing fields, asset attachment) and any org customisation in ESM_CreateQuote are skipped.
- **Decision:** Replace – Call B2BCmexCreateQuoteInvocable (or ESM_CreateQuote) and check its error output as well as isSuccess, because the B2BCmex actions can report success on a silent rollback.
- **Proof:** A quote created from the start page is field-for-field the same as one created in ESM.

### D-04 Quote groups and member counts

- **Standard ESM:** AddMem_ToQG (validate, GetGroupSize, UpdateMemberWithQG and, when the group already has offers, clone them to the new members, UpdateLineItemsQuantity, runCartValidation, postAddToMembers); create_NewGroupAssignMembers (already used for “Save as quote group”); MultiSite_CreateNewGroup; ESM_ExtractMemberCount.
- **Built:** Inserts new QuoteGroup records, writes QuoteGroupId on the new locations and updates MemberCount directly.
- **Reasoning:** Adding a pasted site list and grouping it by site type in one transaction was faster to build. The standard procedures exist and work; they were not wired in.
- **Evidence:** Code review against the active procedures in esm264.
- **Risk:** When a group already has products, new locations do not get ESM’s post-add steps (quantities, repricing, member configuration). Totals can look right on screen while ESM’s per-group state differs.
- **Decision:** Replace – Create groups with create_NewGroupAssignMembers / MultiSite_CreateNewGroup, assign with AddMem_ToQG, read counts with ESM_ExtractMemberCount. Large lists in the background with progress.
- **Proof:** Adding sites to a group that already has products gives the same lines, quantities and totals as ESM’s own Add Members.

### D-05 Tidy-up after locations are created (screens)

- **Standard ESM:** Correct use of checkDuplicate / duplicateCheckFields on B2BCmexCreateQuoteMembersInvocable; ESM_UploadMembers / ESM_SaveValidatedAddress; MultiSite_DeleteMembers / b2bExpress_DeleteMembers for removal.
- **Built:** Locations are created by the standard action. Afterwards the code deletes copies ESM created for the same address and renames locations back to the names given.
- **Reasoning:** In esm264 the standard action named some locations after their address and created a second copy of some addresses (seen with addresses containing a comma), even with the duplicate check on. To keep the demo clean the result was patched afterwards.
- **Evidence:** Observed repeatedly while building the site upload and the coworker document plans.
- **Risk:** Duplicate handling and naming bypass ESM; the delete does not use ESM’s member delete (which also removes related lines).
- **Decision:** Replace – Fix the input mapping on the standard call; use ESM’s delete-members procedure; log the naming / duplicate behaviour as an ESM defect.
- **Proof:** No direct update or delete on QuoteMember outside tests.

### D-06 Same location tidy-up in the coworker document plan

- **Standard ESM:** As D-05.
- **Built:** After B2BCmexCreateQuoteMembersInvocable (checkDuplicate on, by Name) the job deletes copies with the same street and postcode and renames locations to the names in the document.
- **Reasoning:** Same ESM behaviour as D-05, met again when the coworker creates new sites from a customer’s site schedule. It is a separate code path, so it is listed separately to make sure both are fixed.
- **Evidence:** Code comment and test runs with the Northgate site schedule.
- **Risk:** As D-05.
- **Decision:** Replace – Fix together with D-05 through one shared, standard helper.
- **Proof:** As D-05.

### D-07 Coworker Undo removes the locations a plan created

- **Standard ESM:** MultiSite_DeleteMembers / b2bExpress_DeleteMembers.
- **Built:** After ESM’s bulk delete has removed the plan’s lines, deletes the locations the plan created, but only those with no lines left.
- **Reasoning:** Undo has to return the quote to how it was. Removing the plan’s own empty locations directly was the quickest safe route; the guard (no lines left) limits the effect.
- **Evidence:** Code review.
- **Risk:** ESM’s member delete logic is skipped.
- **Decision:** Replace – Call ESM’s delete-members procedure with the same guard.
- **Proof:** No direct delete on QuoteMember outside tests.

### D-08 Coworker clears promotion items directly before removing lines

- **Standard ESM:** Promotion removal through the Cart API (DELETE /carts/{id}/promotions/{id}) or the promotion-delete action; then ESM_BulkDeleteQuoteLineItems.
- **Built:** Deletes QuoteAppliedPromotionItem records for exactly the lines the coworker added (and their child lines), so ESM’s bulk delete accepts them.
- **Reasoning:** ESM_BulkDeleteQuoteLineItems refuses lines that still have an active promotion (“delete the promotion(s) first”). The standard promotion delete removes the whole applied promotion from every line it covers, but Undo must remove only the lines the coworker added and leave the rest of the quote untouched. No line-scoped promotion removal exists, so the items were deleted directly.
- **Evidence:** Error returned by ESM during coworker Undo tests.
- **Risk:** Bypasses ESM’s promotion removal, including reversal of promotion attribute overrides (CompiledAttributeOverride) and repricing of the remaining lines.
- **Decision:** Replace – When the promotion covers only the coworker’s lines, use the standard promotion delete. Otherwise do not offer Undo for those lines, and raise line-scoped promotion removal with ESM Product.
- **Proof:** No direct delete on promotion records outside tests.

### D-09 Clean-up after Edit in working cart

- **Standard ESM:** CloneModifyTo_SalesQLIs copies the lines back and deletes the replaced records itself (step DeleteSalesQRootItem, records captured before the copy), merges discounts and deletes the working cart.
- **Built:** Before ESM copies the edited lines back, the exact records of those lines are captured and, for a quote group line, the cart quantity is set back to the group size with ESM's b2bExpress_updateQuantityAndReprice. After the copy, when ESM's copy is on the quote, the captured records (and their promotion links) are deleted by record; the working cart goes through ESM_DeleteCart; the cart's manual price adjustments are applied again to the copies through ESM's price adjustment; ESM reprices the quote.
- **Reasoning:** Tested 16 Nov in esm264: ESM's procedure stops with “Invalid conversion from runtime type Set<ANY> to Set<Id>” after the copy and before its own delete, with both input forms. ESM's copy keeps the original's asset and root references, so ESM_BulkDeleteQuoteLineItems (deletes by root reference) removed both the original and the copy (the line was restored from the recycle bin). The copy also arrived with quantity 1 instead of one unit per location, at list price, without the quote discounts and without the manual adjustment.
- **Evidence:** Live tests 16 Nov on Northgate Retail - New Sites (demo): BT Net Managed / Retail stores, 830 locations; after the fix a Save returned the quote to the cent (542,508.18 a month, 657,960.00 one-time, 205 lines).
- **Risk:** ESM's discount merge and roll-up steps after its delete are skipped while the procedure fails; lines from different quote groups edited together keep quantity 1 (the screens say so).
- **Decision:** Accepted – Keep while CloneModifyTo_SalesQLIs fails in this org; remove the delete when ESM's procedure completes (raise with Salesforce support).
- **Proof:** Marked ESM-DEVIATION D-09 in EsmCartApi.finishEdit; unit test editSaveReplacesOnlyTheOldRecords; tools/check_esm_writes.py.

### R-01 Catalog in Add products

- **Standard ESM:** CPQ_GetCartsProducts / ESM_GetCartsProducts → CpqAppHandler.getCartsProducts (products for the cart, with visibility, context eligibility and paging); vlocity_cmt CpqCartGetOffersInvocable (offers with context, filters, query, catalog code, attributes, paging).
- **Built:** Reads the EPC model directly: orderable, active products with an active base price-list entry on the quote’s price list, monthly recurring and one-time charges (price-list entry → pricing element → pricing variable charge type), catalog from CatalogProductRelationship / CatalogRelationship; up to 300 products; search on name.
- **Reasoning:** The screen shows every offer with its list price up front, so sellers can compare before adding, and filters instantly. getCartsProducts returns a price only once the product is in the cart. On a working cart it took 9.5 s for the first 50 products, and a search for “Fibre” took 3.5 s. So the build read the same EPC data directly. The data is standard (the products, price list, charges and attributes as modelled); only the way it is read is custom.
- **Evidence:** Measured in esm264: getCartsProducts 9.5 s for the first 50 products; search 3.5 s.
- **Risk:** ESM’s visibility and context rules inside getCartsProducts are not applied, so a product ESM would hide can appear (ESM still checks eligibility when the product is added).
- **Decision:** Redesign – The product list comes from the standard offers route; list prices are added to it from the price list. It is cached and pre-warmed so the screen stays as fast as today (section 4.1).
- **Proof:** For the same quote, the products shown equal the products ESM returns; first page in 1.5 s or less once the cache is warm.

### R-02 Eligibility per location (custom evaluator)

- **Standard ESM:** Context rules applied by getCartsProducts for one cart or member (ContextRulesEnabled = True); vlocity_cmt EligibilityMatrixAction; ESM_checkServiceQualification(V2) for sites.
- **Built:** Reads ESM’s product eligibility matrix (setting B2BCmexEligibilityMatrixName, enabled version) and evaluates its conditions in Apex: one grouped query over the selected locations, then counts per product of the locations that fail, with ESM’s error message.
- **Reasoning:** The screen has to answer “of 1,240 locations, how many cannot take each offer, and why” in one call. ESM evaluates eligibility for one cart or member at a time, so a standard answer would need 1,240 evaluations. The build therefore read the matrix and evaluated it itself. Its limits: it understands only the containsAny form the BT matrix uses today, and maps seven context words to location fields by hand. Found while writing this document: one of them, address status, points to a field that does not exist on the location object, so a matrix row using it would fail.
- **Evidence:** Matrix in esm264: 20 rows, all containsAny on BroadbandConnectionType or City. Spike: EligibilityMatrixAction without a DataRaptor fails (NullPointerException); ESM’s evaluator class ESMCustomMatrixEligibilityImpl is not callable from outside the package. The 1,240 Northgate locations have only 20 distinct (connection type, city) contexts.
- **Risk:** A second eligibility engine that can drift from ESM’s (other functions, new context dimensions, upgrades).
- **Decision:** Redesign – The Bulk Eligibility API evaluates each distinct context once through ESM’s standard evaluator (section 4.2).
- **Proof:** For every product and context, the API’s answer equals ESM’s (parity test); 1,240 locations in 2 s or less.

### R-03 Filters in Add products

- **Standard ESM:** Search and filter in the ESM cart product list.
- **Built:** An attribute becomes a filter when 2–12 different values occur across the products shown. No BT values are coded.
- **Reasoning:** Fast, generic filtering on what is actually in the catalog. It reads the products’ attribute data as modelled in EPC.
- **Evidence:** —
- **Risk:** Low; display only.
- **Decision:** Keep – Keep; works on the standard product list once R-01 is redesigned.
- **Proof:** —

### R-04 Discount preview (“would take off”)

- **Standard ESM:** No preview API. The standard route is postCartsDiscounts followed by pricing.
- **Built:** Estimates what a discount would take off before it is saved: list price × quantity × locations.
- **Reasoning:** Sellers and the coworker need to see the effect before committing. ESM can only show it after the discount exists and the quote is repriced.
- **Evidence:** —
- **Risk:** The only figure in the product that ESM does not calculate.
- **Decision:** Extension – Keep, labelled “estimate – ESM prices it when applied”; never used for a quote total.
- **Proof:** Label present on every screen and card that shows it.

### R-05 Summary lines, facets and totals

- **Standard ESM:** getCartsItems (CPQ_GetCartItems) with paging; ESM_getCartItemsByView; CPQ_GetCartSummary; CPQ_GetCartLineItemPrices.
- **Built:** Server-side paging, search (location, postcode, group, settings), counts per filter and totals across all locations, read from QuoteLineItem, the pricing log, attribute values and group member counts.
- **Reasoning:** No ESM API returns one page of root lines with search across locations and settings, counts per filter and totals across all locations. BT called the standard Summary slow. Measured: about 2.5 s per page of 25 on 187 lines and 1,240 locations.
- **Evidence:** Measured in esm264.
- **Risk:** Reads ESM fields directly, including the pricing-log JSON, which can change between releases.
- **Decision:** Keep – Keep as the read service; add an upgrade contract test; ask ESM Product for a query API.
- **Proof:** Contract test passes on each ESM upgrade.

### R-06 Settings search and display on the Summary tab

- **Standard ESM:** The ESM Summary does not search on attribute values.
- **Built:** Shows each line’s settings (attribute values) under the line and lets the search and filters match on them.
- **Reasoning:** Asked for this session: see the configured settings on the Summary, uncluttered, without a split screen. It is read-only.
- **Evidence:** —
- **Risk:** Low (read only).
- **Decision:** Keep – Keep; covered by the R-05 contract test.
- **Proof:** —

### R-07 Location list, filters and select all

- **Standard ESM:** getAll_members, ESM_GetQuoteMembers, MultiSite_GetGroupMembers, MultiSite_GetUngroupedRecords, ESM_SelectAllMembers.
- **Built:** Search across several fields, pasted lists from Excel, counts per filter, selecting thousands at once.
- **Reasoning:** Needed for quotes with 1,000+ locations: search on any field, paste from a spreadsheet, select all matching.
- **Evidence:** —
- **Risk:** Low (read only).
- **Decision:** Keep – Keep; consider ESM_SelectAllMembers for select all.
- **Proof:** —

### R-08 Bundle tree

- **Standard ESM:** getCartsItems hierarchy, ESM_getRootItem, ESM_GetChildLineItems, ESM_getRelatedProducts.
- **Built:** One call returning the bundle, add-ons, auto-add / exclude effects and Relies On links.
- **Reasoning:** The bundle view needs structure and rule effects together; one read was faster than several calls.
- **Evidence:** —
- **Risk:** Reads catalog metadata directly.
- **Decision:** Replace – Use getCartsItems and ESM_getRelatedProducts where they return the same.
- **Proof:** —

### R-09 Applied promotions

- **Standard ESM:** CPQ_GetPromotionsAppliedToCart.
- **Built:** Reads the promotion details shown under View Details.
- **Reasoning:** Needed the same fields ESM shows; the query was quicker to write.
- **Evidence:** —
- **Risk:** Low.
- **Decision:** Replace – Switch to CPQ_GetPromotionsAppliedToCart.
- **Proof:** —

### R-10 Repricing large quotes from the screen

- **Standard ESM:** ESM_PriceLineItems / ESM_ExecuteBulkPriceLineItems (background, with job status); MultiService_RunCartPricing.
- **Built:** Calls ESM’s priceCart in chunks with a cursor, driven from the browser, with progress.
- **Reasoning:** Repricing 185+ lines after a discount change in one call timed out. Chunking from the screen showed progress and avoided the timeout.
- **Evidence:** Timeouts during build.
- **Risk:** Stops if the tab is closed.
- **Decision:** Replace – Use ESM’s background bulk pricing and poll its job status.
- **Proof:** No screen-driven pricing loop.

### R-11 Rules run in up to three passes; settings staged until Save

- **Standard ESM:** putCartItems / putItemAttributes per change.
- **Built:** Settings without a rule make no call until Save (one putCartItems with pricing). Settings with a rule call putCartItems without pricing (validate only), repeated up to three times while chained rules keep changing other lines.
- **Reasoning:** The BT rules are product-relationship (“Modify Attributes”) rules, which run only on putCartItems with validation; putItemAttributes returned “No attributes to be modified”. One pass does not settle chained rules. Staging no-rule settings saves a call per change.
- **Evidence:** Measured and tested on BT Net Managed.
- **Risk:** Low; all evaluation is ESM’s.
- **Decision:** Keep – Keep. Also switch Has Rule off for the 23 settings that drive no rule (a catalog change).
- **Proof:** —

### R-12 Cart templates list

- **Standard ESM:** searchSalesConfigTemplate.
- **Built:** Reads approved SalesConfigTemplate records directly.
- **Reasoning:** ESM’s own guidance is to read approved templates directly, because the managed search does not reliably filter on non-name fields. Applying a template uses the standard action.
- **Evidence:** Platform guidance for templates.
- **Risk:** Low.
- **Decision:** Keep – Keep.
- **Proof:** —

### R-13 Orders, suborders and order preview

- **Standard ESM:** b2bExpress_getAllSuborders, b2bExpress_getAllSubOrderIds, ESM_getMasterOrder, b2bExpress_subOrderConfigData.
- **Built:** Filters and facets across hundreds of suborders, with settings shown with their labels.
- **Reasoning:** Filtering and counting across hundreds of suborders in one view.
- **Evidence:** —
- **Risk:** Low (read only).
- **Decision:** Keep – Keep, or use b2bExpress_getAllSuborders for the list.
- **Proof:** —

### R-14 Customer view

- **Standard ESM:** GET /v2/cpq/assets/accounts/{id}; b2bExpress_getAssetsFromAccount; ESM_GetAllAssets.
- **Built:** Installed assets, other quotes and orders, matched to this quote’s locations by service account or street and postcode.
- **Reasoning:** ESM returns assets per account; matching them to the quote’s locations is new.
- **Evidence:** —
- **Risk:** Low.
- **Decision:** Keep – Read assets with ESM_GetAllAssets; keep the matching.
- **Proof:** —

### R-15 Address and access check

- **Standard ESM:** ESM_AddressValidation (reads order members only); ESM_checkServiceQualificationV2.
- **Built:** Calls ESM_AddressValidation and then ESMIntentQualifySites, an action that exists in esm264 but is not part of the repository.
- **Reasoning:** ESM_AddressValidation reads order members, so quote locations also need the org’s access check.
- **Evidence:** Procedure definition in esm264.
- **Risk:** BT will not have ESMIntentQualifySites: the code depends on an org-specific action.
- **Decision:** Keep – Document the dependency; BT connects its own access-check service.
- **Proof:** —

### R-16 BT-specific code

- **Standard ESM:** —
- **Built:** One warning uses hard-coded families to flag two configurations adding access products to the same locations; a “needs fibre” rule is defined but not used.
- **Reasoning:** Quick demo safeguard.
- **Evidence:** Code review.
- **Risk:** Hard-coded values.
- **Decision:** Remove – Move family names to configuration; delete the unused rule.
- **Proof:** No BT values in code.

### R-17 Unused price estimates and old bundle editor

- **Standard ESM:** —
- **Built:** An estimate of prices for new working-cart lines and an older editor. Neither is called; every price shown comes from ESM.
- **Reasoning:** Left over from earlier iterations.
- **Evidence:** Code review.
- **Risk:** Confusion during review.
- **Decision:** Remove – Delete.
- **Proof:** —

### R-18 Eligibility gate before applying a working cart

- **Standard ESM:** AddQMQGToWC_CopyToEQ (does not check the eligibility matrix).
- **Built:** Before the standard apply, the Bulk Eligibility API returns the locations ESM's matrix rejects for the cart's products; they are left out (group apply becomes location apply when a group holds them) and the result says how many and why.
- **Reasoning:** Tested in esm264 on a throwaway quote: ESM's standard apply put a fibre-only product (BT_BB_500_ENHANCED) on a copper location. Without a gate the eligibility check in Add products would only be advisory.
- **Evidence:** Enforcement test 14 Nov: both locations received the product.
- **Risk:** Group lines become location lines when a group holds ineligible locations.
- **Decision:** Extension – Keep; raise matrix enforcement at apply with ESM Product.
- **Proof:** Applying a fibre-only offer to a group with copper sites leaves those sites out, with the reason shown.

### R-19 Generic wording matcher for documents

- **Standard ESM:** No ESM API reads customer documents or maps free wording to offers.
- **Built:** Matches a customer's wording to the quote's own catalog (offer words, family, catalog, speeds as numbers) and to each offer's allowed setting values; customer phrases are configuration records; postcodes checked per country; an offer is picked only when it covers all the wording.
- **Reasoning:** Replaces the first version's BT-specific word list and UK-only postcode check, so documents from any customer, catalog and country work.
- **Evidence:** Northgate regression set matches the demo guide; generic files (US branches, EU semicolon CSV, list without names, hotel RFP) planned correctly; 37/37 coworker tests.
- **Risk:** Low; it only proposes, the user confirms every choice and ESM prices.
- **Decision:** Keep – Keep; customers add their phrases as configuration.
- **Proof:** Contract test and generic test pack in data/test-documents.

### N-01 React UI bundles

- **Standard ESM:** ESM LWC / OmniScript screens.
- **Built:** The new screens: start, locations, Add products, working cart, Summary, discounts, orders, customer.
- **Reasoning:** The purpose of the prototype: a new experience on top of ESM.
- **Evidence:** —
- **Risk:** Accessibility checks were mocked (BT feedback).
- **Decision:** Keep – Real accessibility testing.
- **Proof:** —

### N-02 Apex REST services

- **Standard ESM:** —
- **Built:** Thin services for the screens: calls to ESM plus the reads above. All with sharing, running as the user.
- **Reasoning:** ESM APIs work on one cart or record set at a time; the screens need whole-quote views.
- **Evidence:** —
- **Risk:** The service layer BT asked about.
- **Decision:** Keep – Limit to calls to ESM and reads once D-01…D-09 are done.
- **Proof:** —

### N-03 Coworker agent and actions

- **Standard ESM:** Agentforce standard actions (none used).
- **Built:** Router and 4 subagents; every action is custom Apex. All changes are proposals the user applies; all ESM changes run through ESM routes, except D-06…D-08 and the discount writes of D-01.
- **Reasoning:** No standard Agentforce actions exist for ESM operations.
- **Evidence:** —
- **Risk:** Same direct-write items as the screens.
- **Decision:** Keep – —
- **Proof:** —

### N-04 Coworker runtime

- **Standard ESM:** —
- **Built:** Short-term memory, background jobs, configurable checks.
- **Reasoning:** Needed to run long steps without timeouts and to keep the conversation.
- **Evidence:** —
- **Risk:** Low.
- **Decision:** Keep – —
- **Proof:** —

### N-05 Document reading

- **Standard ESM:** —
- **Built:** Reads a customer’s site schedule, matches products to the catalog, and keeps exact sheet / row / page references.
- **Reasoning:** New capability.
- **Evidence:** —
- **Risk:** Uses the catalog read R-01.
- **Decision:** Keep – Switch to the standard product list with R-01.
- **Proof:** —

### D-10 Agentic Workspace: Undo of a new deal

- **Standard ESM:** ESM creates an Enterprise Quote (B2BCmexCreateQuoteInvocable) but has no action that removes one.
- **Built:** Undo of "Start a deal" deletes the quote the workspace has just created, which has no lines yet, and its opportunity only when the deal created it and no other quote uses it.
- **Risk:** Low: it only ever removes what the same change created moments before; any quote with lines or other quotes on the opportunity is left alone.

### D-11 Agentic Workspace: site survey results on the location

- **Standard ESM:** ESM's site check (checkServiceQualification, V2) writes the supplier's answer into the location's access field.
- **Built:** A site survey recorded in the workspace is kept on the location (ESM_Survey_Access__c, ESM_Surveyed_On__c, ESM_Survey_Ref__c). One rule (EsmSiteSurvey.keep), also run as a step of ESM's own site check, keeps a recent survey's access in the access field. Undo restores the earlier survey and access.
- **Risk:** Medium: a recent survey wins over the supplier's answer for the survey's validity (90 days by default), which is the agreed behaviour.

### N-06 Agentic Workspace records

- **Built:** The workspace saves only its own records: prepared changes, saved views and their sharing, workflows and tasks, learned words and activity events. Changes to the quote itself go through ESM's operations.

