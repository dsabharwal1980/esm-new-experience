"""ESM_Custom_Deviation_Register.docx – every custom component that deviates from standard ESM / CME APIs, IPs and actions, with detailed reasoning,
the design of the recommended changes (catalog, Bulk Eligibility API, enforcement, labels, performance, tests) and governance. Also writes DEVIATIONS.md."""
import collections
from docx import Document
from docx.shared import Pt, Cm, RGBColor, Inches
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
from docx.oxml import OxmlElement
from deviations_data import CATS, REASONS, DECISIONS, REG, STATUS

NAVY = RGBColor(0x00, 0x1E, 0x5B); BLUE = RGBColor(0x01, 0x76, 0xD3); GREY = RGBColor(0x5C, 0x5C, 0x5C)
HERE = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/codebase-doc/'
doc = Document()
st = doc.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
for lvl, size in ((1, 15), (2, 12.5), (3, 11)):
    h = doc.styles[f'Heading {lvl}']; h.font.name = 'Calibri'; h.font.size = Pt(size); h.font.color.rgb = NAVY; h.font.bold = True
sec = doc.sections[0]; sec.orientation = WD_ORIENT.LANDSCAPE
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

def table(headers, rows, widths, font=8.5, first_bold=True, header=True):
    t = doc.add_table(rows=1 if header else 0, cols=len(headers)); t.style = 'Table Grid'; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    lay = OxmlElement('w:tblLayout'); lay.set(qn('w:type'), 'fixed'); t._tbl.tblPr.append(lay)
    tot = sum(widths); ws = [Cm(FULL * w / tot) for w in widths]
    if header:
        for i, h in enumerate(headers):
            c = t.rows[0].cells[i]; c.text = ''; r = c.paragraphs[0].add_run(h); r.bold = True; r.font.size = Pt(font); r.font.color.rgb = RGBColor(255, 255, 255); shade(c, '001E5B')
    for ri, row in enumerate(rows):
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cells[i].text = ''; r = cells[i].paragraphs[0].add_run(str(v)); r.font.size = Pt(font); r.bold = first_bold and i == 0
            if not header and i == 0: shade(cells[i], 'EEF5FD')
            elif header and ri % 2: shade(cells[i], 'EEF5FD')
    for i, w in enumerate(ws): t.columns[i].width = w
    for row in t.rows:
        for i, w in enumerate(ws): row.cells[i].width = w
    doc.add_paragraph().paragraph_format.space_after = Pt(1)

# ================================================================== cover
p('BT BUSINESS × SALESFORCE', bold=True, size=9.5, color=BLUE, after=1)
p('ESM New Experience – register of custom components and deviations from standard ESM', bold=True, size=20, color=NAVY, after=1)
p('Every place where the prototype uses its own code instead of, or in addition to, the standard ESM / CME APIs, integration procedures, DataRaptors and packaged actions. For each one: what was built, the standard alternative, the detailed reasoning for the choice, the evidence, the risk and the decision. Section 4 designs the changes, including the Bulk Eligibility API; section 3b records what the build of 14–15 November did. Revised 15 November 2026: every Replace, Redesign and Remove item is done, and the approval hold for custom discounts is an accepted custom solution.', size=10.5, color=GREY, after=6)
p('Sources: the esm-new-experience repository (all non-test Apex, UI and metadata were scanned for direct writes, own queries and own logic) and the esm264 org (Vlocity CMT 900.665). Measurements were taken in esm264. Companion document: “ESM New Experience – what it reuses from ESM” (every procedure, Cart API and action used). November 2026.', italic=True, size=9, color=GREY, after=8)

# ================================================================== 1 how to read
doc.add_heading('1. How to read this register', 1)
p('Each deviation has an ID that is also used in code reviews and the repository register (docs/DEVIATIONS.md). D = direct write, R = custom read or logic, N = new component.', size=9.5)
table(['Category', 'Meaning'], [[k, v] for k, v in CATS.items()], [2.5, 22.2], font=9)
table(['Reason code', 'Meaning'], [[k, v] for k, v in REASONS.items()], [2.5, 22.2], font=9)
table(['Decision', 'Meaning'], [[k, v] for k, v in DECISIONS.items()], [2.5, 22.2], font=9)

