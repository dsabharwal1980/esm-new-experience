"""ESM New Experience – user guide: one source, three outputs (artifact HTML, docs/USER_GUIDE.md in the repo, Word document)."""
import html, os
from docx import Document
from docx.shared import Pt, Cm, RGBColor, Inches
from docx.oxml.ns import qn

REPO = '/workspace/Atlas/repo/esm-new-experience/'
IMG = REPO + 'docs/user-guide/'
HERE = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/codebase-doc/'
P = '/api/v1/assets/tenants/org_01KDY098Y468ZK9Q6DFDZXJBG6/task-assets/4454a44d-b8f1-49fd-b0d8-d7037b564729/'
URL = {'01-start': 'f05229b8-f339-4d67-a0f3-4dfa09d36cb7', '02-create-quote': '45e1d95a-a205-4226-a6f2-625ee0ccbe01', '03-location': '9e4d6347-6d00-4378-b1bd-9d7f2691556a',
       '03b-add-sites': '9ddcbb2c-ddcf-4769-b7c4-008f73afac84', '03c-selected': '3f2fc507-fd2b-4275-9280-6e3e6278fb4a', '04-add-products': '0d40f9e1-ef39-44aa-95c4-565762480936',
       '04b-templates': '0ee96819-1b5c-4b07-b973-681cfe8b3a99', '04c-preview-cart': '94ec6b34-5acb-4a22-93d1-41bfa4496ec0', '05-working-cart': '9f21079d-6180-4db7-ac13-f004651c4f67',
       '05b-configure': '48ca6dff-fd1e-4fa0-a9e4-7cdb6bec6e8a', '05c-adjust': '78c0ba71-d2eb-48a4-b0e3-33f742b62e49', '06-summary': 'd84230c6-90f9-45d7-a19c-291ee336afbc',
       '06b-price-steps': 'c601f79c-8fca-48f2-a46c-937ce71ce694', '06c-settings': '4debb8af-9646-4fa2-9aa8-dd83084f8bda', '07-discounts': 'ed678c37-6820-48ef-834a-35572c2a66f0',
       '07b-new-discount': '4fe79a76-abf6-4b4b-8e5e-918616d80ffc', '08-final-orders': '052758e9-577e-4788-a93d-011c5bc9f041', '08b-orders': '9d0c0f5a-c621-4964-932a-5f001acaf6fd',
       '10-coworker-start': 'cded53f5-0d2b-4a15-b953-c839b54469de', '10b-coworker-answer': '3a9edfc3-8e57-44b2-83b7-7f41b0d1646e', '11-document-plan': '2464bef2-5687-44e1-9397-0980a2ce74a6',
       '11b-review-plan': '2a18ff48-e6a5-4f09-bb89-1eeb407aa535'}

