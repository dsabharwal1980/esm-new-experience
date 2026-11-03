"""Checks that the BT catalog is complete in the target org, record by record, against expected_catalog.json.

Usage: python3 verify_catalog.py <org-alias>     exit code 0 when complete, 1 when something is missing
"""
import json, os, subprocess, sys

def g(r, path):
    for p in path.split('.'):
        r = (r or {}).get(p)
    return r

CHECKS = {
    'products':      ('BT products', "SELECT ProductCode FROM Product2 WHERE ProductCode LIKE 'BT\\_%'", lambda r: [r['ProductCode']]),
    'pricebook':     ('price book entries', "SELECT Product2.ProductCode FROM PricebookEntry WHERE Product2.ProductCode LIKE 'BT\\_%' AND Pricebook2.IsStandard = true", lambda r: [g(r, 'Product2.ProductCode')]),
    'priceentries':  ('price list entries', "SELECT vlocity_cmt__ProductId__r.ProductCode, vlocity_cmt__PricingElementId__r.vlocity_cmt__Code__c FROM vlocity_cmt__PriceListEntry__c WHERE vlocity_cmt__ProductId__r.ProductCode LIKE 'BT\\_%'", lambda r: [g(r, 'vlocity_cmt__ProductId__r.ProductCode'), g(r, 'vlocity_cmt__PricingElementId__r.vlocity_cmt__Code__c')]),
    'bundles':       ('bundle structure (child items)', "SELECT vlocity_cmt__ParentProductId__r.ProductCode, vlocity_cmt__ChildProductId__r.ProductCode FROM vlocity_cmt__ProductChildItem__c WHERE vlocity_cmt__ParentProductId__r.ProductCode LIKE 'BT\\_%'", lambda r: [g(r, 'vlocity_cmt__ParentProductId__r.ProductCode'), g(r, 'vlocity_cmt__ChildProductId__r.ProductCode')]),
    'relationships': ('product relationships', "SELECT vlocity_cmt__Product2Id__r.ProductCode, vlocity_cmt__RelatedProductId__r.ProductCode, vlocity_cmt__RelationshipType__c FROM vlocity_cmt__ProductRelationship__c WHERE vlocity_cmt__Product2Id__r.ProductCode LIKE 'BT\\_%'", lambda r: [g(r, 'vlocity_cmt__Product2Id__r.ProductCode'), g(r, 'vlocity_cmt__RelatedProductId__r.ProductCode'), r['vlocity_cmt__RelationshipType__c']]),
    'rules':         ('rules', "SELECT Name FROM vlocity_cmt__Rule__c WHERE vlocity_cmt__IsActive__c = true AND (Name LIKE 'MN - %' OR Name LIKE 'BT %')", lambda r: [r['Name']]),
    'ruleassign':    ('rule assignments', "SELECT vlocity_cmt__ObjectId__c, vlocity_cmt__RuleId__r.Name FROM vlocity_cmt__RuleAssignment__c WHERE vlocity_cmt__RuleId__r.vlocity_cmt__IsActive__c = true AND (vlocity_cmt__RuleId__r.Name LIKE 'MN - %' OR vlocity_cmt__RuleId__r.Name LIKE 'BT %')", lambda r: [g(r, 'vlocity_cmt__RuleId__r.Name')]),
    'promotions':    ('promotion and quote discounts', "SELECT vlocity_cmt__Code__c FROM vlocity_cmt__Promotion__c WHERE vlocity_cmt__Code__c LIKE 'BT\\_%' AND vlocity_cmt__IsActive__c = true", lambda r: [r['vlocity_cmt__Code__c']]),
    'promoitems':    ('promotion products', "SELECT vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c, vlocity_cmt__ProductId__r.ProductCode FROM vlocity_cmt__PromotionItem__c WHERE vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c LIKE 'BT\\_%'", lambda r: [g(r, 'vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c'), g(r, 'vlocity_cmt__ProductId__r.ProductCode')]),
    'promoprices':   ('promotion and discount price elements', "SELECT vlocity_cmt__Code__c, vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c FROM vlocity_cmt__PricingElement__c WHERE vlocity_cmt__Code__c LIKE 'BT\\_%' AND vlocity_cmt__PromotionId__c != null", lambda r: [r['vlocity_cmt__Code__c'], g(r, 'vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c')]),
    'catalogs':      ('catalog contents', "SELECT vlocity_cmt__CatalogId__r.vlocity_cmt__CatalogCode__c, vlocity_cmt__Product2Id__r.ProductCode, vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c FROM vlocity_cmt__CatalogProductRelationship__c WHERE vlocity_cmt__CatalogId__r.vlocity_cmt__CatalogCode__c LIKE 'BT\\_CAT%'", lambda r: [g(r, 'vlocity_cmt__CatalogId__r.vlocity_cmt__CatalogCode__c'), g(r, 'vlocity_cmt__Product2Id__r.ProductCode'), g(r, 'vlocity_cmt__PromotionId__r.vlocity_cmt__Code__c')]),
}

def query(org, soql):
    r = subprocess.run(['sf', 'data', 'query', '--target-org', org, '-q', soql, '--json'], capture_output=True, text=True)
    return json.loads(r.stdout)['result']['records']

if __name__ == '__main__':
    org = sys.argv[1] if len(sys.argv) > 1 else os.environ.get('ESM_TARGET_ORG')
    exp = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'expected_catalog.json')))
    ok = True
    for k, (label, soql, f) in CHECKS.items():
        have = {json.dumps(f(r)) for r in query(org, soql)}
        miss = [json.loads(x) for x in exp[k] if x not in have]
        ok = ok and not miss
        print(f"   {'PASS' if not miss else 'FAIL'} {label}: {len(exp[k]) - len(miss)} of {len(exp[k])}" + (f"  missing: {', '.join(' / '.join(str(y) for y in m if y) for m in miss[:6])}{' ...' if len(miss) > 6 else ''}" if miss else ''))
    print('   RESULT ' + ('COMPLETE' if ok else 'INCOMPLETE: run the catalog step again (it is safe to repeat)'))
    sys.exit(0 if ok else 1)
