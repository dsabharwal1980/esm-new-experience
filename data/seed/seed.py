"""Seeds the BT demo data that DataPacks do not carry, in a target org that already has the BT catalog deployed.

Usage:  python3 seed.py all            (every step, in order)
        python3 seed.py <step>         (one step: cpq-settings, catalog-links, eligibility, demo-quotes, cart-ready, templates, discounts, estate-lines)
        ESM_DRY_RUN=1 python3 seed.py all   (show what would change, change nothing)

Every step looks records up by name or code and skips anything that already exists, so it is safe to run again.
"""
import json, os, re, sys
from sfapi import *

C = CONFIG
FIELDS_TO_COPY = ['Name', 'OpportunityId', 'Pricebook2Id', NS + 'PriceListId__c', NS + 'PriceListId__r.Name']
CITIES = [('London', 'EC1A'), ('Manchester', 'M1'), ('Birmingham', 'B1'), ('Leeds', 'LS1'), ('Glasgow', 'G1'), ('Bristol', 'BS1'),
          ('Liverpool', 'L1'), ('Edinburgh', 'EH1'), ('Cardiff', 'CF10'), ('Newcastle upon Tyne', 'NE1')]
STREETS = ['High Street', 'Station Road', 'Market Street', 'Church Lane', 'Victoria Road', 'King Street', 'Queen Street', 'Park Road', 'Mill Lane', 'Bridge Street']

# Northgate Retail Estate: the three existing lines scenario D and the Summary examples rely on
ESTATE_LINES = [
    dict(code='BT_BB_500_PRO', group='Retail stores', attrs=[], promo=True, adjust=None),
    dict(code='BT_BB_300_ENHANCED', group='Regional offices', attrs=[('Contract term', '36 months')], promo=False, adjust=None),
    dict(code='BT_NET_1G', group='Distribution centres', attrs=[('Resilience', 'Dual')], promo=False, adjust=('Absolute', '-20.50')),
]
# Cart templates used by scenario C
TEMPLATES = [
    dict(name='Retail store - Full Fibre 500 and voice', category='Retail store',
         description='Standard set-up for a retail store: Full Fibre 500 Pro with the launch promotion, and two Digital Voice Standard lines.',
         tags=['Retail store', 'Broadband', 'Voice'], items=[('BT_BB_500_PRO', 1, []), ('BT_DV_STANDARD', 2, [])], promo='BT_BB_500_PRO', adjust=None),
    dict(name='Distribution centre - Resilient BT Net 1G', category='Distribution centre',
         description='Distribution centre: BT Net 1G Resilient, Full Fibre 150 Essential as a secondary line, and four Digital Voice Essential lines.',
         tags=['Distribution centre', 'BT Net', 'Resilient'], items=[('BT_NET_1G_RES', 1, []), ('BT_BB_150_ESSENTIAL', 1, []), ('BT_DV_ESSENTIAL', 4, [])], promo=None, adjust=None),
    dict(name='Regional office - Full Fibre 900 and voice', category='Regional office',
         description='Regional office: Full Fibre 900 Pro on a 36-month term with an agreed 5% price adjustment, and three Digital Voice Premium lines on UK Unlimited for up to 25 users.',
         tags=['Regional office', 'Broadband', 'Voice'],
         items=[('BT_BB_900_PRO', 1, [('Contract term', '36 months')]), ('BT_DV_PREMIUM', 3, [('Calling plan', 'UK Unlimited'), ('Max users', '25')])],
         promo=None, adjust=('BT_BB_900_PRO', 'Percent', '-5.00')),
]


def q1(soql, what):
    r = one(soql)
    if not r:
        raise SystemExit(f'   Missing in the target org: {what}. Deploy the BT catalog first (see the deployment guide).')
    return r


def price_list():
    return q1(f"SELECT Id FROM {NS}PriceList__c WHERE {NS}Code__c = '{C['priceListCode']}'", f"price list {C['priceListCode']}")['Id']


def pricebook():
    return q1(f"SELECT Id FROM Pricebook2 WHERE Name = '{C['pricebookName']}' OR (IsStandard = true AND Name = '{C['pricebookName']}') LIMIT 1", f"price book {C['pricebookName']}")['Id']


def promotion(code):
    return q1(f"SELECT Id FROM {NS}Promotion__c WHERE {NS}Code__c = '{code}'", f'promotion or discount {code}')['Id']