# (title, intro, [items]); item = ('step', text) | ('img', key, caption) | ('note', text) | ('h', subheading)
G = [
 ('Before you start', 'Two apps run on the same quotes in esm264. Everything runs as you, with your access; prices, rules, eligibility, approvals and orders are ESM\'s own.', [
   ('step', 'Your user needs the permission set ESM Working Cart Access; for the coworker also ESM Coworker Access and Prompt Template User.'),
   ('step', 'Open ESM New Experience (Preview) for the quoting screens, or ESM New Experience + Coworker (Preview) for the same screens with the coworker panel.'),
   ('step', 'Direct links: https://esm264--c.my.salesforce.app/app/c__esmWorkingCart and …/app/c__esmWorkingCartCoworker.')]),
 ('Open or create an Enterprise Quote', 'The start page lists recent Enterprise Quotes with their customer, status and number of locations.', [
   ('img', '01-start', 'Start page'),
   ('step', 'Search by quote or customer, then click a quote to open it.'),
   ('h', 'Create a quote'),
   ('step', 'Click Create Enterprise Quote.'), ('step', '1 Customer: type the customer\'s name and pick it (each shows its quotes and open opportunities).'),
   ('step', '2 Opportunity: pick an open opportunity or name a new one. 3 Quote name; the price list defaults to B2B Pricelist.'),
   ('step', 'Click Create quote. ESM\'s own create-quote action creates the quote (and the opportunity when new); it takes about 20 seconds and the quote opens ready for its sites.'),
   ('img', '02-create-quote', 'Create Enterprise Quote')]),
 ('The quote page', 'The header shows the quote, the customer line (other quotes, sites with products installed, orders — hover it for details), the totals and the actions: Add Assets, Add Products, Configure Enterprise Guided Quote, Discounts and Create Final Orders. The tabs are Summary, Location, Subscriber and Orders.', []),
 ('Locations and quote groups', 'The Location tab lists every location with its group, address, access type and address check.', [
   ('img', '03-location', 'Location tab'),
   ('step', 'Search name, address, city or postcode, or click Paste a list and paste names, postcodes or addresses copied from Excel.'),
   ('step', 'Filter by added date, quote group, city, address status, access, quoted, already has (installed products) or offer on the quote; quick views give common filters (not quoted yet, address needs checking, not in a group, copper access).'),
   ('step', 'Group by and Displaying change the view; tick locations to act on them (Add Products, Save as quote group).'),
   ('h', 'Add sites'),
   ('step', 'Click Add sites. From a file: drop the customer\'s Excel or CSV site list (columns are found by their headings: site name, address, town, postcode, site type). One by one: type each site.'),
   ('step', 'ESM creates the locations and skips any address already on the quote. ESM names a new location after its street; the site name you gave is kept by ESM alongside it, and the screens show and search that name. Sites go into the quote group of their type through ESM\'s group procedures, which also keep the member counts; ESM checks the addresses in the background.'),
   ('img', '03b-add-sites', 'Add sites')]),
 ('Add products', 'Select the locations first, then add products for them.', [
   ('img', '03c-selected', 'Locations selected'),
   ('step', 'Tick the locations (or a group view) on the Location tab and click Add Products.'),
   ('step', 'The catalog shows the products ESM offers for this quote, by catalog. Each card shows the monthly and one-time list price from the quote\'s price list; ESM prices the product when it is added.'),
   ('step', 'Eligible / Not eligible / All: the line under the tabs says "Checked by ESM eligibility matrix ProductEligibilityMatrix v2" and how many locations were checked. A product some locations cannot take shows how many and why (for example copper access where fibre is needed).'),
   ('step', 'Narrow with the catalog tree, the filters on the left (built from the products\' settings, with counts) or the search box; sort by price.'),
   ('img', '04-add-products', 'Add products with ESM eligibility and list prices'),
   ('step', 'Cart Templates tab: approved templates with their products, totals and tags; Apply Template adds them to the same working cart.'),
   ('img', '04b-templates', 'Cart templates'),
   ('step', 'Click Add on each product; the Preview cart shows what will go into the working cart and an indicative total at list price. Click Add to working cart.'),
   ('img', '04c-preview-cart', 'Preview cart')]),
 ('Working cart', 'ESM creates the working cart, adds the products and templates and prices it, with the quote discounts already included.', [
   ('img', '05-working-cart', 'Working cart'),
   ('step', 'Bundles: the bundle\'s lines are shown by level; Add-ons lists the products ESM allows in the bundle that are not added yet, with their price, limits and any rule that blocks them (for example not available when another setting has a value).'),
   ('step', 'Configure: change the offer\'s settings; settings with a rule symbol apply ESM\'s rules straight away and show what else changed; everything is saved and priced once on Save.'),
   ('img', '05b-configure', 'Configure'),
   ('step', 'Adjust: lower or raise this line\'s price by percentage or amount (monthly or one-time); each adjustment becomes its own price step and can be removed. Price shows the line\'s price steps.'),
   ('img', '05c-adjust', 'Adjust price'),
   ('step', 'Applied to a quote group, the line carries one unit per location in the group, as with ESM\'s own apply: the working cart\'s quantity is set to the group\'s size before it is copied, and totals cover the whole group.'),
   ('step', 'One cart can go to a whole quote group plus extra locations, or to several groups at once: ESM copies it to the first target, and each further target gets a fresh cart that ESM clones from the lines just added (settings, adjustments and discounts kept), so each group line carries its own number of locations and single locations get 1.'),
   ('step', 'Apply to N locations: first the eligibility check runs; locations ESM\'s eligibility matrix rejects for these products are left out and the result says how many and why (ESM\'s own apply does not check this). More than 200 locations are applied in the background.'),
   ('step', 'Cancel discards the working cart; nothing is added to the quote.')]),
 ('Summary tab', 'All quote lines, grouped or not, with totals across their locations.', [
   ('img', '06-summary', 'Summary'),
   ('step', 'Search offers, settings, locations or postcodes; filter by added date, offer, includes, setting, applied to, quote group and price changes; quick views and Export.'),
   ('step', 'Click a price to see how it was reached: list price, quote discount, promotion, manual adjustments.'),
   ('img', '06b-price-steps', 'Price steps'),
   ('step', 'All N settings shows the line\'s settings under it, with a search; select a line (radio button) to edit it in a working cart through ESM.'),
   ('step', 'Save after an edit: ESM copies the line back to the quote; the replaced line is then removed, a group line keeps one unit per location, your adjustments in the cart are applied again and ESM reprices the quote (on a large quote this takes a few minutes and the message shows the progress). Lines from different quote groups edited together keep quantity 1; the message says so.'),
   ('img', '06c-settings', 'Settings of a line')]),
 ('Discounts and approval', 'Quote discounts apply to every eligible line, or only to the products they name, including lines added later.', [
   ('img', '07-discounts', 'Discounts'),
   ('step', 'Click Discounts in the header. Existing discounts show their status (for example Pre-approved (template)); Remove deletes one through ESM and reprices.'),
   ('step', 'New discount: start from a template or a new discount, give the name the customer sees, what it takes off (% or amount, monthly or one-time), what it applies to, and why it is needed (for the approver).'),
   ('step', 'Send for approval: the discount goes to the deal desk (ESM Discount Approvals) and changes no price until it is approved; once approved you apply it and the quote and its lines are repriced. This hold is a custom part of the new experience: ESM itself prices a discount as soon as it exists.'),
   ('step', 'Inside a working cart: a discount you create while building the cart goes to the quote for approval. In the working cart\'s Discounts window the approver sees Approve and Reject on its card; once approved, Apply to the quote applies it to the quote and to the open working cart, which is repriced straight away.'),
   ('step', 'Where no approval is needed, a custom discount on every eligible line is created by ESM itself, exactly as ESM\'s own Create Custom Discount does.'),
   ('step', 'Repricing: after a discount change the quote is repriced by ESM. Large quotes (more than 20 lines) are priced in the background by ESM; the panel shows how many lines are done, and pricing carries on if you close the screen.'),
   ('img', '07b-new-discount', 'New discount')]),
 ('Orders', 'Create final orders with ESM\'s standard final-order procedure.', [
   ('step', 'Click Create Final Orders. The panel checks readiness (lines on the quote, discounts awaiting approval, existing orders, locations without a valid address check, open slots) and shows what ESM will create: one primary order and a suborder per location.'),
   ('step', 'Click Create N orders to run it, or Cancel.'),
   ('img', '08-final-orders', 'Create final orders'),
   ('step', 'The Orders tab shows the orders of the quote, or what ordering would create. Click a suborder to see its products, items and settings beside the list.'),
   ('img', '08b-orders', 'Orders tab'),
   ('h', 'Submit suborders'),
   ('step', 'ESM submits only suborders that are Ready To Submit. Submit N ready on the Orders tab submits all of them with ESM\'s own bulk submit, in the background; the bar shows how many are done or failed and you can leave the screen.'),
   ('step', 'To submit one suborder, select it and click Submit order: ESM\'s own Submit Order runs for that suborder only. If ESM refuses, its own message is shown.'),
   ('step', 'Note for esm264: ESM\'s own Submit Order currently stops in this org\'s auto-assetize setting, so submitting shows ESM\'s message and the suborders stay Ready To Submit until that setting is decided.'),
   ('step', 'A suborder for a location in a quote group gets quantity 1 and the full price per location: ESM gives a group line one unit per location in the group and splits it into one suborder per location.')]),
 ('The coworker', 'In ESM New Experience + Coworker (Preview) the coworker panel sits next to the screens. It prepares; you apply.', [
   ('img', '10-coworker-start', 'Coworker on the start page'),
   ('step', 'On the start page: attach what the customer sent (RFP, email, site list) or ask for a quote for a customer; the coworker fills in Create Enterprise Quote for you to create.'),
   ('step', 'On a quote: ask in your own words, for example "What needs attention on this quote?", "Which Leeds stores can take Full Fibre 500?", "Add BT Net 1G with dual resilience to the Leeds distribution centres", "Why is this price what it is?".'),
   ('step', 'To check lists what needs attention (for example locations without an access check); click it to open the screen that shows them. These items are worth a look but do not stop you ordering. Answers about what needs attention, readiness and totals use the same figures as the screens.'),
   ('step', 'Changes come as cards (a priced working cart, a promotion, a template, a discount draft, a new quote group); nothing changes until you click the card\'s button, and every applied card can be undone through ESM. New conversation clears the panel for this quote; the conversation stays cleared after a refresh, also when the app is open more than once in the same browser tab. If a promotion on the lines being undone also covers other lines, ESM removes it and applies it again, so it goes back on the remaining eligible lines. New conversation starts fresh.'),
   ('img', '10b-coworker-answer', 'Coworker on a quote')]),
 ('Quote from a document (RFP, spreadsheet, CSV)', 'Works for any customer, catalog and country.', [
   ('step', 'Click the paperclip (Attach a site list or RFP) or drop the file on the panel: Excel, CSV (comma, semicolon or tab) or a text PDF. Scanned PDFs are refused with a clear message.'),
   ('step', 'Spreadsheets are read exactly: the header row is found on any sheet (title rows, cover and notes sheets are skipped). Recognised columns include site / branch / location name, site ID, address lines 1 and 2, city, state, postcode / ZIP, country, service / product, speed / bandwidth, resilience / redundancy, term and notes.'),
   ('step', 'The plan card shows rows read, sites on the quote, new sites and sites that need your input, the offers per group of sites with where each comes from (sheet and row, or page and section), and the choices to make.'),
   ('img', '11-document-plan', 'Plan from a US branch list (generic test file)'),
   ('step', 'Need your input: sites that cannot be used as they are (listed twice, partial address, postcode not valid for the country, several matches).'),
   ('step', 'Choices: wording that matches several offers, wording no offer fully covers (the closest offer and "Leave these sites out"), a setting value the offer does not have, and sites that already have that kind of product (add alongside, skip or replace).'),
   ('step', 'Review plan lists every offer and site; Apply plan creates the new locations, checks addresses and adds the offers through ESM; locations ESM\'s eligibility rules reject are left out. Undo removes what the plan added; Discard drops the card.'),
   ('img', '11b-review-plan', 'Review plan')]),
 ('For administrators', '', [
   ('step', 'Customer wording: Setup → Custom Metadata Types → ESM Coworker Wording. Each record maps a phrase as customers write it to a catalog term (Kind Catalog, for example leased line → BT Net) or a setting value (Kind Setting, for example diverse → Dual).'),
   ('step', 'Coworker checks: Custom Metadata Type ESM Coworker Check defines the To check list without code.'),
   ('step', 'Eligibility rules come from ESM\'s product eligibility matrix (CPQ setting B2BCmexEligibilityMatrixName); a contract test fails in the pipeline if the matrix gets a rule form the screens cannot evaluate.'),
   ('step', 'Optional org cache partition EsmCache (1 MB) speeds up catalog and eligibility.'),
   ('step', 'Every deviation from standard ESM is listed in docs/DEVIATIONS.md and marked in the code. The check tools/check_esm_writes.py runs on every pull request (.github/workflows/esm-governance.yml) and fails on any unexplained write to ESM data; the remaining direct writes are the approval hold for custom discounts and removing the replaced lines after an edit (ESM\'s own edit save fails in this org).')]),
]

