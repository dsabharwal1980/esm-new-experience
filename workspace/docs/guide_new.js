/* ---------- new chapters for the single guide (inserted by make_full.py) ---------- */
const QW = { rfp: '0Q0Ws00000AkVHZKA3', acme: '0Q0Ws00000AkYlhKAF' };

// @@SCREEN (after section 2.1)
body.push(H2('2.2 The screen, explained: My day'));
body.push(...IMG('S1_myday_marked.png', 'My day, with each part numbered. The legend below says what each one is for.'));
body.push(TABLE([700, 2600, 6338], ['#', 'Part', 'What it does'], [
  ['1', 'Workspace name', '**ESM Agentic Workspace**. **Preview** marks the prototype.'],
  ['2', 'Assistant · ESM harness', 'Opens the design canvas to build an artifact (section 14). On My day it first asks which quote the artifact is for (search or pick a recent quote); on a quote it opens the canvas at once. The green dot means the harness is ready.'],
  ['3', 'Left rail', 'First icon: the panel for My day or this quote. Second icon: **Artifacts** (section 13).'],
  ['4', 'Left panel', '**Today** (My day, New quote from a document), **Quotes** (search, with a badge for how many things wait on each), **Saved views** and **Shared with me**.'],
  ['5', 'Greeting', 'How many things need you, across how many quotes, and which quote to start with. Click its name to open it.'],
  ['6', 'Since yesterday', 'What the assistant prepared overnight, discounts approved, and changes applied.'],
  ['7', 'New quote from a document · Prepare my work now', 'Start a quote from an RFP, spreadsheet or email (section 4), or run the overnight preparation now (section 3.3).'],
  ['8', 'A quote row', 'The quote and customer, what needs doing ("and 1 more" when there is more), the monthly amount, and the blue **Prepared for you** tag for work prepared in advance.'],
  ['9', 'Ask about a quote', 'Type a question that names a quote; it opens that quote with the answer.'],
  ['10', 'Thread · Activity', 'The assistant’s conversation with you, and the list of recent changes.'],
  ['11', 'Suggestions', 'Questions to click, based on what is waiting.'],
  ['12', 'User card and gear', 'Your name and role; the gear has Light or Dark, My settings and Sign out (section 2.1).'],
]));
body.push(H2('2.3 The screen, explained: a quote'));
body.push(...IMG('S2_quote_marked.png', 'A quote (Northgate Retail Estate), with each part numbered.'));
body.push(TABLE([700, 2600, 6338], ['#', 'Part', 'What it does'], [
  ['1', 'My day / quote type', 'Back to My day; the quote is an Enterprise Quote for that customer.'],
  ['2', 'Customer · status', 'The account and the quote status (Draft).'],
  ['3', 'Fact chips', 'Sites, groups, monthly and one-time totals, discounts. Always the live quote.'],
  ['4', 'Waiting for you', 'A change prepared and priced, waiting for your review. **Open** shows it as a card (section 6). Each banner names the offer and the sites.'],
  ['5', 'Quote check', 'Something a check found, for example sites without an access check. **Look into it** asks about it.'],
  ['6', 'Answer cards', 'Every answer and change appears as a card; the quote overview is the first.'],
  ['7', 'Open quote', 'Opens the quote in standard ESM (Salesforce), in a new tab.'],
  ['8', 'What I can do', 'The changes and views defined for the workspace, with **Add sites and services from a document** and **Show all** (section 12).'],
  ['9', 'Sites · Choose', 'Tick sites or groups that a request is about (section 7).'],
  ['10', 'This quote, Saved views, Shared with me', 'The open quote, views you saved for it or for all quotes, and views others shared with you (section 15).'],
  ['11', 'Path to order', 'Where the quote is: Sites, Offers, Prices, Approvals, Orders, how many steps are left, and what comes next.'],
  ['12', 'Suggest', 'How the assistant works for you: it suggests and prepares; you apply.'],
  ['13', 'Thread · Activity', 'What you asked and what is happening now; recent changes on this quote.'],
  ['14', 'Ask box', 'Ask about the quote or say what to change, in your own words (section 5).'],
]));
body.push(H2('2.4 The screen, explained: a change card'));
body.push(...IMG('S3_change_marked.png', 'A change ready to review, with each part numbered.'));
body.push(TABLE([700, 2600, 6338], ['#', 'Part', 'What it does'], [
  ['1', 'Title and state', 'What the change is, on which quote, and its state: Needs your answer, Ready to review, Applying, Applied and checked, Undone, Discarded, or Could not be prepared (with the reason).'],
  ['2', 'Now → After', 'The monthly and one-time amounts before and after, priced by ESM, and the difference.'],
  ['3', 'Each site · Sites', 'The price per site and how many sites it covers.'],
  ['4', 'Who applies it', '**Ready to apply** (within the limits agreed for the assistant) or **You confirm** (always applied by the person). Approvals and limits are said here.'],
  ['5', 'What ESM prepared', 'The facts: which sites, which offer and settings, the price, and anything left out and why.'],
  ['6', 'Why?', 'The details: each step that was checked, the price build, and the rules that matched.'],
  ['7', 'Discard · Apply', 'Discard throws the prepared work away; Apply applies it through ESM and checks the quote afterwards. After Apply, **Undo** appears where a change can be undone.'],
  ['8', 'Ready bar', 'Stays at the bottom of the screen while a change waits, so you can apply or discard it from anywhere on the page.'],
]));

