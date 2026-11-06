---
inclusion: always
---
# Product

ESM New Experience: a new Add Products and Working Cart experience for Enterprise Sales Management (ESM) Enterprise Quotes, built for BT as an exploration of what "good" looks like. It is not a Salesforce product commitment.

Users open an Enterprise Quote, choose locations (quote members) or quote groups, find products with prices and eligibility, add products, templates and promotions to a preview cart, configure them in a working cart with a full price waterfall (list, quote discount, promotion, manual adjustment, net), and apply them to the locations. The Summary tab shows one row per root quote line and edits one root line at a time.

The app works on the customer's own catalog: products, attributes, catalogs, rules, discounts, promotions, cart templates and the eligibility matrix already in the org.

This package also loads the BT demo catalog and demo quotes (Northgate Retail) so the 13 test scenarios can be run as shown in the BT document.

## Scenarios that must keep working
| Scenario | What to check |
|---|---|
| A | Location tab: pick a group, Find products, prices on every offer, Add with promotion, Preview cart, Add to working cart, price details (Monthly / One-time boxes), Apply to the locations |
| B | BT Net Managed multi-level bundle: child lines, Configure on a child line, Save |
| C | Cart templates: search, add a template, its lines and adjustments arrive in the working cart |
| D | Summary tab: open an existing line with Edit, price steps start from the list price, Cancel leaves the quote unchanged |
| E | After Apply: "Applied to X of Y", Continue with the remaining locations, Choose other locations |
| F | Eligibility: offers not available for copper locations are flagged with the reason |
| G | Working cart: add more root products, see which locations each applies to |
| H | Any line: levels, monthly and one-time charges, Configure, Adjust Price, Apply Promotion, Remove |
| I | Quote discount shown in the working cart, click it for its details |
| J | Cancel from anywhere asks for confirmation in the page; nothing is left behind |
| K | Product-specific quote discount only on BT Net Access and Managed Router child lines |
| L | Attribute rules: no rule (no call until Save), cascade, exclude, auto-add with the Remove note, Cancel restores values |
| M | Summary tab: one row per root line (10/25/50 per page), price and price total columns with hover waterfall, totals at expected locations for groups, search, Edit opens one root line |
| N | Search and filters on Summary and Location: added date, offer, includes, price changes, totals, quick views, export; Location paste a list, select all matching, Save as quote group (only locations not in a group, no line changes) |
| O | Summary prices and totals: price and price total columns, totals at expected locations, hover waterfall at offer and item level |
| P | Discounts: create with preview and Undo from the quote header, remove; in a working cart the change is pending, Cancel drops it, Apply saves it and reprices the quote |
| Q | Discount approval: a custom discount goes to the ESM Discount Approvals queue; reject with a reason, send again, approve; header and price steps show what is awaiting approval |

