/* ---------- content: part 2 ---------- */
const body = [];
const MCP = 'https://api.salesforce.com/platform/mcp/v1/d/esm264/custom/EsmHarness';
const STUDIO = 'https://esm264.lightning.force.com/lightning/n/standard-AgentforceStudio?c__nav=agents';
const SLACK = 'https://slack-demo-45859.enterprise.slack.com/';

// Cover
body.push(
  new Paragraph({ spacing: { before: 2400, after: 200 }, children: [new TextRun({ text: 'ESM Agentic Workspace', bold: true, size: 64, color: NAVY })] }),
  new Paragraph({ spacing: { after: 400 }, children: [new TextRun({ text: 'User guide · Part 2: approvals, orders, artifacts and the other surfaces', size: 36, color: BLUE })] }),
  P('Org: **esm264** · User in the examples: **Alex Morgan, Account Executive** · Light theme · November 2026'),
  NOTE('Part 2 continues from part 1 (the workspace, My day, a new quote from a document, asking, changes, choosing sites, questions and options). It covers discounts and approvals, orders, everything else you can read and change, artifacts and the design canvas, saved views and sharing, and the three other places the same work can be done: the Agentforce assistant in Salesforce, Slackbot and Claude Desktop.'),
  new Paragraph({ children: [new PageBreak()] }),
  new Paragraph({ spacing: { after: 200 }, children: [new TextRun({ text: 'Contents', bold: true, size: 34, color: NAVY })] }),
  ...['11. Discounts and approvals', '12. Orders', '13. Everything you can read and change', '14. Artifacts, jobs and the widget catalog', '15. The design canvas: build, save and share', '16. Saved views and sharing', '17. The other surfaces', '18. Test script for part 2', '19. After testing: test data to remove', '20. Next iteration: Agentforce Operations (Regrello) and Apromore'].map((t) => new Paragraph({ spacing: { after: 100 }, children: [new TextRun({ text: t, size: 24 })] })),
);

// 11 Discounts
body.push(H1('11. Discounts and approvals'));
body.push(URL('Open:', APP + '?quoteId=' + Q.pilot));
body.push(P('A custom quote discount is drafted with your reason, approved or rejected by a discount approver, and only then applied to the price. Each step is an ordinary change with a preview. In esm264 every custom discount goes to the **ESM Discount Approvals** queue (Alex Morgan is its member); a discount above your authority is also marked as needing approval on the card.'));
body.push(TABLE([2300, 3400, 3938], ['Step', 'Say, for example', 'What happens'], [
  ['1. Draft', '"Draft a 5% discount on the monthly price of BT Net Managed, reason: 24-month term signed"', 'Shows what it takes off with ESM prices. Apply sends it to the approvers with your reason; prices do not change yet.'],
  ['2. Decide (approver)', '"Approve the discount 5% off BT Net Managed", or "Reject it: needs a 24-month term first"', 'The decision is recorded in the approval history. A rejection needs a reason, which goes back to the sales user.'],
  ['3. Resubmit (if rejected)', '"Resubmit the discount: the customer signed a 24-month term"', 'It goes to the approver again with the new reason.'],
  ['4. Apply the approved discount', '"Apply the approved discount 5% off BT Net Managed"', 'ESM activates it and reprices the quote. Cannot be undone here; remove the discount instead.'],
  ['Remove', '"Remove the discount 5% off BT Net Managed"', 'ESM removes it (a pending approval is recalled first) and reprices. Undo creates the same discount again.'],
  ['See where they stand', '"Show the discounts and their approvals"', 'Each discount with what it takes off and its state: Waiting for approval, Rejected, Approved (not applied yet) or In the price.'],
]));
body.push(spacer());
body.push(...IMG('23_discount_draft.png', 'Drafting 5% off BT Net Managed: €15 a month off, sent to the approvers with the reason when you apply.'));
body.push(...IMG('25_discount_apply_approved.png', 'After approval: Apply the approved discount, with the approval itself shown as Applied and checked.'));
body.push(...IMG('26_discounts_read.png', 'Discounts and approvals: the discount is In the price (approved); the monthly total is €15 lower.'));
body.push(NOTE('A discount applies to the charge of the offer itself. In a bundle, the components keep their prices, so 5% off BT Net Managed is 5% of the bundle’s own €150 monthly charge, not of the bundle total.'));