def quote_id(key):
    return q1(f"SELECT Id FROM Quote WHERE Name = '{C['quotes'][key]}'", f"quote {C['quotes'][key]} (run the demo-quotes step)")['Id']


def pbe(code):
    return q1(f"SELECT Id FROM PricebookEntry WHERE Product2.ProductCode = '{code}' AND Pricebook2.Name = '{C['pricebookName']}' AND IsActive = true LIMIT 1", f'price book entry for {code}')['Id']


# ---------- steps ----------

def cpq_settings():
    step('CPQ settings used by the tested demo (attribute rules, bulk updates, apply to matching lines)')
    for name, value in C.get('cpqSettings', {}).items():
        r = one(f"SELECT Id, {NS}SetupValue__c FROM {NS}CpqConfigurationSetup__c WHERE Name = '{name}'")
        if r and str(r.get(NS + 'SetupValue__c')) == value:
            print(f'   {name} = {value} (already)'); continue
        if r:
            update(NS + 'CpqConfigurationSetup__c', r['Id'], {NS + 'SetupValue__c': value})
        else:
            create(NS + 'CpqConfigurationSetup__c', {'Name': name, NS + 'SetupValue__c': value})
        print(f'   {name} set to {value}')


def cart_ready():
    step('Cart readiness: a BT product can be added to a working cart')
    if DRY:
        print('   [dry run] skipped'); return
    wc = working_cart(quote_id('demo'))
    try:
        r = call('POST', f'{CART}/{wc}/items', {'items': [{'itemId': pbe('BT_BB_500_PRO')}], 'price': False, 'validate': False})
    except RuntimeError as e:
        r = {'error': str(e)}
    finally:
        remove(f'{V}/sobjects/Quote/{wc}')
    if 'Successfully added' in json.dumps(r):
        print('   PASS the cart finds the BT products'); return
    print('   FAIL the cart cannot find the BT products yet: ' + json.dumps(r)[:200])
    print('   Run the catalog finishing steps in the deployment guide (section "Finish the catalog"): post-load.apex,')
    print('   then CMT Administration > EPC Jobs > Generate Compile Data for the B2B Pricelist. Then run: python3 seed.py all')
    raise SystemExit(2)


def catalog_links():
    step('Link the BT catalogs under the root catalog')
    root = one(f"SELECT Id, Name FROM {NS}Catalog__c WHERE {NS}CatalogCode__c = '{C['rootCatalogCode']}'")
    if not root:
        print(f"   Root catalog {C['rootCatalogCode']} not found: the BT catalogs stay top-level catalogs. Set rootCatalogCode in config.json to link them under another catalog.")
        return
    for seq, code in enumerate(C['btCatalogCodes'], start=1):
        child = q1(f"SELECT Id, Name FROM {NS}Catalog__c WHERE {NS}CatalogCode__c = '{code}'", f'catalog {code}')
        if count(f"SELECT COUNT() FROM {NS}CatalogRelationship__c WHERE {NS}ParentCatalogId__c = '{root['Id']}' AND {NS}ChildCatalogId__c = '{child['Id']}'"):
            print(f"   {child['Name']} already under {root['Name']}"); continue
        create(NS + 'CatalogRelationship__c', {'Name': child['Name'], NS + 'ParentCatalogId__c': root['Id'], NS + 'ChildCatalogId__c': child['Id'], NS + 'SequenceNumber__c': 100 + seq * 10})
        print(f"   {child['Name']} linked under {root['Name']}")


