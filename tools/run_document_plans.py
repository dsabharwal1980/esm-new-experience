"""Runs the coworker's document plan (read only: nothing is applied) for every test document and prints what the card would show.
  python3 tools/run_document_plans.py "<quote name>" [file filter]
Spreadsheets and CSVs are read by the panel's reader first (npx vitest run src/coworker/readFile.test.ts writes data/test-documents/out);
PDFs are turned into text with page markers, as the panel does. The plan requests are deleted afterwards."""
import sys, json, time, os, glob, subprocess
sys.path.insert(0, '/workspace/Atlas/catalog')
from sfapi import query, call, V

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
quote_name = sys.argv[1] if len(sys.argv) > 1 else 'Northgate Retail - New Sites (demo)'
flt = sys.argv[2] if len(sys.argv) > 2 else ''
q = query(f"SELECT Id FROM Quote WHERE Name = '{quote_name}' LIMIT 1")[0]['Id']

def pdf_text(path):
    pages = int(subprocess.run(['pdfinfo', path], capture_output=True, text=True).stdout.split('Pages:')[1].split()[0])
    parts = []
    for p in range(1, min(pages, 60) + 1):
        t = subprocess.run(['pdftotext', '-f', str(p), '-l', str(p), '-layout', path, '-'], capture_output=True, text=True).stdout
        parts.append(f'--- page {p} ---\n' + '\n'.join(l.strip() for l in t.splitlines() if l.strip()))
    return '\n'.join(parts)

jobs = []
for f in sorted(glob.glob(os.path.join(REPO, 'data/test-documents/out/*.rows.json'))):
    d = json.load(open(f)); jobs.append((d['file'], {'rows': d['rows']}))
for f in sorted(glob.glob(os.path.join(REPO, 'data/demo-documents/*.pdf')) + glob.glob(os.path.join(REPO, 'data/test-documents/generic/*.pdf'))):
    jobs.append((os.path.basename(f), {'text': pdf_text(f)}))
jobs = [j for j in jobs if (not flt or any(x.lower() in j[0].lower() for x in flt.split('|'))) and 'paste_list' not in j[0]]

created = []
try:
    for name, body in jobs:
        t0 = time.time()
        try:
            r = call('POST', '/services/apexrest/esmcoworker/v1/documents', dict(body, quoteId=q, fileName=name))
        except Exception as e:
            print(f'\n### {name}\n  could not start: {str(e)[:300]}'); continue
        rid = r.get('requestId'); created.append(rid)
        v = {}
        for _ in range(90):
            time.sleep(2)
            v = call('GET', f'/services/apexrest/esmcoworker/v1/requests/{rid}')
            if v.get('status') in ('Done', 'Failed'): break
        print(f"\n### {name}  ({time.time() - t0:.0f}s, {v.get('status')})")
        if v.get('status') != 'Done' or not v.get('proposals'):
            print('  reply:', (v.get('reply') or '')[:400]); continue
        p = v['proposals'][0]; pl = p.get('payload') or {}
        for fct in p.get('facts', []): print('  ·', fct)
        for ni in (pl.get('needInput') or [])[:6]: print(f"  need input: {ni.get('name')} – {ni.get('why')} ({ni.get('source')})")
        for l in pl.get('lines', []): print(f"  line: \"{l.get('wording')}\" -> {l.get('productName') or '(choose)'} {l.get('settings') or ''} · {len(l.get('memberIds') or []) + len(l.get('newRows') or [])} sites · {l.get('source')}")
        for qq in pl.get('questions', []): print(f"  question: {qq.get('label')} | choices: {', '.join(str(c.get('label')) for c in qq.get('choices', []))[:200]}")
finally:
    for rid in created:
        try: call('DELETE', f'{V}/sobjects/ESM_Coworker_Request__c/{rid}')
        except Exception: pass
    print(f'\n{len(created)} plan requests removed')
