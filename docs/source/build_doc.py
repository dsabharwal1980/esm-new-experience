"""Builds ESM_New_Experience_Code_Base.docx: what was built across UI, services, agent, actions and data, with the two architecture diagrams."""
from docx import Document
from docx.shared import Pt, Inches, RGBColor, Cm
from docx.enum.section import WD_ORIENT, WD_SECTION
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

NAVY = RGBColor(0x00, 0x1E, 0x5B)
BLUE = RGBColor(0x01, 0x76, 0xD3)
GREY = RGBColor(0x5C, 0x5C, 0x5C)
HERE = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/codebase-doc/'

doc = Document()
st = doc.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10.5)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
for lvl, size in ((1, 16), (2, 13), (3, 11.5)):
    h = doc.styles[f'Heading {lvl}']; h.font.name = 'Calibri'; h.font.size = Pt(size); h.font.color.rgb = NAVY; h.font.bold = True
sec = doc.sections[0]
sec.left_margin = sec.right_margin = Cm(2.0); sec.top_margin = sec.bottom_margin = Cm(1.8)

def shade(cell, hex_):
    tcPr = cell._tc.get_or_add_tcPr(); s = OxmlElement('w:shd')
    s.set(qn('w:val'), 'clear'); s.set(qn('w:color'), 'auto'); s.set(qn('w:fill'), hex_); tcPr.append(s)

def p(text, bold=False, size=None, color=None, italic=False, after=4, style=None):
    para = doc.add_paragraph(style=style) if style else doc.add_paragraph()
    r = para.add_run(text); r.bold = bold; r.italic = italic
    if size: r.font.size = Pt(size)
    if color: r.font.color.rgb = color
    para.paragraph_format.space_after = Pt(after)
    return para

def rich(parts, style=None, after=3):
    """parts: list of (text, bold) """
    para = doc.add_paragraph(style=style) if style else doc.add_paragraph()
    for t, b in parts:
        r = para.add_run(t); r.bold = b
    para.paragraph_format.space_after = Pt(after)
    return para

def bullet(text, boldlead=None):
    para = doc.add_paragraph(style='List Bullet')
    if boldlead: r = para.add_run(boldlead); r.bold = True
    para.add_run(text); para.paragraph_format.space_after = Pt(2)
    return para

def table(headers, rows, widths, font=9):
    t = doc.add_table(rows=1, cols=len(headers)); t.style = 'Table Grid'; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, h in enumerate(headers):
        c = t.rows[0].cells[i]; c.text = ''; r = c.paragraphs[0].add_run(h); r.bold = True; r.font.size = Pt(font); r.font.color.rgb = RGBColor(255, 255, 255); shade(c, '001E5B')
    for row in rows:
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cells[i].text = ''
            para = cells[i].paragraphs[0]
            if isinstance(v, tuple):
                r = para.add_run(v[0]); r.bold = True; r.font.size = Pt(font)
            else:
                r = para.add_run(str(v)); r.font.size = Pt(font)
    t.autofit = False
    tblPr = t._tbl.tblPr; lay = OxmlElement('w:tblLayout'); lay.set(qn('w:type'), 'fixed'); tblPr.append(lay)
    for i, w in enumerate(widths): t.columns[i].width = Cm(w)
    for row in t.rows:
        for i, w in enumerate(widths): row.cells[i].width = Cm(w)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return t

def landscape_image(title, img, caption, width=24.4):
    s = doc.add_section(WD_SECTION.NEW_PAGE)
    s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Inches(11), Inches(8.5)
    s.left_margin = s.right_margin = Cm(1.5); s.top_margin = s.bottom_margin = Cm(1.3)
    doc.add_heading(title, 1)
    doc.add_picture(HERE + img, width=Cm(width))
    p(caption, italic=True, size=9, color=GREY)

def portrait():
    s = doc.add_section(WD_SECTION.NEW_PAGE)
    s.orientation = WD_ORIENT.PORTRAIT; s.page_width, s.page_height = Inches(8.5), Inches(11)
    s.left_margin = s.right_margin = Cm(2.0); s.top_margin = s.bottom_margin = Cm(1.8)

