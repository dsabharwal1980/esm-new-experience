// ESM Agentic Workspace – user guide, part 1 (initial set of sections)
const fs = require('fs');
const path = require('path');
const { Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, ImageRun, Header, Footer, AlignmentType,
  LevelFormat, ExternalHyperlink, TableOfContents, HeadingLevel, BorderStyle, WidthType, ShadingType, PageNumber, PageBreak } = require('docx');

const DIR = __dirname, SHOTS = path.join(DIR, 'shots');
const APP = 'https://esm264--c.my.salesforce.app/app/c__ESM_Agentic_Workspace';
const Q = { estate: '0Q0Ws00000ARgi9KAD', newSites: '0Q0Ws00000ARs4zKAD', pilot: '0Q0Ws00000AjDkvKAF', acme: '0Q0Ws00000Ah9ThKAJ' };
const BLUE = '0176D3', NAVY = '032D60', GREY = '5C5C5C', LINE = 'D9DEE5', TINT = 'EEF5FD';
const W = 9638; // A4 usable width in DXA with 2 cm margins

/* ---------- small helpers ---------- */
// "Text with **bold** parts" -> runs
const runs = (t, o = {}) => t.split(/(\*\*[^*]+\*\*)/).filter(Boolean).map((s) => s.startsWith('**') ? new TextRun({ text: s.slice(2, -2), bold: true, ...o }) : new TextRun({ text: s, ...o }));
const P = (t, o = {}) => new Paragraph({ spacing: { after: 120 }, ...o, children: runs(t) });
const H1 = (t, pageBreak = true) => new Paragraph({ heading: HeadingLevel.HEADING_1, pageBreakBefore: pageBreak, children: [new TextRun(t)] });
const H2 = (t) => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [new TextRun(t)] });
const H3 = (t) => new Paragraph({ heading: HeadingLevel.HEADING_3, children: [new TextRun(t)] });
const B = (t) => new Paragraph({ numbering: { reference: 'bullets', level: 0 }, spacing: { after: 60 }, children: runs(t) });
let listNo = 0;
const steps = (items) => { const ref = 'steps' + (++listNo); numberingRefs.push(ref); return items.map((t) => new Paragraph({ numbering: { reference: ref, level: 0 }, spacing: { after: 80 }, children: runs(t) })); };
const numberingRefs = [];
const link = (text, url) => new ExternalHyperlink({ link: url, children: [new TextRun({ text, style: 'Hyperlink' })] });
const URL = (label, url) => new Paragraph({ spacing: { after: 120 }, shading: { fill: TINT, type: ShadingType.CLEAR }, children: [new TextRun({ text: label + '  ', bold: true, color: NAVY }), link(url, url)] });
const NOTE = (t) => new Paragraph({ spacing: { before: 60, after: 160 }, border: { left: { style: BorderStyle.SINGLE, size: 18, color: BLUE, space: 8 } }, indent: { left: 200 }, children: runs(t, { color: '1F3A5F' }) });

function IMG(file, caption, width = 620) {
  const p = path.join(SHOTS, file);
  const buf = fs.readFileSync(p);
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20); // PNG header
  const height = Math.round(width * h / w);
  return [
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 120, after: 60 }, children: [new ImageRun({ type: 'png', data: buf, transformation: { width, height }, altText: { title: caption, description: caption, name: file } })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 200 }, children: [new TextRun({ text: caption, italics: true, size: 18, color: GREY })] }),
  ];
}

const border = { style: BorderStyle.SINGLE, size: 4, color: LINE };
const borders = { top: border, bottom: border, left: border, right: border };
function TABLE(widths, header, rows) {
  const cell = (t, i, head) => new TableCell({ borders, width: { size: widths[i], type: WidthType.DXA },
    shading: head ? { fill: NAVY, type: ShadingType.CLEAR } : undefined,
    children: (Array.isArray(t) ? t : [t]).map((x) => typeof x === 'string'
      ? new Paragraph({ spacing: { after: 40 }, children: runs(x, head ? { bold: true, color: 'FFFFFF', size: 20 } : { size: 20 }) })
      : x) });
  return new Table({ columnWidths: widths, margins: { top: 80, bottom: 80, left: 120, right: 120 },
    rows: [new TableRow({ tableHeader: true, children: header.map((h, i) => cell(h, i, true)) }),
      ...rows.map((r) => new TableRow({ children: r.map((c, i) => cell(c, i, false)) }))] });
}
const urlCell = (label, url) => new Paragraph({ spacing: { after: 40 }, children: [link(label, url)] });
const spacer = () => new Paragraph({ spacing: { after: 120 }, children: [] });