// @@PREPARED (after section 3.2)
body.push(H2('3.3 Prepared work, in detail'));
body.push(P('Prepared work is ordinary changes that the assistant prepares and has ESM price before you ask. They are found by rules that look at your recent quotes. Nothing is ever applied by the preparation: you review each change and apply it, or discard it.'));
body.push(TABLE([2900, 3500, 3238], ['Rule', 'What it finds', 'What it prepares'], [
  ['Offer for sites without one', 'Sites or a quote group with no offer, while the rest of the quote has one (for example 2 sites with no offer, the rest on BT Net 1G).', 'That offer for those sites, with the same settings as the rest of the quote, priced by ESM.'],
  ['Lines not priced', 'Lines on the quote with no price.', 'A reprice of the quote.'],
]));
body.push(spacer());
body.push(TABLE([2600, 7038], ['Where you see it', 'What it shows'], [
  ['My day', 'A blue **Prepared for you** tag on the quote row, with the change (for example "BT Net 1G for 2 sites"). **Since yesterday** counts what was prepared.'],
  ['The quote', 'A **Waiting for you** banner per change, naming the offer and the sites (for example "Business Internet Essential for 1 site · Copper"). **Open** shows the card.'],
  ['The card', 'The reason in plain words, for example "The quote group Copper (1 site) has no offer yet; the rest of the quote has Business Internet Essential", then the money now and after.'],
  ['Slackbot, Claude Desktop, Agentforce', '"What needs me today?" lists the same prepared changes, each with a link to review and apply it in the workspace.'],
]));
body.push(spacer());
body.push(...steps([
  'Open My day. Rows with **Prepared for you** have a change waiting.',
  'Open the row (or the tag). The quote opens with the change as a card.',
  'Read the reason and the money. Click **Apply** to apply it through ESM; the card turns to **Applied and checked**. Or click **Discard** if it is not wanted.',
  'To run the preparation now instead of at 05:00, click **Prepare my work now** on My day.',
]));
body.push(...IMG('60_myday_prepared.png', 'My day with two changes prepared for you: Business Internet Essential for 1 site on Acme E2E Nov 20, and BT Net 1G for 2 sites on Northgate Retail Estate.'));
body.push(...IMG('10_change_preview.png', 'A prepared change opened on the quote: BT Net 1G for 2 sites, €0 to €891 a month, Ready to apply.'));
body.push(NOTE('The same change is not prepared twice: if a change for the same offer and the same sites is already waiting, the preparation leaves it. Two changes with the same offer can wait on one quote when they are for different sites; the banners then name the sites (for example Copper, and 60 Main St).'));

