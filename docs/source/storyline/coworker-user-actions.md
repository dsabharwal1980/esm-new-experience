# ESM Coworker – what the user does and what happens

**ESM New Experience + Coworker (Preview)** · demo org esm264 · Northgate Retail quotes

The coworker sits beside the quote screens. It **finds, checks, explains and prepares**. The **user decides and applies**. It never changes the quote by itself, prices always come from ESM, and everything it applies can be undone.

---

## 1. Opening and closing

| User action | What happens | What the user sees |
|---|---|---|
| Opens a quote in the app | Nothing opens by itself. The app counts what needs checking, without the AI. | The **Coworker** button in the quote header. A small number appears on it only if something needs checking (for example **1** = 34 locations without an access check). |
| Clicks **Coworker** or presses **/** | The panel opens on the right. | Wide screen: the panel sits beside the quote and the screens narrow slightly. Smaller screen: it slides over the right side. |
| Clicks **X** or the **Coworker** button again | The panel closes. Anything ESM is still doing carries on in the background. | The screens go back to full width. A spinner on the button shows work still running. |
| Reopens the panel later (same quote, same browser tab) | The conversation and its cards are restored. | The same messages and cards, with their latest status. |
| Clicks **New conversation** | Starts a fresh conversation for this quote. Earlier cards are kept as history on the server. | An empty panel with suggestions. It stays cleared after a refresh, also when the app is open more than once in the same browser tab. |

## 2. Asking

| User action | What happens | What the user sees |
|---|---|---|
| Types a request and presses **Enter** (**Shift+Enter** for a new line, for example a pasted list) | The request goes to the coworker together with what is open on screen: quote, tab, selected locations, open working cart. The coworker runs **as the user**. | One status line that changes as it works ("Reading your request…" → "Finding locations…" → "Checking eligibility…" → "Pricing…"), and a thin bar under the header. |
| Clicks a suggestion or a "To check" item | Same as typing it. | Same. |
| Selects locations on the **Location** tab, then asks "What can these take?" | The coworker uses the selection. The user never has to name the sites. | A chip above the input, for example "3 locations selected". The reply covers exactly those sites. |
| Asks a follow-up ("which of those…", "and their prices") | The coworker remembers what it found earlier in this conversation. | A reply about the same sites. |
| Asks something vague | It asks **at most one** short question, and only when it cannot continue without it. | One question, never a list of questions. |
| Asks for a single small edit ("change the port speed on this line") | It points to where this is quickest in the screen. It does not compete with the screen. | One sentence naming the control to use. |

**Reply style:** at most two sentences. Every number comes from ESM. It never ends with "Do you want to…?".

## 3. What it can answer (read-only, nothing changes)

| Ask | Answer |
|---|---|
| "Find the Leeds sites" | Counts by quote group and access type, for example 124 Leeds sites: 82 Retail stores, 36 Regional offices, 6 Distribution centres; 115 Fiber, 6 Copper, 3 not checked. |
| Pasted site list (names, postcodes, addresses) | Found, not found, and unclear entries (several matches). It asks about the unclear ones instead of guessing. |
| "Which of those can take BT Net 1G?" / "…the broadband range?" | Eligible and not-eligible counts with the reason (for example "6 have only copper access"), from ESM eligibility rules. If ESM has no rule for an offer, it says so. |
| "Why is BT Net 1G 425.00 at the Distribution centres?" | ESM price steps: list 495.00 → 10% quote discount −49.50 → manual adjustment by Admin User −20.50 = 425.00 per location. |
| "Which promotions can the Leeds stores get?" | The promotions that apply to the offer and what they give, for example "Full Fibre 500 launch: 15% off the monthly price of Full Fibre 500 offers". |
| "Which cart templates are there for stores?" | The approved templates for this quote with their products and promotions, for example "Retail store - Full Fibre 500 and voice". |
| "What needs attention?" | Totals plus open items: no access check, discounts awaiting approval, groups below their expected number of sites. |

## 4. Proposals: the coworker prepares, the user applies

When the user asks for a change, the coworker prepares it as a **card**. The quote does not change until the user clicks **Apply**.

| Ask | Card it prepares | How it is prepared |
|---|---|---|
| "Add BT Net 1G with dual resilience to the Leeds distribution centres" | **Working cart**: "BT Net 1G for 6 locations · Resilience Dual · 445.50 a month each · 2,673.00 in total · 500.00 one-time each". Sites that cannot take the offer are listed as "Not included". | A real ESM working cart, priced by ESM. Only allowed setting values are used. It keeps the offer the user named and never switches to a similar offer. |
| "Add Full Fibre 500 Pro to the Leeds stores with the launch promotion" | **Working cart with a promotion**: "Full Fibre 500 Pro · Full Fibre 500 launch: 15% off · 78 locations · 54.72 a month each · 4,268.16 in total". | The promotion is checked against the offer first. A promotion that does not apply is not used; the coworker names the ones that do. It never adds a promotion the user did not ask for. |
| "Apply the Retail store template to the Leeds stores" | **Working cart from a template**: "Retail store - Full Fibre 500 and voice for 78 locations · Full Fibre 500 Pro, Digital Voice Standard · launch promotion · 87.11 a month each · 6,794.58 in total". | Applied as ESM saves the template (values, promotions and adjustments copied, no validation), then priced once. Only sites eligible for every product in the template are included. |
| "The customer wants 8% off monthly on BT Net 1G because they commit to 36 months" | **Discount**: effect (about −237.60 a month across 6 locations, from list prices), whether approval is needed, and a drafted reason. | Uses a pre-approved template when one matches; otherwise a custom discount that goes to the deal desk. |
| "Put these sites into a new quote group called Email sites" | **Quote group**: sites not in a group yet; sites already grouped are left out, because a location belongs to one group. | Nothing is created until Apply. |
| A value that is not offered ("Resilience Triple") | No card. | One sentence with the allowed values (Single, Dual). |

### Card actions

| User action on a card | What happens | What the user sees |
|---|---|---|
| **Apply** (for example "Apply to 6 locations") | ESM applies it in the background, as the user: lines to the locations, discount with approval, or the new group. A line on a quote group carries one unit per location (as with ESM's own apply), so final orders get one suborder per location at quantity 1. A cart for a group plus single sites, or for several groups, is copied once per target: ESM clones a fresh cart from the lines just added for each further target. Large targets (over 50 sites) use ESM's background jobs. | Card shows "Applying…", then **Applied** with **Undo**. Summary, totals and tab counts update by themselves (for example Summary (6), Monthly Total €2,673.00). |
| **Review** (cart) | Opens the **same** priced cart in the normal Working Cart screen for those locations. | A "Prepared by the coworker" banner on the Working Cart. The user can change anything with the usual controls and apply from there; the card then shows "Applied from the working cart". |
| **Back / Cancel** in a reviewed cart | The cart is kept for the card, and ESM prices it again in case the user changed something. | The card shows the updated prices. |
| **Edit reason** (discount) / **Rename** (group) | The user edits the drafted text inside the card before applying. | A text box in the card. |
| **Discard** | The card is dropped and its working cart removed. Nothing on the quote changed. | "Discarded · nothing changed". |
| **Undo** (after Apply) | Removes exactly what was applied, with ESM's own operations: the lines, the discount (with repricing), or the group. | "Undoing…" (ESM removes lines in the background), then "Undone · the quote is as before". Totals update. |
| The quote changed after the card was prepared | Apply is blocked for that card. | "The quote changed since this was prepared" and a **Re-check** button. Re-check makes ESM price it again, without the AI. |

**Also on the Summary tab:** open cart proposals show as a dashed **Proposed** strip with **Review** and **Apply**, so they can be handled with the panel closed.

## 5. Rules the coworker always follows

- It never changes the quote; only **Apply** on a card does.
- Prices, eligibility and totals come from ESM. It never calculates or invents numbers.
- It runs as the signed-in user, with the same access and sharing rules.
- It uses only catalog products and allowed values. When unsure, it asks (one question per distinct item) and never guesses.
- Promotions and templates only when the user asks for them; it never changes a template's values.
- Undo is always available after Apply, including lines with a promotion: ESM removes a promotion only as a whole, so a promotion that also covers other lines is removed and applied again through ESM, which puts it back on the remaining eligible lines. A quote group with products cannot be undone until the products are removed.
- Open cards expire after 24 hours, together with their working carts. The coworker's notes are cleared after 30 days. Applied changes stay on the quote.

## 6. Quote from a document (site sheet, CSV or RFP)

| User action | What happens | What the user sees |
|---|---|---|
| Clicks the **paperclip** or drops a file on the panel (Excel, CSV or PDF) | Excel and CSV are read in the browser, exactly and without AI; columns are recognised by their headers ("Site name", "Postcode", "Service required"…). A text PDF is read by the coworker into sites and requirements. | "Attached *file*", then a status line ("Matching 220 rows to the quote…", or "Reading *file* (about a minute)…" for a PDF). |
| Waits | ESM data sorts every row: **on the quote** (exact name, short name such as "Store 0042", or postcode), **new** (complete UK address), or **needs your input** (missing or invalid postcode, partial address, listed twice, several matches). Wording is mapped to catalog offers and allowed setting values. | One **plan card**, for example "220 rows read · 201 on the quote · 15 new · 4 need your input", the offers, and "4 items need your choice". |
| Answers the checklist | One question per distinct wording, whatever the number of rows ("Full Fibre 500 · 148 sites"). Choices are only catalog offers or allowed values, plus "Leave these sites out" or "Leave unset". Nothing is guessed. | A drop-down per question, highlighted until answered, then **Save choices**. The button reads "Answer 4 items to apply" until every choice is made. |
| **Review plan** | Shows the plan without changing anything. | Offers with settings and site counts (and the row they came from), the new sites, and the rows left out with the reason. |
| **Apply plan** | In the background, as the user, with ESM's standard operations: creates the new locations (the site name from the file is kept by ESM alongside the street name ESM gives each location; put in the matching quote group, address check requested), then builds a priced working cart per offer and applies it in chunks of 200 sites. Offers with the same settings are applied together. | "Applying the plan…". Then **Applied** with "Added 1,172 lines and 52 new locations", and Summary, totals and counts update by themselves. |
| **Undo** | Removes the lines the plan added (ESM background delete), then the locations it created (ESM removes one location per call, so a large plan is undone in steps of 100). | "Undoing…", then "Undone · lines and new locations removed". |
| **Discard** | Drops the plan; nothing was created. | "Discarded · nothing changed". |
| Attaches a scanned PDF | Not read: there is no text layer to read reliably. | "*file* looks like a scanned PDF… Attach the Excel, a CSV or a text PDF instead. Nothing was changed." |
| Attaches a file without a site column | Not read. | "I couldn't find a site column… Add a header such as 'Site name'." |

**Measured on the demo quote:** 220-row sheet read and sorted in about 20 seconds, and the plan applied (198 lines, 14 new locations) in about 1 minute. 1,300-row estate: read in about 20 seconds; 1,172 lines and 52 new locations applied in under 2 minutes; undone in about 3 to 5 minutes. A 2-page RFP is read in about 40 to 60 seconds.
