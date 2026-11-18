"""Returns the two demo quotes to their starting state so every demo journey can be run again.

- Northgate Retail - New Sites (demo): no lines; its 1,240 seeded locations in Retail stores, Regional offices and Distribution centres;
  the quote discounts from config.json.
- Northgate Retail Estate: its three group lines rebuilt; the 1,240 locations plus Store 0821 and Store 0822 Leeds outside any group;
  the quote discounts from config.json.
- On both: locations and quote groups added during a demo are removed, temporary working carts removed, open coworker cards
  discarded, and final orders created during a demo removed (suborders first; orders already submitted are kept and listed).
Quotes made with New deal on the demo account are removed with their locations (the opportunities stay).

Usage: python3 reset.py        (ESM_DRY_RUN=1 to preview)    Needs the app and the coworker installed.
"""
import json
from sfapi import *
import seed
C = CONFIG

KEEP_ORDER_NOTE = 'ESM demo: completed order'          # the demo data's completed order stays


def seeded_names():
    names = {seed.site_name(r) for r in seed.members_for('x')}   # ESM names a location after its street; the site name is in Title
    return names | {x['name'] for x in C.get('estateUngroupedSites', [])}


def wipe_lines(qid, label):
    roots = [r['Id'] for r in query(f"SELECT Id FROM QuoteLineItem WHERE QuoteId = '{qid}' AND {NS}ParentItemId__c = null")]
    for i in range(0, len(roots), 200):
        write('DELETE', f"{V}/composite/sobjects?ids={','.join(roots[i:i + 200])}&allOrNone=false")
    rest = [r['Id'] for r in query(f"SELECT Id FROM QuoteLineItem WHERE QuoteId = '{qid}'")] if not DRY else []
    for i in range(0, len(rest), 200):
        write('DELETE', f"{V}/composite/sobjects?ids={','.join(rest[i:i + 200])}&allOrNone=false")
    print(f'   {label}: {len(roots)} root lines removed')


def locations(key, qid):
    keep = seeded_names()
    extra = [r['Id'] for r in query(f"SELECT Id, Name, {NS}Title__c FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{qid}'") if seed.site_name(r) not in keep]
    for i in range(0, len(extra), 200):
        write('DELETE', f"{V}/composite/sobjects?ids={','.join(extra[i:i + 200])}&allOrNone=false")
    ungrouped = 0
    if key == 'estate':
        names = "','".join(x['name'] for x in C.get('estateUngroupedSites', []))
        for m in query(f"SELECT Id FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{qid}' AND ({NS}Title__c IN ('{names}') OR Name IN ('{names}')) AND {NS}QuoteGroupId__c != null"):
            update(NS + 'QuoteMember__c', m['Id'], {NS + 'QuoteGroupId__c': None}); ungrouped += 1
    groups = {g['name'] for g in C['groups']}
    gone = [g['Id'] for g in query(f"SELECT Id, Name FROM {NS}QuoteGroup__c WHERE {NS}QuoteId__c = '{qid}'") if g['Name'] not in groups]
    for g in gone:
        remove(f"{V}/sobjects/{NS}QuoteGroup__c/{g}")
    print(f'   {C["quotes"][key]}: {len(extra)} added locations removed, {ungrouped} Leeds stores taken out of a group, {len(gone)} added quote groups removed')


def discounts(key, qid):
    want = {seed.promotion(code) for code in C['discounts'].get(key, [])}
    n = 0
    for d in query(f"SELECT Id, {NS}DiscountTemplateId__c FROM {NS}QuoteDiscount__c WHERE {NS}QuoteId__c = '{qid}'"):
        if d[NS + 'DiscountTemplateId__c'] not in want:
            run_apex(f"EsmCartApi.removeDiscount(new Map<String, Object>{{ 'cartId' => '{qid}', 'discountId' => '{d['Id']}' }});"); n += 1
    print(f'   {C["quotes"][key]}: {n} added discounts removed')


