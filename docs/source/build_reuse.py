"""ESM_Reuse_and_Direct_Writes.docx: every ESM procedure, handler, Cart API and action the prototype uses, and each place it writes ESM records directly, with the standard alternative found in esm264."""
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

NAVY = RGBColor(0x00, 0x1E, 0x5B); BLUE = RGBColor(0x01, 0x76, 0xD3); GREY = RGBColor(0x5C, 0x5C, 0x5C)
HERE = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/codebase-doc/'
doc = Document()
st = doc.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
for lvl, size in ((1, 15), (2, 12.5), (3, 11)):
    h = doc.styles[f'Heading {lvl}']; h.font.name = 'Calibri'; h.font.size = Pt(size); h.font.color.rgb = NAVY; h.font.bold = True
sec = doc.sections[0]
sec.orientation = WD_ORIENT.LANDSCAPE
from docx.shared import Inches
sec.page_width, sec.page_height = Inches(11), Inches(8.5)
sec.left_margin = sec.right_margin = Cm(1.6); sec.top_margin = sec.bottom_margin = Cm(1.5)
FULL = 24.7

def shade(cell, hex_):
    tcPr = cell._tc.get_or_add_tcPr(); s = OxmlElement('w:shd')
    s.set(qn('w:val'), 'clear'); s.set(qn('w:color'), 'auto'); s.set(qn('w:fill'), hex_); tcPr.append(s)

def p(text, bold=False, size=None, color=None, italic=False, after=4):
    para = doc.add_paragraph(); r = para.add_run(text); r.bold = bold; r.italic = italic
    if size: r.font.size = Pt(size)
    if color: r.font.color.rgb = color
    para.paragraph_format.space_after = Pt(after); return para

def bullet(text, lead=None):
    para = doc.add_paragraph(style='List Bullet')
    if lead: r = para.add_run(lead); r.bold = True
    para.add_run(text); para.paragraph_format.space_after = Pt(1)

def table(headers, rows, widths, font=8.5, first_bold=True):
    t = doc.add_table(rows=1, cols=len(headers)); t.style = 'Table Grid'; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    lay = OxmlElement('w:tblLayout'); lay.set(qn('w:type'), 'fixed'); t._tbl.tblPr.append(lay)
    tot = sum(widths); ws = [Cm(FULL * w / tot) for w in widths]
    for i, h in enumerate(headers):
        c = t.rows[0].cells[i]; c.text = ''; r = c.paragraphs[0].add_run(h); r.bold = True; r.font.size = Pt(font); r.font.color.rgb = RGBColor(255, 255, 255); shade(c, '001E5B')
    for ri, row in enumerate(rows):
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cells[i].text = ''; r = cells[i].paragraphs[0].add_run(str(v)); r.font.size = Pt(font); r.bold = first_bold and i == 0
            if ri % 2: shade(cells[i], 'EEF5FD')
    for i, w in enumerate(ws): t.columns[i].width = w
    for row in t.rows:
        for i, w in enumerate(ws): row.cells[i].width = w
    doc.add_paragraph().paragraph_format.space_after = Pt(1)

# ------------------------------------------------------------------ cover and summary
p('BT BUSINESS × SALESFORCE', bold=True, size=9.5, color=BLUE, after=1)
p('ESM New Experience – what it reuses from ESM, and where it does not', bold=True, size=20, color=NAVY, after=1)
p('Every ESM integration procedure, CPQ handler method, standard Cart API and invocable action the prototype calls, in detail, and every place it writes ESM records directly, with the standard ESM / CME alternative found in the esm264 org and a plan to move to it. Prepared for the follow-up on BT’s concerns: reuse of existing IPs versus a new service layer, data-model rules, and governance.', size=10.5, color=GREY, after=8)
p('Sources: the esm-new-experience repository (what installs) and the esm264 org (Vlocity CMT 900.665, Winter ’27). Procedure internals were read from the active Integration Procedure definitions in the org. Revised 15 November 2026 after the remediation build: every change in section 8 has been made, deployed to esm264 and tested; the tables show the code as it is now.', italic=True, size=9, color=GREY, after=8)