# ------------------------------------------------------------------ cover
p('BT BUSINESS × SALESFORCE', bold=True, size=10, color=BLUE, after=2)
p('ESM New Experience – what was built', bold=True, size=24, color=NAVY, after=2)
p('Code base, architecture and how it fits together: screens, services, the Agentforce coworker, its actions and the ESM operations underneath', size=12, color=GREY, after=10)
p('Prototype in the esm264 demo org (Release 264). Source: the esm-new-experience Git repository, which installs everything described here. Revised 17 November 2026: suborder submit, group lines with one unit per location, edit save, apply to several targets and discount approval inside the working cart (every write to ESM data through ESM, with two accepted exceptions, D-01 and D-09).', size=9.5, italic=True, color=GREY, after=12)

doc.add_heading('1. In one paragraph', 1)
p('The ESM New Experience is a working prototype of enterprise quoting rebuilt around the seller. It is two React apps on Salesforce Multi-Framework: one with the screens only, and one with the same screens plus an Agentforce coworker. The apps talk to three Apex REST services that run as the signed-in user and change ESM data only through standard ESM operations: working carts, the standard Cart APIs, ESM procedures and actions for quotes, locations, quote groups, promotions, background pricing and final orders. Eligibility is read from ESM’s own eligibility matrix through one bulk read and enforced before a working cart is applied. The one agreed exception is the approval hold for custom discounts. The coworker is an Agent Script agent with four subagents and 17 Apex actions. It reads, finds and explains, and prepares proposals (priced working carts, templates, discount drafts, quote groups and whole document plans). Nothing changes until the user applies a proposal, and it can be undone. The prototype was built with AI tools such as MeshMesh and Claude and a vibe-coding approach.')

doc.add_heading('2. At a glance', 1)
table(['Part', 'What it is', 'Size'], [
    [('Screens – ESM New Experience'), 'React app esmWorkingCart: start page, Summary, Location, Orders, Add products, Working cart, Discounts, Create Final Orders', '61 source files, about 7,700 lines'],
    [('Screens – + Coworker'), 'React app esmWorkingCartCoworker: the same screens plus the coworker panel, cards and document reading', '67 source files, about 8,500 lines'],
    [('Quote and cart service'), 'Apex REST EsmCartApi (/esmcart) – 32 operations, with the Bulk Eligibility API (EsmEligibility) and a short-lived cache (EsmCache)', 'about 2,400 lines + 680 lines of tests'],
    [('Deal and order service'), 'Apex REST EsmQuoteSetup (/esmquote/v1) – deals, locations, customer view, final orders, suborders', 'about 660 lines + tests'],
    [('Coworker service and runtime'), 'Apex REST EsmCoworkerApi (/esmcoworker/v1), background jobs, short-term memory, document reading', '33 Apex classes, about 4,000 lines + 1,240 lines of tests'],
    [('Agent'), 'Agent Script agent ESM_Coworker: router and 4 subagents, rules for grounded answers', '748 lines'],
    [('Agent actions'), '17 Apex invocable actions (EsmCw_*) used by the agent', 'part of the coworker classes'],
    [('Configuration and data'), 'Custom object, custom metadata checks, prompt template, permission sets, approval process, queue, two Lightning apps, BT catalog DataPacks, demo data and reset', '–'],
    [('Delivery'), 'One Git repository with a single installer, uninstaller, documentation, a pipeline check and a pull request template', '50 commits'],
], [4.2, 9.0, 3.8])

landscape_image('3. Functional architecture', 'functional.png',
    'What the seller can do (the journey), what the coworker does for them, and the ESM capabilities everything runs on. The four principles at the bottom hold everywhere.')
landscape_image('4. Technical architecture', 'technical.png',
    'Browser apps, the three Apex REST services, the coworker runtime and agent, the standard ESM operations, the data and security model, and how it is delivered. The green line shows one coworker request end to end.', width=22.2)