/* ---------- content ---------- */
const body = [];

// Cover
body.push(
  new Paragraph({ spacing: { before: 2400, after: 200 }, children: [new TextRun({ text: 'ESM Agentic Workspace', bold: true, size: 64, color: NAVY })] }),
  new Paragraph({ spacing: { after: 400 }, children: [new TextRun({ text: 'User guide · Part 1: the workspace', size: 36, color: BLUE })] }),
  P('For sales people working on BT Enterprise Quotes in ESM (Salesforce Communications Cloud), and for anyone demonstrating or testing the workspace.'),
  P('Org: **esm264** · User in the examples: **Alex Morgan, Account Executive** · Light theme · November 2026'),
  NOTE('Part 1 covers the workspace from My day to a priced change: a new quote from a document, asking about a quote, preparing, applying and undoing a change, choosing sites, questions and Remember, and options to compare. Part 2 will cover discounts and approvals, orders, artifacts and the design canvas, sharing, and the other surfaces: the Agentforce assistant, Slackbot and Claude Desktop.'),
  new Paragraph({ children: [new PageBreak()] }),
  new Paragraph({ spacing: { after: 200 }, children: [new TextRun({ text: 'Contents', bold: true, size: 34, color: NAVY })] }),
  ...['1. Before you start', '2. The screen at a glance', '3. My day', '4. A new quote from a customer document', '5. Open a quote and ask about it', '6. Changes: prepare, review, apply, undo', '7. Choosing the sites a request is about', '8. Questions, and Remember', '9. Options to compare', '10. Test script for part 1'].map((t) => new Paragraph({ spacing: { after: 100 }, children: [new TextRun({ text: t, size: 24 })] })),
);

// 1 Before you start
body.push(H1('1. Before you start'));
body.push(P('The workspace runs inside Salesforce, as the person signed in. Every value it shows comes from the live quote, and every change is prepared and priced by ESM before anything on the quote changes.'));
body.push(H2('1.1 Where to go'));
body.push(TABLE([2600, 7038], ['What', 'Address'], [
  ['Sign in to Salesforce (esm264)', urlCell('https://esm264.my.salesforce.com', 'https://esm264.my.salesforce.com')],
  ['The workspace: My day', urlCell(APP, APP)],
  ['A quote in the workspace', ['Add the quote Id: ' + APP + '?quoteId=<Quote Id>']],
  ['Northgate Retail Estate (demo quote, 1,242 sites)', urlCell('…?quoteId=' + Q.estate, APP + '?quoteId=' + Q.estate)],
  ['Northgate Retail – New Sites (demo) (1,240 sites)', urlCell('…?quoteId=' + Q.newSites, APP + '?quoteId=' + Q.newSites)],
  ['Northgate – Leeds pilot (2 sites, for trying changes)', urlCell('…?quoteId=' + Q.pilot, APP + '?quoteId=' + Q.pilot)],
  ['A prepared change', ['Add the run Id: …?quoteId=<Quote Id>&run=<Run Id>. The assistants in Slack, Claude Desktop and Agentforce give you this link.']],
]));
body.push(spacer());
body.push(H2('1.2 Who can use it'));
body.push(B('Sign in as a sales user with the **ESM Agentic Workspace Access** permission set and the ESM permission sets for Enterprise Sales Management (Communications Cloud permission set licences).'));
body.push(B('The examples use **Alex Morgan** (Account Executive). Alex is also the discount approver in esm264, so the approval steps can be tried with one user.'));
body.push(B('A second user, **Sam Seller**, has the same access and is used to show sharing.'));
body.push(H2('1.3 Which quotes to use'));
body.push(B('**Northgate Retail Estate** and **Northgate Retail – New Sites (demo)** are the main demo quotes. Read freely; preview changes, and discard them unless you mean to keep them.'));
body.push(B('**Northgate – Leeds pilot** is a small quote with two sites (Leeds Briggate and Leeds Boar Lane) for trying changes end to end, including apply and undo. It is removed after testing.'));