doc.add_heading('1. Summary', 1)
table(['Measure', 'Count', 'Notes'], [
    ['ESM integration procedures called directly', '22', 'Working cart and edits: create_WorkingCart, AddQMQGToWC_CopyToEQ (+Batch), CloneSalesQToWC_Discounts, CloneModifyTo_SalesQLIs, b2bExpress_updateQuantityAndReprice (group quantity), ESM_DeleteCart, ESM_BulkDeleteQuoteLineItems. Links: ESM_LinkProducts, ESM_DelinkRelatedItemFromCart. Groups and sites: create_NewGroupAssignMembers, AddMem_ToQG, Remove_QuoteGroup, b2bExpress_DeleteMembers, ESM_AddressValidation. Promotions: CPQ_GetPromotionsAppliedToCart, ESM_DeleteAppliedPromotions. Pricing: ESM_ExecuteBulkPriceLineItems (as a step of ESM’s background job). Orders: b2bExpress_SalesOrder, b2bExpress_SubmitSubOrder, b2bExpress_BulkSubmitSubOrdersExecuteProcess and b2bExpress_BulkSubmitSubOrdersAsyncJobFinish (steps of ESM’s background job).'],
    ['ESM handler methods called from Apex', '8', 'CpqAppHandler getCartsDiscounts, postCartsDiscounts (templates and custom discounts), deleteCartDiscount, priceCart, getCartsItems (bundle structure), searchSalesConfigTemplate, applySalesConfigTemplate; VOIAsyncProcess.startAsyncJob (background bulk pricing).'],
    ['Standard Cart API (v2) resources', '6', 'items, items/{id}/itemattributes, items/{id}/pricing, price, promotions, plus the cart record’s own actions (deleteitem, cloneitem) – about 25 client functions.'],
    ['Packaged invocable actions', '8 + 1', 'CpqCartGetOffers (catalog), CpqCartAddProduct, CpqCartUpdateProductAttributes, CpqCartAddPromotion, SalesConfigTemplateApply, B2BCmexCreateQuote, B2BCmexCreateQuoteMembers, B2BCmexAsyncJobStatus; plus the org’s ESMIntentQualifySites (access check).'],
    ['DataRaptors', '0 direct, 25+ indirect', 'Not called by the prototype; they run inside the ESM procedures above.'],
    ['Pricing, rules, eligibility, approvals', 'ESM', 'No price is calculated by the prototype. Eligibility is read from ESM’s own product eligibility matrix through one bulk read (the Bulk Eligibility API) and enforced before a working cart is applied. The approval hold for custom discounts is the one agreed custom solution (section 6d).'],
    ['New custom code', '3 REST services', 'EsmCartApi, EsmQuoteSetup and the coworker’s EsmCoworkerApi: read and aggregate (paged lists, facets, totals across locations, price steps, settings, bulk eligibility). That is the genuinely new service layer.'],
    ['Direct writes to ESM records in the org', '2 areas', 'Custom quote discounts held for approval (accepted custom solution, D-01), and removing the replaced lines after Edit (D-09, accepted 16 Nov: ESM\'s own edit save fails in this org before its delete). Everything else that was written directly now goes through ESM (section 6). The pipeline check counts 31 writes: 13 on the app’s own records, 7 in unit-test stand-ins, 9 in D-01 and 2 in D-09.'],
], [5.5, 2.0, 17.2], font=9)
p('Bottom line for BT: the prototype runs on ESM, not around it. Every price, rule, eligibility result, cart operation, location and group change, apply-to-locations and final order goes through standard ESM. The one place that still writes ESM records directly is the approval hold for custom discounts, an agreed custom solution because ESM prices a discount as soon as it exists.', bold=True, size=10, color=NAVY)

# ------------------------------------------------------------------ channels
doc.add_heading('2. The three ways the prototype talks to ESM', 1)
table(['Channel', 'Path', 'Called from', 'Used for'], [
    ['Integration procedures (REST)', '/services/apexrest/vlocity_cmt/v1/integrationprocedure/{Type_SubType}', 'Browser (api/esmCart.ts) and Apex (IntegrationProcedureService.runIntegrationService)', 'Working-cart lifecycle, apply to quote, edit lines, links, quote groups, address check, final orders'],
    ['Standard Cart APIs v2 (REST)', '/services/apexrest/vlocity_cmt/v2/cpq/carts/{cartId}/…', 'Browser (api/esmCart.ts)', 'Add items, settings and rules, pricing, price adjustments, promotions, bundle children, quantities, delete and clone'],
    ['ESM Apex (handler and invocables)', 'vlocity_cmt.CpqAppHandler methods; Invocable.Action for packaged actions', 'Apex (EsmCartApi, EsmQuoteSetup, coworker EsmCwEsm)', 'Discounts, pricing, coworker cart operations, location creation, async job status'],
], [4.2, 7.0, 6.5, 7.0], font=9)

