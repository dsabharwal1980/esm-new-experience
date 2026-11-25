"""Builds build_full.js: one guide from part 1, part 2 and the new chapters."""
import re
D = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/guide/'
p1 = open(D + 'build_guide.js').read()
p2 = open(D + 'guide_part2.js').read()
new = open(D + 'guide_new.js').read()
end = open(D + 'guide_end.js').read()
head = open(D + 'guide_head.js').read()
tail = open(D + 'guide_tail.js').read()

def between(s, a, b): i = s.index(a); return s[i:s.index(b, i)]
def chunk(name): return between(new, '// @@' + name, '\n// @@' if new.index('// @@' + name) != new.rindex('// @@') else '\n\0') if False else None

# the new chapters, by marker
parts = {}
marks = [m.start() for m in re.finditer(r'// @@[A-Z]+', new)]
for i, m in enumerate(marks):
    name = re.match(r'// @@([A-Z]+)', new[m:]).group(1)
    parts[name] = new[m:(marks[i + 1] if i + 1 < len(marks) else len(new))]
pre = new[:marks[0]]

a = between(p1, '// 1 Before you start', '// 10 Test script')
a = a.replace('opens the design canvas (Part 2).', 'opens the design canvas (section 14).').replace('and the widget catalog (Part 2).', 'and the widget catalog (section 13).')
a = a.replace("  ['A prepared change',", "  ['Northgate RFP – walkthrough (built from the PDF RFP)', urlCell('…?quoteId=' + QW.rfp, APP + '?quoteId=' + QW.rfp)],\n  ['Acme sites – walkthrough (built from the Excel list)', urlCell('…?quoteId=' + QW.acme, APP + '?quoteId=' + QW.acme)],\n  ['A prepared change',")
a = a.replace("It is removed after testing.'));", "It is removed after testing.'));\nbody.push(B('**Northgate RFP – walkthrough** and **Acme sites – walkthrough** were built from the demo documents in section 4 and are removed after testing.'));")
a = a.replace("// 3 My day", parts['SCREEN'] + "\n// 3 My day")
a = a.replace("// 4 New quote from a document", parts['PREPARED'] + "\n// 4 New quote from a document")
a = a.replace("// 5 Ask about a quote", parts['WALKTHROUGHS'] + "\n// 5 Ask about a quote")
a = a.replace("// 9 Options to compare", parts['QUESTIONS'] + "\n// 9 Options to compare")
a = a.replace("body.push(H1('2. The screen at a glance'));", "body.push(H1('2. The screen, explained'));")
a = a.replace("body.push(H1('3. My day'));", "body.push(H1('3. My day and prepared work'));")
a = a.replace("body.push(H1('4. A new quote from a customer document'));", "body.push(H1('4. New quotes and additions from documents'));")

b = between(p2, '// 11 Discounts', '// 18 Test script')
# part 2 chapters 11-17 become 10-16 (headings and cross references)
b = re.sub(r"(H[12]\('|section )(1[1-7])(?=[.\s')])", lambda m: m.group(1) + str(int(m.group(2)) - 1), b)
nxt = between(p2, '// 20 Next iteration', '\0') if '\0' in p2 else p2[p2.index('// 20 Next iteration'):]
nxt = nxt.replace("H1('20. Next iteration", "H1('19. Next iteration")

contents = ['How to present it: ten steps', '1. Before you start', '2. The screen, explained', '3. My day and prepared work', '4. New quotes and additions from documents', '5. Open a quote and ask about it',
  '6. Changes: prepare, review, apply, undo', '7. Choosing the sites a request is about', '8. Questions, and Remember', '9. Options to compare', '10. Discounts and approvals', '11. Orders',
  '12. Everything you can read and change', '13. Artifacts, jobs and the widget catalog', '14. The design canvas: build, save and share', '15. Saved views and sharing', '16. The other surfaces: Agentforce, Slackbot, Claude Desktop',
  '17. End-to-end test script', '18. After testing: test data to remove', '19. Next iteration: Agentforce Operations (Regrello) and Apromore']
cover = """
const body = [];
const MCP = 'https://api.salesforce.com/platform/mcp/v1/d/esm264/custom/EsmHarness';
const STUDIO = 'https://esm264.lightning.force.com/lightning/n/standard-AgentforceStudio?c__nav=agents';
const SLACK = 'https://slack-demo-45859.enterprise.slack.com/';
""" + pre + """
body.push(
  new Paragraph({ spacing: { before: 2400, after: 200 }, children: [new TextRun({ text: 'ESM Agentic Workspace', bold: true, size: 64, color: NAVY })] }),
  new Paragraph({ spacing: { after: 400 }, children: [new TextRun({ text: 'User guide', size: 40, color: BLUE })] }),
  P('For sales people working on BT Enterprise Quotes in ESM (Salesforce Communications Cloud), and for anyone demonstrating or testing the workspace.'),
  P('Org: **esm264** · User in the examples: **Alex Morgan, Account Executive** · Light theme · November 2026'),
  NOTE('One guide to the whole workspace: the screen and every part of it, My day and the work prepared for you, new quotes and additions from RFPs, spreadsheets and emails (four walkthroughs), asking, changes, sites, questions and options, discounts and orders, artifacts and sharing, the Agentforce assistant, Slackbot and Claude Desktop, an end-to-end test script, and what comes in the next iteration.'),
  new Paragraph({ children: [new PageBreak()] }),
  new Paragraph({ spacing: { after: 200 }, children: [new TextRun({ text: 'Contents', bold: true, size: 34, color: NAVY })] }),
  ...""" + repr(contents) + """.map((t) => new Paragraph({ spacing: { after: 100 }, children: [new TextRun({ text: t, size: 24 })] })),
);
"""
h = head[:head.index('const body = [];')] if 'const body = [];' in head else head
t = tail.replace('User guide, part 1', 'User guide').replace('Guide_Part1.docx', 'Guide.docx').replace('Array.from({ length: 40 }', 'Array.from({ length: 80 }')
open(D + 'build_full.js', 'w').write(h + cover + parts['PRESENT'] + a + b + end + nxt + t)
print('ok', len(h + cover + a + b + end + nxt + t))