// 2 The screen at a glance
body.push(H1('2. The screen at a glance'));
body.push(...IMG('01_myday.png', 'My day: the greeting with what to start with, the quotes that need you, and the assistant on the right.'));
body.push(TABLE([2400, 7238], ['Area', 'What it is for'], [
  ['Top bar', 'The workspace name, and the **Assistant · ESM harness** chip, which opens the design canvas (Part 2).'],
  ['Left rail (two icons)', 'The first icon shows the panel for **My day** or **this quote**. The second shows **Artifacts**: your saved artifacts, those shared with you, jobs to start from, and the widget catalog (Part 2).'],
  ['Left panel', 'On My day: Today, your quotes, saved views and shared with me. On a quote: **Sites** (choose sites, section 7), this quote, saved views.'],
  ['Centre', 'The work itself: My day, or the quote with its facts, what is waiting, and every answer and change as a card.'],
  ['Right panel: Assistant', 'A short thread of what you asked, what is happening now, suggestions to click, and a box to ask or say what to change. **Activity** lists recent changes.'],
  ['User card (bottom left)', 'Your name and role. The gear opens Appearance (Light or Dark), My settings and Sign out (section 2.1).'],
]));
body.push(H2('2.1 Appearance and settings'));
body.push(...steps(['Click the **gear** on your user card, bottom left.', 'Choose **Light** or **Dark**. The choice is kept for next time.', 'Click **Assistant: Suggest** to see what the assistant may do for you: **Suggest** (it prepares and prices every change; you apply it) or **Act within limits** (an assistant may also apply small changes itself), with what always stays yours. Your admin sets the mode.', '**My settings** opens your Salesforce settings; **Sign out** signs you out.']));
body.push(...IMG('02_settings_menu_detail.png', 'The menu on the user card: Appearance, your account, what the assistant may do for you, My settings and Sign out.', 300));
body.push(...IMG('03_dark_theme.png', 'The same My day in the dark theme.'));

// 3 My day
body.push(H1('3. My day'));
body.push(URL('Open:', APP));
body.push(P('My day is the home page. It looks across your recent quotes and lists, one row per quote, what needs you: changes waiting for your answer or ready to review, work prepared for you in advance, discount approvals, and the quote checks that found something. The quote with the most to do comes first.'));
body.push(H2('3.1 What you see'));
body.push(B('**The greeting** says how many things need you, across how many quotes, and which quote to start with (click its name to open it).'));
body.push(B('**Since yesterday** counts the changes prepared for you and the changes applied.'));
body.push(B('**Each row** shows the quote and customer, what needs doing, and the monthly amount. A blue tag **Prepared for you** marks a change that was prepared in advance and only needs your review.'));
body.push(B('**Ask about a quote** at the bottom: for example "What needs attention on Northgate?" opens that quote with the question.'));
body.push(H2('3.2 Work prepared in advance'));
body.push(P('Every night at 05:00 the workspace looks at your recent quotes with defined rules, for example sites that have no offer yet while the rest of the quote has one, or lines that are not priced. For each finding it prepares the change and has ESM price it. Nothing is applied: each change waits for you, with the reason, on My day.'));
body.push(...steps(['To prepare now instead of waiting for tonight, click **Prepare my work now**.', 'Open a row with **Prepared for you** to see the change, its price and the reason.', 'Apply it, or discard it if it is not wanted (section 6).']));
body.push(NOTE('A finding is prepared once. If a change for the same offer and the same sites is already waiting, it is not prepared again.'));