# ------------------------------------------------------------------ IPs
doc.add_heading('3. Integration procedures used – what each one does inside', 1)
p('Steps as defined in the org (handler = vlocity_cmt B2BCmexAppHandler / CpqAppHandler remote actions; DR = DataRaptor).', size=9, color=GREY)
table(['Procedure', 'What it does (steps in the org)', 'Where the prototype uses it', 'Why'], [
    ['create_WorkingCart', 'getObjectDetails → GetRecordTypeId (DR) → createWorkingCart (handler) → cloneSalesQDisToWCartDis (copies the quote’s discounts into the cart)', 'Add products, Working cart: api.createWorkingCart; coworker EsmCwEsm (PrepareCart, PrepareTemplate, document plans)', 'The standard way to open a working cart on an Enterprise Quote; quote discounts come along'],
    ['AddQMQGToWC_CopyToEQ', 'AddQMQGToWC_ContextMapping (IP) → cloneQliFromWCToEC (handler): copies the cart’s root lines to the chosen quote groups / locations', 'Working cart “Apply to N locations”: api.applyToQuote; coworker Apply', 'Standard apply-to-locations'],
    ['AddQMQGToWC_CopyToEQBatch', 'Same mapping → cloneMembersFromWCToSCBatchCallLarge (batch Apex)', 'Apply to large targets (above about 200 locations); document plans', 'Standard batch path for large quotes'],
    ['CloneSalesQToWC_Discounts', 'GetRootItemIdsFromItem (DR) → CloneSalesQLIs_ToGCartQLIs (IP: cloneSalesQToGCart) → UpdateWorkingCartName (DR) → GetQuoteLineItemIds (DR) → cloneSalesQDisToWCartDis → GetQuoteGroupSizeFromCartItem (DR) → if group: GetAllRootLineItemsByQuote, DivideQuantityForLineItem (DR), runCartValidation (reprice)', 'Summary “Edit in working cart”: api.openForEdit', 'Standard edit of existing quote lines, with their discounts'],
    ['CloneModifyTo_SalesQLIs', 'GetQuoteLineItemIds (DR) → reNumberQuote → cloneGCToSalesQLI → DeleteSalesQRootItem (delete) → cloneWCartDisToSalesQDis → UpdateQPRAfterBPricing → DeleteGroupCart (delete)', 'Working cart Save after Edit: api.saveEdit', 'Standard write-back of edited lines'],
    ['create_NewGroupAssignMembers', 'GetGroupSize (DR) → ESMCreateQuoteGroup (DR) → UpdateMemberWithQG (DR) → ESMGetGroupDetailsWithRootItems (DR) → if offers exist: cloneSalesQToGCart, GetAllRootLineItemsByQuote, UpdateLineItemsQuantity (DR), runCartValidation, cloneMembersFromWCToSC, postAddToMembers', 'Location tab “Save as quote group”: api.createGroup', 'Standard new group with members, including the group’s offers'],
    ['ESM_LinkProducts', 'linkProducts (handler)', 'Working cart Relies On links: api.linkProducts', 'Standard product links'],
    ['ESM_DelinkRelatedItemFromCart', 'DeletelinkItem (delete action)', 'Working cart remove link: api.delink', 'Standard unlink'],
    ['ESM_AddressValidation', 'ESMGetOrderMemberAddresses (DR Turbo) → loop → ESMTransformAddressValidation (DR) → TMF REST call → ESMUpdateOrderMembersAddress (DR)', 'Add sites (EsmQuoteSetup.addMembers); coworker document plans', 'ESM’s address check (note: it reads order members, so quote sites also get the org’s ESMIntentQualifySites)'],
    ['AddMem_ToQG', 'validate → GetGroupSize → UpdateMemberWithQG (DR) → when the group has offers: clone them to the new members, UpdateLineItemsQuantity, runCartValidation, postAddToMembers', 'Add sites into an existing quote group (EsmQuoteSetup.assignGroups); coworker document plans', 'Standard add-to-group, including the group’s offers and member count'],
    ['Remove_QuoteGroup', 'Removes a quote group', 'Coworker Undo of a new group', 'Standard group removal'],
    ['b2bExpress_DeleteMembers', 'RemoveMemberFromGroup (IP, when in a group) → DeleteMembers (delete action on MemberIds|1: the first member only)', 'Coworker Undo of the locations a plan created', 'Standard member delete; called once per location because it removes only the first member it is given'],
    ['ESM_BulkDeleteQuoteLineItems', 'Background job deleting root lines and their children', 'Edit clean-up (EsmCartApi.finishEdit), coworker Undo and replace', 'Standard line removal'],
    ['ESM_DeleteCart', 'Deletes a working cart', 'Edit / Cancel clean-up', 'Standard cart removal'],
    ['CPQ_GetPromotionsAppliedToCart', 'Applied promotions of a cart, with ESM’s own remove action per record', 'Working cart promotion details, quote context, promotion estimates', 'Standard read of applied promotions (ESM leaves out records whose promotion no longer exists)'],
    ['ESM_DeleteAppliedPromotions', 'Removes an applied promotion (as a whole) and reprices', 'Coworker: before removing its own lines', 'Standard promotion removal'],
    ['ESM_ExecuteBulkPriceLineItems (job step)', 'bulkPriceLineItems (B2BCmexAppHandler) for the items of a background job; started with VOIAsyncProcess.startAsyncJob, items = root asset reference ids', 'Repricing quotes with more than 20 root lines (EsmCartApi.startReprice), coworker repricing', 'ESM’s background bulk pricing, as ESM’s own bulk configuration uses it; status read from AsyncProcess'],
    ['b2bExpress_updateQuantityAndReprice', 'GetAllRootLineItemsByQuote (DR) → updateQLIsQuantity (DR, every root line of the cart) → runCartValidation (reprice)', 'Before each copy to a quote group (cart quantity = the group’s locations) and before saving an edited group line', 'Standard: a group line carries one unit per location; ESM later splits it into one suborder per location'],
    ['b2bExpress_SubmitSubOrder', 'createAccountDiscounts → canSubmitOrder → checkout (CPQ) or decompose (OM) → assetizeProductRelationships', 'Orders tab: Submit order on one suborder (EsmQuoteSetup.submitSuborders)', 'Standard Submit Order; fails in esm264 in the org’s auto-assetize handler (section 9)'],
    ['b2bExpress_BulkSubmitSubOrdersExecuteProcess', 'Same steps per suborder, run by ESM’s background job (VOIAsyncProcess), with b2bExpress_BulkSubmitSubOrdersAsyncJobFinish', 'Orders tab: Submit N ready', 'Standard bulk submit of suborders that are Ready To Submit'],
    ['b2bExpress_SalesOrder', 'GetMasterOrderDetails (DR) → GetRecordTypesForOrders (DR) → createCart (master order) → GetIndependentQuoteLineItems (DR) → b2bExpress_CreateSubOrder (IP: checkout per location, UpdateSubOrder DR) → createSubOrderEvent / …ForNonMemberItems → ESM_UpdateObjectStatus', 'Create Final Orders: EsmQuoteSetup.createFinalOrders', 'Standard final orders: primary order and suborders'],
], [4.0, 9.8, 6.4, 4.5], font=8)

# ------------------------------------------------------------------ Cart API
doc.add_heading('4. Standard Cart APIs v2 – every call', 1)
table(['Resource and verb', 'Client functions (api/esmCart.ts)', 'Screen'], [
    ['POST /carts/{id}/items', 'addToCart, addChild', 'Add products; working cart add-ons and bundle children'],
    ['GET /carts/{id}/items?id={lineId}', 'getAttributes, bundleRecord', 'Working cart Configure; bundle view'],
    ['PUT /carts/{id}/items', 'setAttributes, applyRules, saveAttributes, applyBundleRules, setQuantity', 'Working cart settings (rules run in ESM), quantities'],
    ['PUT /carts/{id}/items/{lineId}/itemattributes', 'checkRules', 'Settings marked “has rule”: rules only, no pricing'],
    ['POST /carts/{id}/items/{lineId}/pricing', 'adjustPrice', 'Adjust Price: percentage, amount or override; monthly or one-time'],
    ['DELETE /carts/{id}/items/{lineId}/pricing/{adjId}', 'removeAdjustment', 'Remove a manual adjustment'],
    ['GET /carts/{id}/price?price=true[&validate=true]', 'priceCart (and after add, remove, clone, promotion changes)', 'Pricing and validation'],
    ['POST / DELETE /carts/{id}/promotions', 'applyPromotion, removePromotion', 'Promotions in Add products and the working cart'],
    ['Cart record actions deleteitem, cloneitem', 'removeLine, cloneLine', 'Working cart remove / copy line (the API’s own action links)'],
    ['GET /carts/{id}/items?pagesize=50', 'cartLineIds', 'Line ids of a cart'],
], [7.0, 9.0, 8.7], font=9)