# ================================================================== 2 summary
doc.add_heading('2. Summary', 1)
by_dec = collections.Counter(r['decision'] for r in REG)
dw = [r for r in REG if r['id'].startswith('D')]; rr = [r for r in REG if r['id'].startswith('R')]; nn = [r for r in REG if r['id'].startswith('N')]
table(['Measure', 'Count', 'Items'], [
    ['Direct writes to ESM data', str(len(dw)), ', '.join(r['id'] for r in dw) + ' – D-03 to D-08 now go through ESM; D-02 (discounts in the cart) works through ESM handler methods. Two areas still write ESM records directly, both accepted: D-01 (custom discounts held for approval, now also released or added in the quote’s open working carts) and D-09 (removing the replaced lines after Edit, because ESM’s own edit save fails in this org before its delete). The pipeline check counts 31 writes: 13 on the app’s own records, 7 in unit-test stand-ins, 9 in D-01 and 2 in D-09.'],
    ['Custom reads and logic', str(len(rr)), ', '.join(r['id'] for r in rr)],
    ['New components (no ESM equivalent)', str(len(nn)), ', '.join(r['id'] for r in nn)],
    ['Decision: Replace', str(by_dec['Replace']), ', '.join(r['id'] for r in REG if r['decision'] == 'Replace')],
    ['Decision: Redesign', str(by_dec['Redesign']), ', '.join(r['id'] for r in REG if r['decision'] == 'Redesign') + ' – catalog and eligibility (section 4)'],
    ['Decision: Extension', str(by_dec['Extension']), ', '.join(r['id'] for r in REG if r['decision'] == 'Extension')],
    ['Decision: Accepted', str(by_dec['Accepted']), ', '.join(r['id'] for r in REG if r['decision'] == 'Accepted') + ' – the custom approval hold (agreed 15 November) and the clean-up after an edit while ESM\'s edit save fails (16 November)'],
    ['Status on 17 November', str(sum(1 for r in REG if STATUS.get(r['id'], '').startswith('Done'))) + ' done', 'Every item marked Replace, Redesign or Remove is done and tested in esm264; Keep and Extension items are kept as documented; no item is open.'],
    ['Decision: Keep', str(by_dec['Keep']), ', '.join(r['id'] for r in REG if r['decision'] == 'Keep')],
    ['Decision: Remove', str(by_dec['Remove']), ', '.join(r['id'] for r in REG if r['decision'] == 'Remove')],
], [5.0, 1.6, 18.1], font=9)
p('What the reasons show: only three choices were driven by a real gap in ESM: holding a discount unpriced until approval (D-01), line-scoped promotion removal (D-08) and whole-quote eligibility (R-02). Two were driven by measured performance: the catalog (R-01, 9.5 s through the standard route) and repricing (R-10). Most direct writes were build-speed shortcuts with a working standard route, which is why they are marked Replace. Pricing, rules, apply-to-locations and order creation are standard ESM throughout.', bold=True, size=10, color=NAVY)
p('Outcome of the build: four gaps in ESM were confirmed or found and are handled on ESM routes or documented: the hold until approval (accepted custom solution, D-01); promotions removable only as a whole (handled by removing and applying again through ESM, D-08); no supported bulk eligibility read (Bulk Eligibility API on ESM’s matrix, R-02); and ESM’s standard apply not checking the eligibility matrix (gate before apply, R-18). Two ESM behaviours were handled inside ESM’s own routes: new locations are named after the street (the site name goes in Title, D-05) and the member delete removes only the first member (one call per location, D-07).', bold=True, size=10, color=NAVY)
p('New since the reuse document: three direct writes in the coworker that were not listed before (D-06 location tidy-up in document plans, D-07 Undo removing locations, D-08 promotion items deleted before line removal), and a latent defect in the custom eligibility engine (R-02: the address-status context points to a field that does not exist).', size=9.5)