// 4 New quote from a document
body.push(H1('4. A new quote from a customer document'));
body.push(URL('Open:', APP + '  →  New quote from a document'));
body.push(P('Attach an RFP, tender, site schedule or email. The workspace reads the sites and the services asked for and turns them into a plan of ordinary changes: start the deal, add the sites in groups, then add the services. Nothing is created until you apply each step, and every step keeps its preview, its questions and its undo.'));
body.push(TABLE([2600, 7038], ['File', 'How it is read'], [
  ['Excel or CSV', 'Rows are read exactly as they are; columns are recognised by their headers (site name, address, town, postcode, service, bandwidth, resilience and so on).'],
  ['Word (.docx)', 'A site table in the document is read exactly, like a spreadsheet. Otherwise the text is read like a PDF.'],
  ['PDF', 'The text is read into sites and requirements. A scanned PDF without text is not read; attach the Excel or a text PDF.'],
]));
body.push(spacer());
body.push(H2('4.1 Steps'));
body.push(...steps([
  'On My day, click **New quote from a document**, then **Choose a file**.',
  'Check the plan: how many sites, in how many groups, and the steps. Each step says where it came from (for example "From table 1, row 2 to table 1, row 4").',
  'Step 1, **Start the deal**: click **Prepare**. If the document names a customer in Salesforce, it is used; otherwise you are asked which customer it is (type the name and click **Answer**).',
  'Review the preview (customer, opportunity, quote name) and click **Apply**. ESM creates the Enterprise Quote.',
  'Step 2, **Add the sites**: Prepare, review the sites and the address checks, Apply.',
  'Step 3, **Add the service** to the sites: Prepare, review the price ESM built, Apply.',
  'Use **Skip** for a step you do not want. You can close the plan and come back; it is kept.',
]));
body.push(...IMG('05_plan_from_word.png', 'A plan from a Word tender: 3 sites in 1 group, 3 steps, each traced to the table rows.'));
body.push(...IMG('06_plan_step_question.png', 'Step 1 asks which customer the quote is for, because the document names none in Salesforce. Type the name and click Answer.'));
body.push(NOTE('On an existing quote, use **Add sites and services from a document** (under What I can do). The plan then has no Start the deal step.'));

// 5 Ask about a quote
body.push(H1('5. Open a quote and ask about it'));
body.push(URL('Open:', APP + '?quoteId=' + Q.estate));
body.push(P('Open a quote from My day, from the quote list on the left, or with its address. The quote page leads with the facts: sites, groups, monthly and one-time totals and discounts, then what is waiting for you, the checks that found something, and the quote overview.'));
body.push(...IMG('08_quote_screen.png', 'Northgate Retail Estate: the facts as chips, a change waiting for you, a check to look into, the overview, and the path to order on the right.'));
body.push(H2('5.1 Ask in your own words'));
body.push(P('Type in the box on the right, or click a suggestion. The answer comes back as a card in the centre, with the main figures first and at most three rows; open the workspace for all of them.'));
body.push(TABLE([4200, 5438], ['Try', 'You get'], [
  ['What needs attention?', 'The checks that found something, with how many records each.'],
  ['Give me an overview of the quote', 'Sites, access technology, groups, lines and totals.'],
  ['Which sites are on copper?', 'The sites, filtered by access technology.'],
  ['Which sites can take BT Net 1G?', 'How many sites cannot take the offer, and why.'],
  ['How is the price of BT Net Managed built?', 'List price, promotions, discounts and adjustments, and the price paid.'],
  ['Is the quote ready to order?', 'What is left before ordering.'],
  ['What changed on this quote?', 'Every change made through the workspace: who, from where, and the result.'],
]));
body.push(...IMG('09_ask_answer.png', '"Which sites are on copper?": the answer as a card, with Save view to keep it.'));
body.push(NOTE('**Save view** on an answer keeps the question, not a snapshot: each time you open the view it reads the live quote with your own access.'));

