"""Pipeline gate: fails when non-test Apex writes records (insert / update / delete / upsert / Database.*) without saying why.
Every write must be either on the app's own objects (ESM_Coworker_Request__c, User), inside a block marked "unit tests only",
or carry an "ESM-DEVIATION <ID>" marker (see docs/DEVIATIONS.md) within the 25 lines above it.
  python3 tools/check_esm_writes.py   (exit code 1 when something is not explained)"""
import re, sys, glob, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DML = re.compile(r'^\s*(?:if\s*\(.*\)\s*)?\{?\s*(insert|update|delete|upsert)\s+[\w\[(]|Database\.(insert|update|delete|upsert)\s*\(', re.I)
OWN = re.compile(r'ESM_Coworker_Request__c|new User\b|\bupdate u;|PermissionSetAssignment', re.I)
bad, ok = [], 0
for f in glob.glob(os.path.join(ROOT, '*/force-app/main/default/classes/*.cls')):
    if f.endswith('Test.cls') or 'Test' in os.path.basename(f) and 'Test' == os.path.basename(f)[-8:-4]: continue
    lines = open(f).read().splitlines()
    for i, l in enumerate(lines):
        code = l.split('//')[0]
        if not DML.search(code) or code.strip().startswith('*'): continue
        window = '\n'.join(lines[max(0, i - 25):i + 1])
        if OWN.search(l) or 'unit tests only' in window or re.search(r'ESM-DEVIATION [DRN]-\d\d', window): ok += 1; continue
        bad.append(f'{os.path.relpath(f, ROOT)}:{i + 1}: {l.strip()[:120]}')
print(f'{ok} writes explained')
if bad:
    print('Writes without an ESM-DEVIATION marker (add one, with the register entry, or use the standard ESM route):')
    print('\n'.join(bad)); sys.exit(1)
print('OK: no unexplained writes')
