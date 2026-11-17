"""Word guide: ESM Coworker – what the user does and what happens (from the markdown guide + live screens)."""
import re
from docx import Document
from docx.shared import Pt, Inches, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

SRC = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/storyline/coworker-user-actions.md'
COMP = '/workspace/Build Agentforce Coworker Plan for ESM New Experience/storyline/section-coworker-and-ui.md'
SHOTS = '/workspace/coworker-deck/shots/'
NAVY = RGBColor(0x0B, 0x1F, 0x4D); BLUE = RGBColor(0x01, 0x76, 0xD3)

doc = Document()
st = doc.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(10.5)
for s in ('Heading 1', 'Heading 2', 'Heading 3'):
    doc.styles[s].font.name = 'Calibri'; doc.styles[s].font.color.rgb = NAVY
for sec in doc.sections:
    sec.left_margin = sec.right_margin = Inches(0.8); sec.top_margin = sec.bottom_margin = Inches(0.7)

def shade(cell, hex_):
    tcPr = cell._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd'); sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), hex_); tcPr.append(sh)

def inline(par, txt):
    # **bold** and *italic*
    for part in re.split(r'(\*\*[^*]+\*\*|\*[^*]+\*)', txt):
        if not part: continue
        if part.startswith('**'): r = par.add_run(part[2:-2]); r.bold = True
        elif part.startswith('*'): r = par.add_run(part[1:-1]); r.italic = True
        else: par.add_run(part)

def table(rows):
    t = doc.add_table(rows=len(rows), cols=len(rows[0])); t.style = 'Table Grid'
    for i, row in enumerate(rows):
        for j, v in enumerate(row):
            c = t.cell(i, j); c.text = ''; p = c.paragraphs[0]; inline(p, v.strip())
            for r in p.runs: r.font.size = Pt(9.5)
            if i == 0:
                shade(c, '0B1F4D')
                for r in p.runs: r.bold = True; r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    doc.add_paragraph()

def render(md, skip_title=False):
    lines = open(md).read().split('\n'); i = 0
    while i < len(lines):
        l = lines[i]
        if l.startswith('|'):
            rows = []
            while i < len(lines) and lines[i].startswith('|'):
                if not re.match(r'^\|[\s:\-|]+\|$', lines[i]): rows.append([c for c in lines[i].strip().strip('|').split('|')])
                i += 1
            table(rows); continue
        if l.startswith('# '):
            if not skip_title: doc.add_heading(l[2:], 0)
        elif l.startswith('## '): doc.add_heading(l[3:], 1)
        elif l.startswith('### '): doc.add_heading(l[4:], 2)
        elif l.startswith('- '): inline(doc.add_paragraph(style='List Bullet'), l[2:])
        elif re.match(r'^\d+\. ', l): inline(doc.add_paragraph(style='List Number'), re.sub(r'^\d+\. ', '', l))
        elif l.strip() == '---' or not l.strip(): pass
        else: inline(doc.add_paragraph(), l)
        i += 1

def figure(f, caption, width=6.6):
    doc.add_picture(SHOTS + f, width=Inches(width)); doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    c = doc.add_paragraph(caption); c.alignment = WD_ALIGN_PARAGRAPH.CENTER
    for r in c.runs: r.italic = True; r.font.size = Pt(9); r.font.color.rgb = RGBColor(0x5C, 0x5C, 0x5C)

# cover
doc.add_heading('ESM Coworker – user actions guide', 0)
p = doc.add_paragraph(); inline(p, '**ESM New Experience + Coworker (Preview)** · BT · demo org esm264 · Northgate Retail quotes · updated 17 November 2026')
p = doc.add_paragraph(); inline(p, 'This guide explains what the user does with the coworker, what happens, and what the user sees. Every example comes from the live app on the **Northgate Retail – New Sites (demo)** quote.')
doc.add_heading('In one line', 1)
p = doc.add_paragraph(); inline(p, '**The coworker removes the effort; the screens keep the control.** It finds, checks, explains and prepares. The user decides and applies. It never changes the quote by itself, prices always come from ESM, and everything it applies can be undone.')
figure('03_panel_open_empty.png', 'The coworker panel opened beside the quote (closed by default)')
doc.add_page_break()

render(SRC, skip_title=True)

doc.add_heading('Screens from the live app', 1)
for f, cap in [('01_quote_full_width.png', 'Panel closed: the screens use the full width'),
               ('04_selection_question.png', 'Three sites selected on the Location tab: the coworker answers for those 3'),
               ('05_cart_card.png', 'One sentence prepares a priced cart card: Apply, Review or Discard'),
               ('07_summary_proposed_strip.png', 'The Summary shows a "Proposed" strip until the user applies or discards'),
               ('06_review_in_working_cart.png', 'Review: the prepared cart opened in the normal working cart, with the card beside it'),
               ('08_applied_summary.png', 'Applied from the card: Summary and totals update by themselves; Undo on the card'),
               ('10_plan_questions.png', 'Plan from a site sheet: only 4 questions, with catalog choices'),
               ('11_plan_review.png', 'Review plan: choices, offers and source rows'),
               ('13_large_applied.png', '1,300-row estate applied: 1,172 lines and 52 new locations'),
               ('14_pdf_plan.png', 'Plan from an RFP (text PDF)'),
               ('15_scanned_refused.png', 'A scanned PDF is refused; nothing is created')]:
    figure(f, cap); doc.add_paragraph()

doc.add_page_break()
doc.add_heading('How the coworker complements the screens', 1)
render(COMP, skip_title=True)

doc.save('/workspace/coworker-deck/ESM_Coworker_User_Actions_Guide.docx')
print('ok')
