"""Builds ESM_New_Experience_Code_Base.pptx: a detailed walk through the React UI layer, the API clients and the Apex, in the executive deck's style."""
from pptx import Presentation
from pptx.util import Emu, Pt, Inches
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR

NAVY = RGBColor(0x0B, 0x1F, 0x4D); ACCENT = RGBColor(0x55, 0x14, 0xB4); CARD = RGBColor(0xEE, 0xF2, 0xFB)
INK = RGBColor(0x18, 0x18, 0x18); GREY = RGBColor(0x5C, 0x5C, 0x5C); WHITE = RGBColor(255, 255, 255)
BLUE = RGBColor(0x01, 0x76, 0xD3); TEAL = RGBColor(0x05, 0x67, 0x5F); AMBER = RGBColor(0x7A, 0x53, 0x00)
HERE = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/codebase-doc/'
FOOT = 'ESM New Experience for BT · code base · live in sandbox esm264 · prototype'

prs = Presentation(); prs.slide_width = Emu(12192000); prs.slide_height = Emu(6858000)
BL = prs.slide_layouts[6]
W = prs.slide_width
n = [0]

def box(s, x, y, w, h, fill=None, line=None, shape=MSO_SHAPE.RECTANGLE):
    sh = s.shapes.add_shape(shape, Emu(x), Emu(y), Emu(w), Emu(h))
    if fill is None: sh.fill.background()
    else: sh.fill.solid(); sh.fill.fore_color.rgb = fill
    if line is None: sh.line.fill.background()
    else: sh.line.color.rgb = line; sh.line.width = Pt(1)
    sh.shadow.inherit = False
    return sh

def text(s, x, y, w, h, t, size=12, bold=False, color=INK, align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, font='Calibri'):
    tb = s.shapes.add_textbox(Emu(x), Emu(y), Emu(w), Emu(h)); tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = Emu(0); tf.margin_top = tf.margin_bottom = Emu(0); tf.vertical_anchor = anchor
    lines = t if isinstance(t, list) else [t]
    for i, ln in enumerate(lines):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        parts = ln if isinstance(ln, list) else [(ln, bold)]
        for seg, b in parts:
            r = p.add_run(); r.text = seg; r.font.size = Pt(size); r.font.bold = b; r.font.color.rgb = color; r.font.name = font
        p.space_after = Pt(3)
    return tb

def slide(kicker, title):
    s = prs.slides.add_slide(BL); n[0] += 1
    box(s, 0, 0, W, 109728, ACCENT)
    text(s, 548640, 300000, 10972800, 300000, kicker.upper(), 12, True, ACCENT)
    text(s, 548640, 590000, 11155680, 700000, title, 26, True, NAVY)
    text(s, 548640, 6446520, 9144000, 274320, FOOT, 9, False, GREY)
    text(s, 11247120, 6446520, 548640, 274320, str(n[0]), 9, False, GREY, PP_ALIGN.RIGHT)
    return s

def card(s, x, y, w, h, head, body, size=11, fill=CARD, headcolor=NAVY):
    box(s, x, y, w, h, fill)
    text(s, x + 150000, y + 120000, w - 300000, 300000, head, 13, True, headcolor)
    text(s, x + 150000, y + 470000, w - 300000, h - 560000, body, size, False, INK)

def table(s, x, y, w, cols, rows, widths, size=10, head=NAVY, rowh=None):
    nr = len(rows) + 1
    gt = s.shapes.add_table(nr, len(cols), Emu(x), Emu(y), Emu(w), Emu((rowh or 300000) * nr)).table
    tot = sum(widths)
    for i, wd in enumerate(widths): gt.columns[i].width = Emu(int(w * wd / tot))
    def fill(cell, t, bold, color, bg, sz):
        cell.text = ''; tf = cell.text_frame; tf.word_wrap = True
        cell.margin_left = cell.margin_right = Emu(70000); cell.margin_top = cell.margin_bottom = Emu(30000)
        p = tf.paragraphs[0]; r = p.add_run(); r.text = t; r.font.size = Pt(sz); r.font.bold = bold; r.font.color.rgb = color; r.font.name = 'Calibri'
        cell.fill.solid(); cell.fill.fore_color.rgb = bg
    for i, c in enumerate(cols): fill(gt.cell(0, i), c, True, WHITE, head, size)
    for ri, row in enumerate(rows):
        bg = WHITE if ri % 2 == 0 else CARD
        for ci, v in enumerate(row): fill(gt.cell(ri + 1, ci), v, ci == 0, INK if ci else NAVY, bg, size)
    if rowh:
        for r in gt.rows: r.height = Emu(rowh)
    return gt

