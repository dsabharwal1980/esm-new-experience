/* ---------- closing chapters of the single guide ---------- */
// 17 End-to-end test script
body.push(H1('17. End-to-end test script'));
body.push(P('Run these as Alex Morgan, in order. Each row says where, what to do and what you should see. Rows marked * change a quote; on the demo quotes, Discard instead of Apply unless you mean to keep the change.'));
const T = (n, where, doThis, expect) => [String(n), where, doThis, expect];
body.push(H2('17.1 The workspace and My day'));
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T(1, 'My day', 'Open ' + APP + '.', 'Greeting with the things and quotes that need you; rows with Prepared for you tags.'),
  T(2, 'My day', 'Gear → Dark, then Light.', 'The theme changes and is kept after a reload.'),
  T(3, 'My day', 'Prepare my work now.', 'Since yesterday updates; nothing is applied; nothing already waiting is prepared twice.'),
  T(4, 'My day', 'Open a row with Prepared for you.', 'The quote opens with the change: reason, money now and after, Discard and Apply.'),
]));
body.push(H2('17.2 Quotes from documents'));
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T(5, 'My day', 'New quote from a document → Northgate_Retail_Group_RFP_New_Stores.pdf.', 'Plan: 6 sites in 3 groups, 7 steps, traced to the pages.'),
  T('6*', 'Plan', 'Run every step (walkthrough 1).', 'Questions for "BT Net" and "1 Gbps"; Every step is done; 6 sites, €3,270 a month.'),
  T(7, 'My day', 'New quote from a document → Acme_site_list.xlsx.', 'Plan: 6 sites in 2 groups, 5 steps, 1 incomplete address.'),
  T('8*', 'Plan', 'Run every step; type CF10 5AN for Cardiff (walkthrough 2).', 'All 6 sites created; step 5 has no question (1 Gbps remembered).'),
  T(9, 'My day', 'New quote from a document → Pyramid_Construction_site_list.xlsx → Prepare step 1 → type Pyramid Construction.', '"… is not an active ESM customer …": nothing is created. Close the plan.'),
  T('10*', 'Leeds pilot', 'Add sites and services from a document → Northgate_Leeds_stores.xlsx; run both steps.', 'Leeds Briggate and Leeds Boar Lane skipped by name; BT Net 1G for the 2 new stores.'),
  T('11*', 'Acme sites – walkthrough', 'Or paste the text of an email (walkthrough 4) → Read it; run both steps.', 'The Oxford depot added with BT Net 1G Resilient, Dual, €795 a month.'),
  T(12, 'My day', 'New quote from a document → Harbour_Foods_Tender_test.docx → Prepare step 1 → type Acme → Answer.', 'Plan from the Word table: 3 sites, 3 steps; a preview "New quote for Acme". Discard and close.'),
]));
body.push(H2('17.3 Asking, changes, sites, questions and options'));
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T(13, 'Northgate Retail Estate', 'Ask "Which sites are on copper?"', 'A Find sites card with the totals and three rows; Save view.'),
  T(14, 'Northgate Retail Estate', 'Open the waiting change (BT Net 1G for 2 sites).', 'Now and after a month, the facts, Ready to apply. Leave it or Discard.'),
  T('15*', 'Leeds pilot', 'Sites → tick Leeds Briggate; ask "Set BT Net Managed to quantity 2 at these sites". Apply, then Undo.', 'A preview for 1 line; Applied and checked; then Undone, total back.'),
  T(16, 'Leeds pilot', 'Ask "Add business internet to Leeds Boar Lane".', 'A question with the Business Internet offers and Remember ticked.'),
  T('17*', 'Leeds pilot', 'Add an offer to sites → Compare 2–3 options (two offers, Leeds Boar Lane) → Choose this.', 'Two priced options and an assistant’s pick; one applied, the other discarded.'),
]));
body.push(H2('17.4 Discounts, orders, artifacts and the other surfaces'));
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T('18*', 'Leeds pilot', '"Draft a 5% discount on the monthly price of BT Net Managed, reason: 24-month term signed" → Apply.', 'Waiting for approval, with the reason.'),
  T('19*', 'Leeds pilot', '"Approve the discount 5% off BT Net Managed" → Apply; then "Apply the approved discount …" → Apply.', 'Approved, then In the price; monthly total down by €15.'),
  T(20, 'Leeds pilot', '"Is the quote ready to order?"', 'What is left before ordering.'),
  T(21, 'Leeds pilot', '"Submit the orders" (optional).', 'Preview of the suborders; Discard unless you mean to submit.'),
  T('22*', 'Leeds pilot', '"Remove the discount 5% off BT Net Managed" → Apply, then Undo.', 'Removed and repriced; Undo creates it again (it goes to approval).'),
  T(23, 'Northgate – New Sites', 'Artifacts → Northgate review for the customer call → Design → Preview; Share → Sam Seller.', 'Live numbers; Sam sees it under Shared with me.'),
  T(24, 'Agentforce', 'ESM Harness Assistant → Preview (Live Test) → "What needs me today?"', 'The same list as My day, with workspace links.'),
  T(25, 'Slackbot', '"Using esm_harness, what needs me today?"', 'The same list as a card; "Used My day from esm_harness".'),
  T(26, 'Claude Desktop', '"What needs me today in ESM?"', 'The same list; "Used esm-harness integration".'),
  T(27, 'Any assistant', 'Paste the Leeds stores email and ask to plan a quote from it.', 'The plan of steps; nothing created until each step is prepared.'),
]));

// 18 Test data
body.push(H1('18. After testing: test data to remove'));
body.push(P('These records were created for testing and are removed when testing is complete:'));
body.push(B('**Northgate – Leeds pilot**, its sites, the two child quotes ESM made with its orders, its draft orders (00000992 to 00000994), its discount, options and prepared changes.'));
body.push(B('**Northgate RFP – walkthrough** (walkthrough 1) and **Acme sites – walkthrough** (walkthroughs 2 and 4), with their sites and their opportunity "Acme site list".'));
body.push(B('The earlier test quote **Northgate Retail Group RFP New Stores**.'));
body.push(B('Prepared changes, options and runs created while testing, if not applied, and the answers remembered while testing (for example "BT Net" and "1 Gbps") if they should not stay.'));
body.push(B('The demo files (not in the org): Harbour_Foods_Tender_test.docx, Northgate_Retail_Group_RFP_New_Stores.pdf, Acme_site_list.xlsx, Pyramid_Construction_site_list.xlsx, Northgate_Leeds_stores.xlsx.'));
body.push(P('The demo quotes (Northgate Retail Estate, Northgate Retail – New Sites (demo)), the saved artifact "Northgate review for the customer call" and the user Sam Seller stay.'));