# ------------------------------------------------------------------ handler + invocables
doc.add_heading('5. ESM handler methods and invocable actions called from Apex', 1)
table(['ESM method / action', 'What it is', 'Where used', 'Why'], [
    ['CpqAppHandler.getCartsDiscounts', 'Lists a cart’s discounts (same as CPQ_GetDiscount)', 'EsmCartApi discounts', 'Discounts panel'],
    ['CpqAppHandler.postCartsDiscounts', 'Applies a template discount, or creates a custom discount (same as CPQ_ApplyDiscount)', 'EsmCartApi createDiscount (templates); createCustomThroughEsm (custom discounts without the approval hold)', 'Standard discount creation; the custom request is the one ESM’s Create Custom Discount screen sends'],
    ['CpqAppHandler.deleteCartDiscount', 'Removes a discount (same as ESM_DeleteCartDiscount)', 'EsmCartApi removeDiscount, syncDiscounts', 'Standard removal and repricing'],
    ['CpqAppHandler.priceCart', 'Prices a cart', 'EsmCartApi.startReprice for carts of up to 20 root lines', 'One standard call for small carts'],
    ['CpqAppHandler.getCartsItems', 'A line with its hierarchy: child lines and child products not yet added, with limits', 'EsmCartApi.bundleStructure (bundle view)', 'Standard bundle structure; read once per bundle and session'],
    ['CpqAppHandler searchSalesConfigTemplate / applySalesConfigTemplate', 'Cart templates', 'EsmCartApi templates', 'Cart Templates tab'],
    ['VOIAsyncProcess.startAsyncJob', 'Starts an ESM background job', 'EsmCartApi.startReprice (bulk pricing)', 'ESM’s background bulk pricing for large quotes'],
    ['CpqCartGetOffersInvocable', 'The offers ESM shows for a cart', 'EsmCartApi catalog', 'Which products appear in Add products'],
    ['CpqCartAddProductInvocable', 'Adds a product to a cart', 'Coworker EsmCwEsm.addProduct', 'Coworker-prepared carts'],
    ['CpqCartUpdateProductAttributesInvocable', 'Sets a setting; rules run', 'Coworker EsmCwEsm.setAttribute', 'Coworker-prepared settings'],
    ['CpqCartAddPromotionInvocable', 'Applies a promotion', 'Coworker EsmCwEsm.applyPromotion; re-applying a shared promotion after the coworker’s lines are removed', 'Coworker promotions'],
    ['SalesConfigTemplateApplyInvocable', 'Applies a cart template', 'Coworker EsmCwEsm.applyTemplate', 'Coworker templates'],
    ['B2BCmexCreateQuoteInvocable', 'Creates an Enterprise Quote (and opportunity) with ESM’s cart set-up', 'EsmQuoteSetup.createQuote', 'Start page Create Enterprise Quote (about 23 s, ESM’s set-up)'],
    ['B2BCmexCreateQuoteMembersInvocable', 'Creates quote members with ESM’s duplicate check', 'EsmQuoteSetup.addMembers; coworker document plans', 'Standard location creation; the customer’s site name is passed in Title, which ESM keeps'],
    ['B2BCmexAsyncJobStatusInvocable', 'Status of ESM async jobs', 'Coworker apply steps', 'Waits for ESM background work'],
    ['ESMIntentQualifySites (org action)', 'Address and access check for quote sites', 'addMembers, eligibility checks, plans', 'ESM_AddressValidation covers order members only'],
], [6.4, 6.0, 6.6, 5.7], font=9)

