"""Builds the two load passes for the BT catalog.

Two cycles in the BT catalog mean no single load order works:
- the price list holds the price elements of the promotions and quote discounts, and those point back to their promotion;
- six BT Net products carry rule assignments, and their rules point at those products' relationship records.
Pass 1 loads everything except promotions, catalogs and rules, with the price list's promotion links blanked and the
products' rule assignments left out. Pass 2 loads rules, promotions, catalogs and the price list. link_promotions.py and
link_rules.py then set the links that were left out.
"""
import json, os, shutil, sys
HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, 'datapacks'), os.path.join(HERE, 'staging')
NS = '%vlocity_namespace%__'
shutil.rmtree(OUT, ignore_errors=True)
p1, p2 = os.path.join(OUT, 'pass1'), os.path.join(OUT, 'pass2')
for t in os.listdir(SRC):
    if os.path.isdir(os.path.join(SRC, t)):
        shutil.copytree(os.path.join(SRC, t), os.path.join(p2 if t in ('Promotion', 'Catalog', 'Rule') else p1, t))
shutil.copytree(os.path.join(SRC, 'PriceList'), os.path.join(p2, 'PriceList'))
for d in os.listdir(os.path.join(p1, 'PriceList')):
    base = os.path.join(p1, 'PriceList', d)
    for f in os.listdir(base):
        full = os.path.join(base, f)
        if f.endswith('_PricingElements.json'):
            pe = json.load(open(full))
            for e in pe:
                if e.get(NS + 'PromotionId__c'):
                    e[NS + 'PromotionId__c'] = ''
            json.dump(pe, open(full, 'w'), indent=4)
        elif f.endswith('_ParentKeys.json'):
            keys = [k for k in json.load(open(full)) if not k.startswith('Promotion/')]
            json.dump(keys, open(full, 'w'), indent=4)
for d in os.listdir(os.path.join(p1, 'Product2')):
    base = os.path.join(p1, 'Product2', d)
    for f in os.listdir(base):
        full = os.path.join(base, f)
        if f.endswith('_DataPack.json'):
            pack = json.load(open(full))
            ra = pack.pop(NS + 'RuleAssignment__c', None)
            if ra:
                json.dump(pack, open(full, 'w'), indent=4)
                os.remove(os.path.join(base, ra))
        elif f.endswith('_ParentKeys.json'):
            json.dump([k for k in json.load(open(full)) if not k.startswith('Rule/')], open(full, 'w'), indent=4)
print('staged', OUT)