# ---------------- HTML (artifact)
h = ['<!DOCTYPE html><html><head><meta charset="utf-8"><title>ESM New Experience – user guide</title><script src="https://assets.meshmesh.io/system/tailwindcss-browser-4.js"></script>',
     '<style type="text/tailwindcss">@theme { --color-primary:#0176D3; --color-navy:#001E5B; --color-electric:#066AFE; --color-page:#EEF5FD; --color-surface:#FFFFFF; --color-ink:#181818; --color-muted:#5C5C5C; --color-line:#E5E5E5; }</style></head>',
     '<body class="bg-page text-ink text-[16px] leading-relaxed"><header class="bg-linear-135 from-navy via-[#022AC0] to-electric text-white px-8 pt-10 pb-16"><div class="max-w-[1100px] mx-auto">',
     '<p class="text-sm uppercase tracking-wide opacity-80">BT Business × Salesforce · esm264</p><h1 class="text-3xl font-semibold tracking-tight mt-1">ESM New Experience – user guide</h1>',
     '<p class="mt-2 opacity-90 max-w-3xl">Every feature of ESM New Experience and its coworker, step by step, with screenshots from the live apps in esm264.</p></div></header>',
     '<main class="max-w-[1100px] mx-auto px-6 -mt-10 relative grid gap-6 pb-16">',
     '<section class="bg-surface rounded-2xl shadow-[0_4px_20px_rgba(0,30,91,0.08)] p-6"><h2 class="text-xl font-semibold text-navy">Contents</h2><ol class="mt-3 grid sm:grid-cols-2 gap-x-8 list-decimal list-inside text-[15px]">']
