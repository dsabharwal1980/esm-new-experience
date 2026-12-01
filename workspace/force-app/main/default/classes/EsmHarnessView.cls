/**
 * One way to present any harness result, for every surface: the card in other AI assistants (HXL, via Salesforce Hosted MCP),
 * a plain-text summary where cards are not shown, and the same facts for the workspace. It follows the workspace design principles:
 * lead with the answer, three things at most, the money before and after, questions as choices, one main button, business words
 * (no run numbers, no system terms), details on demand. Nothing here is specific to a capability: reads are presented from the shape
 * of their data, changes from the run.
 */
public with sharing class EsmHarnessView {
    public static final Integer TOP = 3;
    /** Rows a list card shows: three for other assistants (they show a short card); the workspace raises it, as it has the room. */
    public static Integer listLimit = TOP;
    public static Boolean inWorkspace = false;
    static final Set<String> MONEY = new Set<String>{ 'monthlyasite', 'onetimeasite', 'monthlyintotal', 'onetimeintotal', 'reductionsmonthly', 'monthly', 'onetime', 'recurring', 'recurringtotal', 'onetimetotal', 'price', 'amount', 'takesoff',
        'monthlybefore', 'monthlyafter', 'recurringeach', 'onetimeeach', 'monthlydelta', 'listprice', 'net' };
    static final Set<String> SKIP = new Set<String>{ 'id', 'quoteid', 'runid', 'search', 'for', 'kind', 'cartid', 'productid', 'pricebookentryid', 'code', 'usedrules', 'label', 'allclear', 'count', 'memberids', 'groupids', 'rootlineid', 'found' };
    static final List<String> NAME_KEYS = new List<String>{ 'name', 'title', 'label', 'site', 'offer', 'product', 'number', 'key', 'setting', 'component' };
    static final List<String> DETAIL_KEYS = new List<String>{ 'appliesTo', 'description', 'subtitle', 'family', 'city', 'status', 'detail', 'group', 'category', 'ask', 'catalog', 'why', 'after' };

    /* ============================================================ reads */

    public static ESMCard forRead(Map<String, Object> r) {
        ESMCard c = new ESMCard();
        String quoteId = str(r.get('quoteId'));
        c.title = str(r.get('label'));
        c.subtitle = quoteName(quoteId);
        if (r.get('status') == 'Question') { questions(c, (List<Object>) r.get('questions'), str(r.get('label'))); link(c, quoteId, null, 'secondary'); return done(c); }
        // a worked-out answer still with ESM, or one ESM could not work out
        if (r.get('status') == 'Preparing') { badge(c, 'ESM is working it out', 'info'); return done(c); }
        if (r.get('status') == 'Failed') { badge(c, 'Not worked out', 'error'); note(c, str(r.get('message'))); return done(c); }
        Object data = r.get('data');
        if (data instanceof Map<String, Object>) {
            Map<String, Object> d = (Map<String, Object>) data;
            // an answer ESM worked out (price, what-if, compare) is shown as its own table: the card only titles it
            if (d.get('rows') instanceof List<Object> && d.get('facts') instanceof List<Object> && d.get('title') != null) { c.title = str(d.get('title')); return done(c); }
            if (d.get('count') != null && !c.title.endsWith('?')) c.title = c.title + ': ' + d.get('count');
            // cart templates are the approved catalogue, not something on this quote: say so, and that one can be applied to it
            if (str(r.get('capability')) == 'Find_Templates') { c.title = 'Approved cart templates' + (d.get('count') == null ? '' : ': ' + d.get('count')); c.subtitle = 'From the catalogue' + (String.isBlank(quoteName(quoteId)) ? '' : ' · apply one to ' + quoteName(quoteId)); }
            // which sites can take an offer: said in words, never a bare number that reads as "none"
            if (str(r.get('capability')) == 'Check_Eligibility' && d.get('offer') != null) {
                Integer chk = d.get('checked') == null ? 0 : Integer.valueOf(String.valueOf(d.get('checked'))), bad = d.get('ineligible') == null ? 0 : Integer.valueOf(String.valueOf(d.get('ineligible')));
                c.title = str(d.get('offer')) + ': ' + (chk == 0 ? 'no sites to check' : bad == 0 ? (chk == 1 ? 'the site can take it' : 'all ' + chk + ' sites can take it') : (chk - bad) + ' of ' + chk + ' sites can take it');
            }
            if (d.get('allClear') == true) { badge(c, 'All clear', 'success'); }
            List<String> numbers = new List<String>(), texts = new List<String>();
            List<Object> rows0 = null; String listKey = null; Map<String, Object> breakdown = null; String breakdownKey = null;
            for (String k : d.keySet()) {
                Object v = d.get(k);
                if (v instanceof List<Object> && rows0 == null && !((List<Object>) v).isEmpty() && ((List<Object>) v)[0] instanceof Map<String, Object>) { rows0 = (List<Object>) v; listKey = k; }
                else if (v instanceof Map<String, Object> && breakdown == null && numericMap((Map<String, Object>) v)) { breakdown = (Map<String, Object>) v; breakdownKey = k; }
                else if (scalar(v) && !SKIP.contains(k.toLowerCase()) && String.valueOf(v) != c.subtitle) { if (dec(v) != null) numbers.add(k); else texts.add(k); }
            }
            // figures first (numbers and money), then short facts; a count the list already shows, or a word the person chose (such as "by group"), is not repeated
            Map<String, Object> asked = r.get('inputs') instanceof Map<String, Object> ? (Map<String, Object>) r.get('inputs') : new Map<String, Object>();
            // money first: a total is the first thing a seller looks for
            List<String> money = new List<String>(), other = new List<String>();
            for (String k : numbers) { String l = k.toLowerCase(); if (l.contains('total') || l.contains('monthly') || l.contains('recurring') || l.contains('onetime')) money.add(k); else other.add(k); }
            numbers = money; numbers.addAll(other);
            for (String k : numbers) if (c.stats.size() < TOP && !(rows0 != null && k.toLowerCase() == 'shown') && dec(d.get(k)) != 0 && !(rows0 != null && (k == 'total' || k == 'count') && dec(d.get(k)) == rows0.size())) stat(c, words(k), value(k, d.get(k)), null);
            for (String k : texts) if (c.stats.size() < TOP && !asked.containsKey(k)) stat(c, words(k), value(k, d.get(k)), null);
            if (breakdown != null) breakdownItems(c, words(breakdownKey), breakdown);
            if (rows0 != null) listItems(c, listKey == 'rows' ? '' : words(listKey), rows0);
            if (!c.hasStats && rows0 == null && breakdown == null) note(c, 'Nothing found.');
        } else if (data instanceof List<Object>) {
            listItems(c, 'Results', (List<Object>) data);
        }
        link(c, quoteId, null, 'secondary');
        return done(c);
    }

    /* ============================================================ changes */

    public static ESMCard forRun(Map<String, Object> v) {
        ESMCard c = new ESMCard();
        String status = str(v.get('status')), quoteId = str(v.get('quoteId')), label = str(v.get('label'));
        Map<String, Object> s = v.get('summary') instanceof Map<String, Object> ? (Map<String, Object>) v.get('summary') : new Map<String, Object>();
        c.title = s.get('title') != null ? str(s.get('title')) : label;
        c.subtitle = quoteName(quoteId);
        if (status == 'Previewed' && v.get('stale') != null) badge(c, 'Out of date', 'warning'); else badge(c, cap(EsmHarness.statusWords(status)), variant(status));
        if (status == 'Question') { questions(c, (List<Object>) v.get('questions'), label); link(c, quoteId, null, 'secondary'); return done(c); }

        // the money first: the whole quote before and after (a change that adds something says what it adds, on its own line)
        Decimal before = dec(s.get('monthlyBefore')), after = dec(s.get('monthlyAfter'));
        Decimal otB = dec(s.get('oneTimeBefore')), otA = dec(s.get('oneTimeAfter'));
        Boolean adds = after == null && s.get('recurringTotal') != null;
        if (adds) {
            Decimal addR = nz(dec(s.get('recurringTotal'))), addO = nz(dec(s.get('oneTimeTotal')));
            Map<String, Decimal> q = quoteTotals(quoteId);
            Boolean applied = status == 'Verified' || status == 'Mismatch';
            if (q != null && (status == 'Previewed' || applied)) {
                before = applied ? q.get('r') - addR : q.get('r'); after = before + addR;
                otB = applied ? q.get('o') - addO : q.get('o'); otA = otB + addO;
            } else { before = null; after = null; otB = null; otA = null; }   // not on the quote (discarded, undone): only what the change was
            Integer n = s.get('locations') == null ? 1 : Integer.valueOf(str(s.get('locations')));
            String each = n > 1 && s.get('recurringEach') != null ? n + ' sites, ' + EsmHarnessSettings.money(dec(s.get('recurringEach'))) + ' a month each' : null;
            String left = s.get('ineligible') != null && dec(s.get('ineligible')) > 0 ? s.get('ineligible') + ' left out' : null;
            stat(c, 'This change', '+' + EsmHarnessSettings.money(addR) + ' a month' + (addO != 0 ? ' · +' + EsmHarnessSettings.money(addO) + ' one-time' : ''),
                String.join(new List<String>{ each == null ? '' : each, left == null ? '' : left }, ' · ').removeStart(' · ').removeEnd(' · '));
        }
        // a change that is not on the quote and will not be (discarded, undone, not prepared) shows what it was, not a before and after
        if (new Set<String>{ 'Discarded', 'Undone', 'Blocked', 'Failed', 'Answered', 'Superseded', 'No change' }.contains(status)) after = null;
        if (after != null) {
            c.hasComparison = true;
            c.nowRecurring = EsmHarnessSettings.money(before) + ' a month';
            c.afterRecurring = EsmHarnessSettings.money(after) + ' a month';
            c.nowOneTime = otA == null ? ' ' : EsmHarnessSettings.money(otB) + ' one-time';
            c.afterOneTime = otA == null ? ' ' : EsmHarnessSettings.money(otA) + ' one-time';
            Decimal delta = after - (before == null ? 0 : before);
            c.hasDelta = true;
            c.deltaLabel = (delta >= 0 ? '+' : '') + EsmHarnessSettings.money(delta) + ' a month';
            c.deltaVariant = delta > 0 ? 'warning' : 'success';
        }
        if (!adds && s.get('recurringEach') != null) stat(c, 'Each site', EsmHarnessSettings.money(dec(s.get('recurringEach'))) + ' a month', s.get('oneTimeEach') == null ? null : EsmHarnessSettings.money(dec(s.get('oneTimeEach'))) + ' one-time');
        if (!adds && s.get('locations') != null) stat(c, 'Sites', str(s.get('locations')), s.get('ineligible') != null && dec(s.get('ineligible')) > 0 ? s.get('ineligible') + ' left out' : null);
        if (s.get('takesOff') != null) stat(c, 'Takes off', EsmHarnessSettings.money(dec(s.get('takesOff'))), null);

        // what ESM did or will do: three facts at most; everything else on demand
        List<Object> facts = s.get('facts') instanceof List<Object> ? (List<Object>) s.get('facts') : new List<Object>();
        Integer shown = 0;
        for (Object f : facts) { if (shown == TOP) break; item(c, 'utility:check', 'success', str(f), null, null); shown++; }
        if (facts.size() > TOP) c.itemsTitle = 'What ESM prepared (' + facts.size() + ')';
        else if (shown > 0) c.itemsTitle = 'What ESM prepared';

        // how ESM checked it: only what helps the person (checks that need attention, the rest of what ESM prepared, the check after applying, the undo)
        List<String> why = new List<String>();
        if ((status == 'Blocked' || status == 'Failed') && v.get('reason') != null && str(v.get('reason')) != str(v.get('message'))) why.add(str(v.get('reason')));
        if (v.get('checks') instanceof List<Object>) for (Object o : (List<Object>) v.get('checks')) {
            Map<String, Object> k = (Map<String, Object>) o;
            if (k.get('ok') == false) why.add('Needs attention: ' + str(k.get('message') == null ? k.get('label') : k.get('message')));
        }
        if (facts.size() > TOP) for (Integer i = TOP; i < facts.size(); i++) why.add(str(facts[i]));
        Map<String, Object> rb = v.get('readBack') instanceof Map<String, Object> ? (Map<String, Object>) v.get('readBack') : null;
        if (status == 'Verified' && rb != null) why.add('Checked on the quote: ' + str(rb.get('details')));
        else if (status == 'Mismatch' && rb != null) why.add('Checked on the quote, and it differs from the preview: ' + str(rb.get('details')));
        else if (status == 'Undone') why.add('Undone through ESM: the quote is back as it was before this change.');
        else if (status == 'Undo incomplete' && v.get('undo') instanceof List<Object>) {
            for (Object o : (List<Object>) v.get('undo')) { Map<String, Object> u = (Map<String, Object>) o; if (u.get('ok') == false) why.add('Not undone: ' + str(u.get('step')) + (u.get('detail') == null ? '' : ' (' + str(u.get('detail')) + ')')); }
        }
        if (!why.isEmpty()) section(c, 'How ESM checked it', ' ', String.join(why, '\n'));

        // the next step: one main button
        String decision = str(v.get('decision'));
        if (status == 'Previewed' && v.get('stale') != null) {
            // it can no longer be applied as it is; its record still holds what was asked for
            callout(c, 'Prepare it again', str(v.get('stale')) + (v.get('canPrepareAgain') == true ? ' Prepare again builds the same change on the quote as it is now.' : ' Build it again in the working cart.'), 'warning');
            if (v.get('canPrepareAgain') == true) message(c, 'Prepare again', 'primary', 'Prepare the change "' + c.title + '" again.');
            message(c, 'Discard', 'secondary', 'Discard the prepared change "' + c.title + '".');
        } else if (status == 'Previewed') {
            // only say something when there is something to know: it needs the person's confirmation for a reason, or it cannot be undone
            Map<String, Object> sm = v.get('summary') instanceof Map<String, Object> ? (Map<String, Object>) v.get('summary') : new Map<String, Object>();
            String rsn = str(v.get('reason'));
            Boolean generic = rsn != null && rsn.startsWithIgnoreCase('Always applied by the person');   // every change is: not worth a box
            if (String.isNotBlank(str(sm.get('warning')))) callout(c, 'Worth knowing', str(sm.get('warning')) + (v.get('canUndo') == false ? ' This cannot be undone.' : ''), 'warning');
            else if (decision != 'Allow' && String.isNotBlank(rsn) && !generic) callout(c, 'You confirm', rsn + (v.get('canUndo') == false ? ' This cannot be undone.' : ''), 'warning');
            else if (v.get('canUndo') == false) callout(c, 'Cannot be undone', 'Once applied, this cannot be undone.', 'warning');
            message(c, 'Apply', 'primary', 'Apply the prepared change "' + c.title + '".');
            message(c, 'Discard', 'secondary', 'Discard the prepared change "' + c.title + '".');
        } else if ((status == 'Verified' || status == 'Mismatch') && v.get('canUndo') != false) {
            message(c, 'Undo', 'secondary', 'Undo the change "' + c.title + '".');
        } else if (status == 'Preparing' || status == 'Applying' || status == 'Undoing') {
            note(c, str(v.get('message')));
            message(c, 'Check progress', 'primary', 'What is the status of "' + c.title + '"?');
        } else if (status == 'Blocked' || status == 'Failed' || status == 'No change') {
            callout(c, status == 'No change' ? 'Nothing to change' : 'Not prepared', str(v.get('message')), status == 'No change' ? 'info' : 'error');
        }
        link(c, quoteId, str(v.get('runId')), status == 'Previewed' ? 'primary' : 'secondary');
        if (!c.buttons.isEmpty()) { ESMCardButton lb = c.buttons[c.buttons.size() - 1];
            if (lb.isLink == true) lb.label = status == 'Previewed' ? 'Review and apply in the ESM workspace' : status == 'Verified' || status == 'Mismatch' ? 'Open in the ESM workspace (Undo is there)' : 'Open in the ESM workspace'; }
        return done(c);
    }

    /** The capabilities, as a card: what can be asked and done on this quote. */
    public static ESMCard forCatalog(List<Map<String, Object>> caps, String quoteId) {
        ESMCard c = new ESMCard();
        c.title = 'What I can do on this quote';
        c.subtitle = quoteName(quoteId);
        Integer reads = 0, changes = 0;
        for (Map<String, Object> m : caps) if (m.get('kind') == 'Read') reads++; else changes++;
        stat(c, 'Views', String.valueOf(reads), null);
        stat(c, 'Changes', String.valueOf(changes), 'prepared, checked, then applied');
        Integer shown = 0;
        for (Map<String, Object> m : caps) {
            if (m.get('kind') == 'Read' || shown == TOP) continue;
            item(c, 'utility:edit', 'primary', str(m.get('label')), str(m.get('description')), null); shown++;
        }
        c.itemsTitle = 'Changes, for example';
        List<String> all = new List<String>();
        for (Map<String, Object> m : caps) all.add(str(m.get('label')) + ' - ' + str(m.get('description')));
        section(c, 'Everything I can do', caps.size() + ' in total', String.join(all, '\n'));
        link(c, quoteId, null, 'secondary');
        return done(c);
    }

    /**
     * The same card as text for assistants that write their own answer (Slackbot, Claude, Agentforce): short markdown that they
     * render well. A bold title with its status, the money before and after, the figures, at most three rows, the callout, and the
     * link to the workspace. The facts are the card's; the layout is the assistant's.
     */
    public static String text(ESMCard c) {
        List<String> out = new List<String>{ '**' + c.title + '**' + (c.hasBadge && String.isNotBlank(c.badgeLabel) ? ' · _' + c.badgeLabel.trim() + '_' : '') };
        if (String.isNotBlank(c.subtitle)) out.add(c.subtitle.trim());
        if (c.hasComparison) out.add('**' + c.nowRecurring + '** → **' + c.afterRecurring + '**' + (c.hasDelta ? ' (' + c.deltaLabel + ')' : '') + (String.isBlank(c.afterOneTime) ? '' : ' · one-time ' + c.nowOneTime.trim() + ' → ' + c.afterOneTime.trim()));
        List<String> figures = new List<String>();
        for (ESMCardStat st : c.stats) figures.add(st.label + ' **' + st.value + '**' + (String.isBlank(st.detail) ? '' : ' (' + st.detail.trim() + ')'));
        if (!figures.isEmpty()) out.add(String.join(figures, ' · '));
        if (c.hasCallout && String.isNotBlank(c.calloutTitle)) out.add('> **' + c.calloutTitle.trim() + ':** ' + c.calloutText.trim());
        if (c.hasItems) {
            if (String.isNotBlank(c.itemsTitle)) out.add('**' + c.itemsTitle.trim() + '**');
            for (ESMCardItem i : c.items) out.add('- ' + i.title.trim() + (String.isBlank(i.value) ? '' : ' — ' + i.value.trim()) + (String.isBlank(i.subtitle) ? '' : ' · ' + i.subtitle.trim()));
        }
        if (c.hasNote && String.isNotBlank(c.note)) out.add('_' + c.note.trim() + '_');
        for (ESMCardButton b : c.buttons) if (b.isLink == true && String.isNotBlank(b.url)) out.add('[' + b.label + '](' + b.url + ')');
        return String.join(out, '\n');
    }

    /* ============================================================ the assistants' other tools */

    static final Map<String, String> KIND_GROUP = new Map<String, String>{ 'waiting' => 'Waiting for you', 'working' => 'ESM is working on it', 'approval' => 'Discount approvals', 'attention' => 'Quote checks' };

    /** My day: what needs the person, grouped, each with its quote and a link to open it. */
    public static ESMCard forMyDay(Map<String, Object> d) {
        ESMCard c = new ESMCard();
        c.title = String.valueOf(d.get('lead'));
        c.subtitle = d.get('greeting') + (d.get('since') == null ? '' : ' · ' + d.get('since'));
        List<Object> items = d.get('items') instanceof List<Object> ? (List<Object>) d.get('items') : new List<Object>();
        Set<String> quotes = new Set<String>(); Integer prepared = 0;
        for (Object o : items) { Map<String, Object> m = (Map<String, Object>) o; quotes.add(String.valueOf(m.get('quoteId'))); if (m.get('prepared') == true) prepared++; }
        stat(c, 'Things', String.valueOf(items.size()), null);
        stat(c, 'Quotes', String.valueOf(quotes.size()), null);
        stat(c, 'Prepared for you', String.valueOf(prepared), 'waiting for your review');
        Integer n = 0;
        for (Object o : items) {
            if (n == TOP) break;
            Map<String, Object> m = (Map<String, Object>) o;
            item(c, m.get('prepared') == true ? 'utility:magicwand' : 'utility:record', 'primary', String.valueOf(m.get('quoteName')),
                m.get('prepared') == true ? 'Prepared for you: ' + m.get('title') : String.valueOf(m.get('title')) + (m.get('detail') == null ? '' : ' (' + m.get('detail') + ')'), null);
            n++;
        }
        c.itemsTitle = 'Start with';
        if (items.size() > TOP) note(c, (items.size() - TOP) + ' more on My day.');
        if (items.isEmpty()) note(c, 'Nothing needs you today.');
        ESMCardButton b = new ESMCardButton(); b.label = 'Open My day'; b.variant = 'primary'; b.isLink = true; b.url = EsmHarnessSettings.workspaceLink(null, null); b.message = ' ';
        c.buttons.add(b); c.hasButtons = true;
        return done(c);
    }

    /** My day as text: grouped by what kind of work it is, each with a link to the quote or the change. */
    public static String myDayText(Map<String, Object> d) {
        List<String> out = new List<String>{ '**' + d.get('lead') + '**' + (d.get('since') == null ? '' : ' ' + d.get('since')) };
        Map<String, List<String>> grouped = new Map<String, List<String>>();
        List<String> order = new List<String>{ 'Prepared for you', 'Waiting for you', 'Discount approvals', 'ESM is working on it', 'Quote checks' };
        List<Object> items = d.get('items') instanceof List<Object> ? (List<Object>) d.get('items') : new List<Object>();
        for (Object o : items) {
            Map<String, Object> m = (Map<String, Object>) o;
            String g = m.get('prepared') == true ? 'Prepared for you' : KIND_GROUP.containsKey(String.valueOf(m.get('kind'))) ? KIND_GROUP.get(String.valueOf(m.get('kind'))) : 'Waiting for you';
            if (!grouped.containsKey(g)) grouped.put(g, new List<String>());
            String what = m.get('prepared') == true ? m.get('title') + (m.get('why') == null ? '' : ': ' + m.get('why')) : m.get('title') + (m.get('detail') == null ? '' : ' (' + m.get('detail') + ')');
            String quoteId = m.get('quoteId') == null ? null : String.valueOf(m.get('quoteId')), runId = m.get('runId') == null ? null : String.valueOf(m.get('runId'));
            grouped.get(g).add('- **' + m.get('quoteName') + '**: ' + what + ' · [' + (runId == null ? 'Open the quote' : 'Review in the workspace') + '](' + EsmHarnessSettings.workspaceLink(quoteId, runId) + ')'
                + ' _(quoteId ' + quoteId + (runId == null ? '' : ', runId ' + runId) + ')_');
        }
        for (String g : order) if (grouped.containsKey(g)) { out.add(''); out.add('**' + g + '**'); out.addAll(grouped.get(g)); }
        if (items.isEmpty()) out.add('Nothing needs you today.');
        return String.join(out, '\n');
    }

    /** A plan from a document: the steps, in order. */
    public static ESMCard forPlan(Map<String, Object> p) {
        ESMCard c = new ESMCard();
        c.title = 'Plan from ' + (p.get('fileName') == null ? 'the document' : String.valueOf(p.get('fileName')));
        c.subtitle = String.valueOf(p.get('lead'));
        stat(c, 'Sites', String.valueOf(p.get('sites')), null);
        List<Object> groups = p.get('groups') instanceof List<Object> ? (List<Object>) p.get('groups') : new List<Object>();
        List<Object> steps = p.get('steps') instanceof List<Object> ? (List<Object>) p.get('steps') : new List<Object>();
        stat(c, 'Groups', String.valueOf(groups.size()), null);
        stat(c, 'Steps', String.valueOf(steps.size()), 'each prepared and applied by you');
        Integer n = 0; List<String> all = new List<String>();
        for (Object o : steps) {
            Map<String, Object> s = (Map<String, Object>) o; n++;
            all.add(n + '. ' + s.get('label') + (s.get('why') == null ? '' : ' (' + s.get('why') + ')'));
            if (n <= TOP) item(c, 'utility:steps', 'primary', n + '. ' + s.get('label'), s.get('why') == null ? null : String.valueOf(s.get('why')), null);
        }
        c.itemsTitle = 'Steps';
        if (Integer.valueOf(p.get('incomplete') == null ? 0 : p.get('incomplete')) > 0) callout(c, 'Addresses to complete', p.get('incomplete') + ' addresses are incomplete; you are asked about them in the sites step.', 'warning');
        if (steps.size() > TOP) section(c, 'All steps', steps.size() + ' steps', String.join(all, '\n'));
        note(c, 'Nothing is created yet. Prepare each step, review it and apply it.');
        return done(c);
    }

    /** Options to compare: each with its price after, and the pick. */
    public static ESMCard forOptions(Map<String, Object> r) {
        ESMCard c = new ESMCard();
        List<Object> options = r.get('options') instanceof List<Object> ? (List<Object>) r.get('options') : new List<Object>();
        c.title = options.size() + ' ways to do it';
        c.subtitle = 'Each built and priced by ESM; choosing one applies it and discards the others';
        Integer n = 0;
        for (Object o : options) {
            Map<String, Object> m = (Map<String, Object>) o; n++;
            Decimal after = EsmHarness.toDecimal(m.get('monthlyAfter'));
            ESMCardItem it = item(c, 'utility:choice', 'primary', 'Option ' + n + ': ' + m.get('label'), EsmHarness.statusWords(String.valueOf(m.get('status'))), after == null ? null : EsmHarnessSettings.money(after) + ' a month');
            if (r.get('pick') != null && String.valueOf(r.get('pick')) == String.valueOf(m.get('runId'))) { it.hasBadge = true; it.badgeLabel = 'Pick'; it.badgeVariant = 'success'; }
        }
        c.itemsTitle = 'Options';
        if (r.get('ready') == true && r.get('pickWhy') != null) callout(c, 'Assistant’s pick', String.valueOf(r.get('pickWhy')), 'info');
        else if (r.get('ready') != true) badge(c, 'ESM is pricing', 'info');
        return done(c);
    }

    /** Work prepared now: each change waiting for review. */
    public static ESMCard forPrepared(Map<String, Object> r) {
        ESMCard c = new ESMCard();
        List<Object> prepared = r.get('prepared') instanceof List<Object> ? (List<Object>) r.get('prepared') : new List<Object>();
        c.title = prepared.isEmpty() ? 'Nothing new to prepare' : 'Prepared ' + prepared.size() + ' change' + (prepared.size() == 1 ? '' : 's') + ' for you';
        c.subtitle = 'Looked at ' + r.get('quotes') + ' quotes · ' + r.get('alreadyWaiting') + ' already waiting · nothing is applied';
        Integer n = 0;
        for (Object o : prepared) {
            if (n == TOP) break;
            Map<String, Object> m = (Map<String, Object>) o;
            item(c, 'utility:magicwand', 'primary', String.valueOf(m.get('quoteName')), String.valueOf(m.get('why')), null); n++;
        }
        c.itemsTitle = prepared.isEmpty() ? ' ' : 'Waiting for your review';
        ESMCardButton b = new ESMCardButton(); b.label = 'Open My day'; b.variant = 'primary'; b.isLink = true; b.url = EsmHarnessSettings.workspaceLink(null, null); b.message = ' ';
        c.buttons.add(b); c.hasButtons = true;
        return done(c);
    }

    /* ============================================================ building blocks */

    static void questions(ESMCard c, List<Object> qs, String label) {
        if (qs == null || qs.isEmpty()) return;
        Map<String, Object> q = (Map<String, Object>) qs[0];
        callout(c, 'One question first', str(q.get('prompt')), 'warning');
        List<Object> opts = q.get('options') instanceof List<Object> ? (List<Object>) q.get('options') : new List<Object>();
        Integer n = 0;
        for (Object o : opts) {
            Map<String, Object> m = (Map<String, Object>) o;
            if (m.get('value') == null || n == TOP) continue;
            Boolean suggested = m.get('value') == q.get('suggested');
            message(c, str(m.get('label')) + (m.get('detail') == null ? '' : ' (' + m.get('detail') + ')'), suggested ? 'primary' : 'secondary',
                'For "' + label + '": ' + str(q.get('prompt')) + ' Answer: ' + str(m.get('label')) + ' [' + str(q.get('input')) + ' = ' + str(m.get('value')) + '].');
            n++;
        }
        if (qs.size() > 1) note(c, (qs.size() - 1) + ' more question' + (qs.size() == 2 ? '' : 's') + ' after this one.');
        c.title = c.title + ': one question first';
    }

    static void listItems(ESMCard c, String title, List<Object> rows) {
        Integer n = 0;
        for (Object o : rows) {
            if (!(o instanceof Map<String, Object>)) continue;
            if (n == listLimit) break;
            Map<String, Object> m = (Map<String, Object>) o;
            String name = first(m, NAME_KEYS), detail = firstLine(m, DETAIL_KEYS), val = null;
            for (String k : m.keySet()) if (MONEY.contains(k.toLowerCase()) && m.get(k) != null) { val = value(k, m.get(k)); break; }
            if (val == null && m.get('count') != null) val = value('count', m.get('count'));
            if (val == null && m.get('sites') != null && scalar(m.get('sites'))) val = value('sites', m.get('sites')) + (String.valueOf(m.get('sites')) == '1' ? ' site' : ' sites');
            if (val != null && name != null && name.contains(val)) val = null;   // the number is already in the title
            item(c, 'utility:record', 'primary', name == null ? title : name, detail, val);
            n++;
        }
        // count against the real total when the read gives one (a read returns at most a page of rows)
        String all = String.valueOf(rows.size());
        for (ESMCardStat st : c.stats) if (st.label == 'Total' && String.isNotBlank(st.value) && st.value.replace(',', '').isNumeric() && Integer.valueOf(st.value.replace(',', '')) > rows.size()) all = st.value;
        Boolean more = rows.size() > listLimit || all != String.valueOf(rows.size());
        c.itemsTitle = String.isBlank(title) ? (more ? Math.min(listLimit, rows.size()) + ' of ' + all : '') : title + (more ? ' (' + Math.min(listLimit, rows.size()) + ' of ' + all + ')' : '');
        if (more) note(c, 'Showing ' + Math.min(listLimit, rows.size()) + ' of ' + all + '. ' + (inWorkspace ? 'Narrow the question (for example by town, group or access) to see the others.' : 'Open the workspace for all of them.'));
    }

    static void breakdownItems(ESMCard c, String title, Map<String, Object> m) {
        Decimal total = 0;
        for (Object v : m.values()) total += dec(v) == null ? 0 : dec(v);
        Integer n = 0;
        for (String k : m.keySet()) {
            if (n == TOP) break;
            ESMCardItem it = item(c, 'utility:chart', 'primary', k, title, value('count', m.get(k)));
            if (total > 0) { it.hasBar = true; it.percent = (dec(m.get(k)) * 100 / total).setScale(0); it.barColor = 'primary'; }
            n++;
        }
        if (String.isBlank(c.itemsTitle)) c.itemsTitle = ' ';
    }

    static Boolean numericMap(Map<String, Object> m) {
        if (m.isEmpty()) return false;
        for (Object v : m.values()) if (dec(v) == null) return false;
        return true;
    }
    static Boolean scalar(Object v) { return v != null && !(v instanceof Map<String, Object>) && !(v instanceof List<Object>) && String.valueOf(v).length() <= 60; }

    static void stat(ESMCard c, String label, String value, String detail) {
        if (c.stats.size() >= TOP + 1) return;
        ESMCardStat s = new ESMCardStat(); s.label = label; s.value = value == null ? ' ' : value; s.detail = detail == null ? ' ' : detail;
        c.stats.add(s); c.hasStats = true;
    }
    static ESMCardItem item(ESMCard c, String icon, String color, String title, String subtitle, String value) {
        ESMCardItem it = new ESMCardItem(); it.icon = icon; it.iconColor = color; it.title = title == null ? ' ' : title; it.subtitle = subtitle == null ? ' ' : subtitle;
        it.value = value == null ? ' ' : value; it.detail = ' '; it.barColor = 'primary'; it.badgeLabel = ' '; it.badgeVariant = 'info'; it.percent = 0;
        c.items.add(it); c.hasItems = true;
        return it;
    }
    static void section(ESMCard c, String title, String subtitle, String body) {
        ESMCardSection s = new ESMCardSection(); s.title = title; s.subtitle = subtitle; s.icon = 'utility:info'; s.body = body; s.actionLabel = ' '; s.actionMessage = ' ';
        c.sections.add(s); c.hasSections = true; c.sectionsTitle = 'Details';
    }
    static void badge(ESMCard c, String label, String variant) { c.hasBadge = true; c.badgeLabel = label; c.badgeVariant = variant; }
    /** The quote's monthly and one-time totals as ESM shows them (locations of a group counted), or null if they cannot be read. */
    static Map<String, Decimal> quoteTotals(String quoteId) {
        if (String.isBlank(quoteId)) return null;
        try {
            // ESM keeps the quote's totals on the quote (what the quote's chips show), so one read is enough
            Quote q = [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM Quote WHERE Id = :quoteId WITH USER_MODE];
            return new Map<String, Decimal>{ 'r' => nz(q.vlocity_cmt__EffectiveRecurringTotal__c), 'o' => nz(q.vlocity_cmt__EffectiveOneTimeTotal__c) };
        } catch (Exception e) { return null; }
    }
    static Decimal nz(Decimal d) { return d == null ? 0 : d; }

    static void callout(ESMCard c, String title, String text, String variant) { c.hasCallout = true; c.calloutTitle = title; c.calloutText = text == null ? ' ' : text; c.calloutVariant = variant; }
    static void note(ESMCard c, String text) { if (String.isBlank(text)) return; c.hasNote = true; c.note = text; }
    static void message(ESMCard c, String label, String variant, String msg) {
        ESMCardButton b = new ESMCardButton(); b.label = label; b.variant = variant; b.isMessage = true; b.message = msg; b.url = ' ';
        c.buttons.add(b); c.hasButtons = true;
    }
    static void link(ESMCard c, String quoteId, String runId, String variant) {
        if (String.isBlank(quoteId)) return;
        ESMCardButton b = new ESMCardButton(); b.label = 'Open in workspace'; b.variant = variant; b.isLink = true; b.url = EsmHarnessSettings.workspaceLink(quoteId, runId); b.message = ' ';
        c.buttons.add(b); c.hasButtons = true;
    }
    /** Every text the card shows is set, so the card renders the same in every client. */
    static ESMCard done(ESMCard c) {
        c.subtitle = c.subtitle == null ? ' ' : c.subtitle;
        if (!c.hasBadge) { c.badgeLabel = ' '; c.badgeVariant = 'info'; }
        if (!c.hasCallout) { c.calloutTitle = ' '; c.calloutText = ' '; c.calloutVariant = 'info'; }
        if (!c.hasNote) c.note = ' ';
        if (String.isBlank(c.itemsTitle)) c.itemsTitle = ' ';
        if (String.isBlank(c.sectionsTitle)) c.sectionsTitle = ' ';
        if (!c.hasComparison) { c.nowRecurring = ' '; c.nowOneTime = ' '; c.afterRecurring = ' '; c.afterOneTime = ' '; }
        if (!c.hasDelta) { c.deltaLabel = ' '; c.deltaVariant = 'info'; }
        c.icon = 'utility:quote';
        return c;
    }

    static String variant(String status) {
        if (status == 'Verified' || status == 'Undone') return 'success';
        if (status == 'Blocked' || status == 'Failed' || status == 'Failed, undo incomplete' || status == 'Undo incomplete') return 'error';
        if (status == 'Question' || status == 'Previewed' || status == 'Mismatch') return 'warning';
        return 'info';
    }
    static String quoteName(String quoteId) {
        if (String.isBlank(quoteId)) return null;
        List<Quote> qs = [SELECT Name FROM Quote WHERE Id = :quoteId WITH USER_MODE LIMIT 1];
        return qs.isEmpty() ? null : qs[0].Name;
    }
    /** a row's second line may be longer (a price waterfall, a list of settings), within reason */
    static String firstLine(Map<String, Object> m, List<String> keys) {
        for (String k : keys) { Object v = m.get(k); if (v != null && !(v instanceof Map<String, Object>) && !(v instanceof List<Object>) && String.isNotBlank(String.valueOf(v))) return String.valueOf(v).abbreviate(200); }
        return null;
    }
    static String first(Map<String, Object> m, List<String> keys) {
        for (String k : keys) if (m.get(k) != null && scalar(m.get(k))) return str(m.get(k));
        return null;
    }
    /** "oneTimeTotal" -> "One time total" */
    // field names said the way a seller says them
    static final Map<String, String> SAID = new Map<String, String>{ 'rootlines' => 'Offers', 'recurringtotal' => 'Monthly', 'onetimetotal' => 'One-time', 'notchecked' => 'Not checked', 'reductionsmonthly' => 'Taken off a month', 'monthlyasite' => 'Monthly, a site', 'onetimeasite' => 'One-time, a site', 'monthlyintotal' => 'Monthly, all sites', 'onetimeintotal' => 'One-time, all sites' };
    @TestVisible static String words(String key) {
        if (String.isBlank(key)) return '';
        if (SAID.containsKey(key.toLowerCase())) return SAID.get(key.toLowerCase());
        String w = key.replaceAll('([a-z0-9])([A-Z])', '$1 $2').replace('_', ' ').toLowerCase();
        return w.left(1).toUpperCase() + w.substring(1);
    }
    static String value(String key, Object v) {
        if (MONEY.contains(key.toLowerCase()) && dec(v) != null) return EsmHarnessSettings.money(dec(v));
        if (v instanceof Boolean) return (Boolean) v ? 'Yes' : 'No';
        if ((v instanceof Integer || v instanceof Long || v instanceof Decimal || v instanceof Double) && dec(v) != null) {
            Decimal x = dec(v);
            return x == x.round(System.RoundingMode.DOWN) ? EsmHarnessSettings.grouped(x).substringBefore('.') : String.valueOf(x);
        }
        return str(v);
    }
    static String cap(String s) { return String.isBlank(s) ? s : s.left(1).toUpperCase() + s.substring(1); }
    static Decimal dec(Object o) { return EsmHarness.toDecimal(o); }
    static String str(Object o) { return o == null ? null : String.valueOf(o); }
}