def orders(qid, label):
    rows = query(f"SELECT Id, OrderNumber, Status, Description, {NS}ParentOrderId__c FROM Order WHERE {NS}QuoteId__c = '{qid}' OR {NS}ParentOrderId__r.{NS}QuoteId__c = '{qid}'")
    rows = [r for r in rows if (r.get('Description') or '') != KEEP_ORDER_NOTE]
    kept = [r['OrderNumber'] for r in rows if r['Status'] not in ('Draft', None)]
    drop = [r for r in rows if r['Status'] in ('Draft', None)]
    for r in sorted(drop, key=lambda r: r[NS + 'ParentOrderId__c'] is None):   # suborders before their primary order
        remove(f"{V}/sobjects/Order/{r['Id']}")
    print(f'   {label}: {len(drop)} demo orders removed' + (f'; kept (already submitted): {", ".join(kept)}' if kept else ''))


def new_deal_quotes():
    """Quotes made with New deal during demos on the demo account: removed with their locations, lines and working carts
    (the two demo quotes and the opportunities stay). Quotes with orders already submitted are kept and listed."""
    others = query(f"SELECT Id, Name FROM Quote WHERE Account.Name = '{C['account']}' AND RecordType.DeveloperName = 'EnterpriseQuote' AND Name NOT IN ('" + "','".join(C['quotes'].values()) + "')")
    removed, kept = [], []
    for q in others:
        if [o for o in query(f"SELECT Id FROM Order WHERE {NS}QuoteId__c = '{q['Id']}' AND Status != 'Draft'")]:
            kept.append(q['Name']); continue
        orders(q['Id'], q['Name'])
        for c in query(f"SELECT Id FROM Quote WHERE {NS}ParentQuoteId__c = '{q['Id']}'"):
            remove(f"{V}/sobjects/Quote/{c['Id']}")
        mem = [r['Id'] for r in query(f"SELECT Id FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{q['Id']}'")]
        for i in range(0, len(mem), 200):
            write('DELETE', f"{V}/composite/sobjects?ids={','.join(mem[i:i + 200])}&allOrNone=false")
        remove(f"{V}/sobjects/Quote/{q['Id']}")
        removed.append(q['Name'])
    print(f'   {len(removed)} New deal quotes removed' + (f": {', '.join(removed)}" if removed else '') + (f'; kept (orders submitted): {", ".join(kept)}' if kept else ''))


def coworker_cards(ids):
    n = 0
    for r in query("SELECT Id, Proposals__c FROM ESM_Coworker_Request__c WHERE Quote__c IN ('" + "','".join(ids) + "') AND CreatedDate = LAST_N_DAYS:30"):
        for p in json.loads(r.get('Proposals__c') or '[]'):
            if p.get('state') in ('Open', 'Failed', 'Stale'):
                write('POST', f"/services/apexrest/esmcoworker/v1/requests/{r['Id']}/proposals/{p['id']}/discard", {}); n += 1
    print(f'   {n} open coworker cards discarded')


if __name__ == '__main__':
    print(f'Target org: {ORG}')
    ids = {k: seed.quote_id(k) for k in C['quotes']}
    step('Open coworker cards')
    coworker_cards(list(ids.values()))
    step('Final orders created during a demo')
    for k, qid in ids.items():
        orders(qid, C['quotes'][k])
    step('Locations, quote groups and quote discounts back to the start')
    for k, qid in ids.items():
        locations(k, qid)
        discounts(k, qid)
    step('Remove test lines and temporary working carts')
    for k, qid in ids.items():
        wipe_lines(qid, C['quotes'][k])
    carts = query("SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'WorkingCart' AND " + NS + "ParentQuoteId__c IN ('" + "','".join(ids.values()) + "')")
    for c in carts:
        remove(f"{V}/sobjects/Quote/{c['Id']}")
    print(f'   {len(carts)} temporary working carts removed')
    seed.discounts()          # puts back a starting discount that was removed during a demo
    seed.estate_lines()
    step('Quotes made with New deal during demos')
    new_deal_quotes()
    print('\nReset complete.')
