"""Generates the harness card (HXL widget), its Lightning types and the 'ESM Harness' Hosted MCP server definition (python3 hxl.py)."""
import json, os, uuid

ROOT = '/workspace/Atlas/repo/esm-new-experience/workspace/force-app/main/default'

def n(definition, attributes=None, children=None, meta=None):
    x = {'definition': definition, 'id': str(uuid.uuid4())}
    if attributes is not None: x['attributes'] = attributes
    if meta: x['meta'] = meta
    if children is not None: x['children'] = children
    return x

def text(t, variant='body', color='default', weight=None, meta=None):
    a = {'text': t, 'variant': variant, 'color': color, 'isItalic': False, 'isStrikethrough': False}
    if weight: a['weight'] = weight
    return n('tile/text', a, meta=meta)

def row(children, gap='md', justify='between', align='center', meta=None):
    return n('tile/row', {'gap': gap, 'justify': justify, 'align': align, 'isWrapped': True}, children, meta)

def col(children, align='start', gap='xs', width='stretch', meta=None):
    return n('tile/column', {'align': align, 'gap': gap, 'width': width}, children, meta)

def button(item, kind):
    action = n('action/sendMessage', {'content': '{!' + item + '.message}'}) if kind == 'message' else n('action/openLink', {'url': '{!' + item + '.url}', 'target': '_blank'})
    del action['id']
    return n('tile/button', {'label': '{!' + item + '.label}', 'variant': '{!' + item + '.variant}', 'actions': {'click': [action]}},
             meta={'forEach': '{!$attrs.buttons}', 'forItem': item, 'if': '{!' + item + ('.isMessage}' if kind == 'message' else '.isLink}')})

body = n('tile/widget', children=[n('tile/container', {'variant': 'default', 'borderless': False, 'isVisible': True}, [col([
    # 1. the answer first: what it is, the headline, the status
    row([n('tile/row', {'gap': 'sm', 'justify': 'start', 'align': 'center', 'isWrapped': False}, [
            n('tile/icon', {'name': '{!$attrs.icon}', 'color': 'primary', 'size': 'lg', 'alt': ' '}),
            col([text('{!$attrs.subtitle}', 'caption', 'muted'), text('{!$attrs.title}', 'h3')])]),
         n('tile/badge', {'label': '{!$attrs.badgeLabel}', 'variant': '{!$attrs.badgeVariant}'}, meta={'if': '{!$attrs.hasBadge}'})]),
    # 2. the money: before and after
    row([col([text('Now', 'caption', 'muted'), text('{!$attrs.nowRecurring}', 'h4'), text('{!$attrs.nowOneTime}', 'caption', 'muted')]),
         col([text('After', 'caption', 'muted'), text('{!$attrs.afterRecurring}', 'h4'), text('{!$attrs.afterOneTime}', 'caption', 'muted')]),
         n('tile/badge', {'label': '{!$attrs.deltaLabel}', 'variant': '{!$attrs.deltaVariant}'}, meta={'if': '{!$attrs.hasDelta}'})],
        gap='lg', justify='start', align='start', meta={'if': '{!$attrs.hasComparison}'}),
    # 3. key figures (three or four at most)
    row([col([text('{!$s.label}', 'caption', 'muted'), text('{!$s.value}', 'h4'), text('{!$s.detail}', 'caption', 'muted')], meta={'forEach': '{!$attrs.stats}', 'forItem': '$s'})],
        gap='lg', justify='start', align='start', meta={'if': '{!$attrs.hasStats}'}),
    # 4. the question or the decision
    n('tile/callout', {'title': '{!$attrs.calloutTitle}', 'description': '{!$attrs.calloutText}', 'variant': '{!$attrs.calloutVariant}'}, [], {'if': '{!$attrs.hasCallout}'}),
    # 5. the top items, with a share bar where there is one
    col([text('{!$attrs.itemsTitle}', 'h5'),
         col([row([n('tile/row', {'gap': 'sm', 'justify': 'start', 'align': 'center', 'isWrapped': False}, [
                       n('tile/icon', {'name': '{!$it.icon}', 'color': '{!$it.iconColor}', 'size': 'sm', 'alt': ' '}),
                       col([text('{!$it.title}', 'body', weight='bold'), text('{!$it.subtitle}', 'caption', 'muted')])]),
                   text('{!$it.value}', 'body')]),
              n('tile/progress', {'label': ' ', 'value': '{!$it.percent}', 'max': 100, 'size': 'sm', 'color': '{!$it.barColor}', 'shape': 'linear'}, meta={'if': '{!$it.hasBar}'})],
             align='stretch', gap='xs', width='auto', meta={'forEach': '{!$attrs.items}', 'forItem': '$it'})],
        align='stretch', gap='sm', width='auto', meta={'if': '{!$attrs.hasItems}'}),
    text('{!$attrs.note}', 'caption', 'muted', meta={'if': '{!$attrs.hasNote}'}),
    # 6. details on demand
    col([n('tile/accordion', children=[n('tile/accordionItem', {'title': '{!$sec.title}', 'subtitle': '{!$sec.subtitle}', 'iconName': '{!$sec.icon}', 'iconAlt': ' ', 'isExpanded': False},
                                         [col([text('{!$sec.body}', 'caption')], align='stretch', gap='sm', width='auto')], {'forEach': '{!$attrs.sections}', 'forItem': '$sec'})])],
        align='stretch', gap='sm', width='auto', meta={'if': '{!$attrs.hasSections}'}),
    # 7. one main button, the rest quieter
    row([button('$b', 'message'), button('$b', 'link')], gap='sm', justify='end', meta={'if': '{!$attrs.hasButtons}'}),
], align='stretch', gap='md', width='auto')])])