// @@WALKTHROUGHS (after section 4.1)
body.push(H2('4.2 What the workspace does with a document'));
body.push(TABLE([2800, 6838], ['It', 'For example'], [
  ['Finds the customer', 'The longest customer name in the document that has an opportunity in Salesforce. If none is found, step 1 asks; type the name and click **Answer**.'],
  ['Checks the customer can be quoted', 'ESM only quotes for active ESM customers. If the customer is not active (for example its customer status is empty), step 1 says so and asks for another customer, before anything is created.'],
  ['Groups the sites', 'By kind of site (Retail store, Distribution centre, Depot, Site office…), split further when one kind asks for different services.'],
  ['Checks every address', 'Street, town and postcode, and the postcode format. An incomplete address is asked about when its step is prepared: type the missing part, or leave the site out.'],
  ['Skips sites already on the quote', 'Same house number, street and postcode; the preview names them ("Leeds Briggate and Leeds Boar Lane are already on the quote: skipped").'],
  ['Reads the services', 'One step per service and group, with the settings asked for (for example 1 Gbps, Dual). A word it does not know is asked about, and Remember keeps your answer (section 8).'],
  ['Never adds an offer twice', 'A site that already has the offer is left out of the step, and the preview says so.'],
]));
body.push(spacer());
body.push(TABLE([3000, 3300, 3338], ['You have', 'Where to start', 'Walkthrough'], [
  ['An RFP as PDF or Word, new customer quote', 'My day → New quote from a document', '4.3'],
  ['A site list in Excel or CSV, new quote', 'My day → New quote from a document', '4.4'],
  ['A site list for a quote that exists', 'The quote → What I can do → Add sites and services from a document', '4.5'],
  ['A customer email', 'Either of the above → Or paste the text of an email', '4.6'],
  ['A document in Slack, Claude Desktop or Agentforce', 'Ask the assistant to plan from it', '4.7'],
]));

body.push(H2('4.3 Walkthrough 1: an RFP (PDF) to a new quote'));
body.push(URL('Result in esm264:', APP + '?quoteId=' + QW.rfp));
body.push(P('The RFP **Northgate_Retail_Group_RFP_New_Stores.pdf** asks for 6 new sites: 4 retail stores on BT Net 1G, a distribution centre on BT Net 1G Resilient and a regional office on BT Net 1G, all 1 Gbps.'));
body.push(...steps([
  'On My day, click **New quote from a document** → **Choose a file** → the PDF. The plan reads **6 sites in 3 groups, 7 steps**; each step says where it came from (page and section).',
  'Step 1 **Start the deal for Northgate Retail Group** → **Prepare**. The document names the customer, so no question. Review (customer, opportunity, quote name, price list) → **Apply**. ESM creates the Enterprise Quote and the workspace opens it with the plan.',
  'Steps 2–4 **Add 4 retail store sites**, **Add 1 distribution centre site**, **Add 1 regional office site** → Prepare → Apply each. ESM creates the sites in their groups and checks the addresses.',
  'Step 5 **Add BT Net 1G to the retail store sites** → Prepare. The RFP says "BT Net", so the card asks **Which offer do you mean by "BT Net"?** Click **BT Net 1G**. Then **Which setting is "1 Gbps" for?** Click **Access speed and Port speed**. With Remember ticked, both are understood next time.',
  'Review the price (€495 a month per site) → Apply. Do the same for steps 6 and 7.',
  'The plan ends with **Every step is done**. The quote has 6 sites in 3 groups and €3,270 a month.',
]));
body.push(...IMG('30_rfp_plan.png', 'The plan from the PDF RFP: 6 sites in 3 groups, 7 steps, each traced to the page and section.'));
body.push(...IMG('31_rfp_start_deal.png', 'Step 1 prepared: the new quote for Northgate Retail Group, on the existing opportunity.'));
body.push(...IMG('32_rfp_add_sites.png', 'Adding the 4 retail store sites: ESM creates them, then checks the addresses.'));
body.push(...IMG('33_rfp_add_offer_question.png', '"BT Net" could be several offers: the card asks, with the real offers and Remember.'));
body.push(...IMG('34_rfp_offer_q2.png', '"1 Gbps" could be the access speed or the port speed: the card asks once.'));
body.push(...IMG('35_rfp_offer_preview.png', 'BT Net 1G for the 4 retail stores, priced by ESM, ready to apply.'));
body.push(...IMG('38_rfp_done.png', 'Every step is done: the quote built from the RFP.'));