portrait()

# ------------------------------------------------------------------ repository
doc.add_heading('5. Repository and delivery', 1)
p('Everything lives in one Git repository, esm-new-experience. One command installs it into an org, and each step can be run again safely.')
table(['Folder', 'Contents'], [
    [('install.sh / uninstall.sh'), 'Install: pre-check → BT catalog → finish the catalog (one manual Generate Compile Data step) → demo data → app → coworker (publishes and activates the agent) → post-check. Options to skip steps and a validate-only mode. Uninstall removes the coworker, then the app; quotes and data stay.'],
    [('app/'), 'Salesforce DX project for ESM New Experience: the esmWorkingCart UI bundle, EsmCartApi and EsmQuoteSetup with tests, the Lightning app, permission sets ESM_Working_Cart_Access and ESM_Working_Cart_Deploy, the custom-discount approval process, queue and workflow. Scripts: deploy, pre-check, post-check, add-approver, uninstall.'],
    [('coworker/'), 'Salesforce DX project for the coworker: the esmWorkingCartCoworker UI bundle, the Agent Script authoring bundle, 33 Apex classes with tests, ESM_Coworker_Request__c, ESM_Coworker_Check__mdt with 4 checks, ESM_Coworker_Wording__mdt (customer phrases), the ESM_Parse_Site_Document prompt template, the Lightning app and ESM_Coworker_Access. Scripts: deploy (publishes the agent), pre/post-check, schedule-cleanup, uninstall.'],
    [('data/catalog/'), 'BT catalog as DataPacks (38 products, attribute categories, catalogs, price list, pricing variables, promotions, rules, entity filters, layouts and picklists) with stage, link_promotions, link_rules, verify_catalog, post-load and repair-attributes scripts.'],
    [('data/seed/'), 'seed.py: CPQ settings, catalog links, eligibility rows, the Northgate Retail account and opportunity, two Enterprise Quotes with 1,240 locations in 3 quote groups, cart templates, quote discounts, the Estate quote lines and the Leeds pilot history. reset.py: returns both demo quotes to the start.'],
    [('data/demo-documents/'), 'The files used in the demo: RFP PDFs (text and scanned), site schedule Excel, Scotland CSV, new-openings sheet.'],
    [('docs/'), 'INSTALL.md, USER_GUIDE.md with screenshots, DEVIATIONS.md (the register), the BT document, the short brief, the executive presentation, this document, the reuse document and the deviation register; source/ holds the generators of the documents.'],
    [('tools/, .github/'), 'check_esm_writes.py fails when code writes ESM data without an ESM-DEVIATION marker; it runs on every pull request (.github/workflows/esm-governance.yml); pull_request_template.md asks for the register entry. run_document_plans.py runs the generic document test pack.'],
    [('data/test-documents/'), 'Generic test documents (US branches, EU semicolon CSV, a list without names, a hotel RFP) and the Northgate regression set.'],
    [('.kiro/'), 'Steering files (product, structure, tech) and task guides (deploy, load demo data, reset, verify scenarios) so BT engineers can work on the code with their own AI tooling.'],
], [3.6, 13.4])