# ================================================================== 3 register
doc.add_heading('3. Register', 1)
table(['ID', 'Deviation', 'Category', 'Reason', 'Standard ESM / CME alternative', 'Decision', 'Status on 17 November'],
      [[r['id'], r['title'], r['cat'], r['reason'], r['esm'], r['decision'], STATUS.get(r['id'], 'Kept.')] for r in REG],
      [1.1, 4.0, 1.5, 1.3, 8.4, 1.8, 6.6], font=7)

# ================================================================== 4 designs
doc.add_heading('3b. Build results (14–17 November, esm264)', 1)
table(['Area', 'Result'], [
    ['Tests', 'App Apex tests 22/22, coworker Apex tests 37/37 (including the contract test against the org\'s eligibility matrix), file-reader tests 16/16; pipeline write check: 30 writes, all explained.'],
    ['Bulk Eligibility API', '1,240 locations in 0.1–0.3 s server time (20 distinct contexts); 1,670 locations in 0.07 s (1 context); about 1.5 s including the network.'],
    ['ESM evaluator', 'Not callable from outside the package (ESMCustomMatrixEligibilityImpl, B2BCmexAppHandler); EligibilityMatrixAction returns only pass/fail and needs a DataRaptor context. The API therefore evaluates ESM\'s matrix itself.'],
    ['Enforcement at apply', 'ESM\'s standard apply does not check the matrix (fibre-only offer put on a copper site in a test); both apps now leave such locations out (R-18).'],
    ['Catalog', 'Standard offers route: 60 offers for the Northgate quote, 1 price-list product hidden by ESM; about 3.4 s from the sandbox, loaded in parallel with the quote context (also 3.4 s), so opening a quote is not slower; cached 15 min in the browser.'],
    ['Create quote', 'Through B2BCmexCreateQuoteInvocable: 23 s (ESM\'s cart set-up) against about 2 s for the old direct insert.'],
    ['Locations and groups', 'Duplicate check moved to street and postcode (ESM always names a new location after its street); groups and counts through ESM procedures.'],
    ['Promotion removal', 'ESM_DeleteAppliedPromotions ignores lineItemIds (tested twice): removing a promotion from some lines of a shared applied promotion is still done directly (D-08).'],
    ['Documents', 'Northgate regression set matches the demo guide; generic files (US, Ireland, Netherlands, list without names, hotel RFP) planned correctly in the live screen.'],
    ['15 November', 'R-09, R-16 and R-17 done (see the register). Coworker counts fixed: location questions about access checks go to Find Locations, and questions about what needs attention, readiness or totals carry the quote-check figures with the message (instructions alone still let the agent answer without looking; it said three and twelve where the screens show 34). Live: 34 locations, 33,792.00 a month, 40,140.00 one-time; checks described as not blocking ordering.'],
    ['15 November, later', 'R-10: ESM background bulk pricing; 170-line load-test quote priced 170/170 in 3.5 min (ESM queue; the first run 1 min 40 s); a deliberately wrong line was restored to its price; items must be the root lines\' asset reference ids (line ids run but price nothing). R-08: bundle structure from ESM getCartsItems, the same 11 entries and prices for BT Net Managed; 2.4 s warm (13.5 s cold), fetched once per bundle per session. D-01: the custom discount request captured from ESM\'s own screen and reproduced; used when no approval hold applies.'],
    ['15 November, evening', 'D-01 accepted as a custom solution (approval hold). D-05/D-06: the site name goes to ESM in Title, which both ESM create routes keep (tested), so the write-back is gone. D-07 fix: ESM\'s member delete removes only the first member given, so Undo deletes one location per call. D-08: shared promotions removed whole and applied again through ESM (tested on a scratch quote: the remaining line priced 62.01 again). Direct writes now 28, all explained.'],
    ['16 November', 'Suborders: detail fixed (ESM keeps a parent as a line reference) and submit built on ESM\'s own procedures (b2bExpress_SubmitSubOrder; bulk as ESM\'s background job); ESM\'s submit fails in esm264 in the org\'s auto-assetize handler (to decide). Group lines carry one unit per location, as ESM\'s own apply (b2bExpress_updateQuantityAndReprice before the copy): 60 suborders at quantity 1, 34,542.00 a month = the quote. D-09 reopened and accepted: ESM\'s edit save fails before its delete and its copy shares the original\'s references; replaced records removed by record, quantity, adjustments and quote discounts restored through ESM (quote back to the cent).'],
    ['17 November', 'Apply to a group plus locations, or several groups: ESM\'s copy deletes the working cart, so each further target gets a cart ESM clones from the lines just created (tested: group 60 + 3 locations; two groups at 60 and 360). D-01: approval inside the working cart (Approve/Reject on the cart\'s card, decided on the quote\'s discount); applying releases the held copy in open carts or adds the discount to them (tested live: cart 16.46 → 13.46 a month). Pipeline check: 31 writes, all explained (13 own records, 7 test stand-ins, 9 D-01, 2 D-09).'],
    ['Still direct (documented)', 'D-01 held custom discounts and discounts on chosen products (accepted custom solution); D-02 working-cart edits through ESM handler methods; the remaining entries in the register marked Kept.'],
], [4.0, 20.7], font=8.5)

