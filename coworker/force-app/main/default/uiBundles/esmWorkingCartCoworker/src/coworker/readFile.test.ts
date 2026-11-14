// @vitest-environment node
/**
 * Reads every spreadsheet and CSV in data/demo-documents (Northgate demo) and data/test-documents/generic (other customers,
 * countries and column names) with the same reader the coworker panel uses, and writes the rows to data/test-documents/out
 * so the server-side plan can be run on them (tools/run_document_plans.py).
 */
import { describe, it, expect } from 'vitest';
import { readFileSync, readdirSync, mkdirSync, writeFileSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { readFile } from './readFile';

const REPO = resolve(__dirname, '../../../../../../../..');
const DIRS = [join(REPO, 'data/demo-documents'), join(REPO, 'data/test-documents/generic')];
const OUT = join(REPO, 'data/test-documents/out');

const files = DIRS.flatMap((d) => (existsSync(d) ? readdirSync(d).filter((f) => /\.(xlsx|csv)$/i.test(f)).map((f) => join(d, f)) : []));

describe('readFile on many kinds of site lists', () => {
  mkdirSync(OUT, { recursive: true });
  for (const path of files) {
    const name = path.split('/').pop()!;
    it(name, async () => {
      const file = new File([readFileSync(path)], name);
      try {
        const r = await readFile(file);
        expect(r.kind).toBe('rows');
        if (r.kind !== 'rows') return;
        writeFileSync(join(OUT, name + '.rows.json'), JSON.stringify({ file: name, columns: r.columns, rows: r.rows }, null, 1));
        expect(r.rows.length).toBeGreaterThan(0);
        for (const row of r.rows) expect(row.name || row.street || row.postcode).toBeTruthy();
      } catch (e: any) {
        writeFileSync(join(OUT, name + '.error.txt'), String(e.message ?? e));
        // a file that is not a site list must say so plainly, never fail silently
        expect(String(e.message ?? e)).toMatch(/site list|site column|Nothing was changed/);
      }
    });
  }

  it('generic files are read with their own columns', async () => {
    const us = await readFile(new File([readFileSync(join(REPO, 'data/test-documents/generic/HarborFCU_branches_US.xlsx'))], 'HarborFCU_branches_US.xlsx'));
    if (us.kind !== 'rows') throw new Error('not rows');
    expect(us.rows).toHaveLength(5);   // title rows, the notes sheet and the total line are not sites
    expect(us.rows[0]).toMatchObject({ ref: 'HB-001', name: 'Harbor Main Street', street: '120 Main Street, Suite 100', town: 'Portland', state: 'ME', postcode: '04101', country: 'United States', service: 'Dedicated internet', bandwidth: '1000', resilience: 'Dual', term: '36 months' });
    expect(us.rows[0].source).toBe('Branches sheet, row 5');
    const eu = await readFile(new File([readFileSync(join(REPO, 'data/test-documents/generic/Lumen_hotels_sites_EU_semicolon.csv'))], 'Lumen_hotels_sites_EU_semicolon.csv'));
    if (eu.kind !== 'rows') throw new Error('not rows');
    expect(eu.rows).toHaveLength(4);
    expect(eu.rows[0]).toMatchObject({ ref: 'LH-DUB1', name: 'Lumen Hotel Dublin', postcode: 'D02 X285', country: 'Ireland', bandwidth: '500 Mbps' });
    const noName = await readFile(new File([readFileSync(join(REPO, 'data/test-documents/generic/Canalside_sites_no_name_column.xlsx'))], 'Canalside_sites_no_name_column.xlsx'));
    if (noName.kind !== 'rows') throw new Error('not rows');
    expect(noName.rows[0]).toMatchObject({ name: 'CL-7001', street: '3 Canal Wharf', postcode: 'LS11 5PS', town: 'Leeds', service: 'Business Internet Pro' });
  });
});