# ------------------------------------------------------------------ direct writes
doc.add_heading('6. Where custom code wrote ESM records directly – and what it does now', 1)
p('All areas found in the first review were worked through on 14–17 November. Most now go through ESM; two are kept as agreed custom solutions: the approval hold for custom discounts (D-01) and the clean-up after an edit while ESM’s own edit save fails in this org (D-09, reopened 16 Nov). Everything runs as the user with sharing.', size=9.5, color=GREY)
table(['Area', 'What it did before', 'What it does now (deployed, tested in esm264)', 'ESM route used', 'Status'], [
    ['1 Custom quote discounts',
     'Inserted QuoteDiscount, QuoteDiscountPricing and QuoteDiscountItem directly; the value parked in the Description until approval.',
     'A custom discount that needs approval is still created by the app with no pricing row, so no price moves; on approval the pricing row is added and ESM reprices. Since 17 Nov applying it also covers the quote’s open working carts (a held copy the cart took gets its pricing row; a cart opened before the discount existed gets it, created by ESM for all eligible lines), and the cart is repriced. Without the approval hold, a custom discount on every eligible line is created by ESM itself.',
     'CpqAppHandler.postCartsDiscounts with the request captured from ESM’s Create Custom Discount screen (tested: 7.00 one-time → OT_STD_PRC_ADJ_ABS −7; 3% recurring → REC_MNTH_STD_PRC_ADJ_PCT −3); deleteCartDiscount for removal.',
     'Accepted custom solution (D-01): ESM prices a discount as soon as it exists, so it cannot hold one unpriced until approval. Chosen-product discounts also stay on the custom path. Raise “hold until approved” with ESM Product.'],
    ['2 Create Enterprise Quote',
     'Inserted the Opportunity and the Quote directly.',
     'ESM creates the quote (and the opportunity when new) with its cart set-up; the error output and the quote’s existence are checked.',
     'B2BCmexCreateQuoteInvocable.',
     'Resolved (D-03). About 23 s instead of 2 s: ESM’s set-up.'],
    ['3 Quote groups and member counts',
     'Inserted QuoteGroup records, wrote QuoteGroupId and MemberCount directly.',
     'New groups and new members of existing groups go through ESM, which also keeps the member counts and gives new members the group’s offers.',
     'create_NewGroupAssignMembers, AddMem_ToQG.',
     'Resolved (D-04).'],
    ['4 Tidy-up after location creation',
     'Renamed locations back to the names given and deleted copies ESM created for the same address.',
     'ESM finds duplicates on street and postcode. The customer’s site name is passed to ESM in Title, which both ESM create routes keep while naming the location after its street; screens, searches and pasted lists use Title. No update or delete on locations.',
     'B2BCmexCreateQuoteMembersInvocable (and ESM_UploadMembers, tested); b2bExpress_DeleteMembers for removal (one location per call).',
     'Resolved (D-05, D-06, D-07).'],
    ['5 Clean-up after Edit / Cancel',
     'Deleted replaced root lines and the working cart directly when the standard procedure stopped early.',
     'ESM’s CloneModifyTo_SalesQLIs fails in esm264 after copying and before its own delete, and its copy keeps the original’s references, so ESM’s bulk delete (by reference) removed both (tested 16 Nov). The replaced records, captured before the copy, are deleted by record once ESM’s copy is on the quote; the group quantity, the cart’s adjustments and the quote discounts are restored through ESM.',
     'b2bExpress_updateQuantityAndReprice before the copy; ESM_DeleteCart; Cart API price adjustment; ESM background bulk pricing.',
     'Reopened and accepted (D-09, 16 Nov): direct delete of the replaced records only, until ESM’s procedure completes.'],
    ['6 Coworker promotion clean-up',
     'Deleted the coworker’s own promotion items directly before removing its lines, when the promotion was shared with other lines.',
     'Every applied promotion on those lines is removed through ESM; one that also covered other lines is applied again through ESM once the lines are gone, so ESM puts it back on the remaining eligible lines (tested: the remaining line back to 62.01).',
     'ESM_DeleteAppliedPromotions, CpqCartAddPromotionInvocable.',
     'Resolved (D-08). ESM decides again which lines qualify when the promotion is re-applied.'],
], [3.0, 4.6, 6.6, 5.2, 5.3], font=7.5)
p('Test-only paths (not used in the org): in Apex unit tests, location creation, group assignment and Create Final Orders use stand-ins that insert the records ESM would create, because the packaged ESM actions cannot run in unit tests. In the org these always go through ESM. The pipeline check fails on any write to ESM data that is not one of these and has no ESM-DEVIATION marker.', size=9, italic=True, color=GREY)


# ------------------------------------------------------------------ custom reads and logic
doc.add_heading('6b. Custom logic and reads compared with existing ESM APIs', 1)
p('These do not write ESM data. Where an ESM read returns the same, the prototype now uses it; what remains custom is the cross-quote view no ESM API offers.', size=9.5, color=GREY)
table(['Area', 'Now', 'ESM API used / compared', 'Why it is this way', 'Status'], [
    ['Eligibility per location', 'Bulk Eligibility API (EsmEligibility): reads ESM’s enabled product eligibility matrix (CPQ setting B2BCmexEligibilityMatrixName) and evaluates it once per distinct location context; enforced before a working cart is applied, where locations ESM’s matrix rejects are left out.', 'ESM’s own evaluator (ESMCustomMatrixEligibilityImpl, B2BCmexAppHandler) is not callable from outside the package; EligibilityMatrixAction returns only pass/fail and needs a DataRaptor context.', '1,240 locations in 0.1–0.3 s server time (20 contexts). ESM’s standard apply does not check the matrix (a fibre-only offer was put on a copper site in a test).', 'Kept as an extension (R-02, R-18) with a contract test that fails if the matrix gets a rule form the API cannot evaluate. Ask ESM Product for a bulk eligibility API.'],
    ['Discount preview', 'EsmCartApi.previewDiscount: list price × quantity × locations, before anything is saved.', 'No preview API; the standard path is postCartsDiscounts then pricing.', 'To show the effect before the user commits.', 'Kept; labelled “would take off”; never used for totals.'],
    ['Summary lines, facets and totals', 'getSummaryLines / getSummaryFacets / getRootItems: one page of root lines with search, filters, counts and totals across all locations.', 'getCartsItems, ESM_getCartItemsByView, CPQ_GetCartSummary, CPQ_GetCartLineItemPrices.', 'No ESM API returns this across 1,240 locations; the standard Summary is what BT called slow.', 'Kept as the read service; reads ESM’s pricing log, so it needs an upgrade test.'],
    ['Location list, facets, select all', 'getMemberList / getMemberListIds / getMemberFacets; the location name shown is Title when set (the customer’s site name), else Name.', 'getAll_members, ESM_GetQuoteMembers, MultiSite_GetGroupMembers, ESM_SelectAllMembers.', 'Search across fields, pasted lists, counts per filter, selecting thousands at once.', 'Kept (read only).'],
    ['Catalog (which products appear)', 'The offers ESM shows for the quote (CpqCartGetOffersInvocable); list prices added from the price list; cached 15 minutes in the browser.', 'CpqCartGetOffersInvocable (used).', 'ESM decides visibility (60 offers for the Northgate quote, 1 price-list product hidden by ESM).', 'Resolved (R-01).'],
    ['Bundle structure', 'ESM getCartsItems: the bundle’s lines and the child products allowed, with min/max and price book entries; read once per bundle and session (2.4 s warm). Auto-add / exclude reasons and Relies On definitions are read from the catalog.', 'getCartsItems (used); ESM_getRelatedProducts returns a line’s related assets, not rule reasons.', 'Same 11 entries, limits and prices as the old read for BT Net Managed.', 'Resolved (R-08); the rule-reason read stays, no ESM read returns it.'],
    ['Applied promotions', 'CPQ_GetPromotionsAppliedToCart; the promotion’s code, validity and duration from the catalog.', 'CPQ_GetPromotionsAppliedToCart (used).', 'ESM returns the applied record and its remove action, not the definition fields.', 'Resolved (R-09).'],
    ['Repricing large quotes', 'Up to 20 root lines: one priceCart. More: ESM’s background bulk pricing, followed by the screen; it carries on if the screen is closed.', 'VOIAsyncProcess + ESM_ExecuteBulkPriceLineItems (used).', '170 lines priced in about 3.5 minutes (ESM’s queue); slower than the old screen loop but on the server.', 'Resolved (R-10).'],
    ['Orders, suborder detail, order preview', 'EsmQuoteSetup.orders / suborder / orderPreview with filters, facets and labelled settings.', 'b2bExpress_getAllSuborders, ESM_getMasterOrder, b2bExpress_subOrderConfigData.', 'Filters and facets across hundreds of suborders.', 'Kept (read only).'],
    ['Customer view', 'EsmQuoteSetup.account: assets, quotes and orders matched to this quote’s locations.', 'GET /v2/cpq/assets/accounts/{id}, ESM_GetAllAssets.', 'Matching installed assets to the quote’s locations.', 'Kept (read only).'],
], [3.0, 6.2, 5.0, 5.0, 5.5], font=7.5)
p('Removed on 15 November: the unused price estimate for new working-cart lines, the unused “needs fibre” rule and the old bundle editor. Every price shown comes from ESM.', size=9, italic=True, color=GREY)