doc.add_heading('4. Design of the recommended changes', 1)
p('Status: built and deployed on 14–17 November (see 3b). The designs below are kept as written; where the build differed (for example the gate at apply, which turned out to be needed), 3b and section 5 record it.', italic=True, size=9.5, color=GREY)

doc.add_heading('4.1 Catalog through the standard offers route (R-01)', 2)
table(['Topic', 'Design'], [
    ['Source of the product list', 'The standard route decides which products are shown: CpqCartGetOffersInvocable (or getCartsProducts) for the quote, with the context of the selected locations, so ESM’s visibility and context rules apply. Our code no longer decides which products appear.'],
    ['List prices up front (kept)', 'For the product ids the standard route returns, the server adds the monthly and one-time list prices from the quote’s price list (the same EPC price-list entries as today). This keeps the reason the screen exists. The label says list price; the real price still comes from ESM after adding.'],
    ['Speed: cache', 'The result is cached in Platform Cache (org partition), keyed by price list + catalog + context + catalog version. The catalog version changes when compile data is generated or the platform cache is refreshed, so a catalog change is never hidden. Time to live: 8 hours.'],
    ['Speed: pre-warm', 'A scheduled job fills the cache for each active price list and the common contexts after compile data is generated and each night, so sellers do not wait for the 9.5 s first load.'],
    ['Speed: search and filters', 'Search and filters work on the cached list in the browser, so they stay instant (standard search measured 3.5 s).'],
    ['Paging', 'The first page is shown as soon as it arrives; further pages load in the background.'],
    ['When the standard call fails', 'The last cached list is shown with a notice “catalog from hh:mm”; adding a product still goes through ESM, which checks eligibility again.'],
    ['Coworker', 'EsmCw_FindProducts, EsmCw_CheckEligibility and document reading use the same cached standard list.'],
    ['To verify first', 'Whether the invocable returns the same set as getCartsProducts for a working cart, and whether ESM’s own API response cache is enabled in the org (it would reduce the cold time).'],
], [4.0, 20.7], font=9)