# ------------------------------------------------------------------ UI
doc.add_heading('6. User interface', 1)
p('Both apps are React 19 single-page apps (TypeScript, Vite 7, Tailwind 4, lucide icons) packaged as UI bundles on Salesforce Multi-Framework. They run inside Salesforce, so every call is made as the signed-in user. The coworker app adds the coworker panel; the screens are otherwise the same code. The Account and Opportunity pages of today’s ESM are not changed; the start page offers Create Enterprise Quote instead.')
doc.add_heading('6.1 Screens', 2)
table(['Screen (file)', 'What it does'], [
    [('Start page (StartPage, NewDealPanel)'), 'Opens when the app has no quote: Create Enterprise Quote for a customer on an open or new opportunity, recent quotes, and Ask the coworker.'],
    [('Quote page (Home)'), 'Quote header with totals, customer strip, Coworker, Add Assets, Add Products, Configure Enterprise Guided Quote, Discounts and Create Final Orders; tabs Summary, Location, Subscriber, Orders.'],
    [('Summary (SummaryTab, LineSettings, Waterfall)'), 'One row per root line with totals across locations; price trail on hover (list, discounts, promotions, adjustments); discounts and promotions per line with their amount on each charge; key settings under the offer, all settings opened in place with a find box; filters (added, offer, includes, setting, applied to, group, action, price changes, monthly price), quick views, sorting, export.'],
    [('Location (LocationsTab, AddSitesPanel, ScopePanel)'), 'Locations with filters, multi-word search, pasted lists, selection of thousands, save as quote group; add sites one by one or from Excel/CSV/PDF; installed-product badge and filter. The name shown is the customer’s site name, kept by ESM in Title; ESM names the location after its street.'],
    [('Add products (FindProducts, CartTemplates)'), 'The offers ESM shows for the quote, with monthly and one-time list prices; catalog filters; eligibility per location from ESM’s eligibility matrix with reasons and the matrix named; cart templates.'],
    [('Working cart (WorkingCart, CartTree, AttrSelect)'), 'Bundles by level with the structure from ESM (getCartsItems), settings with rules applied (chained rules), add-ons, Relies On links, promotions, Adjust Price (percentage, absolute, override; monthly and one-time), quote discounts inside the cart. Apply to the locations: first the eligibility gate leaves out locations ESM’s matrix rejects, then ESM applies (large targets in the background).'],
    [('Discounts (DiscountsPanel, DiscountDetails)'), 'Quote discounts from templates or custom; custom ones that need approval go to the deal desk with a reason and change no price until approved (accepted custom solution); without the hold, ESM creates the custom discount itself; approve or reject with a reason; repricing of large quotes by ESM in the background, with progress.'],
    [('Orders (OrdersTab, SuborderPane)'), 'Create Final Orders panel with a checklist; the primary order and one suborder per location; filters, chips, sorting, export; split view with the suborder’s products and their settings.'],
    [('Shared pieces (Filters, ConfirmDialog, ui)'), 'Multi-select filters, date filters in the user’s time zone, chips, quick views, CSV export, one in-page confirmation dialog.'],
], [4.6, 12.4])
doc.add_heading('6.2 Client modules', 2)
table(['Module', 'Purpose'], [
    [('api/esmCart.ts'), 'Client for EsmCartApi and the standard Cart APIs (items, pricing, attributes, promotions, adjustments).'],
    [('api/quoteSetup.ts'), 'Client for EsmQuoteSetup: accounts, opportunities, quotes, locations, customer view, orders and suborders.'],
    [('api/coworker.ts'), 'Client for EsmCoworkerApi: requests, documents, proposal actions and insights (coworker app).'],
    [('coworker/CoworkerPanel, DocumentPlanCard'), 'The panel: conversation, cards with Apply, Review, Undo and Discard; plan cards from documents with the open choices.'],
    [('coworker/useCoworker'), 'Conversation state per quote in the browser tab, polling of running requests, New conversation (stops earlier checks).'],
    [('coworker/readFile'), 'Reads attached files in the browser: Excel/CSV rows exactly (by header, with the real spreadsheet row), PDF text with page markers; scanned PDFs refused.'],
    [('coworker/screenBus'), 'Shares what is open and selected (working cart, discounts panel) with the coworker.'],
    [('components/UpdateBar'), 'Tells an open tab when a newer version of the app is deployed, with Reload.'],
], [4.6, 12.4])

