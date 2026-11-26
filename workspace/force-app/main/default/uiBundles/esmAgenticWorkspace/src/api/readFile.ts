/**
 * Reads an attached file in the browser.
 *  - Excel / CSV: rows are read exactly, here, with no AI; columns are recognised by their headers.
 *  - Word (.docx): a site table is read as rows, exactly; otherwise its text is read like a PDF's.
 *  - PDF: the text layer is extracted here; the coworker then reads the sites and requirements from that text.
 *  - Scanned PDF (no text layer): not read; the user is asked for the Excel or a text PDF.
 */
export type SiteRow = { ref?: string; name: string; street?: string; street2?: string; town?: string; state?: string; postcode?: string; country?: string; type?: string; service?: string; bandwidth?: string; resilience?: string; term?: string; extras?: string; source?: string };
export type ReadResult = { kind: 'rows'; rows: SiteRow[]; columns: string[]; title?: string } | { kind: 'text'; text: string; pages: number };

/* Column headers are recognised by meaning, in any order and on any of the first 25 rows, for site lists from any customer.
   The order matters only where one header could mean two things (for example "Site address" is an address, "Site ID" a reference). */
const COLUMNS: [keyof SiteRow, RegExp][] = [
  ['street2', /address ?(line)? ?2|street ?2|address 2/i],
  ['postcode', /post ?code|postal|zip|pin ?code|eircode/i],
  ['country', /^country|country ?(code|name)?$/i],
  ['state', /^(state|county|province|region)( ?code)?$/i],
  ['street', /address|street|premises|building/i],
  ['town', /^(town|city|locality|suburb|municipality)|town ?\/ ?city|city ?\/ ?town/i],
  ['ref', /^(site |location |store |branch )?(ref|reference|id|code|no|number|#)$|^#$|^s ?no$/i],
  ['name', /site ?name|^site$|location ?name|^location$|^name$|branch ?name|^branch$|store ?name|^store$|^premises name|office ?name/i],
  ['type', /site ?(type|category|class)|location ?type|^type$|category|^segment$/i],
  ['bandwidth', /bandwidth|speed|capacity|mbps|gbps|throughput/i],
  ['resilience', /resilien|redundan|divers|backup|failover/i],
  ['term', /term|contract|duration|commitment/i],
  ['service', /service|product|requirement|offer|solution|connectivity|package|plan$/i],
  ['extras', /extra|static ?ip|option|add.?on|notes?|comment|feature|equipment/i],
];

function mapHeader(cells: unknown[]): Partial<Record<keyof SiteRow, number>> {
  const map: Partial<Record<keyof SiteRow, number>> = {};
  cells.forEach((c, i) => {
    const h = String(c ?? '').replace(/[_\-.]+/g, ' ').replace(/\s+/g, ' ').trim();
    if (!h || h.length > 60) return;
    for (const [key, re] of COLUMNS) if (map[key] === undefined && re.test(h)) { map[key] = i; break; }
  });
  return map;
}
/** how good a header row is: a site column or a full address, plus the other columns found */
function headerScore(map: Partial<Record<keyof SiteRow, number>>): number {
  const has = (k: keyof SiteRow) => map[k] !== undefined;
  if (!has('name') && !has('ref') && !(has('street') && (has('postcode') || has('town')))) return 0;
  return Object.keys(map).length + (has('name') ? 2 : 0) + (has('street') ? 1 : 0);
}

/** CSV files from other countries often use semicolons (or tabs) between columns */
async function workbook(file: File, XLSX: any) {
  if (/\.csv$/i.test(file.name)) {
    const text = await file.text();
    const first = text.split(/\r?\n/).find((l) => l.trim()) ?? '';
    const count = (ch: string) => first.split(ch).length - 1;
    const FS = count(';') > count(',') ? ';' : count('\t') > count(',') ? '\t' : ',';
    return XLSX.read(text, { type: 'string', FS });
  }
  return XLSX.read(await file.arrayBuffer(), { type: 'array' });
}

type Grid = { sheetName: string; grid: unknown[][]; firstRow: number; label: (sheetName: string, row: number) => string };

/** The best header row in any of the grids (sheets, or tables in a Word document), then one row per site under it. */
function rowsFromGrids(grids: Grid[], fileName: string): ReadResult | null {
  let best: { g: Grid; h: number; map: Partial<Record<keyof SiteRow, number>>; score: number } | null = null;
  for (const g of grids) for (let h = 0; h < Math.min(g.grid.length, 25); h++) {
    const map = mapHeader(g.grid[h]);
    const score = headerScore(map);
    if (score >= 3 && (!best || score > best.score)) best = { g, h, map, score };
  }
  if (!best) return null;
  const { g, h, map } = best;
  const rows: SiteRow[] = [];
  for (let r = h + 1; r < g.grid.length; r++) {
    const cells = g.grid[r] ?? [];
    const get = (k: keyof SiteRow) => (map[k] === undefined ? '' : String(cells[map[k]!] ?? '').trim());
    const row: SiteRow = { name: get('name'), source: g.label(g.sheetName, g.firstRow + r + 1) };
    (Object.keys(map) as (keyof SiteRow)[]).forEach((k) => { if (k !== 'name' && k !== 'street2') (row as any)[k] = get(k); });
    if (get('street2')) row.street = [row.street, get('street2')].filter(Boolean).join(', ');
    // a list without a name column: the site reference (or the street) names the site
    if (!row.name) row.name = row.ref || row.street || '';
    // a row that repeats the header, a total line or notes under the table is not a site
    if (/^(total|subtotal|notes?)\b/i.test(row.name) && !row.street && !row.postcode) continue;
    if (row.name || row.postcode || row.street) rows.push(row);
  }
  void fileName;
  // the lines above the table (a title such as "Northgate Retail Group – new stores") often name the customer
  const title = g.grid.slice(0, h).map((r) => (r ?? []).map((c) => String(c ?? '').trim()).filter(Boolean).join(' ')).filter(Boolean).join('\n').slice(0, 500);
  return { kind: 'rows', rows, columns: (Object.keys(map) as string[]), title: title || undefined };
}

async function readSheet(file: File): Promise<ReadResult> {
  const XLSX = await import('xlsx');
  const wb = await workbook(file, XLSX);
  // blank rows are kept so a row's position is the spreadsheet's own row number
  const grids: Grid[] = wb.SheetNames.map((sheetName: string) => {
    const ws = wb.Sheets[sheetName];
    return { sheetName, grid: XLSX.utils.sheet_to_json<unknown[]>(ws, { header: 1, blankrows: true, defval: '', raw: false }), firstRow: ws['!ref'] ? XLSX.utils.decode_range(ws['!ref']).s.r : 0,
      label: (n: string, row: number) => `${wb.SheetNames.length > 1 || n !== 'Sheet1' ? `${n} sheet, ` : ''}row ${row}` };
  });
  const out = rowsFromGrids(grids, file.name);
  if (!out) throw new Error(`I couldn't find a site list in ${file.name}. It needs a header row with a site name or a site reference, or a street with a postcode or town. Nothing was changed.`);
  return out;
}

/**
 * Word (.docx): a table that looks like a site list is read exactly, as rows (no AI); otherwise the document's text is read like a PDF's,
 * so the sites and requirements in the wording are found by the same reading step. Old .doc files are not read.
 */
async function readDocx(file: File): Promise<ReadResult> {
  const mammoth: any = await import('mammoth/mammoth.browser');
  const buf = await file.arrayBuffer();
  const html: string = (await mammoth.convertToHtml({ arrayBuffer: buf })).value ?? '';
  const doc = new DOMParser().parseFromString(html, 'text/html');
  const grids: Grid[] = [...doc.querySelectorAll('table')].map((t, i) => ({ sheetName: `Table ${i + 1}`, firstRow: 0,
    grid: [...t.querySelectorAll('tr')].map((tr) => [...tr.querySelectorAll('td,th')].map((c) => (c.textContent ?? '').replace(/\s+/g, ' ').trim())),
    label: (n: string, row: number) => `${n.toLowerCase()}, row ${row}` }));
  const rows = rowsFromGrids(grids, file.name);
  // the text keeps paragraphs and table rows on their own lines, for the reading step
  const text: string = (await mammoth.extractRawText({ arrayBuffer: buf })).value ?? '';
  if (rows && rows.kind === 'rows' && rows.rows.length > 0) return rows;
  if (text.replace(/\s+/g, '').length < 40) throw new Error(`${file.name} has no text I can read. Attach the Excel, a CSV or a text PDF instead. Nothing was changed.`);
  return { kind: 'text', text, pages: 1 };
}

async function readPdf(file: File): Promise<ReadResult> {
  const pdfjs: any = await import('pdfjs-dist/legacy/build/pdf.mjs');
  // run pdf.js without a separate worker file (works inside the Salesforce page)
  if (!(globalThis as any).pdfjsWorker) (globalThis as any).pdfjsWorker = await import('pdfjs-dist/legacy/build/pdf.worker.mjs');
  const doc = await pdfjs.getDocument({ data: new Uint8Array(await file.arrayBuffer()), isEvalSupported: false, useSystemFonts: true }).promise;
  const parts: string[] = [];
  for (let p = 1; p <= Math.min(doc.numPages, 60); p++) {
    const page = await doc.getPage(p);
    const tc = await page.getTextContent();
    let line = ''; let lastY: number | null = null; const lines: string[] = [];
    for (const it of tc.items as any[]) {
      const y = Math.round(it.transform?.[5] ?? 0);
      if (lastY !== null && Math.abs(y - lastY) > 2) { lines.push(line.trim()); line = ''; }
      line += (line && !line.endsWith(' ') ? ' ' : '') + it.str; lastY = y;
    }
    if (line.trim()) lines.push(line.trim());
    parts.push(`--- page ${p} ---\n` + lines.filter(Boolean).join('\n'));
  }
  const text = parts.join('\n');
  if (text.replace(/--- page \d+ ---/g, '').replace(/\s+/g, '').length < 40)
    throw new Error(`${file.name} looks like a scanned PDF: there is no text I can read reliably. Attach the Excel, a CSV or a text PDF instead. Nothing was changed.`);
  return { kind: 'text', text, pages: doc.numPages };
}

export async function readFile(file: File): Promise<ReadResult> {
  const name = file.name.toLowerCase();
  if (file.size > 15 * 1024 * 1024) throw new Error(`${file.name} is larger than 15 MB; split it into smaller files.`);
  if (/\.(xlsx|xlsm|xls|csv|tsv|ods)$/.test(name)) return readSheet(file);
  if (name.endsWith('.pdf')) return readPdf(file);
  if (name.endsWith('.docx')) return readDocx(file);
  if (name.endsWith('.doc')) throw new Error(`${file.name} is an old Word file; save it as .docx (or PDF) and attach it again.`);
  throw new Error(`I can read Excel, CSV, PDF and Word (.docx) files; ${file.name} is not one of them.`);
}
