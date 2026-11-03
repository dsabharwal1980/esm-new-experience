"""Returns the two demo quotes to their starting state so every test scenario can be run again.

- Northgate Retail - New Sites (demo): every quote line removed (it starts empty).
- Northgate Retail Estate: lines removed, then its three setup lines rebuilt.
- Temporary working carts on both quotes removed.
Quote discounts, promotions, templates, catalog and locations are kept.

Usage: python3 reset.py        (ESM_DRY_RUN=1 to preview)
"""
from sfapi import *
import seed


def wipe_lines(qid, label):
    roots = [r['Id'] for r in query(f"SELECT Id FROM QuoteLineItem WHERE QuoteId = '{qid}' AND {NS}ParentItemId__c = null")]
    for i in range(0, len(roots), 200):
        write('DELETE', f"{V}/composite/sobjects?ids={','.join(roots[i:i + 200])}&allOrNone=false")
    rest = [r['Id'] for r in query(f"SELECT Id FROM QuoteLineItem WHERE QuoteId = '{qid}'")] if not DRY else []
    for i in range(0, len(rest), 200):
        write('DELETE', f"{V}/composite/sobjects?ids={','.join(rest[i:i + 200])}&allOrNone=false")
    print(f'   {label}: {len(roots)} root lines removed')


if __name__ == '__main__':
    print(f'Target org: {ORG}')
    step('Remove test lines and temporary working carts')
    ids = {k: seed.quote_id(k) for k in CONFIG['quotes']}
    for k, qid in ids.items():
        wipe_lines(qid, CONFIG['quotes'][k])
    carts = query("SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'WorkingCart' AND " + NS + "ParentQuoteId__c IN ('" + "','".join(ids.values()) + "')")
    for c in carts:
        remove(f"{V}/sobjects/Quote/{c['Id']}")
    print(f'   {len(carts)} temporary working carts removed')
    seed.estate_lines()
    print('\nReset complete.')