doc.add_heading('4.2 Bulk Eligibility API (R-02)', 2)
p('Goal: answer “how many of these locations cannot take each offer, and why” for thousands of locations, with ESM’s evaluator deciding, and as fast as today.', size=10)
table(['Topic', 'Design'], [
    ['Contract', 'POST /services/apexrest/esmcart/v2/eligibility. Input: quoteId; productCodes (optional, default: the products shown); scope (groupIds, memberIds, targetGroupIds, filters); mode = counts | members. Output: evaluatedBy (“ESM eligibility matrix, standard evaluator”), matrix name and version, number of locations, number of distinct contexts, per product: ineligible count, reasons (ESM error message, count, sample location ids), time taken, cache hit or miss.'],
    ['Key idea: evaluate each distinct context once', 'Eligibility depends only on the location fields the matrix uses (today connection type and city). Locations with the same values get the same answer. The 1,240 Northgate locations have only 20 distinct contexts; the 1,670-site load-test quote has 1. So ESM evaluates 20 times, not 1,240.'],
    ['Step 1', 'Read the matrix name from the CPQ setting and find which context fields the matrix rows use, from the matrix itself (not a hand-written list). This also removes the address-status defect.'],
    ['Step 2', 'One grouped query over the locations in scope on those fields gives the distinct contexts and how many locations each has.'],
    ['Step 3', 'For each distinct context, ESM’s standard evaluator decides. Option A (preferred): vlocity_cmt EligibilityMatrixAction with a small new DataRaptor (ESM_EligibilityContext) that supplies the context of one representative location. Option B, if A does not return a per-product answer: the standard offers route (4.1) with that context, reading which products ESM drops.'],
    ['Step 4', 'Multiply each context’s answer by its location count and return the totals per product, with ESM’s own error message as the reason.'],
    ['Cache', 'Keyed by quote + scope + matrix version + latest location change; 10 minutes. Repeated checks are instant.'],
    ['Large or many contexts', 'Up to about 25 contexts: answered in the call. More (for example if a future matrix uses postcode: 180 distinct on Northgate): run in the background with progress, as the coworker jobs do.'],
    ['Spike findings so far', 'EligibilityMatrixAction without a DataRaptor fails (NullPointerException), so the DataRaptor in step 3 is required. ESM’s evaluator class ESMCustomMatrixEligibilityImpl is not callable from outside the package, so it cannot be called directly. Both were tested in esm264 this week.'],
    ['Fallback if neither option works', 'Keep the current evaluator only as a labelled indicator, behind a parity test that compares its answers with ESM’s (getCartsProducts on a sample location for each context) on every release, and raise a bulk eligibility API with ESM Product.'],
    ['Who uses it', 'Add products (counts per offer), the working cart Apply step (4.3), the coworker (Check Eligibility, Prepare Cart, document plans). It replaces getEligibility everywhere.'],
], [4.0, 20.7], font=9)

doc.add_heading('4.3 Enforcement when applying to locations', 2)
table(['Topic', 'Design'], [
    ['What ESM already enforces', 'Eligibility when a product is added to a cart (ContextRulesEnabled = True).'],
    ['What is not yet known', 'Whether the standard apply (AddQMQGToWC_CopyToEQ → cloneQliFromWCToEC) checks eligibility again per location when the cart’s lines are copied to many locations.'],
    ['Test', 'Apply BT_BB_500_ENHANCED (needs fibre access) to a group that contains non-fibre locations on a scratch quote, then undo.'],
    ['If ESM blocks or skips them', 'Nothing to add: ESM enforces. The screen shows what ESM did.'],
    ['If ESM copies them anyway', 'Before calling the standard apply, the server runs the Bulk Eligibility API and leaves out locations ESM’s matrix rejects; the user sees which locations were left out and why. This gate is new custom logic and will be added to the register as an extension.'],
], [4.0, 20.7], font=9)

doc.add_heading('4.4 Labels in the screens and the coworker', 2)
table(['Where', 'Label'], [
    ['Catalog prices', '“List price – ESM prices it when added”'],
    ['Eligibility counts', '“Checked by ESM eligibility rules (matrix version n) at hh:mm”; until 4.2 is live: “Indicator – ESM checks again when added”'],
    ['Discount preview', '“Estimate – ESM prices it when applied”'],
    ['Held custom discount', '“Awaiting approval – not priced yet”'],
    ['Catalog from cache after a failure', '“Catalog from hh:mm”'],
    ['Coworker cards', 'Each figure names its source (ESM price, ESM eligibility, estimate)'],
], [5.0, 19.7], font=9)