body.push(H2('4.4 Walkthrough 2: a site list (Excel) to a new quote'));
body.push(URL('Result in esm264:', APP + '?quoteId=' + QW.acme));
body.push(P('The spreadsheet **Acme_site_list.xlsx** has 6 sites on the sheet Sites, with the header on row 3: 3 regional depots on BT Net 1G Resilient (1 Gbps, Dual) and 3 site offices on BT Net 1G (1 Gbps, Single). The Cardiff Site Office has no postcode.'));
body.push(...steps([
  'On My day, click **New quote from a document** → choose the Excel file. The plan reads **6 sites in 2 groups, 5 steps; 1 address is incomplete and will be asked about**.',
  'Step 1 **Start the deal for Acme** → Prepare. Acme has open opportunities; with none named, a new opportunity is created with the quote’s name ("50 open ones exist; name one to use it instead"). Apply.',
  'Step 2 **Add 3 depot sites** → Prepare → Apply.',
  'Step 3 **Add 3 site office sites** → Prepare. The card says **Cardiff Site Office (6 Central Square, Cardiff) has no postcode. Type the postcode, or leave the site out for now?** Type **CF10 5AN** in the box and press Enter. The preview now creates all 3 sites. Apply.',
  'Step 4 **Add BT Net 1G Resilient to the depot sites** → Prepare. Answer **Which setting is "1 Gbps" for?** with Access speed and Port speed (Remember ticked). Review €795 a month each → Apply.',
  'Step 5 **Add BT Net 1G to the site office sites** → Prepare. No question this time: "1 Gbps" is remembered. Review €495 a month each → Apply.',
]));
body.push(...IMG('40_xlsx_plan.png', 'The plan from the spreadsheet: 6 sites in 2 groups, 5 steps, 1 incomplete address.'));
body.push(...IMG('41_xlsx_start_deal.png', 'Step 1: a new quote for Acme on a new opportunity.'));
body.push(...IMG('45_xlsx_incomplete_address.png', 'The incomplete address names the site; type the postcode, or leave the site out.'));
body.push(...IMG('46_xlsx_address_fixed.png', 'With the postcode typed in, all 3 site offices are created.'));
body.push(...IMG('47_xlsx_setting_question.png', 'Which setting is "1 Gbps" for? Asked once, with Remember.'));
body.push(...IMG('48_xlsx_offer_preview.png', 'BT Net 1G Resilient for the 3 depots: Resilience Dual, 1 Gbps, €2,385 a month.'));
body.push(...IMG('49_xlsx_remembered.png', 'Step 5 without a question: 1 Gbps is remembered for BT Net 1G.'));
body.push(...IMG('50_xlsx_done.png', 'Every step is done: Acme sites – walkthrough, 6 sites, 2 offers.'));
body.push(NOTE('If the customer is not an active ESM customer, step 1 stops before anything is created: "… is not an active ESM customer (its customer status is not Active), so ESM cannot quote for it yet. Which customer should the quote be for?" Ask your admin to activate the customer, or type another one.'));
body.push(...IMG('43_customer_not_active.png', 'A customer that ESM cannot quote for yet: the question comes before anything is created.'));

body.push(H2('4.5 Walkthrough 3: adding sites and services to an existing quote'));
body.push(URL('Open:', APP + '?quoteId=' + Q.pilot));
body.push(P('The spreadsheet **Northgate_Leeds_stores.xlsx** lists 4 Leeds stores on BT Net 1G. Two of them (Leeds Briggate and Leeds Boar Lane) are already on Northgate – Leeds pilot.'));
body.push(...steps([
  'Open the quote. Under **What I can do**, click **Add sites and services from a document**, then choose the file.',
  'The plan reads **4 sites in 1 group, 2 steps**. There is no Start the deal step, because the quote exists.',
  'Step 1 **Add 4 retail store sites** → Prepare. The preview says **2 new sites will be created** and **Leeds Briggate and Leeds Boar Lane are already on the quote: skipped**. Apply.',
  'Step 2 **Add BT Net 1G to the retail store sites** → Prepare. It covers the 2 new stores (€495 a month each); 1 Gbps is remembered. Apply.',
]));
body.push(...IMG('52_existing_plan.png', 'A plan on an existing quote: no Start the deal step.'));
body.push(...IMG('53_existing_skipped.png', 'The two stores already on the quote are named and skipped; 2 new sites will be created.'));
body.push(...IMG('54_existing_offer.png', 'BT Net 1G for the 2 new stores only.'));
body.push(...IMG('55_existing_done.png', 'Every step is done: the quote now has 4 sites.'));