# ------------------------------------------------------------------ 1 title
s = prs.slides.add_slide(BL); n[0] += 1
box(s, 0, 0, W, 6858000, NAVY); box(s, 0, 4754880, W, 73152, ACCENT)
text(s, 731520, 1250000, 10800000, 914400, 'ESM New Experience – the code base', 38, True, WHITE)
text(s, 731520, 2600000, 10515600, 1280160, 'What was built in the React UI layer, the API clients and the Apex – screens, client functions, services, the Agentforce coworker, its actions and the standard ESM operations underneath', 18, False, RGBColor(0xC9, 0xD3, 0xEA))
text(s, 731520, 5029200, 10515600, 914400, ['Technical walkthrough · November 2026', 'A working prototype on real ESM foundations, built with AI tools such as MeshMesh and Claude and a vibe-coding approach'], 13, False, RGBColor(0xC9, 0xD3, 0xEA))

# ------------------------------------------------------------------ 2 at a glance
s = slide('At a glance', 'Six layers, one repository, standard ESM underneath')
stats = [('2', 'React apps on Salesforce Multi-Framework (screens only, and screens + coworker)'), ('~16,200', 'lines of TypeScript across 128 UI source files (both apps)'),
         ('3', 'API clients in the browser: cart and quote, deal and orders, coworker'), ('3', 'Apex REST services: /esmcart, /esmquote/v1, /esmcoworker/v1'),
         ('17', 'Apex actions behind the Agent Script coworker (router + 4 subagents)'), ('60', 'Apex tests (22 app, 38 coworker), plus 16 file-reader tests')]
