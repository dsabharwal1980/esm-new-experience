"""Adds the product rule assignments that pass 1 of the catalog load leaves out (see stage.py). Safe to run again.
Usage: python3 link_rules.py <org-alias>
"""
import glob, json, os, subprocess, sys
NS = '%vlocity_namespace%__'
HERE = os.path.dirname(os.path.abspath(__file__))
org = sys.argv[1]

def sf(*a):
    r = subprocess.run(['sf', *a, '--target-org', org, '--json'], capture_output=True, text=True)
    return json.loads(r.stdout)

def ids(obj, keys):
    keys = "','".join(keys)
    return {r['vlocity_cmt__GlobalKey__c']: r['Id'] for r in sf('data', 'query', '-q', f"SELECT Id, vlocity_cmt__GlobalKey__c FROM {obj} WHERE vlocity_cmt__GlobalKey__c IN ('{keys}')")['result']['records']}

want = []
for f in glob.glob(os.path.join(HERE, 'datapacks', 'Product2', '*', '*_RuleAssignments.json')):
    for a in json.load(open(f)):
        want.append((a[NS + 'ObjectId__c'][NS + 'GlobalKey__c'], a[NS + 'RuleId__c'][NS + 'GlobalKey__c'], a.get(NS + 'RuleType__c')))
prod = ids('Product2', [w[0] for w in want])
rule = ids('vlocity_cmt__Rule__c', [w[1] for w in want])
have = {(r['vlocity_cmt__ObjectId__c'], r['vlocity_cmt__RuleId__c']) for r in sf('data', 'query', '-q', "SELECT vlocity_cmt__ObjectId__c, vlocity_cmt__RuleId__c FROM vlocity_cmt__RuleAssignment__c WHERE vlocity_cmt__ObjectId__c IN ('" + "','".join(prod.values()) + "')")['result']['records']}
added = 0
for pk, rk, rtype in want:
    if pk not in prod or rk not in rule:
        print(f'   not yet loaded: product {pk} / rule {rk}'); continue
    if (prod[pk], rule[rk]) in have:
        continue
    vals = f"vlocity_cmt__ObjectId__c={prod[pk]} vlocity_cmt__RuleId__c={rule[rk]}"  # rule type is set by the package from the rule
    res = sf('data', 'create', 'record', '-s', 'vlocity_cmt__RuleAssignment__c', '-v', vals)
    if res.get('status') == 0: added += 1
    else: print('   ', res.get('message'))
print(f'   {added} rule assignments added ({len(want)} expected in total)')
