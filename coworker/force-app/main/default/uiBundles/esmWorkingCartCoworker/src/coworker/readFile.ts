/**
 * Reads an attached file in the browser.
 *  - Excel / CSV: rows are read exactly, here, with no AI; columns are recognised by their headers.
 *  - PDF: the text layer is extracted here; the coworker then reads the sites and requirements from that text.
 *  - Scanned PDF (no text layer): not read; the user is asked for the Excel or a text PDF.
 */
export type SiteRow = { ref?: string; name: string; street?: string; town?: string; postcode?: string; type?: string; service?: string; bandwidth?: string; resilience?: string; term?: string; extras?: string; source?: string };
export type ReadResult = { kind: 'rows'; rows: SiteRow[]; columns: string[] } | { kind: 'text'; text: string; pages: number };

const COLUMNS: [keyof SiteRow, RegExp][] = [
  ['ref', /^(site )?(ref|reference|id|#)$/i],
  ['name', /site ?name|^site$|location ?name|^location$|^name$|branch/i],
  ['street', /address|street/i],
  ['town', /town|city/i],
  ['postcode', /post ?code|zip/i],
  ['type', /site ?type|^type$|category/i],
  ['service', /service|product|requirement|offer/i],
  ['bandwidth', /bandwidth|speed/i],
  ['resilience', /resilien/i],
  ['term', /term|contract/i],
  ['extras', /extra|static ?ip|option/i],
];

function mapHeader(cells: unknown[]): Partial<Record<keyof SiteRow, number>> {
  const map: Partial<Record<keyof SiteRow, number>> = {};
  cells.forEach((c, i) => {
    const h = String(c ?? '').replace(/[_\-.]+/g, ' ').trim();
    if (!h) return;
    for (const [key, re] of COLUMNS) if (map[key] === undefined && re.test(h)) { map[key] = i; break; }
  });
  return map;
}

async function readSheet(file: File): Promise<ReadResult> {
  const XLSX = await import('xlsx');
  const wb = XLSX.read(await file.arrayBuffer(), { type: 'array' });
  // the first sheet that has a recognisable header row with a site column
  for (const sheetName of wb.SheetNames) {
    const ws = wb.Sheets[sheetName];
    // blank rows are kept so a row's position is the spreadsheet's own row number
    const grid = XLSX.utils.sheet_to_json<unknown[]>(ws, { header: 1, blankrows: true, defval: '' });
    const firstRow = ws['!ref'] ? XLSX.utils.decode_range(ws['!ref']).s.r : 0;
    for (let h = 0; h < Math.min(grid.length, 15); h++) {
      const map = mapHeader(grid[h]);
      const found = Object.keys(map).length;
      if (map.name === undefined || found < 2) continue;
      const rows: SiteRow[] = [];
      for (let r = h + 1; r < grid.length; r++) {
        const cells = grid[r] ?? [];
        const get = (k: keyof SiteRow) => (map[k] === undefined ? '' : String(cells[map[k]!] ?? '').trim());
        // the spreadsheet's own row number (blank rows are skipped when reading, so the position alone would be off)
        const sheetRow = firstRow + r + 1;
        const row: SiteRow = { name: get('name'), source: `${wb.SheetNames.length > 1 || sheetName !== 'Sheet1' ? `${sheetName} sheet, ` : ''}row ${sheetRow}` };
        (Object.keys(map) as (keyof SiteRow)[]).forEach((k) => { if (k !== 'name') (row as any)[k] = get(k); });
        if (row.name || row.postcode || row.street) rows.push(row);
      }
      return { kind: 'rows', rows, columns: (Object.keys(map) as string[]) };
    }
  }
  throw new Error(`I couldn't find a site column in ${file.name}. Add a header such as "Site name" and attach it again.`);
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
  if (/\.(xlsx|xlsm|xls|csv)$/.test(name)) return readSheet(file);
  if (name.endsWith('.pdf')) return readPdf(file);
  throw new Error(`I can read Excel, CSV and PDF files; ${file.name} is not one of them.`);
}