body.push(H2('4.6 Walkthrough 4: a customer email'));
body.push(P('For an email, paste the text instead of attaching a file. Here the customer asks Acme’s quote for one more depot.'));
body.push(...steps([
  'Open **Acme sites – walkthrough** → **Add sites and services from a document** → **Or paste the text of an email**.',
  'Paste: "Please add our new Oxford depot to the network refresh: Oxford Regional Depot, 12 Botley Road, Oxford, OX2 0HA. It should get BT Net 1G Resilient like the other depots, 1 Gbps with dual resilience." → **Read it**.',
  'The plan reads **1 site in 1 group, 2 steps**: Add 1 regional depot site, then Add BT Net 1G Resilient to it.',
  'Prepare → Apply each. The offer comes with Resilience Dual and 1 Gbps (remembered), €795 a month.',
]));
body.push(...IMG('56_paste_email.png', 'Pasting the customer’s email.'));
body.push(...IMG('57_paste_plan.png', 'The plan from the email: 1 site, 2 steps.'));
body.push(...IMG('59_paste_offer.png', 'BT Net 1G Resilient for the Oxford depot, priced by ESM.'));
body.push(NOTE('Document sites go into their own group, named after the kind of site (here Regional Depot), even when the quote has a similar group. The quote’s existing group lines are left as they are.'));

body.push(H2('4.7 From Slack, Claude Desktop or Agentforce'));
body.push(P('Paste the document text to the assistant and ask it to plan, for example "Plan a quote from this RFP" or "Add the sites in this email to Northgate – Leeds pilot". The assistant returns the same plan as the workspace, read-only: the steps, each with what it will change. Nothing is created until each step is prepared; the assistant then prepares a step at a time and gives you the link to review and apply it in the workspace.'));
body.push(P('For example, an email asking for two Leeds stores on BT Net 1G gives: **Plan from the document · 2 sites in 1 group, 3 steps**: 1. Start the deal for Northgate Retail Group · 2. Add 2 retail store sites · 3. Add BT Net 1G to the retail store sites (1 Gbps; single) · "Nothing is created yet. Prepare each step, review it and apply it."'));

// @@QUESTIONS (after section 8 image)
body.push(H2('8.1 Typing an answer, and what is remembered'));
body.push(B('**Questions with no choices** (a customer the document does not name) have a box: type and click **Answer**.'));
body.push(B('**An incomplete address** has both: type the missing part (for example the postcode), or click **Leave it out**.'));
body.push(B('**What is remembered**: what a word means as an offer ("BT Net" → BT Net 1G), which sites a phrase means ("Leeds stores"), and which setting a value is for ("1 Gbps" → Access speed and Port speed). Remembered answers are used in every later step and on every quote, for you.'));