for i, (t, _, _) in enumerate(G, 1): h.append(f'<li><a class="text-primary" href="#s{i}">{html.escape(t)}</a></li>')
h.append('</ol></section>')
for i, (t, intro, items) in enumerate(G, 1):
    h.append(f'<section id="s{i}" class="bg-surface rounded-2xl shadow-[0_4px_20px_rgba(0,30,91,0.08)] p-6"><h2 class="text-xl font-semibold text-navy">{i}. {html.escape(t)}</h2>')
    if intro: h.append(f'<p class="mt-2 text-muted">{html.escape(intro)}</p>')
    n = 0; open_ol = False
    for it in items:
        if it[0] == 'step':
            if not open_ol: h.append('<ol class="mt-3 space-y-1">'); open_ol = True
            n += 1; h.append(f'<li class="flex gap-3"><span class="shrink-0 size-6 rounded-full bg-primary text-white text-sm grid place-items-center">{n}</span><span>{html.escape(it[1])}</span></li>')
        else:
            if open_ol: h.append('</ol>'); open_ol = False
            if it[0] == 'img': h.append(f'<figure class="mt-4"><img class="w-full rounded-xl border border-line" src="{P}{URL[it[1]]}.png" alt="{html.escape(it[2])}"><figcaption class="text-sm text-muted mt-1">{html.escape(it[2])}</figcaption></figure>')
            elif it[0] == 'h': h.append(f'<h3 class="font-semibold mt-5">{html.escape(it[1])}</h3>')
    if open_ol: h.append('</ol>')
    h.append('</section>')