# ------------------------------------------------------------------ services
doc.add_heading('7. Backend services (Apex REST)', 1)
p('Three services, all running as the signed-in user with sharing. They hold no pricing or configuration logic of their own: they read ESM data and call standard ESM operations.')
doc.add_heading('7.1 EsmCartApi – /services/apexrest/esmcart', 2)
table(['Area', 'Operations'], [
    [('Quote and catalog'), 'quotes, context, catalog (ESM offers), eligibility, bulkeligibility (Bulk Eligibility API), templates, appliedpromotions (CPQ_GetPromotionsAppliedToCart)'],
    [('Locations'), 'members, memberlist, memberlistids, memberfacets, memberids'],
    [('Summary'), 'quotelines, summarylines (paged, searched, filtered; price trail and settings per line), summaryfacets (offers, items, groups, actions, settings), rootitems'],
    [('Working cart'), 'cart, linetree, bundlestructure (ESM getCartsItems), save, groupsizes (one unit per location for group lines), prepareeditsave and finishedit (edit save: replaced records captured, then removed by record; adjustments re-applied; D-09), applytemplate, reprice (one priceCart, or ESM background bulk pricing), repricestatus'],
    [('Quote discounts'), 'discounts, discountpreview, adddiscount, removediscount, syncdiscounts, decidediscount, resubmitdiscount, applydiscount (also releases the discount in the quote’s open working carts, or adds it to them)'],
], [4.0, 13.0])
doc.add_heading('7.2 EsmQuoteSetup – /services/apexrest/esmquote/v1', 2)
table(['Operation', 'What it does'], [
    [('accounts, opportunities, pricelists'), 'Business accounts with their quote counts, open opportunities, active price lists (B2B Pricelist first).'],
    [('createquote'), 'Creates an Enterprise Quote with ESM’s B2BCmexCreateQuoteInvocable, on an open or new opportunity.'],
    [('addmembers'), 'Creates locations with ESM’s create-members action (duplicate check on street and postcode; the site name in Title), puts them in their quote group through ESM (create_NewGroupAssignMembers for a new group, AddMem_ToQG for an existing one), then runs ESM’s address check and access check.'],
    [('account'), 'The customer around the quote: other quotes, installed products (and which of this quote’s locations already have them), orders.'],
    [('orderpreview, createfinalorders'), 'What Create Final Orders will create and what blocks it; runs ESM’s standard final-order procedure.'],
    [('orders, suborder'), 'The primary order and its suborders with filters, counts and sorting; one suborder with its products, their items (matched by ESM’s line references) and their settings.'],
    [('submitsuborders, submitstatus'), 'Submits suborders that are Ready To Submit with ESM’s own procedures: one with b2bExpress_SubmitSubOrder, several as ESM’s background job (b2bExpress_BulkSubmitSubOrdersExecuteProcess); progress of that job.'],
], [4.6, 12.4])
doc.add_heading('7.3 EsmCoworkerApi – /services/apexrest/esmcoworker/v1', 2)
p('POST /requests (a question with what the screen has open: quote, tab, working cart, selection), POST /documents (rows or text from an attached file), GET /requests/{id}, POST …/proposals/{id}/apply | undo | discard | recheck | answers | state, GET /insights. Each turn is stored in ESM_Coworker_Request__c and worked on by background jobs.')

