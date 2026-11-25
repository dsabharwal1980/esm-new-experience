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

