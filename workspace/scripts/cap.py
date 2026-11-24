"""Writes ESM_Harness_Capability custom metadata records from plain definitions (python3 cap.py)."""
import json, html, os, sys

DIR = '/workspace/Atlas/repo/esm-new-experience/workspace/force-app/main/default/customMetadata'

def val(field, v, kind='string'):
    if v is None:
        return f'    <values>\n        <field>{field}</field>\n        <value xsi:nil="true"/>\n    </values>\n'
    if kind == 'string':
        v = html.escape(v if isinstance(v, str) else json.dumps(v), quote=True).replace('&#x27;', "'")
        return f'    <values>\n        <field>{field}</field>\n        <value xsi:type="xsd:string">{v}</value>\n    </values>\n'
    t = {'bool': 'xsd:boolean', 'num': 'xsd:double'}[kind]
    v = str(v).lower() if kind == 'bool' else v
    return f'    <values>\n        <field>{field}</field>\n        <value xsi:type="{t}">{v}</value>\n    </values>\n'

def write(name, label, description, kind, inputs, steps, sort, widget=None, checks=None, policy=None, limit=None, metric=None):
    x = ('<?xml version="1.0" encoding="UTF-8"?>\n<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata" '
         'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">\n'
         f'    <label>{html.escape(label)}</label>\n    <protected>false</protected>\n')
    x += val('Description__c', description) + val('Kind__c', kind) + val('Inputs__c', json.dumps(inputs)) + val('Steps__c', json.dumps(steps))
    if checks is not None: x += val('Checks__c', checks)
    if policy is not None: x += val('Policy__c', policy)
    if limit is not None: x += val('Limit__c', limit, 'num')
    if metric is not None: x += val('Limit_Metric__c', metric)
    if widget is not None: x += val('Widget__c', widget)
    x += val('Active__c', True, 'bool') + val('Sort__c', sort, 'num') + '</CustomMetadata>\n'
    open(os.path.join(DIR, f'ESM_Harness_Capability.{name}.md-meta.xml'), 'w').write(x)
    print('wrote', name)

def read(name, label, description, op, inputs, sort, widget, adapter='EsmHA_Catalog', inp=None):
    write(name, label, description, 'Read', inputs,
          [{'stage': 'read', 'kind': 'ADAPTER', 'target': adapter, 'op': op, 'input': inp if inp is not None else {i['name']: '${inputs.' + i['name'] + '}' for i in inputs}, 'output': 'data'}],
          sort, widget)

if __name__ == '__main__':
    batch = sys.argv[1] if len(sys.argv) > 1 else '1'
    if batch == '1':
        read('Find_Offers', 'Find offers', 'Searches the catalog of the quote\'s price list by words (product name, family or feature), with list prices.',
             'offers', [{'name': 'search', 'type': 'text', 'required': True, 'description': 'Words to look for, for example "fibre broadband"'},
                        {'name': 'max', 'type': 'number', 'min': 1, 'max': 25, 'default': 10, 'description': 'How many offers at most'}], 11, 'offers')
        read('Find_Promotions', 'Find promotions', 'Promotions in date for the offers named, or for the offers already on the quote, with what each gives.',
             'promotions', [{'name': 'offer', 'type': 'text', 'description': 'Offer names, separated by commas; empty for the offers on the quote'}], 12, 'promotions')
        read('Find_Templates', 'Find cart templates', 'Approved cart templates for the quote\'s price list, with their products and totals.',
             'templates', [{'name': 'search', 'type': 'text', 'description': 'Words to look for; empty for every template'}], 13, 'templates')
        read('Customer_View', 'Customer view', 'The customer of the quote: other quotes, products already installed at its sites (and which sites on this quote have them), and orders.',
             'customer', [{'name': 'product', 'type': 'text', 'description': 'An installed product to look for; empty for everything'}], 14, 'customer')
        read('Needs_Attention', 'What needs attention', 'What needs attention on the quote, from the defined checks, with how many records each concerns.',
             'attention', [], 15, 'attention')