def eligibility():
    step('Eligibility rules: append the BT rows to the product eligibility matrix')
    setting = one(f"SELECT Id, {NS}SetupValue__c FROM {NS}CpqConfigurationSetup__c WHERE Name = 'B2BCmexEligibilityMatrixName'")
    name = (setting or {}).get(NS + 'SetupValue__c') or C['eligibilityMatrixName']
    ver = one(f"SELECT Id, {NS}VersionNumber__c FROM {NS}CalculationMatrixVersion__c WHERE {NS}CalculationMatrixId__r.Name = '{name}' AND {NS}IsEnabled__c = true ORDER BY {NS}VersionNumber__c DESC LIMIT 1")
    if not ver:
        print(f'   No enabled version of the matrix "{name}" in this org. Create the ESM product eligibility matrix first (ESM setup), then run this step again.'); return
    headers = [json.loads(r[NS + 'InputData__c']).get('name') for r in query(f"SELECT {NS}InputData__c FROM {NS}CalculationMatrixRow__c WHERE {NS}CalculationMatrixVersionId__c = '{ver['Id']}' AND Name = 'Header'")]
    missing = [h for h in ('ProductCode', 'Expression', 'ErrorMessage', 'Result') if h not in headers]
    if missing:
        print(f'   The matrix "{name}" has no {", ".join(missing)} column. Add the columns used by ESM context eligibility, then run again.'); return
    have = {r[NS + 'InputData__c'] for r in query(f"SELECT {NS}InputData__c FROM {NS}CalculationMatrixRow__c WHERE {NS}CalculationMatrixVersionId__c = '{ver['Id']}' AND Name != 'Header'")}
    have_codes = {json.loads(x).get('ProductCode') for x in have if x}
    rows = json.load(open(os.path.join(HERE, 'eligibility_rows.json')))
    added = 0
    for r in rows:
        if r['input']['ProductCode'] in have_codes:
            continue
        inp, outp = json.dumps(r['input']), json.dumps(r['output'])
        create(NS + 'CalculationMatrixRow__c', {'Name': md5(inp), NS + 'CalculationMatrixVersionId__c': ver['Id'], NS + 'InputData__c': inp, NS + 'OutputData__c': outp, NS + 'GlobalKey__c': gk()})
        added += 1
    print(f'   {added} rows added to "{name}" version {ver[NS + "VersionNumber__c"]} ({len(rows) - added} already there)')
    if not setting:
        create(NS + 'CpqConfigurationSetup__c', {'Name': 'B2BCmexEligibilityMatrixName', NS + 'SetupValue__c': name}); print('   CPQ setting B2BCmexEligibilityMatrixName set to', name)
    ctx = one(f"SELECT {NS}SetupValue__c FROM {NS}CpqConfigurationSetup__c WHERE Name = 'ContextRulesEnabled'")
    if not ctx or str(ctx.get(NS + 'SetupValue__c')).lower() != 'true':
        print('   Note: CPQ setting ContextRulesEnabled is not True. ESM itself enforces eligibility only when it is True; the new experience reads the matrix either way.')


def esm_location(site, number, street):
    """A location as ESM keeps it: named after its street, the house number in Address1, the street name in Street, the customer's
    site name in Title (the screens and the coworker show and search the Title)."""
    return {'Name': street[:80], NS + 'Title__c': site[:128], NS + 'Address1__c': number, NS + 'StreetAddress__c': street}


def split_street(line):
    """'10 High Street' -> ('10', 'High Street'), as the app does when a site is added."""
    m = re.match(r'^(\d+[A-Za-z]?(?:\s*[-\u2013/]\s*\d+[A-Za-z]?)?)[,\s]+(.+)$', (line or '').strip())
    return (m.group(1), m.group(2).strip()) if m else (None, (line or '').strip())


def site_name(m):
    return m.get(NS + 'Title__c') or m['Name']


