# ESM Coworker – demo and test documents (Northgate Retail, esm264)

Use the quote **Northgate Retail – New Sites (demo)** in the app **ESM New Experience + Coworker (Preview)**. Open the coworker, click the paperclip (or drop the file on the panel), answer the questions on the card, and use **Review plan** before **Apply plan**. Every plan can be undone from the card. Undo after each test so the quote is back to its starting state.

All site names, addresses and postcodes on the quote are real locations of the demo quote. New sites use realistic UK addresses that are not on the quote.

| # | File | Scenario | What you should see |
|---|---|---|---|
| D1 | **Northgate_quick_start_12_stores.csv** | Happy path: a short list with exact offer names | 12 on the quote · 0 new · 0 need input. No questions; **Apply plan** is available straight away. Full Fibre 500 Pro, 36 months, on 12 Leeds stores. |
| D2 | **Northgate_site_schedule.xlsx** | The main demo: a customer site schedule (220 rows) | 201 on the quote · 15 new · 4 need input. 4 questions: "1G leased line" (BT Net 1G or BT Net 1G Resilient), "Full Fibre 500" (Essential, Enhanced or Pro), "Digital Voice" (which one, or leave out), "48 months" not offered (12, 24 or 36). Apply: about 198 lines and 14 new locations in about 1 minute. After the offers are chosen, the card also asks what to do with sites that already have that kind of product (for example "129 of the 138 sites for Full Fibre 500 Pro already have Full Fibre 300 Essential"): **Add alongside**, **Skip these sites** or **Replace** (removes their own lines; Undo does not bring them back). The counts depend on what is on the quote at the time. |
| D3 | **Northgate_three_offers_by_site_type.xlsx** | Different products for different locations, in one plan | 124 on the quote (all of Manchester) · 0 new · 0 need input. Three offers: BT Net 1G (Resilience Dual) on 6 DCs, Full Fibre 300 Enhanced on 36 offices, Full Fibre 500 Pro (24 months) on 82 stores. No questions. |
| D4 | **Northgate_new_openings_2027.xlsx** | Sites that are not on the quote yet: they are created | 0 on the quote · 24 new · 2 need input (Store 1519 Perth: postcode not valid; Store 1520 Ely: town missing). Apply creates the 24 locations, checks their addresses and adds the offers. Undo removes the lines and the new locations. |
| D5 | **Northgate_attribute_check.xlsx** | Settings in the customer's words | 24 on the quote (Cardiff). "diverse routing" is read as Resilience Dual, "3 years" as 36 months, "2 years" as 24 months, "1 year" as 12 months. 2 questions: "Full Fibre 500" (which plan) and "60 months" is not offered for Full Fibre 300 Enhanced (12, 24 or 36). |
| D6 | **Northgate_unknown_products.xlsx** | Products that are not (or only partly) in the catalog | 15 on the quote (Liverpool). "SD-WAN" is matched to the catalog's own **Meraki MX SD-WAN** (the wording is fully covered by that offer). "Managed Wi-Fi" has no offer that covers it: it becomes a question showing the closest offer (BT Net Managed) and "Leave these sites out" — the coworker never picks a partial match by itself. The 5 stores with Full Fibre 500 Pro go ahead. |
| D7 | **northgate_branch_export_messy.csv** | A messy export: title lines, unusual headers (Branch, Street, City, Zip, Requirement, Contract), lower case, extra spaces, a blank row, a duplicate and a synonym | 20 on the quote (Newcastle) · 1 need input (Store 0060 listed twice). "FTTP 300Mb Enhanced" is matched to Full Fibre 300 Enhanced without a question; "full fibre 500 pro" in lower case is matched exactly. |
| D8 | **Northgate_tender_workbook_multi_sheet.xlsx** | A tender workbook with a cover and an assumptions sheet before the site list | The coworker skips the first two sheets and reads "Sites": 42 on the quote (Birmingham DCs and offices). 1 question: "1G leased line" (BT Net 1G or BT Net 1G Resilient). |
| D9 | **northgate_scotland_sites.csv** | A short CSV without street addresses | 30 on the quote · 10 need input (8 new sites have only a postcode, so they cannot be created; 1 postcode missing; 1 site not on the quote). 1 question: "full fibre 500". |
| D10 | **Northgate_RFP_connectivity_refresh.pdf** | An RFP in words plus a site table (text PDF) | 30 on the quote · 3 new · 2 unclear ("Unit 7, Thorpe Park", "Bristol store (Cabot Circus)"). Questions about Full Fibre 500 (48 months not offered) and Digital Voice. |
| D11 | **Northgate_email_request.pdf** | A customer e-mail saved as PDF: sites and needs in sentences | The coworker reads the text: DC 0004 and DC 0014 Leeds (BT Net 1G, dual, 36 months), Office 0004 and 0014 Leeds (Full Fibre 300 Enhanced), 1 new store (Store 1601 Wakefield) and 1 unclear ("the store on Briggate"). The 8% discount request is not part of the plan: ask the coworker for it afterwards ("Draft an 8% discount on broadband"). Because a PDF is read by AI, check the card before applying. |
| D12 | **Northgate_full_estate_1300_rows.xlsx** | Volume: the whole estate | 1,240 on the quote · 52 new · 8 need input. Read in about 20 seconds; Apply: about 1,172 lines and 52 new locations in under 2 minutes. |
| D13 | **Northgate_RFP_scanned.pdf** | A scanned PDF with no text layer | Refused politely: "looks like a scanned PDF … attach the Excel, a CSV or a text PDF". Nothing is created. |
| D14 | **Northgate_sites_list.docx** | A file type the coworker does not read | Refused: "I can read Excel, CSV and PDF files". Nothing is created. |