// 12 Orders
body.push(H1('12. Orders'));
body.push(P('When the quote is ready, ESM creates the final orders: a primary order and a suborder per site or group. The suborders that are Ready To Submit are then submitted. Both are applied by the person and cannot be undone here (orders are cancelled in order management).'));
body.push(...steps([
  'Ask **"Is the quote ready to order?"**. You see what is left: sites not checked, sites without access, working carts not applied, discounts waiting, rule messages.',
  'Ask **"Create the final orders"**. The preview checks the quote (lines, approvals, no orders yet, addresses checked, no open slots in groups) and says how many orders ESM creates. Apply.',
  'Ask **"Submit the orders"**. The preview lists the suborders that are Ready To Submit. Apply only when you mean to send them.',
]));
body.push(...IMG('27_order_readiness.png', 'Ready to order?: what is left before ordering.'));
body.push(...IMG('28_submit_orders_preview.png', 'Submit 2 suborders of order 00000992: applied by you, and it cannot be undone.'));

// 13 Catalogue
body.push(H1('13. Everything you can read and change'));
body.push(P('The workspace offers what is defined for it: 15 views and 20 changes today. **What I can do** on a quote lists them; **Show all** lists every one. Ask in your own words, or click one to fill in a short form. The assistants in Slack, Claude Desktop and Agentforce use exactly the same list.'));
body.push(H2('13.1 Changes'));
body.push(TABLE([2700, 4300, 2638], ['Change', 'Say, for example', 'Undo'], [
  ['Start a new deal', '"Start a new quote for Acme"', 'Removes the empty quote'],
  ['Add sites to the quote', '"Add these sites" (a list), or from a document', 'Yes'],
  ['Add an offer to sites', '"Add BT Net 1G to the copper sites"', 'Yes'],
  ['Change a setting', '"Change the bandwidth of BT Net Managed to 1 Gbps at the Leeds sites"', 'Yes'],
  ['Change quantity', '"Set BT Net Managed to quantity 2 at these sites"', 'Yes'],
  ['Add an optional component', '"Add Static IP Pack to BT Net Managed"', 'Yes'],
  ['Adjust a price', '"Take 10% off the monthly price of BT Net Managed"', 'Yes'],
  ['Remove a promotion', '"Remove the promotion Installation Free"', 'Yes (applies it again)'],
  ['Apply a cart template', '"Which cart templates can I use?", then "Apply the template <name>"', 'Yes'],
  ['Create a quote group', '"Put Leeds Briggate and Leeds Boar Lane in a group called Leeds"', 'Yes'],
  ['Reprice the quote', '"Reprice the quote"', 'Not needed'],
  ['Remove an offer', '"Remove BT Net Managed from Leeds Boar Lane"', 'No: says so first'],
  ['Remove sites', '"Remove Leeds Boar Lane from the quote"', 'No: says so first'],
  ['Draft, decide, resubmit, apply or remove a discount', 'See section 11', 'Draft and remove: yes'],
  ['Create orders, submit orders', 'See section 12', 'No'],
]));
body.push(H2('13.2 Views'));
body.push(TABLE([3000, 6638], ['View', 'Say, for example'], [
  ['Quote overview', '"Give me an overview of the quote"'],
  ['What needs attention', '"What needs attention?"'],
  ['Find sites', '"Which sites are on copper?", "Sites in Leeds"'],
  ['Sites by city, group or access', '"How many sites per access technology?"'],
  ['Offers on the quote', '"Which offers are on the quote?"'],
  ['Find offers', '"Find internet offers with a static IP"'],
  ['Which sites can take an offer', '"Which sites can take BT Net 1G?"'],
  ['Find promotions', '"Which promotions can I use?"'],
  ['Find cart templates', '"Which cart templates can I use?"'],
  ['How a price is built', '"How is the price of BT Net Managed built?"'],
  ['Discounts and approvals', '"Show the discounts and their approvals"'],
  ['Ready to order?', '"Is the quote ready to order?"'],
  ['Customer view', '"What does the customer already have?"'],
  ['Similar quotes', '"Show similar quotes for this customer"'],
  ['Changes on this quote', '"What changed on this quote?"'],
]));