h.append('</main></body></html>')
open(HERE + 'user_guide.html', 'w').write('\n'.join(h))

# ---------------- Markdown (repo)
m = ['# ESM New Experience – user guide', '', 'Every feature of ESM New Experience and its coworker, step by step, with screenshots from the live apps in esm264.', '']
for i, (t, intro, items) in enumerate(G, 1):
    m += [f'## {i}. {t}', '']
    if intro: m += [intro, '']
    n = 0
    for it in items:
        if it[0] == 'step': n += 1; m.append(f'{n}. {it[1]}')
        elif it[0] == 'img': m += ['', f'![{it[2]}](user-guide/{it[1]}.png)', '']
        elif it[0] == 'h': m += ['', f'### {it[1]}', '']; n = 0
    m.append('')
open(REPO + 'docs/USER_GUIDE.md', 'w').write('\n'.join(m))

# ---------------- Word
d = Document()
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10.5); st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
for lvl, size in ((1, 15), (2, 12)):
    s = d.styles[f'Heading {lvl}']; s.font.name = 'Calibri'; s.font.size = Pt(size); s.font.color.rgb = RGBColor(0x00, 0x1E, 0x5B)
sec = d.sections[0]; sec.left_margin = sec.right_margin = Cm(2); sec.top_margin = sec.bottom_margin = Cm(1.8)
p = d.add_paragraph(); r = p.add_run('BT BUSINESS × SALESFORCE · esm264'); r.bold = True; r.font.size = Pt(9); r.font.color.rgb = RGBColor(0x01, 0x76, 0xD3)
p = d.add_paragraph(); r = p.add_run('ESM New Experience – user guide'); r.bold = True; r.font.size = Pt(22); r.font.color.rgb = RGBColor(0x00, 0x1E, 0x5B)
d.add_paragraph('Every feature of ESM New Experience and its coworker, step by step, with screenshots from the live apps in esm264.')
for i, (t, intro, items) in enumerate(G, 1):
    d.add_heading(f'{i}. {t}', 1)
    if intro: d.add_paragraph(intro)
    for it in items:
        if it[0] == 'step': d.add_paragraph(it[1], style='List Number')
        elif it[0] == 'h': d.add_heading(it[1], 2)
        elif it[0] == 'img':
            d.add_picture(IMG + it[1] + '.png', width=Inches(6.3))
            c = d.add_paragraph(it[2]); c.runs[0].italic = True; c.runs[0].font.size = Pt(9)
d.save(HERE + 'ESM_New_Experience_User_Guide.docx')
print('written')