// 6 Prepare, apply, check, undo
body.push(H1('6. Changes: prepare, review, apply, undo'));
body.push(P('Every change follows the same four steps. The quote does not change until you apply.'));
body.push(TABLE([2000, 7638], ['Step', 'What happens'], [
  ['1. Prepare', 'You say what to change, or open a prepared one. Every value is checked against the org; if something is unclear you get a question with real choices (section 8). ESM then builds and prices the change in a working cart.'],
  ['2. Review', 'The card shows the money **now** and **after**, what ESM prepared, the risk, and who applies it. **Why?** shows the details.'],
  ['3. Apply', 'ESM applies the change to the quote, then the workspace reads the quote back and checks it against the preview: **Applied and checked**, or a warning if it does not match.'],
  ['4. Undo', 'Where a change can be undone, **Undo** reverses it through ESM. Changes that cannot be undone say so before you apply.'],
]));
body.push(spacer());
body.push(...IMG('10_change_preview.png', 'A change ready to review on Northgate Retail Estate: BT Net 1G for 2 sites, €0 to €891 a month, with Discard and Apply.'));
body.push(H2('6.1 Try it'));
body.push(URL('Open:', APP + '?quoteId=' + Q.pilot));
body.push(...steps([
  'On **Northgate – Leeds pilot**, type: **Set BT Net Managed to quantity 2 at these sites** (after choosing Leeds Briggate, section 7), or **…at all sites**.',
  'Review: now and after a month, the line it changes, and **You confirm** (this kind of change is always applied by the person).',
  'Click **Apply**. ESM updates the quantity; the card turns to **Applied and checked**.',
  'Click **Undo**. ESM puts the old quantity back; the card shows **Undone**.',
]));
body.push(...IMG('12_applied_verified.png', 'Applied and checked, with Undo.'));
body.push(...IMG('13_undone.png', 'Undone: the quote is as it was.'));
body.push(H2('6.2 Who applies a change'));
body.push(B('**You confirm**: changes that are always applied by the person (for example quantities, discounts and orders).'));
body.push(B('**Ready to apply**: within the limits agreed for the assistant. An assistant (in Slack, Claude Desktop or Agentforce) may apply these when you ask it to; you can also apply them here.'));
body.push(B('Changes above a limit, or that need approval, say so on the card before you apply.'));

// 7 Choosing sites
body.push(H1('7. Choosing the sites a request is about'));
body.push(P('On a quote, **Sites** at the top of the left panel lists the quote groups and the sites (search by site, street, town or postcode). Tick sites or whole groups. A blue bar shows what is selected; every request then uses it: "these sites", or a change form with the sites left empty, means exactly the ticked ones.'));
body.push(...steps(['Click **Sites → Choose** in the left panel.', 'Tick **Leeds Briggate**. The bar says "Selected: Leeds Briggate".', 'Ask: **Set BT Net Managed to quantity 2 at these sites**. The change covers 1 line (Leeds Briggate).', 'Click **Clear** to stop using the selection.']));
body.push(...IMG('11_selected_sites_change.png', 'One site selected: the change covers only the line at Leeds Briggate.'));

// 8 Questions and Remember
body.push(H1('8. Questions, and Remember'));
body.push(P('When a request could mean more than one thing, the workspace asks before it prepares anything, with the real choices from the org (suggested choice in blue). Questions that have no choices, such as a customer the document does not name, have a box to type the answer.'));
body.push(P('When you answer, **Remember what "…" means next time** (ticked by default) saves your answer as a rule for you, so the same words are understood next time without asking.'));
body.push(...steps(['On Northgate – Leeds pilot, type **Add business internet to Leeds Boar Lane**.', 'The card asks "Which offer do you mean by business internet?" with the Business Internet offers.', 'Click one. With Remember ticked, "business internet" will mean that offer next time.']));
body.push(...IMG('14_question_remember.png', 'A question with the real choices, and Remember.'));

// 9 Options to compare
body.push(H1('9. Options to compare'));
body.push(P('To show the customer two or three ways to do the same thing, prepare them side by side. Each option is built and priced by ESM; nothing on the quote changes until you choose one.'));
body.push(...steps([
  'On the quote, under **What I can do**, click **Add an offer to sites**.',
  'Tick **Compare 2–3 options** and choose what differs, for example **Offer**.',
  'Enter the options (for example Business Internet Essential and Business Internet Pro) and the sites (Leeds Boar Lane). Click **Prepare the options**.',
  'Compare the monthly price of each. The assistant picks one (the lowest monthly price, or the best within a **Budget a month** you enter).',
  'Click **Choose this** on the one you want: it is applied, and the others are discarded.',
]));
body.push(...IMG('15_options.png', 'Two options priced by ESM, with the assistant’s pick and a budget box.'));