# ------------------------------------------------------------------ attributes
doc.add_heading('6c. Attribute (setting) updates – which cart API is called', 1)
p('Short answer: settings without rules make no call until Save, which sends one putCartItems with pricing. Settings with rules call putCartItems without pricing (validate only), not putItemAttributes. putItemAttributes is in the client but is not called.', bold=True, size=10, color=NAVY)
table(['User action (working cart Configure panel)', 'Calls made', 'Pricing', 'Code'], [
    ['Change a setting without Has Rule', 'None – the value is staged on screen', 'No', 'CartTree.changeAttr returns before any call'],
    ['Change a setting with Has Rule', 'GET /carts/{id}/items?id={root} → PUT /carts/{id}/items (price=false, validate=true) → GET linetree (custom); repeated up to 3 passes while chained rules keep changing other lines', 'No (waits for Save)', 'api.applyBundleRules(…, 3, false)'],
    ['Save', 'GET /carts/{id}/items?id={root} → one PUT /carts/{id}/items with every staged change (price=true, validate=true)', 'Once', 'api.setAttributes'],
    ['Cancel after rules ran', 'Original values put back through the rules, then one price call', 'Once', 'api.applyBundleRules(…, 3, true)'],
    ['Coworker sets a setting', 'CpqCartUpdateProductAttributesInvocable', 'Once, at the end of the card', 'EsmCwEsm.setAttribute'],
], [5.0, 10.0, 3.0, 6.7], font=9)
p('Why not putItemAttributes: the first version did call putItemAttributes for Has Rule settings (0.9 s measured). When the BT rules were built, putItemAttributes returned “No attributes to be modified”: the BT rules are product-relationship (“Modify Attributes”) configuration rules, and those run only on putCartItems with validation. putItemAttributes evaluates attribute-based rules, so the code moved to putCartItems without pricing. It was a functional reason, not performance. The BT document still describes the earlier putItemAttributes version and needs correcting.', size=9.5)
p('Has Rule flags in the BT catalog: 43 setting assignments are flagged Has Rule but only 20 drive a rule. Each change to one of the other 23 makes a rules call that is not needed (about 1–2.5 s). Turning Has Rule off for those 23 is a catalog change, not a code change.', size=9.5)
p('Recommendation: keep putCartItems (validate, no price) for relationship rules; use putItemAttributes where a product’s rules are attribute-based; correct the 23 Has Rule flags (a catalog change for BT). The unused bundle editor was removed on 15 November.', size=9.5)


# ------------------------------------------------------------------ discounts in the working cart
doc.add_heading('6d. Discounts in the working cart and the approval hold', 1)
table(['Topic', 'Standard ESM', 'Prototype', 'Assessment'], [
    ['Where discounts are added', 'Discounts are added on the Enterprise Quote and Enterprise Order only. ESM’s procedures copy them into a working cart (create_WorkingCart → cloneSalesQDisToWCartDis) and merge them back (CloneModifyTo_SalesQLIs → cloneWCartDisToSalesQDis), but the ESM screens do not let users add or edit them in the cart.', 'The Discounts panel also works inside a working cart. Template discounts are applied on the working-cart record (postCartsDiscounts) and copied to the Enterprise Quote on Apply (syncDiscounts); removed ones are deleted there. Custom discounts are always redirected to the parent Enterprise Quote.', 'A UX extension beyond ESM. In esm264 there are 13 discount records on working carts. To stay with ESM, limit the cart panel to read-only (as ESM) and add discounts on the quote.'],
    ['Approval', 'ESM has its own discount approval: QuoteDiscount ApprovalStatus (Not Submitted, Pending, Approved, Rejected) and Status (Activated, Not Activated), CPQ setting “Cart Level Discount Approval Required” (False in esm264), CPQ_SubmitDiscountsForApproval and the DefaultApprovalStatusImplementation hook.', 'A platform approval process (ESM_Custom_Discount_Approval) with the ESM Discount Approvals queue and the seller’s reason; the discount is created with no pricing row until approved; on approval the pricing row is added and ESM reprices.', 'Accepted custom solution (agreed 15 Nov, D-01): ESM’s approval gates submitting the quote, not the price.'],
    ['Held until approved – tested 14 Nov', 'Controlled test in esm264 (setting on 07:33–08:03, scratch quote, then removed): ESM created the discount (via CPQ_ApplyDiscount) as Not Submitted / Not Activated with its pricing row, and pricing applied it at once (Full Fibre 500 Pro 72.95 → 65.66). CPQ_SubmitDiscountsForApproval set it to Approved immediately; no approval request was created.', 'Prices are never changed by an unapproved custom discount.', 'ESM cannot hold a discount unpriced until approval. The hold is functionality ESM does not have; raise it as a product requirement.'],
    ['Custom discounts without the hold – 15 Nov', 'The request ESM’s own Create Custom Discount screen sends was captured (CPQ_ApplyDiscount with createCustomDiscount: Discount Name, Allocation, All items in cart, Product, Category, Discount per charge type, Duration unit, End date, Active period).', 'Reproduced from Apex through postCartsDiscounts: ESM creates the discount, its pricing row and status. Used when no approval hold applies and the discount covers every eligible line.', 'Standard route where the hold is not needed. The chosen-products part of the request is still to be captured.'],
], [3.0, 7.6, 7.0, 7.1], font=8)