for i, (big, small) in enumerate(stats):
    x = 548640 + (i % 3) * 3749040; y = 1600000 + (i // 3) * 2250000
    box(s, x, y, 3474720, 2000000, CARD)
    text(s, x + 228600, y + 160000, 3017520, 700000, big, 36, True, ACCENT)
    text(s, x + 228600, y + 950000, 3017520, 1000000, small, 13, False, INK)

# ------------------------------------------------------------------ 3 architecture picture
s = slide('Architecture', 'How the layers fit together')
pic = s.shapes.add_picture(HERE + 'technical.png', Emu(0), Emu(1250000), height=Emu(5150000)); pic.left = int((W - pic.width) / 2)

# ------------------------------------------------------------------ 4 repository
s = slide('Repository', 'One Git repository installs everything')
table(s, 548640, 1450000, 11094720, ['Folder', 'What it holds', 'Deploys as'], [
    ['app/', 'esmWorkingCart UI bundle · EsmCartApi, EsmQuoteSetup + tests · Lightning app · permission sets · approval process, queue, workflow · deploy / pre-check / post-check / uninstall scripts', 'ESM New Experience (Preview)'],
    ['coworker/', 'esmWorkingCartCoworker UI bundle · Agent Script bundle ESM_Coworker · 33 Apex classes + 6 test classes · ESM_Coworker_Request__c · ESM_Coworker_Check__mdt (4 checks) · ESM_Coworker_Wording__mdt · prompt template · permission set · scripts', 'ESM New Experience + Coworker (Preview) and the ESM Coworker agent'],
    ['data/catalog/', 'BT catalog DataPacks (38 products, attributes, catalogs, price list, pricing variables, promotions, rules) with stage, link, verify and post-load scripts', 'Catalog in ESM'],
    ['data/seed/', 'seed.py (Northgate Retail demo: 2 quotes, 1,240 locations, templates, discounts) · reset.py (back to the start)', 'Demo data'],
    ['install.sh', 'Pre-check → catalog → finish catalog → demo data → app → coworker (publishes the agent) → post-check; validate-only and skip options', 'One-command install'],
    ['docs/ · .kiro/', 'Install guide, BT document, decks, architecture diagrams · steering files and task guides for BT’s AI tooling', '–'],
], [1.4, 6.4, 2.6], size=12)

# ------------------------------------------------------------------ 5 UI stack
s = slide('React UI layer', 'The stack and the app shell')
card(s, 548640, 1450000, 3600000, 4700000, 'Stack', ['React 19 + TypeScript 5.9', 'Vite 7 build, Vitest', 'Tailwind CSS 4 + lucide icons', 'react-router 8 (one route: Home)', 'xlsx – reads Excel/CSV in the browser', 'pdf.js – reads PDF text in the browser', 'Packaged as UI bundles on Salesforce Multi-Framework; runs inside Salesforce as the signed-in user'], 13.5)
card(s, 4297680, 1450000, 3600000, 4700000, 'Two bundles, one code base', ['esmWorkingCart → app “ESM New Experience (Preview)”', 'esmWorkingCartCoworker → app “… + Coworker (Preview)”', 'Same pages; the coworker bundle adds coworker/ (panel, cards, document reading, conversation state) and the coworker client', 'Today’s ESM app and the Account / Opportunity pages are untouched'], 13.5)
card(s, 8046720, 1450000, 3596640, 4700000, 'App shell', ['routes.tsx → AppLayout → Home', 'AppLayout mounts UpdateBar: tells an open tab when a newer build is deployed', 'Home owns the quote, the tab, the selection and the working cart; renders StartPage when there is no quote', 'components/ui: shared buttons, dialogs, inputs; hooks/useAsyncData', 'Deep links: c__quoteId, c__tab, c__account, c__opportunity'], 13.5)

# ------------------------------------------------------------------ 6-7 screens
s = slide('React UI layer', 'Screens (1 of 2)')
table(s, 548640, 1400000, 11094720, ['Screen', 'Components', 'What it does'], [
    ['Start page', 'StartPage, NewDealPanel', 'Create Enterprise Quote (customer, open or new opportunity, quote name, price list); recent quotes; Ask the coworker'],
    ['Quote page', 'Home', 'Header with totals and customer strip; actions Coworker, Add Assets, Add Products, Discounts, Create Final Orders; tabs'],
    ['Summary', 'SummaryTab, LineSettings, Waterfall', 'One row per root line; totals across locations; price trail on hover; discounts per charge; key settings, all settings in place, settings search; filters incl. Setting; quick views; export'],
    ['Location', 'LocationsTab, AddSitesPanel, ScopePanel', 'Filters, multi-word search, pasted lists, select thousands, save as quote group; add sites one by one or from a file; installed-product badge'],
    ['Add products', 'FindProducts, CartTemplates', 'The offers ESM shows (CpqCartGetOffers) with list prices, filters, eligibility per location from ESM’s matrix with reasons, configurations per target set, cart templates'],
], [1.4, 2.6, 6.4], size=12.5)
s = slide('React UI layer', 'Screens (2 of 2)')
table(s, 548640, 1400000, 11094720, ['Screen', 'Components', 'What it does'], [
    ['Working cart', 'WorkingCart, CartTree, AttrSelect', 'Bundles by level, structure from ESM getCartsItems; settings with rules (chained, up to 3 passes); add-ons and Relies On; promotions; Adjust Price (%, amount, override; monthly, one-time); eligibility gate, then Apply'],
    ['Discounts', 'DiscountsPanel, DiscountDetails, ApprovalBadge', 'Template or custom quote discounts; custom ones sent for approval with a reason; approve / reject; also inside a working cart (saved with Apply)'],
    ['Orders', 'OrdersTab, FinalOrdersPanel, SuborderPane', 'Checklist before Create Final Orders; primary order and suborders with filters, chips, sort, export; split view with products and settings'],
    ['Shared', 'Filters, ConfirmDialog, ui, Waterfall', 'MultiSelect, AddedFilter, FilterChips, SortSelect, QuickViews, Hl (highlight), downloadCsv; useConfirm; IconTile, Card; PriceHover, WaterfallTable, PriceImpact'],
    ['Coworker', 'CoworkerPanel, CoworkerButton, DocumentPlanCard', 'Conversation with cards (Apply, Review, Undo, Discard); plan cards from documents with one choice per wording'],
], [1.4, 2.9, 6.1], size=12)

# ------------------------------------------------------------------ 8 state and patterns
s = slide('React UI layer', 'State and patterns that make it fast and safe')
card(s, 548640, 1450000, 5400000, 2250000, 'Server does the heavy lifting', ['Summary and Location lists are paged, searched, filtered and counted on the server, so thousands of lines and locations stay fast', 'Totals across locations are computed once on the server, not by summing pages'], 13.5)
card(s, 6243320, 1450000, 5400000, 2250000, 'Staged edits, priced once', ['Settings are staged in the working cart; only settings with rules call ESM straight away (rules only, no pricing); Save prices once', 'Cancel restores values through the rules and prices once'], 13.5)
card(s, 548640, 3900000, 5400000, 2250000, 'Coworker sees the screen', ['screenBus shares what is open: the selection, the open working cart, the Discounts panel', 'Each request carries quote, tab, cart and selection, so “these” means what the user selected'], 13.5)
card(s, 6243320, 3900000, 5400000, 2250000, 'Conversation per quote', ['useCoworker keeps each quote’s conversation in the browser tab and polls running requests', 'New conversation starts a new generation: earlier checks stop and nothing old is written back'], 13.5)

# ------------------------------------------------------------------ 9 coworker UI
s = slide('React UI layer', 'The coworker in the screens')
table(s, 548640, 1400000, 11094720, ['Module', 'Responsibility'], [
    ['CoworkerPanel', 'Panel opened from the header (or “/”), closed by default; starters on the start page; “To check” badge from the checks; cards with Apply, Review, Undo, Discard; screen cards that open a screen'],
    ['DocumentPlanCard', 'One card per document: facts first (on the quote, new, need input), then one choice per distinct wording with catalog values only; exact references (requirement page and section, site rows, site refs)'],
    ['useCoworker', 'Conversation state, ask / attach / answer / act, polling until ESM finishes, saved per quote in the tab, New conversation'],
    ['readFile', 'Excel/CSV: header detection, real spreadsheet row numbers, no AI · PDF: text with “--- page N ---” markers · scanned PDF: refused politely'],
    ['screenBus', 'Shares the discount selection, the open working cart and whether the coworker is open, without passing props through every page'],
    ['Home integration', 'Proposed strip on the Summary before Apply; Review opens the prepared cart in the normal working cart; refresh after Apply'],
], [2.0, 8.4], size=12.5)

# ------------------------------------------------------------------ 10 api overview
s = slide('API clients', 'Three clients, three kinds of back end')
card(s, 548640, 1450000, 3600000, 2450000, 'api/esmCart.ts', ['53 functions · quote, locations, Summary, working cart, discounts, templates', 'Calls EsmCartApi, the standard Cart APIs and ESM integration procedures'], 13.5)
card(s, 4297680, 1450000, 3600000, 2450000, 'api/quoteSetup.ts', ['10 functions · deals, locations, customer view, final orders, suborders', 'Calls EsmQuoteSetup (/esmquote/v1)'], 13.5)
card(s, 8046720, 1450000, 3596640, 2450000, 'api/coworker.ts', ['7 functions · ask, get, op, setState, document, answers, insights', 'Calls EsmCoworkerApi (/esmcoworker/v1)'], 13.5)
table(s, 548640, 4150000, 11094720, ['Back end', 'Path', 'Used for'], [
    ['Custom Apex (read-heavy, aggregated)', '/services/apexrest/esmcart · /esmquote/v1 · /esmcoworker/v1', 'Paged lists, facets, totals, price trails, settings, discounts, deals, orders, coworker'],
    ['Standard Cart APIs', '/services/apexrest/vlocity_cmt/v2/cpq/carts', 'Add items, pricing, settings and rules, promotions, adjustments, bundle children, quantities'],
    ['ESM integration procedures', '/services/apexrest/vlocity_cmt/v1/integrationprocedure', 'Create working cart, apply to quote (and batch), edit lines, link products, quote groups'],
], [2.6, 4.2, 4.2], size=11)

# ------------------------------------------------------------------ 11 esmCart.ts
s = slide('API clients', 'esmCart.ts – every function, by target')
table(s, 548640, 1400000, 11094720, ['Area', 'Functions', 'Target'], [
    ['Quote and catalog', 'quotes · context · catalog · eligibility · bulkEligibility · templates · appliedPromotions', 'EsmCartApi'],
    ['Locations', 'members · memberIds · memberList · memberListIds · memberFacets', 'EsmCartApi'],
    ['Quote groups', 'createGroup', 'ESM procedure create_NewGroupAssignMembers'],
    ['Summary', 'summaryLines · summaryFacets · rootItems · quoteLines', 'EsmCartApi'],
    ['Working cart lifecycle', 'createWorkingCart · applyToQuote · applyToQuoteBatch · openForEdit · saveEdit · discardCart', 'ESM procedures create_WorkingCart, AddQMQGToWC_CopyToEQ(Batch), CloneModifyTo_SalesQLIs, CloneSalesQToWC_Discounts; EsmCartApi finishedit'],
    ['Cart items and pricing', 'addToCart · priceCart · cartLineIds · setQuantity · removeLine · cloneLine · addChild · bundleRecord', 'Cart API'],
    ['Settings and rules', 'getAttributes · setAttributes · applyRules · checkRules · saveAttributes · applyBundleRules · lineTree (with bundleStructure once per session)', 'Cart API (lineTree, bundleStructure: EsmCartApi)'],
    ['Promotions and prices', 'applyPromotion · removePromotion · adjustPrice · removeAdjustment', 'Cart API'],
    ['Links', 'linkProducts · delink', 'ESM procedures ESM_LinkProducts, ESM_DelinkRelatedItemFromCart'],
    ['Templates', 'applyTemplate', 'EsmCartApi'],
    ['Quote discounts', 'discounts · discountPreview · addDiscount · removeDiscount · decideDiscount · resubmitDiscount · applyDiscount · syncDiscounts · repriceAll (ESM background pricing, followed with repricestatus)', 'EsmCartApi'],
], [2.1, 5.3, 3.6], size=11)

# ------------------------------------------------------------------ 12 quoteSetup and coworker clients
s = slide('API clients', 'quoteSetup.ts and coworker.ts')
table(s, 548640, 1400000, 5400000, ['quoteSetup.ts', 'Calls'], [
    ['accounts · opportunities · priceLists', 'GET accounts, opportunities, pricelists'],
    ['createQuote', 'POST createquote'],
    ['addMembers', 'POST addmembers'],
    ['account', 'GET account (customer view)'],
    ['orderPreview · createFinalOrders', 'GET orderpreview · POST createfinalorders'],
    ['orders · suborder', 'GET orders (filters, sort) · GET suborder'],
], [2.6, 2.8], size=11)
table(s, 6243320, 1400000, 5400000, ['coworker.ts', 'Calls'], [
    ['ask', 'POST /requests (quote, tab, cart, selection, text, session)'],
    ['document', 'POST /documents (rows or text)'],
    ['get', 'GET /requests/{id}'],
    ['op', 'POST …/proposals/{id}/apply | undo | discard | recheck'],
    ['answers · setState', 'POST …/answers · POST …/state'],
    ['insights', 'GET /insights (the “To check” items)'],
], [1.8, 3.6], size=11)
text(s, 548640, 4700000, 11094720, 1200000, ['Every call goes through one fetch helper that runs as the signed-in user, labels calls with the user action for timing (perfAction), and turns ESM messages into plain errors on screen.'], 13, False, GREY)

# ------------------------------------------------------------------ 13 apex overview
s = slide('Apex', 'Three REST services, a coworker runtime, no pricing logic')
card(s, 548640, 1450000, 3600000, 4700000, 'App package', ['EsmCartApi – /esmcart (about 2,190 lines): quote, catalog, locations, Summary, working cart, discounts, repricing', 'EsmEligibility (about 190 lines): Bulk Eligibility API', 'EsmQuoteSetup – /esmquote/v1 (about 660 lines): deals, locations, customer view, final orders, suborders', 'Tests: 4 classes (22 tests), with a contract test on the org’s eligibility matrix'], 13.5)
card(s, 4297680, 1450000, 3600000, 4700000, 'Coworker package', ['EsmCoworkerApi – /esmcoworker/v1', 'Runtime: store, gateway, jobs and batches, cleanup', 'Document reading: EsmCwDocument, EsmCwMatch', 'ESM wrappers and lookups: EsmCwEsm, Settings, Promotions, Templates', '17 agent actions EsmCw_*', 'Tests: 6 classes, 38 tests'], 13.5)
card(s, 8046720, 1450000, 3596640, 4700000, 'Design rules', ['with sharing, runs as the signed-in user', 'Reads ESM data and calls standard ESM operations; never computes a price', 'Heavy work in background jobs, one step per transaction', 'Every change is a proposal the user applies; undo for everything'], 13.5)

# ------------------------------------------------------------------ 14 EsmCartApi
s = slide('Apex', 'EsmCartApi – /services/apexrest/esmcart')
table(s, 548640, 1400000, 11094720, ['Route', 'Method', 'What it returns or does'], [
    ['quotes · context', 'getQuotes · getContext', 'Recent Enterprise Quotes; the quote with totals, customer, groups, discounts'],
    ['catalog · eligibility · bulkeligibility · templates', 'getCatalog · getEligibility · EsmEligibility · getTemplates', 'ESM offers with list prices; eligibility from ESM’s matrix, once per distinct location context; approved cart templates'],
    ['members · memberlist(ids) · memberfacets · memberids', 'getMembers · getMemberList · getMemberListIds · getMemberFacets · getMemberIds', 'Locations paged, searched and filtered; ids for “select all”; counts per filter value'],
    ['summarylines · summaryfacets · rootitems · quotelines', 'getSummaryLines · getSummaryFacets · getRootItems · getQuoteLines', 'Summary rows with price trail and settings; facets incl. settings; items of a line; lines of a cart'],
    ['cart · linetree · bundlestructure · appliedpromotions', 'getCart · getLineTree · bundleStructure · getAppliedPromotions', 'A working cart; a bundle’s lines, rules and links; its structure from ESM getCartsItems; applied promotions from CPQ_GetPromotionsAppliedToCart'],
    ['save · finishedit · applytemplate · reprice · repricestatus', 'saveToQuote · finishEdit · applyTemplate · startReprice · repriceStatus', 'Apply a cart to the quote; finish editing (fallback through ESM deletes); apply a template; reprice: one priceCart, or ESM background bulk pricing with its progress'],
    ['discounts · discountpreview · adddiscount · removediscount', 'getDiscounts · previewDiscount · addDiscount · removeDiscount', 'Quote discounts; the effect before saving; add and remove'],
    ['decidediscount · resubmitdiscount · applydiscount · syncdiscounts', 'decideDiscount · resubmitDiscount · applyApprovedDiscount · syncDiscounts', 'Approve or reject with a reason; resubmit; apply once approved; sync to a working cart'],
], [3.4, 3.8, 4.2], size=11)

# ------------------------------------------------------------------ 15 EsmQuoteSetup
s = slide('Apex', 'EsmQuoteSetup – /services/apexrest/esmquote/v1')
table(s, 548640, 1400000, 11094720, ['Route', 'Method', 'What it does'], [
    ['accounts · opportunities · pricelists', 'accounts · opportunities · priceLists', 'Business accounts with quote counts; open opportunities; active price lists (B2B Pricelist first)'],
    ['createquote', 'createQuote', 'Enterprise Quote through ESM’s B2BCmexCreateQuoteInvocable, on an open or new opportunity'],
    ['addmembers', 'addMembers', 'Locations via B2BCmexCreateQuoteMembers (duplicate check; the site name kept by ESM in Title), into their quote group through create_NewGroupAssignMembers or AddMem_ToQG, then ESM_AddressValidation and ESMIntentQualifySites'],
    ['account', 'account', 'Customer view: other quotes, installed products by location (service account or street and postcode), orders'],
    ['orderpreview · createfinalorders', 'orderPreview · createFinalOrders', 'What Create Final Orders will create and what blocks it; runs b2bExpress_SalesOrder'],
    ['orders · suborder', 'orders · suborder · attributesOf / attrDefs', 'Primary order and suborders with filters, counts, sort; one suborder with products and labelled settings'],
], [2.8, 3.0, 5.6], size=12.5)

# ------------------------------------------------------------------ 16 coworker runtime
s = slide('Apex', 'Coworker service and runtime')
table(s, 548640, 1400000, 11094720, ['Class', 'Role'], [
    ['EsmCoworkerApi', 'REST: POST requests, documents; GET requests/{id}; POST proposals apply | undo | discard | recheck | answers | state; GET insights'],
    ['EsmCoworkerStore', 'Short-term memory: one ESM_Coworker_Request__c per turn (context, status, reply, proposals); money and scope helpers'],
    ['EsmCoworkerTurnJob → EsmCoworkerGateway', 'Queueable as the user: tags the message with the context, sends it to ESM_Coworker, stores the reply and its cards'],
    ['EsmCoworkerDocJob → EsmCwDocument', 'Reads rows or PDF text (prompt template ESM_Parse_Site_Document), matches sites and catalog, builds one plan card with exact references'],
    ['EsmCoworkerApplyJob · EsmCoworkerStepBatch', 'Runs Apply / Undo of a card step by step with standard ESM operations, waiting on ESM between steps'],
    ['EsmCoworkerPlanJob · EsmCoworkerPlanBatch', 'Applies or undoes a whole document plan in steps (locations, groups, lines), so long plans are not limited'],
    ['EsmCwEsm · EsmCwSettings · EsmCwPromotions · EsmCwTemplates', 'Thin wrappers: add product, set attribute, promotion, template, reprice, apply to quote, discard, delete lines, shared promotions removed whole and applied again; settings and allowed values'],
    ['EsmCoworkerCleanup', 'Scheduled nightly: discards open proposals older than 24 hours with their scratch carts'],
], [3.6, 7.4], size=12)

# ------------------------------------------------------------------ 17 agent and actions
s = slide('Agentforce coworker', 'Agent Script agent and its 17 actions')
box(s, 548640, 1400000, 3200000, 4800000, CARD)
text(s, 700000, 1520000, 2900000, 4600000, [[('ESM_Coworker', True)], 'Agent Script (AiAuthoringBundle), published and activated by the installer', '', [('Router → 4 subagents', True)], 'Sites and offers', 'Discounts', 'Explain', 'Customer, deals and orders', '', [('Rules', True)], 'Figures only from action results, quoted exactly · asks, never guesses · never applies · says where its information comes from'], 12)
table(s, 3950000, 1400000, 7693360, ['Subagent', 'Read actions', 'Proposal / card actions'], [
    ['Sites and offers', 'FindLocations · FindProducts · CheckEligibility · FindPromotions · FindTemplates · Customer', 'PrepareCart · PrepareTemplate · PrepareGroup'],
    ['Discounts', 'QuoteDiscounts', 'DraftDiscount'],
    ['Explain', 'FindQuoteLines · ExplainPrice · QuoteDiscounts · QuoteCheck', '–'],
    ['Customer, deals and orders', 'Customer · StartDeal · OrderReadiness', 'OpenScreen'],
], [2.0, 4.2, 2.4], size=12.5)
text(s, 3950000, 4250000, 7693360, 1800000, ['All actions are Apex invocable classes named EsmCw_<Action>. Read actions only read ESM and remember what they found (for “these”). Proposal actions prepare a real ESM working cart or draft and return a card; nothing reaches the quote until the user clicks Apply.'], 12, False, GREY)

# ------------------------------------------------------------------ 18 request lifecycle
s = slide('Agentforce coworker', 'One request, end to end')
steps = [('1', 'Ask', 'Seller types in the panel; useCoworker sends quote, tab, open cart and selection'), ('2', 'Store', 'EsmCoworkerApi creates the request record and queues the turn'),
         ('3', 'Think', 'TurnJob → Gateway → ESM_Coworker; the router picks a subagent'), ('4', 'Act', 'EsmCw_* actions read ESM or prepare a working cart / draft'),
         ('5', 'Show', 'Reply and card saved; the panel polls and shows it; Proposed strip on the Summary'), ('6', 'Apply', 'Seller applies; ApplyJob runs standard ESM operations as the user'),
         ('7', 'Refresh', 'Summary and totals refresh; Undo stays on the card')]
for i, (num, h, b) in enumerate(steps):
    x = 548640 + i * 1590000
    box(s, x, 1650000, 1480000, 3300000, CARD)
    box(s, x + 120000, 1770000, 460000, 460000, ACCENT, shape=MSO_SHAPE.OVAL)
    text(s, x + 120000, 1830000, 460000, 360000, num, 16, True, WHITE, PP_ALIGN.CENTER)
    text(s, x + 120000, 2370000, 1260000, 360000, h, 15, True, NAVY)
    text(s, x + 120000, 2800000, 1260000, 2100000, b, 11, False, INK)
text(s, 548640, 5250000, 11094720, 800000, 'Documents follow the same path through /documents → DocJob → EsmCwDocument (prompt template for PDFs), and a whole plan applies through PlanJob / PlanBatch.', 12, False, GREY)

# ------------------------------------------------------------------ 19 ESM operations
s = slide('Standard ESM', 'The standard operations everything runs on')
table(s, 548640, 1400000, 11094720, ['Purpose', 'Standard ESM operation', 'Called from'], [
    ['Working carts', 'create_WorkingCart · AddQMQGToWC_CopyToEQ (+ Batch) · CloneModifyTo_SalesQLIs · CloneSalesQToWC_Discounts', 'esmCart.ts, EsmCwEsm'],
    ['Cart items, pricing, settings', 'Cart APIs v2: items, pricing, itemattributes, promotions, adjustments', 'esmCart.ts'],
    ['Cart actions for the coworker', 'CpqCartAddProduct · CpqCartUpdateProductAttributes · CpqCartAddPromotion · SalesConfigTemplateApply', 'EsmCwEsm'],
    ['Quote groups and links', 'create_NewGroupAssignMembers · AddMem_ToQG · Remove_QuoteGroup · ESM_LinkProducts · ESM_DelinkRelatedItemFromCart', 'esmCart.ts, EsmQuoteSetup, coworker'],
    ['Quotes, locations and checks', 'B2BCmexCreateQuote · B2BCmexCreateQuoteMembers · b2bExpress_DeleteMembers · ESM_AddressValidation · ESMIntentQualifySites · B2BCmexAsyncJobStatus', 'EsmQuoteSetup, coworker'],
    ['Catalog and promotions', 'CpqCartGetOffers · CPQ_GetPromotionsAppliedToCart · ESM_DeleteAppliedPromotions', 'EsmCartApi, coworker'],
    ['Eligibility', 'ESM’s product eligibility matrix, read in bulk (Bulk Eligibility API) and enforced before apply', 'EsmEligibility, CheckEligibility'],
    ['Pricing and rules', 'Pricing plan and configuration rules from compiled data; priceCart; background bulk pricing (VOIAsyncProcess, ESM_ExecuteBulkPriceLineItems)', 'Cart APIs, EsmCartApi'],
    ['Discounts, approvals and orders', 'postCartsDiscounts · deleteCartDiscount · accepted custom approval hold · b2bExpress_SalesOrder', 'EsmCartApi, EsmQuoteSetup'],
], [2.4, 5.6, 2.4], size=12.5)

# ------------------------------------------------------------------ 20 data and security
s = slide('Data and security', 'What is stored, and who can do what')
table(s, 548640, 1400000, 5400000, ['Object / metadata', 'Purpose'], [
    ['ESM_Coworker_Request__c', 'One coworker turn: quote, text, context, status, reply, proposals, session, timing'],
    ['ESM_Coworker_Check__mdt', '4 checks: access check, awaiting approval, approved not applied, group below expected'],
    ['ESM_Parse_Site_Document', 'Prompt template that reads document text into sites and requirements'],
    ['Approval process, queue, workflow', 'Custom quote discounts to ESM Discount Approvals'],
    ['ESM records', 'Quote, QuoteLineItem, QuoteMember, QuoteGroup, QuoteDiscount, Product2, Order'],
], [2.2, 3.2], size=12)
table(s, 6243320, 1400000, 5400000, ['Permission set', 'Who'], [
    ['ESM_Working_Cart_Access', 'Users of ESM New Experience'],
    ['ESM_Coworker_Access', 'Users of the coworker (with ESM_Working_Cart_Access)'],
    ['Prompt Template User', 'Users who attach documents (Salesforce standard)'],
    ['ESM_Working_Cart_Deploy', 'Installers'],
], [2.4, 3.0], size=11)
text(s, 6243320, 4300000, 5400000, 1500000, ['Everything runs as the signed-in user with sharing: the same access, sharing and approvals as in ESM today. Separate preview apps; nothing existing changed.'], 12, False, GREY)

# ------------------------------------------------------------------ 21 quality
s = slide('Quality', 'How it is tested and kept healthy')
card(s, 548640, 1450000, 3600000, 4700000, 'Automated', ['App: 22 tests – quote, cart, Summary, locations, discounts, repricing, bundle structure, eligibility (with a contract test on the org’s matrix), orders', 'Coworker: 38 tests – requests, every card kind with apply and undo, document plans, shared promotions through ESM, eligibility, customer view; file reader: 16 tests', 'Pipeline check on every pull request: 27 writes, all explained'], 13.5)
card(s, 4297680, 1450000, 3600000, 4700000, 'Live in esm264', ['Demo quotes with 1,240 locations', 'Multi-level BT Net Managed with rules, eligibility, quote discounts with approval, promotions, templates', 'RFP PDF and site-schedule plans checked row by row against the files', 'Create Final Orders with suborders'], 13.5)
card(s, 8046720, 1450000, 3596640, 4700000, 'Operations', ['Installer pre-checks and post-checks', 'Newer-version notice in both apps', 'Demo reset script', 'After an industries package upgrade: Standard Cart APIs setting on, then Generate Compile Data for the B2B Pricelist'], 13.5)

# ------------------------------------------------------------------ 22 extending
s = slide('Extending it', 'Where to add the next thing')
table(s, 548640, 1400000, 11094720, ['To add…', 'Change', 'Then'], [
    ['A screen or a column', 'pages/<Screen>.tsx (both bundles) and, if new data is needed, a route in EsmCartApi or EsmQuoteSetup', 'npm run build, deploy the UI bundle; add an Apex test for the route'],
    ['A cart operation', 'A function in api/esmCart.ts calling the standard Cart API or ESM procedure', 'No Apex needed when ESM already offers it'],
    ['A coworker skill', 'An EsmCw_<Action> invocable class, the action and its rule in ESM_Coworker.agent', 'Add a test, deploy, publish a new agent version'],
    ['A “to check” item', 'A record of ESM_Coworker_Check__mdt (title, condition, screen)', 'Deploy; the badge and the coworker pick it up'],
    ['BT’s own catalog', 'DataPacks in data/catalog and the seed configuration', 'install.sh, then Generate Compile Data'],
], [2.2, 5.4, 3.4], size=13)

prs.save(HERE + 'ESM_New_Experience_Code_Base.pptx')
print('saved', n[0], 'slides')
