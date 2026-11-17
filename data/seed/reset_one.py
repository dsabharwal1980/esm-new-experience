"""Returns one demo quote to its starting state (the same steps as reset.py, for that quote only).
Usage: python3 reset_one.py demo|estate"""
import sys
from sfapi import *
import seed
import reset

k = sys.argv[1]
C = CONFIG
qid = seed.quote_id(k)
label = C['quotes'][k]
print(f'Target org: {ORG} · {label}')
step('Open coworker cards'); reset.coworker_cards([qid])
step('Final orders created during a demo'); reset.orders(qid, label)
KEEP = '--keep-discounts' in sys.argv     # keeps every quote discount (approved or awaiting approval) and open working carts
step('Locations and quote groups back to the start' + ('' if KEEP else ', and quote discounts')); reset.locations(k, qid)
if not KEEP: reset.discounts(k, qid)
step('Remove test lines' + ('' if KEEP else ' and temporary working carts')); reset.wipe_lines(qid, label)
if not KEEP:
    carts = query(f"SELECT Id FROM Quote WHERE RecordType.DeveloperName = 'WorkingCart' AND {NS}ParentQuoteId__c = '{qid}'")
    for c in carts:
        remove(f"{V}/sobjects/Quote/{c['Id']}")
    print(f'   {len(carts)} temporary working carts removed')
    seed.discounts()
if k == 'estate':
    seed.estate_lines()
if '--keep-new-deal' not in sys.argv:
    step('Quotes made with New deal during demos'); reset.new_deal_quotes()
print('\nReset complete.')