# ------------------------------------------------------------------ catalog
doc.add_heading('6e. Catalog, filters and search (Add products)', 1)
table(['Part', 'What the prototype does now', 'Standard ESM', 'Assessment'], [
    ['Product list', 'The offers ESM shows for the quote (CpqCartGetOffersInvocable), so ESM decides which products appear; EPC data used as modelled.', 'CpqCartGetOffersInvocable / getCartsProducts.', 'Standard (R-01).'],
    ['Prices shown', 'The monthly and one-time list prices on the quote’s price list (price-list entry → pricing element → charge type), labelled “list price”; promotions on the quote shown alongside.', 'Price after the product is added and the cart is priced.', 'The real price still comes from ESM once added.'],
    ['Catalog tree', 'Catalog and parent catalog from CatalogProductRelationship and CatalogRelationship.', 'Catalog navigation in getCartsProducts / the cart.', 'Custom read, low risk.'],
    ['Filters (facets)', 'Built in the browser from each product’s attribute values: an attribute becomes a filter when 2–12 values differ across the catalog shown.', 'Search and filter in the ESM cart product list.', 'Generic (no BT values hard-coded).'],
    ['Eligibility', 'The Bulk Eligibility API on ESM’s eligibility matrix, labelled with the matrix name and version; enforced before apply.', 'Context rules in getCartsProducts; ESM_checkServiceQualificationV2 for sites.', 'Extension until ESM offers a bulk eligibility API (see 6b).'],
    ['BT-specific code', 'Removed on 15 November: the overlap warning compares product families (any catalog), icons are chosen by generic words, the coworker no longer suggests a demo customer, and the unused “needs fibre” rule is gone.', '–', 'Resolved (R-16).'],
], [3.0, 7.6, 6.4, 7.7], font=8)

# ------------------------------------------------------------------ coworker
doc.add_heading('6f. What is standard and what is custom in the coworker', 1)
table(['Part', 'Standard platform', 'Custom (built for the prototype)'], [
    ['Agent', 'Agentforce, Agent Script (AiAuthoringBundle), publish and activate, Einstein Trust Layer, standard generateAiAgentResponse action to talk to the agent', 'The agent ESM_Coworker itself: router, 4 subagents, all instructions and grounding rules (748 lines); quote-check and discount facts are attached to the messages that need them, so answers carry ESM’s figures'],
    ['Actions', 'Invocable Apex as the action type', 'All 19 action references are custom Apex (17 classes EsmCw_*); no standard Agentforce actions are used'],
    ['Document reading', 'Prompt Builder and the Prompt Template User permission set', 'Prompt template ESM_Parse_Site_Document and EsmCwDocument / EsmCwMatch (sorting sites, matching any customer wording to the quote’s own catalog, postcodes per country, exact references); Excel/CSV/PDF reading in the browser; customer phrases as configuration (ESM_Coworker_Wording__mdt)'],
    ['Runtime', 'Queueable and batch Apex', 'ESM_Coworker_Request__c (short-term memory), EsmCoworkerApi REST service, turn / document / apply / plan jobs, nightly clean-up'],
    ['Checks', 'Custom metadata as a mechanism', 'ESM_Coworker_Check__mdt with 4 checks (access check, awaiting approval, approved not applied, group below expected)'],
    ['User interface', 'Salesforce Multi-Framework UI bundle', 'Coworker panel, cards, document plan card, conversation state; not the standard Agentforce panel'],
    ['ESM operations', 'All changes the coworker prepares run standard ESM operations (working carts, cart actions, templates, promotions, apply to quote, address and access checks)', 'Thin wrappers (EsmCwEsm); locations, groups, line and promotion removal and Undo all through ESM; discount drafts follow the accepted approval hold (D-01)'],
    ['Org dependency', '–', 'ESMIntentQualifySites, an action that already exists in esm264 (not in the repository); BT needs its own access-check service'],
], [3.0, 9.2, 12.5], font=8.5)

# ------------------------------------------------------------------ custom code that only reads
doc.add_heading('7. Why there is a new service layer at all', 1)
p('ESM’s procedures and Cart APIs work on one cart or one record set at a time. The new experience needs views across the whole quote: “Summary page 3 of 19, filtered by setting, with totals across 1,240 locations”, location lists with counts per filter value, price trails per line, the customer’s installed products by location, suborders with their settings. No ESM API returns these, so the three Apex services read ESM data and aggregate it. They do not calculate prices or apply rules; they read what ESM calculated (pricing log, effective totals, attribute values). That is the part to agree with ESM Product: either a supported read API in ESM, or a reference service BT owns.')