// 10 Test script
body.push(H1('10. Test script for part 1'));
body.push(P('Run these in order as Alex Morgan. Each row says where to go, what to do and what you should see. Steps 6–10 change only Northgate – Leeds pilot.'));
const T = (n, where, doThis, expect) => [String(n), where, doThis, expect];
body.push(TABLE([500, 2300, 3500, 3338], ['#', 'Where', 'Do', 'Expect'], [
  T(1, 'My day', 'Open the workspace.', 'Greeting with the number of things and quotes; the first quote to start with; rows with Prepared for you tags.'),
  T(2, 'My day', 'Gear → Dark, then Light.', 'The theme changes and is kept after a reload.'),
  T(3, 'My day', 'Click Prepare my work now.', 'Since yesterday updates; no change is applied; nothing already waiting is prepared twice.'),
  T(4, 'My day', 'New quote from a document → attach the Word tender (Harbour Foods).', 'Plan: 3 sites in 1 group, 3 steps, traced to table rows.'),
  T(5, 'Plan step 1', 'Prepare; type a customer (for example Acme); Answer.', 'A preview "New quote for Acme"; nothing created. Discard and close the plan.'),
  T(6, 'Northgate Retail Estate', 'Ask "Which sites are on copper?"', 'A Find sites card with the totals and three rows.'),
  T(7, 'Northgate Retail Estate', 'Open the waiting change (BT Net 1G for 2 sites).', 'Now and after a month, the facts, Ready to apply. Leave it, or Discard.'),
  T(8, 'Leeds pilot', 'Sites → tick Leeds Briggate; ask "Set BT Net Managed to quantity 2 at these sites".', 'Preview for 1 line at Leeds Briggate; €620 → €1,240 a month.'),
  T(9, 'Leeds pilot', 'Apply, then Undo.', 'Applied and checked; then Undone, and the monthly total is back.'),
  T(10, 'Leeds pilot', 'Ask "Add business internet to Leeds Boar Lane".', 'A question with the Business Internet offers and Remember ticked.'),
  T(11, 'Leeds pilot', 'Add an offer to sites → Compare options (two offers, Leeds Boar Lane).', 'Two priced options, an assistant’s pick; Choose this applies one and discards the other.'),
]));

/* ---------- document ---------- */
const doc = new Document({
  creator: 'ESM Agentic Workspace', title: 'ESM Agentic Workspace – User guide, part 1',
  styles: {
    default: { document: { run: { font: 'Arial', size: 21 } } },
    paragraphStyles: [
      { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 34, bold: true, color: NAVY, font: 'Arial' }, paragraph: { spacing: { before: 120, after: 200 }, outlineLevel: 0 } },
      { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 26, bold: true, color: BLUE, font: 'Arial' }, paragraph: { spacing: { before: 240, after: 120 }, outlineLevel: 1 } },
      { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 22, bold: true, color: NAVY, font: 'Arial' }, paragraph: { spacing: { before: 200, after: 100 }, outlineLevel: 2 } },
    ],
  },
  numbering: { config: [
    { reference: 'bullets', levels: [{ level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 300 } } } }] },
    ...Array.from({ length: 40 }, (_, i) => ({ reference: 'steps' + (i + 1), levels: [{ level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 300 } } } }] })),
  ] },
  sections: [{
    properties: { page: { size: { width: 11906, height: 16838 }, margin: { top: 1134, right: 1134, bottom: 1134, left: 1134 } } },
    headers: { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT, children: [new TextRun({ text: 'ESM Agentic Workspace · User guide, part 1', size: 16, color: GREY })] })] }) },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: 'Page ', size: 16, color: GREY }), new TextRun({ children: [PageNumber.CURRENT], size: 16, color: GREY }), new TextRun({ text: ' of ', size: 16, color: GREY }), new TextRun({ children: [PageNumber.TOTAL_PAGES], size: 16, color: GREY })] })] }) },
    children: body,
  }],
});
Packer.toBuffer(doc).then((b) => { fs.writeFileSync(path.join(DIR, 'ESM_Agentic_Workspace_User_Guide_Part1.docx'), b); console.log('written', b.length); });
