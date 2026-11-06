---
name: verify-scenarios
description: Check that the ESM New Experience works after a deployment or a change, using the post-deploy check and the scenario checklist A to Q. Use when asked to test, verify or smoke-test the ESM working cart app.
---
# Verify the ESM New Experience

1. Run the read-only post-check: `sf apex run --file app/scripts/postcheck.apex --target-org <alias>` and read the lines containing `CHECK`. All must be PASS, ending with `RESULT DEPLOYED`.
2. Open the app (App Launcher, "ESM New Experience (Preview)") as a user with the ESM_Working_Cart_Access permission set.
3. Use the demo quote "Northgate Retail - New Sites (demo)" for scenarios A, B, C, E to L and "Northgate Retail Estate" for D and M.
4. Walk through the checklist and note anything that differs:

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

5. Afterwards return the demo quotes to their starting state with the reset-demo-data skill.