def t(title, kind='lightning__textType'): return {'title': title, 'lightning:type': kind}
def lst(title, props): return {'title': title, 'items': {'properties': props, 'lightning:type': 'lightning__objectType'}, 'lightning:type': 'lightning__listType'}
B, N, M, I = 'lightning__booleanType', 'lightning__numberType', 'lightning__multilineTextType', 'lightning__iconName'
attrs = {
    'title': t('Title'), 'subtitle': t('Subtitle'), 'icon': t('Icon', I),
    'hasBadge': t('Has badge', B), 'badgeLabel': t('Badge'), 'badgeVariant': t('Badge variant'),
    'hasComparison': t('Has before and after', B), 'nowRecurring': t('Monthly now'), 'nowOneTime': t('One-time now'), 'afterRecurring': t('Monthly after'),
    'afterOneTime': t('One-time after'), 'hasDelta': t('Has difference', B), 'deltaLabel': t('Difference'), 'deltaVariant': t('Difference variant'),
    'hasStats': t('Has figures', B), 'stats': lst('Key figures', {'label': t('Label'), 'value': t('Value'), 'detail': t('Detail')}),
    'hasCallout': t('Has callout', B), 'calloutTitle': t('Callout title'), 'calloutText': t('Callout text', M), 'calloutVariant': t('Callout variant'),
    'hasItems': t('Has items', B), 'itemsTitle': t('Items title'),
    'items': lst('Items', {'icon': t('Icon', I), 'iconColor': t('Icon colour'), 'title': t('Title'), 'subtitle': t('Subtitle'), 'value': t('Value'),
                           'hasBar': t('Has bar', B), 'percent': t('Share', N), 'barColor': t('Bar colour')}),
    'hasNote': t('Has note', B), 'note': t('Note', M),
    'hasSections': t('Has details', B), 'sections': lst('Details', {'title': t('Title'), 'subtitle': t('Subtitle'), 'icon': t('Icon', I), 'body': t('Body', M)}),
    'hasButtons': t('Has buttons', B),
    'buttons': lst('Buttons', {'label': t('Label'), 'variant': t('Variant'), 'isLink': t('Is link', B), 'isMessage': t('Is message', B), 'url': t('URL'), 'message': t('Message', M)}),
}

def write(path, content):
    full = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    open(full, 'w').write(content if isinstance(content, str) else json.dumps(content, indent=2))
    print('wrote', path)

write('uiWidgets/esmHarnessCard/esmHarnessCard.json', json.dumps({'type': 'lightning__agentforceWidget', 'title': 'ESM Harness card', 'contentBody': {'widgetBody': body}}))
write('uiWidgets/esmHarnessCard/schema.json', json.dumps({'title': 'ESM harness card inputs', 'description': 'Any harness result: the answer, the money before and after, key figures, a question or decision, the top items, details on demand and the next step',
                                                           'type': 'object', 'properties': {'attributes': {'properties': attrs, 'lightning:type': 'lightning__objectType'}}}))
write('uiWidgets/esmHarnessCard/esmHarnessCard.uiwidget-meta.xml', '''<?xml version="1.0" encoding="UTF-8"?>
<UiWidgetBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <masterLabel>ESM Harness card</masterLabel>
    <description>One card for every harness result in other AI assistants: the answer first, the money before and after, questions as choices, details on demand, one main button.</description>
    <widgetType>JSON</widgetType>
</UiWidgetBundle>
''')