def members_for(qid):
    recs, i = [], 0
    for g in C['groups']:
        for k in range(g['count']):
            city, pc = CITIES[i % len(CITIES)]
            copper = i % 21 == 0
            recs.append({**esm_location(f"{g['prefix']} {k + 1:04d} {city}", str(10 + (i % 180)), STREETS[(i // 10) % len(STREETS)]),
                         NS + 'QuoteId__c': qid, NS + 'MemberType__c': 'Location', NS + 'City__c': city,
                         NS + 'PostalCode__c': f"{pc} {1 + i % 9}{'ABDEFGHJLNPQRSTUWXYZ'[i % 20]}{'ABDEFGHJLNPQRSTUWXYZ'[(i * 7) % 20]}",
                         NS + 'Country__c': 'United Kingdom', NS + 'BroadbandConnectionType__c': 'Copper' if copper else 'Fiber',
                         NS + 'MaxDownloadSpeed__c': '80Mbps' if copper else '1000Mbps', NS + 'MaxUploadSpeed__c': '20Mbps' if copper else '220Mbps',
                         NS + 'AddressValidationResult__c': 'Partial' if i % 37 == 0 else 'Valid'})
            i += 1
    return recs


def demo_quotes():
    step('Demo account, opportunity, Enterprise Quotes, 1,240 locations each and quote groups')
    pl, pb = price_list(), pricebook()
    rt = q1("SELECT Id FROM RecordType WHERE SobjectType = 'Quote' AND DeveloperName = 'EnterpriseQuote'", 'Quote record type EnterpriseQuote (ESM)')['Id']
    # the customer is a Billing account, as in ESM (its site accounts are Service accounts)
    billing = q1("SELECT Id FROM RecordType WHERE SobjectType = 'Account' AND DeveloperName = 'Billing'", 'Account record type Billing (ESM)')['Id']
    acc = one(f"SELECT Id, RecordTypeId FROM Account WHERE Name = '{C['account']}'")
    acc_id = acc['Id'] if acc else create('Account', {'Name': C['account'], 'RecordTypeId': billing, 'Industry': 'Retail', NS + 'Status__c': 'Active', NS + 'Active__c': 'Yes'})
    if acc and acc.get('RecordTypeId') != billing:
        update('Account', acc_id, {'RecordTypeId': billing})
    opp = one(f"SELECT Id FROM Opportunity WHERE Name = '{C['opportunity']}'")
    opp_id = opp['Id'] if opp else create('Opportunity', {'Name': C['opportunity'], 'AccountId': acc_id, 'StageName': 'Prospecting', 'CloseDate': '2027-12-31', 'Pricebook2Id': pb})
    for key, qname in C['quotes'].items():
        q = one(f"SELECT Id FROM Quote WHERE Name = '{qname}'")
        qid = q['Id'] if q else create('Quote', {'Name': qname, 'OpportunityId': opp_id, 'RecordTypeId': rt, 'Pricebook2Id': pb, 'Status': 'Draft', NS + 'PriceListId__c': pl})
        print(f"   {qname}: {'exists' if q else 'created'}")
        if qid == 'DRYRUN':
            continue
        if not count(f"SELECT COUNT() FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{qid}'"):
            bulk_create(NS + 'QuoteMember__c', members_for(qid)); print('     1,240 locations created')
        align_members(qid)
        members = query(f"SELECT Id, Name, {NS}Title__c, {NS}QuoteGroupId__c FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{qid}'")
        existing = {r['Name'] for r in query(f"SELECT Name FROM {NS}QuoteGroup__c WHERE {NS}QuoteId__c = '{qid}'")}
        for g in C['groups']:
            if g['name'] in existing:
                continue
            ids = [{'Id': m['Id']} for m in members if site_name(m).startswith(g['prefix'] + ' ') and not m[NS + 'QuoteGroupId__c']]
            ip('create_NewGroupAssignMembers', {'GroupName': g['name'], 'MemberType': 'Location', 'SalesQuoteId': qid, 'Members': ids})
            print(f"     group {g['name']}: {len(ids)} locations")
        if key == 'estate':
            have = {site_name(m) for m in members}
            extra = [x for x in C.get('estateUngroupedSites', []) if x['name'] not in have]
            if extra:
                bulk_create(NS + 'QuoteMember__c', [{**esm_location(x['name'], *split_street(x['street'])), NS + 'QuoteId__c': qid, NS + 'MemberType__c': 'Location',
                    NS + 'City__c': x['city'], NS + 'PostalCode__c': x['postcode'], NS + 'Country__c': 'United Kingdom', NS + 'BroadbandConnectionType__c': 'Fiber',
                    NS + 'MaxDownloadSpeed__c': '1000Mbps', NS + 'MaxUploadSpeed__c': '220Mbps', NS + 'AddressValidationResult__c': 'Valid'} for x in extra])
                print(f"     {len(extra)} Leeds stores added outside any group (the 'not in a group' scenarios)")


def align_members(qid):
    """Locations made before the ESM naming (named after the site, house number inside Street): aligned in place, so their quote
    groups, lines and service accounts stay. Idempotent."""
    rows = query(f"SELECT Id, Name, {NS}Title__c, {NS}Address1__c, {NS}StreetAddress__c FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{qid}' AND {NS}MemberType__c = 'Location' AND {NS}Address1__c = null")
    fix = []
    for m in rows:
        number, street = split_street(m.get(NS + 'StreetAddress__c'))
        if not number:
            continue
        fix.append({'Id': m['Id'], **esm_location(m.get(NS + 'Title__c') or m['Name'], number, street)})
    bulk_update(NS + 'QuoteMember__c', fix)
    if fix:
        print(f'     {len(fix)} locations aligned with ESM (named after the street, house number in Address1, site name in Title)')


def working_cart(qid):
    return ip('create_WorkingCart', {'SalesQuoteId': qid, 'FieldsToCopy': FIELDS_TO_COPY, 'DefaultFieldValues': {}}).get('WorkingCartId')


def cart_lines(wc):
    return query(f"SELECT Id, Product2.ProductCode FROM QuoteLineItem WHERE QuoteId = '{wc}' AND {NS}ParentItemId__c = null ORDER BY {NS}LineNumber__c")


def line_of(wc, code):
    return [l['Id'] for l in cart_lines(wc) if l['Product2']['ProductCode'] == code][-1]


def set_attrs(wc, code, attrs):
    if not attrs:
        return
    rec = call('GET', f'{CART}/{wc}/items?id={line_of(wc, code)}&includeAttachment=false')['records'][0]
    for c in (rec.get('attributeCategories') or {}).get('records', []):
        for a in c['productAttributes']['records']:
            for label, value in attrs:
                if a['label'] == label:
                    a['userValues'] = value
    write('PUT', f'{CART}/{wc}/items', {'items': {'records': [rec]}, 'price': False, 'validate': True})


def adjust(wc, code, method, value):
    write('POST', f'{CART}/{wc}/items/{line_of(wc, code)}/pricing', {'price': True, 'validate': True, 'adjustments': [
        {'AdjustmentValue': value, 'AdjustmentMethod': method, 'AdjustmentType': 'Adjustment', 'Field': NS + 'RecurringCharge__c',
         'PricingVariableCode': 'REC_MNTH_STD_PRC', 'DetailType': 'ADJUSTMENT'}]})


def templates():
    step('Cart templates (built from working carts on the demo quote, saved through the standard template service)')
    if DRY:
        print('   [dry run] would create', [t['name'] for t in TEMPLATES if not one(f"SELECT Id FROM {NS}SalesConfigTemplate__c WHERE Name = '{t['name']}'")]); return
    qid = quote_id('demo')
    for t in TEMPLATES:
        if one(f"SELECT Id FROM {NS}SalesConfigTemplate__c WHERE Name = '{t['name']}'"):
            print(f"   {t['name']}: exists"); continue
        wc = working_cart(qid)
        try:
            for code, qty, attrs in t['items']:
                write('POST', f'{CART}/{wc}/items', {'items': [{'itemId': pbe(code)}], 'price': False, 'validate': True})
                set_attrs(wc, code, attrs)
                if qty > 1:
                    update('QuoteLineItem', line_of(wc, code), {'Quantity': qty})
            call('GET', f'{CART}/{wc}/price?price=true')
            if t['promo']:
                write('POST', f'{CART}/{wc}/promotions', {'items': [{'itemId': promotion(C['promotionCode'])}], 'price': True, 'validate': True})
            if t['adjust']:
                adjust(wc, *t['adjust'])
            res = run_apex(f"""vlocity_cmt.CpqAppHandler h = new vlocity_cmt.CpqAppHandler(); Map<String,Object> o = new Map<String,Object>();
h.invokeMethod('saveSalesConfigTemplate', new Map<String,Object>{{'cartId'=>'{wc}','templateName'=>'{t['name']}','description'=>'{t['description']}','category'=>'{t['category']}'}}, o, new Map<String,Object>());
System.debug('RES '+JSON.serialize(o));""")
            out = json.loads(res[-1]) if res else {}
            tid = ((out.get('result') or {}).get('records') or [{}])[0].get('templateId')
            if not tid:
                print(f"   {t['name']}: not saved: {json.dumps(out)[:300]}"); continue
            update(NS + 'SalesConfigTemplate__c', tid, {NS + 'Status__c': 'Approved', NS + 'Category__c': t['category']})
            tags = {r['Name']: r['Id'] for r in query(f"SELECT Id, Name FROM {NS}SalesConfigTemplateTag__c")}
            for tag in t['tags']:
                if tag not in tags:
                    tags[tag] = create(NS + 'SalesConfigTemplateTag__c', {'Name': tag})
                create(NS + 'SalesConfigTemplateTagLink__c', {'Name': tag, NS + 'SalesConfigTemplateId__c': tid, NS + 'SalesConfigTemplateTagId__c': tags[tag]})
            print(f"   {t['name']}: created and approved")
        finally:
            remove(f'{V}/sobjects/Quote/{wc}')


def discounts():
    step('Quote discounts on the demo quotes')
    for key, codes in C['discounts'].items():
        qid = quote_id(key)
        for code in codes:
            tid = promotion(code)
            if count(f"SELECT COUNT() FROM {NS}QuoteDiscount__c WHERE {NS}QuoteId__c = '{qid}' AND {NS}DiscountTemplateId__c = '{tid}'"):
                print(f"   {C['quotes'][key]}: {code} already applied"); continue
            ip('CPQ_ApplyDiscount', {'cartId': qid, 'discountTemplateIds': [tid]})
            print(f"   {C['quotes'][key]}: {code} applied")


def estate_lines():
    step('Northgate Retail Estate: the three existing group lines')
    qid = quote_id('estate')
    if count(f"SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = '{qid}' AND {NS}ParentItemId__c = null"):
        print('   lines exist: nothing to do (run reset.py to rebuild them)'); return
    groups = {r['Name']: r['Id'] for r in query(f"SELECT Id, Name FROM {NS}QuoteGroup__c WHERE {NS}QuoteId__c = '{qid}'")}
    for s in ESTATE_LINES:
        wc = working_cart(qid)
        try:
            write('POST', f'{CART}/{wc}/items', {'items': [{'itemId': pbe(s['code'])}], 'price': True, 'validate': True})
            set_attrs(wc, s['code'], s['attrs'])
            call('GET', f'{CART}/{wc}/price?price=true') if not DRY else None
            if s['promo']:
                write('POST', f'{CART}/{wc}/promotions', {'items': [{'itemId': promotion(C['promotionCode'])}], 'price': True, 'validate': True})
            if s['adjust']:
                adjust(wc, s['code'], *s['adjust'])
            # as ESM's own apply: a group line carries one unit per location in the group, so the cart quantity is set to the group size first
            size = count(f"SELECT COUNT() FROM {NS}QuoteMember__c WHERE {NS}QuoteGroupId__c = '{groups[s['group']]}'") or 1
            ip('b2bExpress_updateQuantityAndReprice', {'QuoteId': wc, 'Quantity': size})
            ip('AddQMQGToWC_CopyToEQ', {'SalesQuoteId': qid, 'WorkingCartId': wc, 'QuoteGroupIds': [{'Id': groups[s['group']]}], 'MemberIds': []})
            print(f"   {s['code']} on {s['group']} (quantity {size}, one per location)")
        finally:
            remove(f'{V}/sobjects/Quote/{wc}')


def history():
    """A completed order from last year (the Leeds pilot) and what it installed: BT Net 1G at 6 Leeds distribution centres and
    Full Fibre 300 Essential at 20 Leeds stores, as assets on the customer's service accounts. The coworker and the screens use it
    to say which sites already have a product. Idempotent: nothing is created when the order exists."""
    step('Customer history: the completed Leeds pilot order and its installed products')
    H = C['history']
    acc = q1(f"SELECT Id FROM Account WHERE Name = '{C['account']}'", 'demo account')['Id']
    if one(f"SELECT Id FROM Order WHERE AccountId = '{acc}' AND Name = '{H['orderName']}' AND {NS}ParentOrderId__c = null"):
        print('   exists: nothing to do'); return
    rt = lambda o, n: q1(f"SELECT Id FROM RecordType WHERE SobjectType = '{o}' AND DeveloperName = '{n}'", f'{o} record type {n}')['Id']
    svc_rt, master_rt, sub_rt, pb = rt('Account', 'Service'), rt('Order', 'MasterOrder'), rt('Order', 'SubOrder'), pricebook()
    qids = [quote_id(k) for k in C['quotes']]
    sites = []
    for item in H['installed']:
        ms = query(f"SELECT Name, {NS}Title__c, {NS}Address1__c, {NS}StreetAddress__c, {NS}City__c, {NS}PostalCode__c FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c = '{quote_id('demo')}' AND {NS}Title__c LIKE '{item['sites']}' ORDER BY {NS}Title__c LIMIT {item['count']}")
        sites += [(item, m) for m in ms]
    master = create('Order', {'Name': H['orderName'], 'AccountId': acc, 'RecordTypeId': master_rt, 'EffectiveDate': H['installDate'], 'Status': 'Draft', 'Pricebook2Id': pb,
                              'Description': H['note'], NS + 'OrderStatus__c': 'Complete', NS + 'FulfilmentStatus__c': 'Activated'})
    n, tot = 0, [0, 0]
    for item, m in sites:
        site = site_name(m)
        line = ' '.join(x for x in (m.get(NS + 'Address1__c'), m.get(NS + 'StreetAddress__c')) if x)
        svc = one(f"SELECT Id FROM Account WHERE ParentId = '{acc}' AND Name = '{site}'")
        svc = svc['Id'] if svc else create('Account', {'Name': site, 'ParentId': acc, 'RecordTypeId': svc_rt, 'ShippingStreet': line,
                                                       'ShippingCity': m[NS + 'City__c'], 'ShippingPostalCode': m[NS + 'PostalCode__c'], 'ShippingCountry': 'United Kingdom'})
        for qm in query(f"SELECT Id FROM {NS}QuoteMember__c WHERE {NS}QuoteId__c IN ('" + "','".join(qids) + f"') AND {NS}Title__c = '{site}'"):
            update(NS + 'QuoteMember__c', qm['Id'], {NS + 'ServiceAccountId__c': svc})
        sub = create('Order', {'Name': f"{H['orderName']} – {site}", 'AccountId': acc, 'RecordTypeId': sub_rt, 'EffectiveDate': H['installDate'], 'Status': 'Draft', 'Pricebook2Id': pb,
                               'Description': H['note'], NS + 'ParentOrderId__c': master, NS + 'DefaultServiceAccountId__c': svc, NS + 'OrderStatus__c': 'Complete', NS + 'FulfilmentStatus__c': 'Activated'})
        oi = create('OrderItem', {'OrderId': sub, 'PricebookEntryId': pbe(item['code']), 'Quantity': 1, 'UnitPrice': 0, NS + 'RecurringCharge__c': item['monthly'],
                                  NS + 'RecurringTotal__c': item['monthly'], NS + 'OneTimeCharge__c': item['oneTime'], NS + 'OneTimeTotal__c': item['oneTime'], NS + 'ServiceAccountId__c': svc})
        prod = one(f"SELECT Product2Id, Product2.Name FROM PricebookEntry WHERE Id = '{pbe(item['code'])}'")
        create('Asset', {'Name': prod['Product2']['Name'] if prod else item['code'], 'Product2Id': prod['Product2Id'] if prod else None, 'AccountId': acc, 'Quantity': 1,
                         'Status': 'Installed', 'InstallDate': H['installDate'], 'PurchaseDate': H['installDate'], NS + 'ProvisioningStatus__c': 'Active',
                         NS + 'ServiceAccountId__c': svc, NS + 'BillingAccountId__c': acc, NS + 'OrderId__c': sub, NS + 'OrderProductId__c': oi,
                         NS + 'RecurringCharge__c': item['monthly'], NS + 'RecurringTotal__c': item['monthly'], NS + 'OneTimeCharge__c': item['oneTime'], NS + 'OneTimeTotal__c': item['oneTime'],
                         NS + 'LineNumber__c': '0001'})
        # ESM resets the status on creation: record the completed state and the amounts afterwards
        update('Order', sub, {NS + 'OrderStatus__c': 'Complete', NS + 'FulfilmentStatus__c': 'Activated', NS + 'RecurringTotal2__c': item['monthly'], NS + 'OneTimeTotal2__c': item['oneTime']})
        tot[0] += item['monthly']; tot[1] += item['oneTime']
        try:
            update('Order', sub, {'Status': 'Activated'})
        except Exception as e:
            print(f'   (suborder for {site_name(m)} left as Draft with ESM status Complete: {str(e)[:80]})')
        n += 1
    update('Order', master, {NS + 'OrderStatus__c': 'Complete', NS + 'FulfilmentStatus__c': 'Activated', NS + 'RecurringTotal2__c': round(tot[0], 2), NS + 'OneTimeTotal2__c': round(tot[1], 2)})
    print(f"   {H['orderName']}: 1 primary order and {n} suborders, completed {H['installDate']}; {n} installed products on {n} service accounts")


STEPS = [('cpq-settings', cpq_settings), ('catalog-links', catalog_links), ('eligibility', eligibility), ('demo-quotes', demo_quotes), ('cart-ready', cart_ready),
         ('templates', templates), ('discounts', discounts), ('estate-lines', estate_lines), ('history', history)]

if __name__ == '__main__':
    pick = sys.argv[1] if len(sys.argv) > 1 else 'all'
    print(f'Target org: {ORG}')
    for name, fn in STEPS:
        if pick in ('all', name):
            fn()
    print('\nDone.')