# ------------------------------------------------------------------ coworker
doc.add_heading('8. The Agentforce coworker', 1)
doc.add_heading('8.1 Agent', 2)
p('ESM_Coworker is written in Agent Script (an AiAuthoringBundle), published and activated by the coworker installer. A router sends each request to one of four subagents. Its rules keep answers grounded: figures come only from action results and are quoted exactly; it asks rather than guesses; it never applies anything itself; and it says where its information comes from.')
table(['Subagent', 'Purpose'], [
    [('Sites and offers'), 'Find locations, match pasted site lists, search offers, promotions and cart templates, check which locations can take them, and prepare an offer (with a promotion), a template or a quote group as a proposal.'],
    [('Discounts'), 'Explain the quote’s discounts, their status and impact, and draft a quote discount the customer asked for.'],
    [('Explain'), 'How quote line prices are built, the quote totals, what is on the quote or in the open working cart, and what needs attention.'],
    [('Customer, deals and orders'), 'The customer beyond this quote (other quotes, installed products, orders), starting a new deal, adding sites, readiness to order and the final orders.'],
], [4.2, 12.8])
doc.add_heading('8.2 Agent actions (Apex invocable actions)', 2)
table(['Action (class)', 'Type', 'What it does'], [
    [('Find Locations (EsmCw_FindLocations)'), 'Read', 'Finds quote locations by words, a pasted list, city, access type or quote group; remembers them for “these”.'],
    [('Find Products (EsmCw_FindProducts)'), 'Read', 'Searches the quote’s price-list catalog; list prices from ESM.'],
    [('Check Eligibility (EsmCw_CheckEligibility)'), 'Read', 'Eligibility of offers for the locations, from ESM rules; runs the access check on unchecked sites first; exact counts.'],
    [('Find Promotions (EsmCw_FindPromotions)'), 'Read', 'Promotions that apply to the named offers, with what each gives.'],
    [('Find Templates (EsmCw_FindTemplates)'), 'Read', 'Approved cart templates for the quote, with their products.'],
    [('Find Quote Lines (EsmCw_FindQuoteLines)'), 'Read', 'What is in the working cart open on screen, and which offers are already on the quote and where, with prices per location.'],
    [('Explain Price (EsmCw_ExplainPrice)'), 'Read', 'The price steps of quote lines from the ESM pricing log.'],
    [('Quote Discounts (EsmCw_QuoteDiscounts)'), 'Read', 'The quote’s discounts with status and impact.'],
    [('Quote Check (EsmCw_QuoteCheck)'), 'Read', 'What needs attention (same counts as the screens) and the totals; the same figures are attached to messages about attention, readiness and totals, so answers carry ESM’s numbers.'],
    [('Customer View (EsmCw_Customer)'), 'Read', 'Other quotes, installed products by location, orders.'],
    [('Order Readiness (EsmCw_OrderReadiness)'), 'Read', 'Whether the quote is ready to order and what Create Final Orders will create.'],
    [('Start New Deal (EsmCw_StartDeal)'), 'Read', 'Finds the customer and its open opportunities and fills in Create Enterprise Quote.'],
    [('Prepare Working Cart (EsmCw_PrepareCart)'), 'Proposal', 'A priced working cart with one offer (optionally a promotion) for the eligible locations.'],
    [('Prepare Template (EsmCw_PrepareTemplate)'), 'Proposal', 'A working cart from an approved cart template.'],
    [('Prepare Quote Group (EsmCw_PrepareGroup)'), 'Proposal', 'A new quote group for locations not in a group.'],
    [('Draft Discount (EsmCw_DraftDiscount)'), 'Proposal', 'A quote discount with its effect from ESM, whether it needs approval, and a drafted reason.'],
    [('Open Screen (EsmCw_OpenScreen)'), 'Card', 'A card with a button that opens a screen of the app (for example Create Final Orders, Add sites, Create Enterprise Quote).'],
], [5.3, 1.8, 9.9], font=8.5)
p('In addition, documents are read outside the agent: EsmCwDocument and EsmCwMatch, with the ESM_Parse_Site_Document prompt template, turn a site sheet, CSV or RFP from any customer, catalog and country into one plan card. Wording is matched to the quote’s own catalog (customer phrases as configuration in ESM_Coworker_Wording__mdt), postcodes are checked per country, and every offer and site has an exact reference to its page, section or row.', size=10)