# ------------------------------------------------------------------ plan
doc.add_heading('8. Remediation – status on 17 November', 1)
table(['#', 'Change', 'Status', 'Proof'], [
    ['1', 'Quote groups and members through AddMem_ToQG / create_NewGroupAssignMembers', 'Done (D-04)', 'Live tested; member counts kept by ESM'],
    ['2', 'Custom discounts through postCartsDiscounts', 'Done where no approval hold applies; the hold is an accepted custom solution (D-01)', '7.00 one-time and 3% recurring created by ESM; held discounts change no price until approved'],
    ['3', 'Create Enterprise Quote through ESM', 'Done (D-03): B2BCmexCreateQuoteInvocable', 'Quote created from the start page by ESM (about 23 s)'],
    ['4', 'Location tidy-up through ESM', 'Done (D-05, D-06): site name kept by ESM in Title; Undo deletes through b2bExpress_DeleteMembers, one per call (D-07)', 'No update or delete on locations outside tests'],
    ['5', 'Edit fallback', 'Reopened and accepted (D-09, 16 Nov): replaced records deleted by record (ESM’s copy shares their references); group quantity, adjustments and quote discounts restored through ESM', 'Save returned the quote to the cent (542,508.18 a month)'],
    ['6', 'Pipeline check on writes to ESM data', 'Done: tools/check_esm_writes.py runs from .github/workflows/esm-governance.yml on every pull request; ESM-DEVIATION markers in the code', '31 writes, all explained (17 Nov)'],
    ['7', 'Repricing, applied promotions, unused code', 'Done (R-10, R-09, R-17)', 'No screen-driven pricing loop; promotions read through ESM; estimate and old editor removed'],
    ['8', 'Catalog Has Rule flags', 'Open: catalog change for BT (23 settings)', '–'],
    ['9', 'Eligibility', 'Done as the Bulk Eligibility API with enforcement at apply (R-02, R-18); ask ESM Product for a supported bulk API', 'Contract test against the org’s matrix'],
    ['10', 'Coworker promotion clean-up', 'Done (D-08): removed whole and re-applied through ESM', 'Remaining line back to its promoted price in a test'],
    ['11', 'Bundle structure', 'Done (R-08): ESM getCartsItems', 'Same structure, limits and prices as before'],
    ['12', 'Group lines: one unit per location (16 Nov)', 'Done: cart quantity set to the group size with b2bExpress_updateQuantityAndReprice before the copy, as ESM’s own apply', 'Suborders get quantity 1 and the full price per location (60 suborders, 34,542.00 a month = the quote)'],
    ['13', 'Apply to a group plus locations, or several groups (17 Nov)', 'Done: ESM’s copy deletes the cart, so each further target gets a cart ESM clones from the lines just created (CloneSalesQToWC_Discounts)', 'Group 60 + 3 locations at 1; two groups at 60 and 360'],
    ['14', 'Submit suborders (16 Nov)', 'Built on ESM’s own submit; blocked in esm264 by the org’s auto-assetize handler (section 9)', 'Awaiting a decision on the org setting'],
    ['15', 'Discount approval inside the working cart (17 Nov)', 'Done: Approve/Reject on the cart’s card, decided on the quote’s discount; Apply releases or adds it in the open carts (D-01)', 'Cart 16.46 → 13.46 a month for a 3.00 discount (live test)'],
], [0.6, 8.0, 8.6, 7.5], font=9, first_bold=False)
p('Result: the prototype writes ESM data only through ESM procedures, Cart APIs and packaged actions, with two agreed exceptions (the approval hold for custom discounts, D-01, and removing the replaced lines after an edit while ESM’s edit save fails, D-09). The new code is the read and aggregation services, the Bulk Eligibility API and the UI.', bold=True, size=10, color=NAVY)

doc.add_heading('9. ESM behaviours found during the build', 1)
p('Recorded so BT and ESM Product can review them; each was tested in esm264 on a scratch or load-test quote and undone.', size=9.5, color=GREY)
table(['Behaviour', 'Effect', 'How the prototype handles it'], [
    ['A discount is priced as soon as it exists, whatever its approval status', 'ESM cannot hold a custom discount unpriced until approval', 'Accepted custom hold (D-01); raise with ESM Product'],
    ['ESM names a new location after its street', 'The customer’s site name would be lost', 'Site name passed in Title, which ESM keeps'],
    ['b2bExpress_DeleteMembers deletes only the first member it is given', 'Undo of many locations would leave most behind', 'One call per location, 100 per run'],
    ['Applied promotions are removed only as a whole (lineItemIds and the line named are ignored); a line with a promotion cannot be deleted', 'No ESM route removes a shared promotion from some lines', 'Removed whole and applied again through ESM'],
    ['ESM’s standard apply does not check the eligibility matrix', 'A fibre-only offer can be put on a copper site', 'Eligibility gate before apply (R-18)'],
    ['Background bulk pricing needs root asset reference ids, not line ids', 'With line ids the job “succeeds” but prices nothing', 'Asset reference ids passed'],
    ['ESM’s eligibility evaluator is not callable from outside the package', 'No supported bulk eligibility read', 'Bulk Eligibility API on ESM’s matrix, with a contract test'],
    ['A group line carries one unit per location; ESM splits it into suborders by dividing its quantity by the group size', 'A group line with quantity 1 gave suborders quantity 1/60', 'Cart quantity set to the group size before each copy (b2bExpress_updateQuantityAndReprice)'],
    ['AddQMQGToWC_CopyToEQ deletes the working cart once it has copied it', 'A cart cannot be copied twice (group plus locations, several groups)', 'Each further target gets a cart ESM clones from the lines just created'],
    ['CloneModifyTo_SalesQLIs fails after copying (“Invalid conversion … Set<ANY> to Set<Id>”); the copy keeps the original’s references and arrives at quantity 1, at list price, without quote discounts or adjustments', 'Saving an edit left a duplicate line; deleting by reference removed both', 'D-09: replaced records deleted by record; quantity, adjustments and discounts restored through ESM'],
    ['ESM’s Submit Order fails in the org’s auto-assetize handler (“Invalid conversion from runtime type Boolean to Map”)', 'Suborders cannot be submitted, also from ESM’s own screen', 'Org setting to decide (order management handler)'],
    ['A working cart opened while a discount awaits approval takes its own held copy', 'Approving and applying on the quote left the cart’s copy held', 'Apply releases the copies and adds the discount to open carts (D-01)'],
], [8.0, 7.0, 9.7], font=9)

doc.save(HERE + 'ESM_Reuse_and_Direct_Writes.docx')
print('saved')