// 14 Artifacts
body.push(H1('14. Artifacts, jobs and the widget catalog'));
body.push(P('The second icon in the left rail opens **Artifacts**. An artifact is a page you build from widgets (views of the quote) to keep, reuse and share: for example a review for a customer call. Like saved views, it keeps the recipe, not a snapshot: each time it is opened it reads the live quote with the viewer’s own access.'));
body.push(TABLE([2600, 7038], ['Part of the panel', 'What it is for'], [
  ['New artifact', 'Opens an empty design canvas (section 15).'],
  ['Your artifacts', 'The artifacts you saved; a share icon shows those you shared.'],
  ['Shared with me', 'Artifacts other people shared with you.'],
  ['Start from a job', 'Ready-made sequences: New quote from a document, Confirm offers, prices and promotions, Discount approvals, Ready to order, Prep for pricing negotiation, Three ways to structure it. A job runs its views in order, and opens a form or the document flow where it needs you.'],
  ['Widget catalog', 'Every view, to add to the canvas with +.'],
]));
body.push(...IMG('16_artifacts_panel.png', 'The Artifacts panel on Northgate Retail – New Sites (demo).'));

// 15 Design canvas
body.push(H1('15. The design canvas: build, save and share'));
body.push(URL('Open:', 'Assistant · ESM harness (top right), or Artifacts → New artifact, or open a saved artifact'));
body.push(TABLE([2000, 7638], ['Control', 'What it does'], [
  ['Design', 'Build the page: add widgets from the catalog, or describe one in the box at the bottom ("show the price build for BT Net Managed", "which sites are on copper"). Remove a widget with ×.'],
  ['Preview', 'See the page as the reader will, with the live numbers.'],
  ['Exit', 'Back to the quote. Unsaved changes are not kept.'],
  ['Save artifact', 'Keeps the page (its widgets and inputs) under a name, in Your artifacts.'],
  ['Share', 'Choose people or groups to share it with. They open it with their own access; only you can change or remove it.'],
]));
body.push(spacer());
body.push(...steps(['Open the Northgate quote and click **Assistant · ESM harness** (or Artifacts → New artifact).', 'In **Design**, add **Quote overview** from the catalog, then type in the box at the bottom: **which sites are on copper**.', 'Click **Preview** to check it, then **Save artifact** and give it a name.', 'Click **Share**, find **Sam Seller**, and **Save sharing**.', 'Sam sees it under **Shared with me** and opens it with Sam’s own access.']));
body.push(...IMG('17_canvas_artifact.png', 'A saved artifact in Preview: Northgate review for the customer call.'));
body.push(...IMG('18_canvas_design.png', 'Design mode: widgets with ×, and the box to describe a new widget.'));
body.push(...IMG('19_share_dialog.png', 'Share: shared with Sam Seller; find a person or group to add.'));

// 16 Saved views
body.push(H1('16. Saved views and sharing'));
body.push(...steps([
  'On any answer card, click **Save view** and give it a name. Tick **For all my quotes** to keep it for every quote, not just this one.',
  'The view appears under **Saved views** in the left panel (and on My day). Opening it runs the same question on the live quote.',
  'To share a view, use the share icon next to it, then choose people or groups.',
  'Views and artifacts shared with you are under **Shared with me**.',
]));

// 17 Surfaces
body.push(H1('17. The other surfaces'));
body.push(P('The same work can be done from Salesforce’s Agentforce assistant, from Slackbot, and from Claude Desktop. All three use the same list of views and changes, the same checks and the same rules as the workspace, and each call runs as the signed-in person with their own access.'));
body.push(TABLE([3000, 6638], ['What they can do', 'In plain words'], [
  ['My day', 'What needs you today across your quotes; or find a quote by name, with what is waiting on it.'],
  ['What can I do', 'The list of views and changes, so the assistant never invents one.'],
  ['Read', 'Any view in section 13.2.'],
  ['Prepare a change', 'Any change in section 13.1, including a new deal; questions come back with real choices.'],
  ['Status, apply, discard, undo', 'Follow a change, and apply or undo it when you ask.'],
  ['Plan from a document', 'Paste an RFP or site list; get the plan of steps (section 4).'],
  ['Options to compare', 'Two or three versions of a change, priced by ESM (section 9).'],
  ['Prepare my work', 'The overnight preparation, now.'],
]));
body.push(spacer());
body.push(NOTE('Changes marked **You confirm** are always applied by the person. An assistant prepares them and gives you a link: **review and apply it in the ESM workspace**. It opens the workspace at that change. Changes within the agreed limits can be applied by the assistant when you ask it to.'));

