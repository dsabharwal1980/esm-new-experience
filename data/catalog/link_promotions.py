"""Sets the promotion link on the promotion and quote discount price elements (pass 2 of the catalog load).

The DataPack loader cannot set these links in one go (price list and promotions point at each other), so this step
reads them from the price list DataPack and sets them by code. Safe to run again.
Usage: python3 link_promotions.py <org-alias>
"""
import glob, json, os, subprocess, sys
NS = '%vlocity_namespace%__'
HERE = os.path.dirname(os.path.abspath(__file__))
org = sys.argv[1]

def sf(*a):
    r = subprocess.run(['sf', *a, '--target-org', org, '--json'], capture_output=True, text=True)
    return json.loads(r.stdout)

promo_by_key = {}
for f in glob.glob(os.path.join(HERE, 'datapacks', 'Promotion', '*', '*_DataPack.json')):
    d = json.load(open(f)); promo_by_key[d[NS + 'GlobalKey__c']] = d[NS + 'Code__c']
links = []
for f in glob.glob(os.path.join(HERE, 'datapacks', 'PriceList', '*', '*_PricingElements.json')):
    for e in json.load(open(f)):
        ref = e.get(NS + 'PromotionId__c')
        if ref:
            links.append((e[NS + 'Code__c'], promo_by_key.get(ref.get(NS + 'GlobalKey__c'))))
codes = "','".join(c for c, _ in links)
pes = {r['vlocity_cmt__Code__c']: r for r in sf('data', 'query', '-q', f"SELECT Id, vlocity_cmt__Code__c, vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c FROM vlocity_cmt__PricingElement__c WHERE vlocity_cmt__Code__c IN ('{codes}')")['result']['records']}
promos = {r['vlocity_cmt__Code__c']: r['Id'] for r in sf('data', 'query', '-q', "SELECT Id, vlocity_cmt__Code__c FROM vlocity_cmt__Promotion__c WHERE vlocity_cmt__Code__c LIKE 'BT\\_%'")['result']['records']}
for pe_code, promo_code in links:
    pe = pes.get(pe_code)
    if not pe or promo_code not in promos:
        print(f'   not yet loaded: {pe_code} -> {promo_code}'); continue
    if (pe.get('vlocity_cmt__PromotionId__r') or {}).get('vlocity_cmt__Code__c') == promo_code:
        continue
    res = sf('data', 'update', 'record', '-s', 'vlocity_cmt__PricingElement__c', '-i', pe['Id'], '-v', f"vlocity_cmt__PromotionId__c={promos[promo_code]}")
    print(f"   {pe_code} linked to {promo_code}" if res.get('status') == 0 else f"   {pe_code}: {res.get('message')}")
print(f'   {len(links)} promotion price elements checked')
