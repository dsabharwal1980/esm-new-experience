/**
 * Harness adapter: creating sites (Quote Members), the ESM way.
 *   summary (try)   what will be created, from the checked rows (nothing is created yet)
 *   create (apply)  ESM's create-members action with its duplicate check, ESM's group procedures, ESM's address check (EsmQuoteSetup)
 *   remove (undo)   ESM's bulk delete of the members just created
 *   verify          every new site exists once, in the right group
 */
public with sharing class EsmHA_Sites implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'summary') return summary(input);
        if (op == 'create') return create(quoteId, input);
        if (op == 'remove') return remove(quoteId, input);
        if (op == 'verify') return verify(quoteId, input);
        throw new EsmHarness.HarnessException('EsmHA_Sites has no operation ' + op);
    }

    Map<String, Object> summary(Map<String, Object> input) {
        Map<String, Object> g = input.get('checked') instanceof Map<String, Object> ? (Map<String, Object>) input.get('checked') : new Map<String, Object>();
        List<Object> toCreate = listOf(g.get('toCreate')), skipped = listOf(g.get('skipped')), incomplete = listOf(g.get('incomplete'));
        String grp = input.get('group') == null ? null : String.valueOf(input.get('group'));
        List<Object> facts = new List<Object>{ toCreate.size() + ' new site' + (toCreate.size() == 1 ? '' : 's') + ' will be created by ESM' + (String.isBlank(grp) ? '' : ' in ' + grp) };
        for (String why : new List<String>{ 'already on the quote', 'listed twice' }) {
            List<String> names = new List<String>();
            for (Object o : skipped) { Map<String, Object> r = (Map<String, Object>) o; if (r.get('why') == why) names.add(String.isBlank(String.valueOf(r.get('site'))) || r.get('site') == null ? r.get('houseNumber') + ' ' + r.get('street') : String.valueOf(r.get('site'))); }
            if (names.isEmpty()) continue;
            String shown = names.size() <= 3 ? (names.size() == 1 ? names[0] : String.join(new List<String>(names).clone(), ', ').replaceFirst(', ([^,]*)$', ' and $1')) : names[0] + ', ' + names[1] + ' and ' + (names.size() - 2) + ' more';
            facts.add(shown + (names.size() == 1 ? ' is ' : ' are ') + why + ': skipped');
        }
        if (!incomplete.isEmpty()) facts.add(incomplete.size() + ' with an incomplete address: left out');
        facts.add('ESM checks the addresses after creating them; access can then be checked');
        return new Map<String, Object>{ 'kind' => 'sites', 'title' => 'Add ' + toCreate.size() + ' site' + (toCreate.size() == 1 ? '' : 's') + (String.isBlank(grp) ? '' : ' to ' + grp),
            'facts' => facts, 'rows' => toCreate, 'skipped' => skipped, 'incomplete' => incomplete, 'count' => toCreate.size() };
    }

    Map<String, Object> create(String quoteId, Map<String, Object> input) {
        List<Object> rows = listOf(input.get('rows'));
        String grp = input.get('group') == null ? null : String.valueOf(input.get('group'));
        List<Object> members = new List<Object>();
        for (Object o : rows) {
            Map<String, Object> r = (Map<String, Object>) o;
            String street = ((r.get('houseNumber') == null ? '' : String.valueOf(r.get('houseNumber')) + ' ') + String.valueOf(r.get('street'))).trim();
            members.add(new Map<String, Object>{ 'name' => r.get('site') != null ? r.get('site') : street, 'street' => street, 'city' => r.get('city'),
                'postcode' => r.get('postcode'), 'groupName' => r.get('group') != null ? r.get('group') : grp, 'type' => 'Location' });
        }
        if (members.isEmpty()) throw new EsmHarness.HarnessException('No sites to create.');
        Map<String, Object> out = E.addMembers(quoteId, members);
        List<Object> ids = new List<Object>();
        if (out.get('memberIds') instanceof List<Object>) for (Object i : (List<Object>) out.get('memberIds')) if (i != null) ids.add(String.valueOf(i));
        return new Map<String, Object>{ 'memberIds' => ids, 'added' => out.get('added'), 'skipped' => out.get('skipped'), 'groupsCreated' => out.get('groupsCreated'), 'addressCheck' => out.get('addressCheck') };
    }

    Map<String, Object> remove(String quoteId, Map<String, Object> input) {
        List<String> ids = new List<String>();
        for (Object o : listOf(input.get('memberIds'))) ids.add(String.valueOf(o));
        if (ids.isEmpty()) return new Map<String, Object>{ 'removed' => 0 };
        E.deleteMembers(quoteId, ids, true);
        return new Map<String, Object>{ 'removed' => ids.size() };
    }

    Map<String, Object> verify(String quoteId, Map<String, Object> input) {
        List<String> ids = new List<String>();
        for (Object o : listOf(input.get('memberIds'))) ids.add(String.valueOf(o));
        Integer expected = input.get('expected') == null ? ids.size() : Integer.valueOf(String.valueOf(input.get('expected')));
        String grp = input.get('group') == null ? null : String.valueOf(input.get('group'));
        Integer found = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
        Integer inGroup = String.isBlank(grp) ? found : [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND vlocity_cmt__QuoteGroupId__r.Name = :grp WITH USER_MODE];
        Boolean ok = found == expected && inGroup == found;
        return new Map<String, Object>{ 'ok' => ok, 'expected' => expected, 'found' => found, 'inGroup' => inGroup,
            'details' => found + ' of ' + expected + ' new sites on the quote' + (String.isBlank(grp) ? '' : ', ' + inGroup + ' in ' + grp) };
    }

    static List<Object> listOf(Object o) { return o instanceof List<Object> ? (List<Object>) o : new List<Object>(); }
}