body.push(H2('17.1 Agentforce: the ESM Harness Assistant'));
body.push(URL('Agentforce Studio:', STUDIO));
body.push(P('An Agentforce employee agent in esm264 that uses the same harness. It is active and available to users with the **ESM Agentic Workspace Access** permission set. It also has a Slack connection, for when esm264 is connected to a Slack workspace.'));
body.push(...steps(['In Agentforce Studio, open **ESM Harness Assistant**, then **Preview** with **Live Test**; or open the Agentforce panel in Salesforce and choose the ESM Harness Assistant.', 'Ask **"What needs me today?"**.', 'Ask **"On Northgate – Leeds pilot, set BT Net Managed to quantity 2 at all sites"**. It prepares the change, ESM prices it, and it gives you the link to review and apply it in the workspace.', 'Ask **"Is there a change waiting on Northgate – Leeds pilot?"**. It lists what is waiting, with the links.']));
body.push(...IMG('20_agentforce_assistant.png', 'The ESM Harness Assistant in Agentforce Builder’s preview: two changes waiting, each with its workspace link.'));

body.push(H2('17.2 Slackbot (Slack Demo 45859)'));
body.push(URL('Slack:', SLACK));
body.push(P('Slackbot reaches the harness as a custom MCP app, **esm_harness**, next to esm_multisite_quoting. Each person signs in to esm264 once; Slackbot then acts with their access.'));
body.push(H3('Set up (once, by a Slack admin)'));
body.push(TABLE([2800, 6838], ['Field in "Add a custom MCP server"', 'Value'], [
  ['Name', 'esm_harness'],
  ['Server URL', MCP],
  ['Authentication', 'OAuth 2.0'],
  ['Client ID and Client secret', 'The Consumer Key and Secret of the **ESM MCP Slack** external client app in esm264 (Setup → External Client App Manager → ESM MCP Slack → Settings → OAuth Settings). The same as esm_multisite_quoting.'],
  ['Authorization URL', 'https://esm264.my.salesforce.com/services/oauth2/authorize'],
  ['Token URL', 'https://esm264.my.salesforce.com/services/oauth2/token'],
  ['Identity URL', 'https://esm264.my.salesforce.com/services/oauth2/userinfo'],
  ['Account identifier', '$.user_id'],
  ['Permissions', 'Read-only tools: Always allow. Write tools: Ask (or Always allow).'],
]));
body.push(H3('Use it'));
body.push(...steps(['In Slack, open **Slackbot**.', 'Ask **"Using esm_harness, what needs me today?"**. Slackbot uses My day and answers with the same list as the workspace.', 'Ask **"On Northgate – Leeds pilot, set BT Net Managed to quantity 2 at all sites"**. Follow the link to review and apply it in the workspace.']));
body.push(...IMG('21_slackbot.png', 'Slackbot used My day from esm_harness: 7 things need you today, across 4 quotes.'));

body.push(H2('17.3 Claude Desktop'));
body.push(P('Claude Desktop reaches the harness through a small bridge on your computer, with the **ESM MCP Claude** external client app in esm264 (sign-in returns to http://localhost:8091).'));
body.push(H3('Set up (once, on your computer)'));
body.push(...steps([
  'In Claude Desktop, open **Settings → Developer → Edit config** and add an entry **esm-harness** that runs **npx -y mcp-remote** with the server URL ' + MCP + ', the port **8091**, and the client ID of ESM MCP Claude (the same pattern as your esm-multisite-quoting entry).',
  'Quit Claude Desktop (Cmd+Q) and open it again. A browser tab opens: sign in to esm264 and click **Allow**.',
  'If it says "Not responding", run the same bridge command once in Terminal, sign in from the link it prints, press Ctrl+C, and restart Claude Desktop.',
]));
body.push(H3('Use it'));
body.push(...steps(['Ask **"What needs me today in ESM?"**.', 'Ask about a quote, or for a change; Claude prepares it and gives the workspace link to apply it.', 'To see the harness card where Claude can show it, ask through a view: **"Using esm-harness, give me an overview of the quote Northgate Retail Estate"**.']));
body.push(...IMG('22_claude_desktop.png', 'Claude Desktop with esm-harness: the same 7 things across 4 quotes.'));
body.push(NOTE('In Slack and Claude the assistant writes its own answer from what the harness returns, so the layout is theirs and the facts are the workspace’s. Where a client can show the harness card, it appears under the answer.'));