doc.add_heading('8.3 Coworker runtime', 2)
table(['Class', 'Role'], [
    [('EsmCoworkerApi'), 'REST bridge between the screens and the coworker.'],
    [('EsmCoworkerStore'), 'Short-term memory: one ESM_Coworker_Request__c per request with context, status, reply and proposals.'],
    [('EsmCoworkerTurnJob'), 'Runs one request in the background as the user: sends the tagged message to the agent and stores the reply.'],
    [('EsmCoworkerGateway'), 'Sends a message to ESM_Coworker in the user’s context through the standard agent-response action.'],
    [('EsmCoworkerDocJob, EsmCwDocument'), 'Reads an attached document and prepares the plan card (sites on the quote, new, needing input; one choice per wording; catalog values only).'],
    [('EsmCoworkerApplyJob, EsmCoworkerStepBatch'), 'Runs what the user chose on a card, step by step and as the user, with standard ESM operations; undo (lines through ESM_BulkDeleteQuoteLineItems; a promotion shared with other lines is removed whole and applied again through ESM).'],
    [('EsmCoworkerPlanJob, EsmCoworkerPlanBatch'), 'Applies or undoes a whole document plan in steps, so long plans are not limited by one transaction; Undo removes the plan’s locations through ESM, one per call.'],
    [('EsmCwEsm, EsmCwSettings, EsmCwPromotions, EsmCwTemplates'), 'Thin wrappers around standard ESM operations and lookups (settings and allowed values, promotions, templates).'],
    [('EsmCoworkerCleanup'), 'Nightly tidy-up: open proposals older than 24 hours are discarded with their scratch carts.'],
], [5.6, 11.4])
doc.add_heading('8.4 Proposal cards and the request lifecycle', 2)
p('Card kinds: cart (a priced working cart, also used for promotions and cart templates), discount, group, document_plan and screen. A request moves from Working to Done; a card moves from Open to Applying and Applied, or to Discarded; Applied cards can be undone. Before Apply, the Summary shows a Proposed strip with Review and Apply; Review opens the prepared cart in the normal working cart. After Apply, the Summary and totals refresh and Undo stays on the card.')
doc.add_heading('8.5 Checks (what needs attention)', 2)
p('Custom metadata ESM_Coworker_Check__mdt drives the “To check” badge and the coworker’s notices, with the same counts on screen and in answers: locations without an access check, discounts awaiting approval, approved discounts not applied yet, and quote groups below their expected number of sites.')

# ------------------------------------------------------------------ ESM operations
doc.add_heading('9. Standard ESM operations used', 1)
p('The prototype adds no pricing or configuration logic. Every price, total, rule and eligibility result comes from ESM through these standard operations:')
table(['Purpose', 'Standard operation'], [
    [('Working carts'), 'create_WorkingCart; AddQMQGToWC_CopyToEQ (and its batch for large targets); b2bExpress_updateQuantityAndReprice (a group line carries one unit per location); CloneSalesQToWC_Discounts for edits and for a fresh cart for each further target (ESM’s copy deletes the cart); CloneModifyTo_SalesQLIs for edits; ESM_BulkDeleteQuoteLineItems and ESM_DeleteCart for clean-up; standard Cart APIs v2 for items, pricing, attributes, promotions and price adjustments; getCartsItems for the bundle structure'],
    [('Catalog'), 'CpqCartGetOffersInvocable (which offers appear); list prices from the price list'],
    [('Quotes'), 'B2BCmexCreateQuoteInvocable (Create Enterprise Quote)'],
    [('Cart actions (coworker)'), 'CpqCartAddProductInvocable, CpqCartUpdateProductAttributesInvocable, CpqCartAddPromotionInvocable, SalesConfigTemplateApplyInvocable'],
    [('Locations and groups'), 'B2BCmexCreateQuoteMembersInvocable (site name in Title), create_NewGroupAssignMembers, AddMem_ToQG, Remove_QuoteGroup, b2bExpress_DeleteMembers, ESM_AddressValidation, ESMIntentQualifySites (access check), B2BCmexAsyncJobStatusInvocable'],
    [('Promotions'), 'CPQ_GetPromotionsAppliedToCart, ESM_DeleteAppliedPromotions, standard Cart API promotions'],
    [('Eligibility'), 'ESM’s product eligibility matrix (B2BCmexEligibilityMatrixName), read and evaluated once per distinct location context by the Bulk Eligibility API, and enforced before apply; a contract test checks the matrix’s rule forms'],
    [('Pricing and rules'), 'ESM pricing plan and configuration rules from compiled data; priceCart for carts of up to 20 root lines, ESM’s background bulk pricing (VOIAsyncProcess, ESM_ExecuteBulkPriceLineItems) for larger quotes'],
    [('Discounts and approvals'), 'postCartsDiscounts (templates; custom discounts without the hold), deleteCartDiscount; the approval hold for custom discounts is an accepted custom solution (approval process and queue)'],
    [('Final orders'), 'b2bExpress_SalesOrder (primary order, then suborders in the background); b2bExpress_SubmitSubOrder and ESM’s bulk submit job for submitting suborders'],
], [4.2, 12.8])