write('lightningTypes/esmHarnessOutput/schema.json', {'title': 'ESM harness action output', 'lightning:type': 'lightning__objectType', 'unevaluatedProperties': False, 'lightning:tags': ['mcp'],
    'properties': {'text': t('Text', M), 'json': t('Result JSON', M), 'runId': t('Change'), 'error': t('Error', M), 'card': t('Card', '@apexClassType/c__ESMCard')}})
write('lightningTypes/esmHarnessResult/schema.json', {'title': 'ESM harness tool result', 'lightning:type': 'lightning__objectType', 'unevaluatedProperties': False, 'lightning:tags': ['mcp'],
    'properties': {'actionName': t('Action'), 'isSuccess': t('Success', B), 'outputValues': t('Output', 'c__esmHarnessOutput')}})
write('lightningTypes/esmHarnessResult/renderer.json', {'renderer': {'componentOverrides': {'$': {'definition': '@widget/c/esmHarnessCard',
    'attributes': {k: '{!$attrs.outputValues.card.' + k + '}' for k in attrs}}}}})

TOOLS = [
    ('find_capabilities', 'What can I do', 'EsmHX_FindCapabilities', True, False,
     'Read-only: lists what can be read and changed on an ESM Enterprise Quote, each with its inputs. Call it first to choose; never invent a capability. Pass quoteId for the card.'),
    ('read', 'Read from the quote', 'EsmHX_Read', True, False,
     'Read-only: runs a Read capability on the quote (sites, lines, prices, discounts, eligibility, offers, promotions, templates, customer, what needs attention). If it returns a question, show the choices and call again with the answer. Present the card; where cards are not shown, present the text.'),
    ('prepare_change', 'Prepare a change', 'EsmHX_Prepare', False, False,
     'Prepares a change through a Change or Create capability. Nothing on the quote changes: every value is checked against the org, questions come back with real choices (ask the person, then call again with answersJson), and ESM builds and prices it in a working cart in the background (status Preparing, then ready to review). Show the card with the money before and after.'),
    ('change_status', 'Status of a change', 'EsmHX_Status', True, False,
     'Read-only: the current state of a prepared or applied change, with its price, checks, decision and read-back. Use it after prepare, apply or undo while ESM works in the background.'),
    ('apply_change', 'Apply a prepared change', 'EsmHX_Apply', False, True,
     'Applies a change that is ready to review, through ESM, then reads the quote back. Only when the person asked to apply it. If the decision says the person confirms, tell them to apply it in the workspace instead; the harness refuses otherwise.'),
    ('discard_change', 'Discard a prepared change', 'EsmHX_Discard', False, False,
     'Throws away a prepared change; the working cart ESM built for it is removed. The quote was never changed.'),
    ('undo_change', 'Undo an applied change', 'EsmHX_Undo', False, True,
     'Reverses an applied change through ESM, step by step in reverse order, in the background. Only when the person asked; check progress with change_status.'),
]
res = '''    <resources>
        <description>ESM harness card</description>
        <resourceName>esmHarnessCardUi</resourceName>
        <resourceTitle>ESM harness card</resourceTitle>
        <resourceUri>ui://widget/lightningType/c__esmHarnessResult</resourceUri>
    </resources>
'''
tools = ''
for name, title, cls, ro, destructive, desc in TOOLS:
    tools += f'''    <tools>
        <apiDefinition>
            <apiIdentifier>aa:apex-{cls}</apiIdentifier>
            <apiSource>API_CATALOG</apiSource>
            <operation>{cls}</operation>
        </apiDefinition>
        <descriptionOverride>{desc}</descriptionOverride>
        <destructive>{str(destructive).lower()}</destructive>
        <idempotent>{str(ro).lower()}</idempotent>
        <openWorld>false</openWorld>
        <readOnly>{str(ro).lower()}</readOnly>
        <returnDirect>false</returnDirect>
        <toolName>{name}</toolName>
        <toolTitle>{title}</toolTitle>
        <uiResource>esmHarnessCardUi</uiResource>
    </tools>
'''
write('mcpServerDefinitions/EsmHarness.mcpServerDefinition-meta.xml', f'''<?xml version="1.0" encoding="UTF-8"?>
<McpServerDefinition xmlns="http://soap.sforce.com/2006/04/metadata">
    <description>ESM harness for any AI assistant: values checked against the org, changes prepared and priced by ESM before applying, read back and undoable. Every call runs as the signed-in person.</description>
    <masterLabel>ESM Harness</masterLabel>
{res}{tools}</McpServerDefinition>
''')