// @@PRESENT (before section 1)
body.push(H1('How to present it: ten steps'));
body.push(P('Tell the story of one sales person’s day, from "what needs me?" to "the quote is ready to order", and bring in each feature only when the story needs it. About 25 minutes. Each step says what to show, what to say, and the one point to land; the chapter in brackets has the details.'));
const PS = (n, title, show, say, point, img, cap) => {
  body.push(new Paragraph({ heading: HeadingLevel.HEADING_2, keepNext: true, children: [new TextRun(n + '. ' + title)] }));
  const row = (l, t, last) => new TableRow({ cantSplit: true, children: [
    new TableCell({ borders, width: { size: 1500, type: WidthType.DXA }, shading: { fill: TINT, type: ShadingType.CLEAR }, children: [new Paragraph({ keepNext: !last, children: [new TextRun({ text: l, bold: true, color: NAVY, size: 20 })] })] }),
    new TableCell({ borders, width: { size: 8138, type: WidthType.DXA }, children: [new Paragraph({ keepNext: !last, children: runs(t, { size: 20 }) })] })] });
  body.push(new Table({ columnWidths: [1500, 8138], margins: { top: 80, bottom: 80, left: 120, right: 120 }, rows: [row('Show', show), row('Say', say), row('Point', '**' + point + '**', true)] }));
  if (img) body.push(...IMG(img, cap, 520));
};
PS(1, 'The problem (1 min, no clicks)', 'Nothing yet.', '"Today a multi-site quote means many ESM screens, spreadsheets and manual checks. Here you say what you want; ESM still does all the pricing and rules, and nothing changes until you apply it."', 'ESM stays the engine; this is a safer, simpler way to work with it.');
PS(2, 'My day (2 min)', 'Open the workspace. Point to the greeting, "Start with …", the quote rows and the blue Prepared for you tags (section 3).', '"Every morning it has already looked at my quotes and tells me what needs me."', 'You start from your work, not from a menu.', '60_myday_prepared.png', 'My day: what needs you, across your quotes.');
PS(3, 'Open a quote and ask (3 min)', 'Click Northgate Retail Estate. Point to the facts at the top, the Waiting for you banner and the check. Ask in the right panel: "Which sites are on copper?", then "How is the price of BT Net Managed built?" (section 5).', '"I ask in plain words; the answer comes from the live quote."', 'Plain questions, live answers from the quote.', '08_quote_screen.png', 'A quote: facts, what is waiting, the checks, and the assistant.');
PS(4, 'A change: review, apply, undo (4 min)', 'On Northgate – Leeds pilot: Sites → tick Leeds Briggate, then "Set BT Net Managed to quantity 2 at these sites". Walk through the card: Now → After, What ESM prepared, Why?, You confirm. Apply → Applied and checked → Undo (section 6).', '"ESM prepares and prices it first. I see the money before and after. Nothing changes until I apply, it is checked afterwards, and I can undo it."', 'Nothing changes until you apply; everything is checked and can be undone. Spend time here: this is the core promise.', '10_change_preview.png', 'A change ready to review: the money now and after, and who applies it.');
PS(5, 'Prepared for you (2 min)', 'Back on My day, open a Prepared for you row (for example Acme E2E Nov 20). Read the reason, then Apply or Discard (section 3.3).', '"Overnight it found sites with no offer and prepared the change, priced. I only decide."', 'The assistant does the groundwork; you decide.');
PS(6, 'A new quote from a customer document (5 min)', 'My day → New quote from a document → the Northgate RFP (PDF). Show the plan: 6 sites, 3 groups, 7 steps, each traced to its page. Prepare and apply step 1 (the quote), then a sites step. On the offer step it asks "Which offer do you mean by BT Net?": answer with Remember ticked (section 4.3).', '"The RFP becomes a priced quote, step by step. It asks when the document is unclear, and remembers my answer. Excel site lists and emails work the same way; sites already on a quote are skipped."', 'An RFP becomes a priced quote, with you in control.', '30_rfp_plan.png', 'The plan from the RFP, each step traced to the document.');
PS(7, 'Options for the customer (2 min)', 'What I can do → Add an offer to sites → Compare 2–3 options; prepare two offers, then Choose this (section 9).', '"I can show the customer two or three ways, each priced by ESM, and keep the one they choose."', 'Alternatives for the customer, all priced by ESM.', '15_options.png', 'Two options priced side by side.');
PS(8, 'Discounts and orders (3 min)', 'On the Leeds pilot: "Draft a 5% discount on the monthly price of BT Net Managed, reason: 24-month term". It goes to approval; approve it, then apply it. Then ask "Is the quote ready to order?" (sections 10 and 11).', '"Approvals and order readiness are part of the same flow, with the reason recorded."', 'From price to approval to order, in one place.', '27_order_readiness.png', 'Ready to order?: what is left before ordering.');
PS(9, 'Artifacts and sharing (2 min)', 'Left rail → Artifacts → Northgate review for the customer call → Preview → Share (sections 13–14).', '"I build a page for the customer call once and share it; the numbers are always live."', 'Build once, share, always live.', '17_canvas_artifact.png', 'A saved artifact, read live.');
PS(10, 'The same assistant in Slack, Claude Desktop and Agentforce (2 min)', 'In Slack: "Using esm_harness, what needs me today?" (or Claude Desktop, or the Agentforce assistant). Same list, with the link to apply in the workspace (section 16). Close with what comes next (section 19).', '"Wherever I work, it is the same assistant and the same safety: changes are applied in the workspace."', 'One assistant, every surface; next come Agentforce Operations and Apromore.', '21_slackbot.png', 'Slackbot with the same list as My day.');
body.push(H2('While you present'));
body.push(B('Use **Northgate – Leeds pilot** for anything you apply; on the big demo quotes, read only, or Discard.'));
body.push(B('If someone asks "what can it do?", open **What I can do** on a quote: the changes and views, with Show all.'));
body.push(B('If a question comes back, that is the point: it asks instead of guessing. Answer it and carry on.'));