## Promotions and cart templates (typed in the panel, no file)

| # | Type in the coworker | What you should see |
|---|---|---|
| P1 | "Which promotions can the Leeds stores get on Full Fibre 500 Pro?" | "Full Fibre 500 launch: 15% off" (15% off the monthly price). Nothing changes. |
| P2 | "Add Full Fibre 500 Pro to the Leeds stores with the launch promotion" | A cart card: 78 locations · Full Fibre 500 Pro · Full Fibre 500 launch: 15% off · 54.72 a month each · 4,268.16 in total; 4 copper stores not included. Apply, then Undo. |
| P3 | "Add BT Net 1G to the Leeds distribution centres with the launch promotion" | No card: the launch promotion does not apply to BT Net 1G, and the coworker says which promotions do (expected; not yet run). |
| T1 | "Which cart templates are there for stores?" | "Retail store - Full Fibre 500 and voice" (Full Fibre 500 Pro, Digital Voice Standard, launch promotion). |
| T2 | "Apply the Retail store template to the Leeds stores" | A cart card from the template: 78 locations · 87.11 a month each · 6,794.58 in total. Apply adds 156 lines; Undo removes them. |
| T3 | "Apply the distribution centre template to the Leeds distribution centres" | A card from "Distribution centre - Resilient BT Net 1G" (BT Net 1G Resilient, Full Fibre 150 Essential, Digital Voice Essential) for the 6 Leeds DCs (expected; not yet run). |

Site sheets and RFPs do not yet name promotions or templates: a document plan maps offers and their settings. Ask for the promotion or template in the panel after the plan is applied.

## What the coworker sees as selected (typed in the panel, no file)

The grey label above the input shows what the coworker sees from the screen.

| Where | What you select | Label | Example question and answer |
|---|---|---|---|
| Location tab | Tick rows | "3 locations selected" | "What can these take?": the 3 selected locations only |
| Summary tab | Pick a line (radio button) | "Selected: BT Net Managed · Regional offices (group) · 360 locations" | "Why is this price what it is?": the price steps of that line (list 150.00, 10% quote discount, manual adjustment, 114.00; 565.20 a month with its 7 items) |
| Working cart | The locations brought from the Location tab | "Working cart · 120 locations" | "Which promotions can these get on Full Fibre 500 Pro?" |
| Discounts panel | Click a discount card (it gets a blue border), or start a new discount | "Discounts · selected: BT Net access and router 20% off" or "Discounts · drafting …" | "What does this discount take off?": 24,840.00 a month across 360 locations, from the ESM pricing. For a draft: what it would take off, as an estimate from list prices, and that it needs approval |
| Nothing selected | | "Summary" or "Location tab" | "Is BT Net Managed on the quote?": the whole quote |

Any question about discounts (with or without the panel open) is answered from the current discount figures: each discount's status, what applied ones take off now, what approved-but-not-applied ones would take off, and, separately, manual price adjustments and promotions. With the coworker open, the Discounts panel opens beside it.

Naming sites in the message ("the Leeds stores", a pasted list) always wins for that message. Questions about the whole quote (is an offer on the quote, totals, what needs attention) cover the whole quote unless you say "these", "this line" or name a group.

## Suggested demo order

1. **D1** (30 seconds): show the simplest case: drop, check, apply, undo.
2. **D2**: the main story, with 4 questions answered from catalog choices.
3. **D6**: the coworker asks instead of guessing when a product is not in the catalog.
4. **P2 and T2**: a promotion and a cart template on a card, priced by ESM.
5. **D4**: new sites are created as well as priced.
6. **D12**: scale.
7. **D13**: what it refuses, and why that builds trust.

## Notes

- Excel and CSV are read exactly, in the browser, with no AI. PDFs are read by AI from their text, so check the card before applying.
- The coworker recognises columns by their headers (site name, address, town/city, postcode, site type, service/product/requirement, bandwidth/speed, resilience, term/contract, options/extras). The header row can be anywhere in the first 15 rows, on the first sheet that has one.
- Counts for D1, D3–D8 are worked out from the current locations on the demo quote. If locations are added or removed, the counts change.