doc.add_heading('4.5 Performance – before, target and measured after the build', 2)
table(['Operation', 'Before', 'Standard ESM route (measured)', 'Target', 'Measured after the build (esm264)'], [
    ['Catalog, first page', 'about 1–2 s (own query)', 'getCartsProducts 9.5 s for 50 products', '1.5 s or less (warm cache)', 'CpqCartGetOffers about 3.4 s, loaded in parallel with the quote context (also 3.4 s), so opening a quote is not slower; cached 15 min in the browser'],
    ['Catalog search / filters', 'instant', '3.5 s per search', 'instant', 'instant (filters the cached list in the browser)'],
    ['Eligibility, 1,240 locations', 'one grouped query', 'per cart / member: 1,240 evaluations', '2 s or less for up to 25 contexts', '0.1–0.3 s server time for 20 contexts; about 1.5 s with the network; 1,670 locations (1 context) 0.07 s'],
    ['Summary page', 'about 2.5 s', '—', 'unchanged', 'unchanged'],
    ['Setting change without a rule', 'no call', 'one call per change', 'unchanged', 'unchanged'],
    ['Create custom discount', 'direct insert', 'postCartsDiscounts', 'no more than 1 s slower', 'postCartsDiscounts 1.2 s where no hold applies; held discounts unchanged'],
    ['Create Enterprise Quote', 'about 2 s (direct insert)', 'B2BCmexCreateQuoteInvocable', '—', 'about 23 s (ESM’s cart set-up)'],
    ['Reprice a large quote', 'priceCart in chunks from the screen', 'ESM background bulk pricing', 'no screen loop', '170 root lines in 1 min 40 s to 3.5 min (ESM’s queue), progress shown; up to 20 lines in one call'],
    ['Open a bundle', 'about 1.1 s server (own catalog read)', 'getCartsItems', '—', '2.4 s warm (13.5 s cold), once per bundle and session'],
    ['Add sites to a group', 'one transaction', 'AddMem_ToQG per group', 'same for up to 200; background above', 'through AddMem_ToQG / create_NewGroupAssignMembers; live tested'],
], [3.6, 3.8, 4.4, 3.6, 9.3], font=8)
p('Measured on the Northgate quotes (1,240 and 1,242 locations), the 170-line and 1,670-site load-test quotes and a scratch quote, from this sandbox (timings with the network include about 1.3 s of tool overhead).', size=9.5)

doc.add_heading('4.6 Test plan', 2)
table(['Test', 'What it proves', 'Pass when'], [
    ['Catalog parity', 'The products shown come from ESM', 'Same product set as getCartsProducts for the same quote and context'],
    ['Eligibility parity', 'ESM decides eligibility', 'For every product and distinct context, the API answer equals ESM’s'],
    ['Eligibility at scale', 'Speed holds', '1,240 and 1,670 locations within the targets in 4.5'],
    ['Enforcement', 'An ineligible product cannot reach a location', 'Test in 4.3 shows ESM or the gate leaves the location out'],
    ['Catalog change', 'The cache never hides a change', 'After compile data is generated, the next load shows the change'],
    ['Discount route', 'D-01 creation through ESM', 'Discount identical in ESM Pricing Controls; held discount changes no price'],
    ['Direct-write scan', 'No new direct writes', 'Pipeline check finds no DML on ESM objects outside the allow-list'],
    ['Apex tests', 'No regression', 'All tests pass, coverage of the new classes above 85%'],
    ['Upgrade contract', 'Reads still valid after an ESM upgrade', 'Contract tests for R-05 and the pricing log pass'],
], [4.0, 8.0, 12.7], font=9)

# ================================================================== 5 detailed reasoning
doc.add_heading('5. Detailed reasoning for each deviation', 1)
for r in REG:
    doc.add_heading(f"{r['id']}  {r['title']}", 3)
    table(['', ''], [
        ['Category / priority', f"{r['cat']}  ·  priority {r['pri']}"],
        ['Where in the code', r['where']],
        ['What was built', r['built']],
        ['Standard ESM / CME', r['esm']],
        ['Reason', ', '.join(REASONS[c.strip()].split(' – ')[0] for c in r['reason'].split(','))],
        ['Detailed reasoning', r['reasoning']],
        ['Evidence', r['evidence']],
        ['Risk / what is lost', r['risk']],
        ['Decision', f"{r['decision']} – {DECISIONS[r['decision']]}"],
        ['Status after the build', STATUS.get(r['id'], 'Kept.')],
        ['Target', r['target']],
        ['Proof it is done', r['proof']],
    ], [4.0, 20.7], font=8.5, header=False)