// 18 Test script
body.push(H1('18. Test script for part 2'));
body.push(P('Run these as Alex Morgan, after part 1. Steps 1–7 change only Northgate – Leeds pilot; step 6 is optional and cannot be undone.'));
const T = (n, where, doThis, expect) => [String(n), where, doThis, expect];
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T(1, 'Leeds pilot', '"Draft a 5% discount on the monthly price of BT Net Managed, reason: 24-month term signed" → Apply.', 'Preview "5% off BT Net Managed", €15 a month off; after Apply: waiting for approval.'),
  T(2, 'Leeds pilot', '"Approve the discount 5% off BT Net Managed" → Apply.', 'Applied and checked; recorded in the approval history.'),
  T(3, 'Leeds pilot', '"Apply the approved discount 5% off BT Net Managed" → Apply.', 'Applied and checked; monthly total down by €15.'),
  T(4, 'Leeds pilot', '"Show the discounts and their approvals".', 'The discount, In the price (approved).'),
  T(5, 'Leeds pilot', '"Is the quote ready to order?"', 'What is left before ordering.'),
  T(6, 'Leeds pilot', '"Submit the orders" (optional).', 'Preview of the suborders; Discard unless you mean to submit.'),
  T(7, 'Leeds pilot', '"Remove the discount 5% off BT Net Managed" → Apply, then Undo.', 'Removed and repriced; Undo creates it again (it goes to approval).'),
  T(8, 'Northgate – New Sites', 'Artifacts → open Northgate review for the customer call → Design → Preview.', 'The page with live numbers; widgets can be added or removed.'),
  T(9, 'Northgate – New Sites', 'Share → Sam Seller → Save sharing. Sign in as Sam.', 'Sam sees it under Shared with me and opens it.'),
  T(10, 'Agentforce', 'ESM Harness Assistant → Preview (Live Test) → "What needs me today?"', 'The same list as My day.'),
  T(11, 'Slackbot', '"Using esm_harness, what needs me today?"', 'The same list; "Used My day from esm_harness".'),
  T(12, 'Claude Desktop', '"What needs me today in ESM?"', 'The same list; "Used esm-harness integration".'),
  T(13, 'Any assistant', '"On Northgate – Leeds pilot, set BT Net Managed to quantity 2 at all sites".', 'A prepared change with the money before and after, and the link to apply it in the workspace.'),
]));

// 19 Test data
body.push(H1('19. After testing: test data to remove'));
body.push(P('These records were created for testing and are removed when testing is complete:'));
body.push(B('**Northgate – Leeds pilot**, its two sites, its draft orders (00000992 to 00000994), its discount and its prepared changes.'));
body.push(B('The prepared changes and options created while testing on other quotes, if not applied.'));
body.push(B('The test tender file Harbour_Foods_Tender_test.docx (not in the org).'));
body.push(P('The demo quotes (Northgate Retail Estate, Northgate Retail – New Sites (demo)), the saved artifact "Northgate review for the customer call" and the user Sam Seller stay.'));

// 20 Next iteration
body.push(H1('20. Next iteration: Agentforce Operations (Regrello) and Apromore'));
body.push(P('The next iteration adds the work around the quote and the view of the whole process. **Agentforce Operations (formerly Regrello)** will run the long, multi-party steps that today happen by email and spreadsheets, as blueprints the harness starts from the workspace and that hand their results back to the quote: chasing the customer for missing site details (for example a site list with a blank postcode), then adding the sites through the usual prepared and checked change; site surveys for sites with no access or copper only, with the results written back as access checks; and bid governance for large or non-standard deals, with solution, commercial, legal and credit sign-offs collected in parallel. These workflows will appear in My day and on the quote next to the prepared changes, and the quote itself still only changes through the harness, with your review and Apply. **Apromore** will read the harness and ESM history as an event log of quote-to-order, show where deals slow down (for example discount approvals above 20% waiting days), let the team test a change such as submitting large discounts on day one before adopting it, and keep watching once it is live; its findings will feed the blueprints and the work the harness prepares overnight. Agentforce Operations is licensed for this prototype and Apromore can be enabled; what is built first will be agreed with BT, and they are not needed for anything described in this guide.'));