# ------------------------------------------------------------------ data & security
doc.add_heading('10. Data, configuration and security', 1)
table(['Item', 'Detail'], [
    [('ESM_Coworker_Request__c'), 'Quote, request text, context (tab, selection, open cart, document text), status and status text, reply, proposals, result, agent session, job ids, timing.'],
    [('ESM_Coworker_Check__mdt'), 'Title, condition, source, compare, mode, order, screen and screen filter, ask, active – 4 records.'],
    [('ESM_Parse_Site_Document'), 'Prompt template that reads document text into sites and requirements with their places in the document.'],
    [('Lightning apps'), 'ESM New Experience (Preview) and ESM New Experience + Coworker (Preview); today’s ESM app is unchanged.'],
    [('Approval'), 'ESM_Custom_Discount_Approval on quote discounts, queue ESM Discount Approvals, workflow for status.'],
    [('Permission sets'), 'ESM_Working_Cart_Access (use the app), ESM_Working_Cart_Deploy (install), ESM_Coworker_Access (use the coworker), plus Salesforce’s Prompt Template User for reading documents.'],
    [('Principles'), 'Runs as the user; standard ESM only; asks, never guesses; the coworker prepares and only Apply changes the quote; undo for everything; separate preview apps.'],
], [4.4, 12.6])

# ------------------------------------------------------------------ quality
doc.add_heading('11. Testing and quality', 1)
bullet(' EsmCartApiTest, EsmQuoteSetupTest, EsmEligibilityTest and EsmEligibilityContractTest (22 tests in EsmCartApiTest and EsmQuoteSetupTest, plus the eligibility tests) cover the quote, cart, Summary, location, discount (including approval released in open carts), edit save, repricing, bundle structure, eligibility, order and suborder-submit operations; the contract test runs against the org’s eligibility matrix.', 'App: ')
bullet(' six test classes (38 tests) cover requests, every card kind with apply and undo, document plans with exact references, shared-promotion removal through ESM, eligibility and the customer view; ESM is stood in for exactly as it behaves (for example, member delete removes only the first member given). The browser file reader has 16 tests.', 'Coworker: ')
bullet(' end to end in esm264 on the demo quotes with 1,240 locations, including multi-level BT Net Managed bundles with rules, eligibility, quote discounts with approval (also inside a working cart: approve, apply, cart repriced), promotions, cart templates, RFP and site-schedule plans, apply to a group plus locations and to several groups, edit and save of a group line (quote back to the cent), and Create Final Orders with one suborder per location at quantity 1.', 'Live: ')
bullet(' a newer-version notice in both apps; installer pre-checks and post-checks; demo reset script; the pipeline check on every pull request (31 writes, all explained).', 'Operations: ')

doc.add_heading('12. Notes for running it', 1)
bullet(' after an upgrade of the industries package, check that “Standard Salesforce libraries and cache with the CPQ Cart-Based APIs” is still on (Vlocity CMT Administration > Enable Features), then run Generate Compile Data for the B2B Pricelist and Refresh Platform Cache (Full). Without it, configuration rules and manual price adjustments stop working.', 'Industries package upgrades:')
bullet(' the Winter ’27 release expects adjustment values as numbers; the apps send numbers.', 'Price adjustments:')
bullet(' bash install.sh <org> installs everything; data/seed/reset.py resets the demo (and removes quotes made with New deal on the demo account); reset_one.py resets one quote (--keep-discounts keeps its discounts and carts); INSTALL.md has the details and troubleshooting.', 'Install and reset:')

doc.save(HERE + 'ESM_New_Experience_Code_Base.docx')
print('saved')