# ================================================================== 6 governance
doc.add_heading('6. Keeping every deviation documented (governance)', 1)
table(['Control', 'How it works'], [
    ['One register', 'docs/DEVIATIONS.md in the repository is the source of truth, generated from the same data as this document. No deviation without an ID.'],
    ['Marked in the code', 'Each deviating method carries a comment “ESM-DEVIATION D-nn / R-nn” so a reviewer finds the reasoning from the code and the code from the register.'],
    ['Pipeline check', 'tools/check_esm_writes.py runs on every pull request (.github/workflows/esm-governance.yml) and fails when non-test Apex writes records without an ESM-DEVIATION marker, unless the write is on the app’s own records or inside a unit-test stand-in. Today: 31 writes, all explained (17 Nov).'],
    ['Pull request template', 'Every change answers: does it deviate from standard ESM? If yes: register ID, the standard alternative, the reasoning, evidence (measurement or test), and an ESM solution architect as reviewer.'],
    ['Upgrade review', 'At each ESM upgrade the register is re-checked: contract tests for custom reads, and each Extension or gap item re-tested against the new release (for example whether ESM now holds a discount until approval).'],
    ['Product feedback', 'Gaps go to ESM Product: hold-until-approved discounts, line-scoped promotion removal, bulk eligibility (and the matrix check at apply), a whole-quote query API, locations named after the street, the member delete removing only the first member.'],
], [4.0, 20.7], font=9)

# ================================================================== 7 sequence
doc.add_heading('7. Order of work – all done', 1)
p('Every step below was built, deployed to esm264 and tested on 14–17 November.', size=9.5, color=GREY)
table(['#', 'Change', 'Register IDs', 'Effort'], [
    ['1', 'Bulk Eligibility API: DataRaptor spike, API, Add products, Apply, coworker; labels', 'R-02', '3–4 days'],
    ['2', 'Catalog through the standard offers route with cache and pre-warm', 'R-01, N-05', '3 days'],
    ['3', 'Enforcement test at apply; gate only if needed', '4.3', '0.5–1 day'],
    ['4', 'Quote groups and members through ESM procedures', 'D-04', '2–3 days'],
    ['5', 'Location tidy-up and Undo through ESM member procedures', 'D-05, D-06, D-07', '1–2 days'],
    ['6', 'Promotion removal through the standard route', 'D-08', '1 day'],
    ['7', 'Custom discount creation through postCartsDiscounts where no hold applies; the hold kept as an accepted custom solution', 'D-01', '3–5 days'],
    ['8', 'Create Enterprise Quote through ESM', 'D-03', '1–2 days'],
    ['9', 'Edit fallback, applied promotions, bulk repricing, bundle tree; remove unused code', 'D-09, R-08, R-09, R-10, R-16, R-17', '2–3 days'],
    ['10', 'Pipeline check, code markers, pull request template', '6', '0.5–1 day'],
], [0.8, 13.0, 6.5, 4.4], font=9, first_bold=False)

doc.save(HERE + 'ESM_Custom_Deviation_Register.docx')

# ================================================================== markdown register for the repository
md = ['# ESM deviation register', '', 'Every place the code deviates from standard ESM / CME APIs, integration procedures and actions. Generated with the Word document “ESM_Custom_Deviation_Register.docx”. Mark deviating code with `ESM-DEVIATION <ID>`.', '']
md += ['| ID | Deviation | Category | Reason | Decision | Status on 17 November | Where |', '|---|---|---|---|---|---|---|']
md += [f"| {r['id']} | {r['title']} | {r['cat']} | {r['reason']} | {r['decision']} | {STATUS.get(r['id'], 'Kept.')} | {r['where']} |" for r in REG]
md += ['', '## Reasoning', '']
for r in REG:
    md += [f"### {r['id']} {r['title']}", '', f"- **Standard ESM:** {r['esm']}", f"- **Built:** {r['built']}", f"- **Reasoning:** {r['reasoning']}",
           f"- **Evidence:** {r['evidence']}", f"- **Risk:** {r['risk']}", f"- **Decision:** {r['decision']} – {r['target']}", f"- **Proof:** {r['proof']}", '']
open(HERE + 'DEVIATIONS.md', 'w').write('\n'.join(md))
print('saved', len(REG), 'entries')
