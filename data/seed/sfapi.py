"""Small REST helper for the seed scripts.

Uses the Salesforce CLI login for the target org (alias from the ESM_TARGET_ORG environment
variable or config.json), so no credentials are stored or printed. Python 3.9+, standard library only.
"""
import json, os, subprocess, tempfile, time, urllib.parse, uuid, hashlib

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = json.load(open(os.path.join(HERE, 'config.json')))
ORG = os.environ.get('ESM_TARGET_ORG') or CONFIG['targetOrg']
V = '/services/data/v' + CONFIG.get('apiVersion', '62.0')
NS = 'vlocity_cmt__'
CART = '/services/apexrest/vlocity_cmt/v2/cpq/carts'
IP = '/services/apexrest/vlocity_cmt/v1/integrationprocedure'
DRY = os.environ.get('ESM_DRY_RUN') == '1'


def call(method, path, body=None, tries=4):
    args = ['sf', 'api', 'request', 'rest', path, '--method', method, '--target-org', ORG]
    fn = None
    if body is None and method == 'DELETE':
        body = {'mode': 'raw', 'raw': ''}
    if body is not None:
        fd, fn = tempfile.mkstemp(suffix='.json'); os.write(fd, json.dumps(body).encode()); os.close(fd)
        args += ['--body', '@' + fn]
    try:
        for i in range(tries):
            p = subprocess.run(args, capture_output=True, text=True)
            out = (p.stdout or '').strip()
            if p.returncode == 0:
                try:
                    return json.loads(out) if out else {}
                except Exception:
                    return {'raw': out}
            err = out + (p.stderr or '')
            if any(x in err for x in ('502', '503', '504', 'fetch failed', 'ECONNRESET', 'UNABLE_TO_LOCK_ROW')) and i < tries - 1:
                time.sleep(3 * (i + 1)); continue
            raise RuntimeError(f'{method} {path}: {err[:900]}')
    finally:
        if fn:
            os.remove(fn)


def query(soql):
    res = call('GET', V + '/query?q=' + urllib.parse.quote(soql))
    out = res.get('records', [])
    while res.get('nextRecordsUrl'):
        res = call('GET', res['nextRecordsUrl']); out += res.get('records', [])
    return out


def count(soql):
    return call('GET', V + '/query?q=' + urllib.parse.quote(soql))['totalSize']


def write(method, path, body=None):
    """All changes go through here so ESM_DRY_RUN=1 shows what would change without changing anything."""
    if DRY:
        print(f'    [dry run] {method} {path}')
        return {'id': 'DRYRUN', 'success': True}
    return call(method, path, body)


def remove(path):
    """DELETE that ignores records already removed (the standard copy service deletes its working cart itself)."""
    try:
        return write('DELETE', path)
    except RuntimeError as e:
        if 'ENTITY_IS_DELETED' in str(e) or 'NOT_FOUND' in str(e):
            return None
        raise


def create(obj, rec):
    return write('POST', f'{V}/sobjects/{obj}', rec).get('id')


def update(obj, rid, rec):
    return write('PATCH', f'{V}/sobjects/{obj}/{rid}', rec)


def bulk_create(obj, recs):
    ids = []
    for i in range(0, len(recs), 200):
        if DRY:
            print(f'    [dry run] create {len(recs[i:i + 200])} {obj}'); continue
        res = call('POST', V + '/composite/sobjects', {'allOrNone': True, 'records': [dict(attributes={'type': obj}, **r) for r in recs[i:i + 200]]})
        bad = [r for r in res if not r.get('success')]
        if bad:
            raise RuntimeError(json.dumps(bad[:2]))
        ids += [r['id'] for r in res]
    return ids


def bulk_update(obj, recs):
    for i in range(0, len(recs), 200):
        if DRY:
            print(f'    [dry run] update {len(recs[i:i + 200])} {obj}'); continue
        res = call('PATCH', V + '/composite/sobjects', {'allOrNone': True, 'records': [dict(attributes={'type': obj}, **r) for r in recs[i:i + 200]]})
        bad = [r for r in res if not r.get('success')]
        if bad:
            raise RuntimeError(json.dumps(bad[:2]))


def ip(name, body):
    return write('POST', f'{IP}/{name}/', body)


def one(soql):
    r = query(soql)
    return r[0] if r else None


def gk():
    return str(uuid.uuid4())


def md5(s):
    return hashlib.md5(s.encode()).hexdigest()


def run_apex(code):
    """Runs anonymous Apex in the target org and returns its debug lines that start with RES."""
    if DRY:
        print('    [dry run] anonymous Apex'); return []
    fd, fn = tempfile.mkstemp(suffix='.apex'); os.write(fd, code.encode()); os.close(fd)
    try:
        p = subprocess.run(['sf', 'apex', 'run', '--file', fn, '--target-org', ORG], capture_output=True, text=True)
        return [l.split('RES ', 1)[1] for l in p.stdout.splitlines() if 'RES ' in l]
    finally:
        os.remove(fn)


def step(title):
    print(f'\n== {title}' + ('  (dry run)' if DRY else ''))
