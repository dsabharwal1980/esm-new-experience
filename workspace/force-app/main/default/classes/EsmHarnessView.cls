/**
 * One way to present any harness result, for every surface: the card in other AI assistants (HXL, via Salesforce Hosted MCP),
 * a plain-text summary where cards are not shown, and the same facts for the workspace. It follows the workspace design principles:
 * lead with the answer, three things at most, the money before and after, questions as choices, one main button, business words
 * (no run numbers, no system terms), details on demand. Nothing here is specific to a capability: reads are presented from the shape
 * of their data, changes from the run.
 */
public with sharing class EsmHarnessView {
    public static final Integer TOP = 3;
    static final Set<String> MONEY = new Set<String>{ 'monthly', 'onetime', 'recurring', 'recurringtotal', 'onetimetotal', 'price', 'amount', 'takesoff',
        'monthlybefore', 'monthlyafter', 'recurringeach', 'onetimeeach', 'monthlydelta', 'listprice', 'net' };
    static final Set<String> SKIP = new Set<String>{ 'id', 'quoteid', 'runid', 'search', 'for', 'kind', 'cartid', 'productid', 'pricebookentryid', 'code', 'usedrules', 'label', 'allclear', 'count', 'memberids', 'groupids', 'rootlineid' };
    static final List<String> NAME_KEYS = new List<String>{ 'name', 'title', 'label', 'site', 'offer', 'product', 'number', 'key', 'setting', 'component' };
    static final List<String> DETAIL_KEYS = new List<String>{ 'description', 'subtitle', 'family', 'city', 'status', 'detail', 'group', 'category', 'ask', 'catalog', 'why', 'after' };

    /* ============================================================ reads */

    public static ESMCard forRead(Map<String, Object> r) {
        ESMCard c = new ESMCard();
        String quoteId = str(r.get('quoteId'));
        c.title = str(r.get('label'));
        c.subtitle = quoteName(quoteId);
        if (r.get('status') == 'Question') { questions(c, (List<Object>) r.get('questions'), str(r.get('label'))); link(c, quoteId, null, 'secondary'); return done(c); }
        Object data = r.get('data');
        if (data instanceof Map<String, Object>) {
            Map<String, Object> d = (Map<String, Object>) data;
            if (d.get('count') != null && !c.title.endsWith('?')) c.title = c.title + ': ' + d.get('count');
            if (d.get('allClear') == true) { badge(c, 'All clear', 'success'); }
            List<String> numbers = new List<String>(), texts = new List<String>();
            List<Object> rows0 = null; String listKey = null; Map<String, Object> breakdown = null; String breakdownKey = null;
            for (String k : d.keySet()) {
                Object v = d.get(k);
                if (v instanceof List<Object> && rows0 == null && !((List<Object>) v).isEmpty() && ((List<Object>) v)[0] instanceof Map<String, Object>) { rows0 = (List<Object>) v; listKey = k; }
                else if (v instanceof Map<String, Object> && breakdown == null && numericMap((Map<String, Object>) v)) { breakdown = (Map<String, Object>) v; breakdownKey = k; }
                else if (scalar(v) && !SKIP.contains(k.toLowerCase()) && String.valueOf(v) != c.subtitle) { if (dec(v) != null) numbers.add(k); else texts.add(k); }
            }
            // figures first (numbers and money), then short facts
            for (String k : numbers) if (c.stats.size() < TOP && dec(d.get(k)) != 0) stat(c, words(k), value(k, d.get(k)), null);
            for (String k : texts) if (c.stats.size() < TOP) stat(c, words(k), value(k, d.get(k)), null);
            if (breakdown != null) breakdownItems(c, words(breakdownKey), breakdown);
            if (rows0 != null) listItems(c, words(listKey), rows0);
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
        badge(c, cap(EsmHarness.statusWords(status)), variant(status));
        if (status == 'Question') { questions(c, (List<Object>) v.get('questions'), label); link(c, quoteId, null, 'secondary'); return done(c); }

        // the money first: before and after
        Decimal before = dec(s.get('monthlyBefore')), after = dec(s.get('monthlyAfter'));
        if (after == null && s.get('recurringTotal') != null) { before = 0; after = dec(s.get('recurringTotal')); }
        if (after != null) {
            c.hasComparison = true;
            c.nowRecurring = EsmHarnessSettings.money(before) + ' a month';
            c.afterRecurring = EsmHarnessSettings.money(after) + ' a month';
            Decimal otB = dec(s.get('oneTimeBefore')), otA = dec(s.get('oneTimeAfter'));
            if (otA == null && s.get('oneTimeTotal') != null) { otB = 0; otA = dec(s.get('oneTimeTotal')); }
            c.nowOneTime = otA == null ? ' ' : EsmHarnessSettings.money(otB) + ' one-time';
            c.afterOneTime = otA == null ? ' ' : EsmHarnessSettings.money(otA) + ' one-time';
            Decimal delta = after - (before == null ? 0 : before);
            c.hasDelta = true;
            c.deltaLabel = (delta >= 0 ? '+' : '') + EsmHarnessSettings.money(delta) + ' a month';
            c.deltaVariant = delta > 0 ? 'warning' : 'success';
        }
        if (s.get('recurringEach') != null) stat(c, 'Each site', EsmHarnessSettings.money(dec(s.get('recurringEach'))) + ' a month', s.get('oneTimeEach') == null ? null : EsmHarnessSettings.money(dec(s.get('oneTimeEach'))) + ' one-time');
        if (s.get('locations') != null) stat(c, 'Sites', str(s.get('locations')), s.get('ineligible') != null && dec(s.get('ineligible')) > 0 ? s.get('ineligible') + ' left out' : null);
        if (s.get('takesOff') != null) stat(c, 'Takes off', EsmHarnessSettings.money(dec(s.get('takesOff'))), null);

        // what ESM did or will do: three facts at most; everything else on demand
        List<Object> facts = s.get('facts') instanceof List<Object> ? (List<Object>) s.get('facts') : new List<Object>();
        Integer shown = 0;
        for (Object f : facts) { if (shown == TOP) break; item(c, 'utility:check', 'success', str(f), null, null); shown++; }
        if (facts.size() > TOP) c.itemsTitle = 'What ESM prepared (' + facts.size() + ')';
        else if (shown > 0) c.itemsTitle = 'What ESM prepared';

        // why this decision, and the checks: details on demand
        List<String> why = new List<String>();
        if (v.get('reason') != null) why.add(str(v.get('reason')));
        if (v.get('checks') instanceof List<Object>) for (Object o : (List<Object>) v.get('checks')) {
            Map<String, Object> k = (Map<String, Object>) o;
            why.add((k.get('ok') == false ? 'Needs attention: ' : 'Passed: ') + str(k.get('message') == null ? k.get('label') : k.get('message')));
        }
        if (facts.size() > TOP) for (Integer i = TOP; i < facts.size(); i++) why.add(str(facts[i]));
        if (v.get('readBack') instanceof Map<String, Object>) why.add('Read back: ' + str(((Map<String, Object>) v.get('readBack')).get('details')));
        if (!why.isEmpty()) section(c, 'Why?', 'Checks, decision and read-back', String.join(why, '\n'));

        // the next step: one main button
        String decision = str(v.get('decision'));
        if (status == 'Previewed') {
            callout(c, decision == 'Allow' ? 'Ready to apply' : 'You confirm', (decision == 'Allow' ? 'Within the limits agreed for the assistant.' : str(v.get('reason')))
                + (v.get('canUndo') == false ? ' This cannot be undone.' : ''), decision == 'Allow' && v.get('canUndo') != false ? 'info' : 'warning');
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
        link(c, quoteId, str(v.get('runId')), 'secondary');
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

    /** The same card as plain text, for assistants that do not show cards. */
    public static String text(ESMCard c) {
        List<String> out = new List<String>{ c.title + (c.hasBadge ? ' (' + c.badgeLabel + ')' : '') };
        for (ESMCardStat s : c.stats) out.add(s.label + ': ' + s.value + (String.isBlank(s.detail) ? '' : ' (' + s.detail + ')'));
        if (c.hasComparison) out.add('Monthly: ' + c.nowRecurring + ' -> ' + c.afterRecurring + (c.hasDelta ? ' (' + c.deltaLabel + ')' : ''));
        for (ESMCardItem i : c.items) out.add('- ' + i.title + (String.isBlank(i.value) ? '' : ': ' + i.value) + (String.isBlank(i.subtitle) ? '' : ' (' + i.subtitle + ')'));
        if (c.hasCallout) out.add(c.calloutTitle + ': ' + c.calloutText);
        if (c.hasNote) out.add(c.note);
        return String.join(out, '\n');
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
            if (n == TOP) break;
            Map<String, Object> m = (Map<String, Object>) o;
            String name = first(m, NAME_KEYS), detail = first(m, DETAIL_KEYS), val = null;
            for (String k : m.keySet()) if (MONEY.contains(k.toLowerCase()) && m.get(k) != null) { val = value(k, m.get(k)); break; }
            if (val == null && m.get('count') != null) val = value('count', m.get('count'));
            if (val == null && m.get('sites') != null && scalar(m.get('sites'))) val = value('sites', m.get('sites')) + ' sites';
            if (val != null && name != null && name.contains(val)) val = null;   // the number is already in the title
            item(c, 'utility:record', 'primary', name == null ? title : name, detail, val);
            n++;
        }
        c.itemsTitle = title + (rows.size() > TOP ? ' (top ' + TOP + ' of ' + rows.size() + ')' : '');
        if (rows.size() > TOP) note(c, 'Showing ' + TOP + ' of ' + rows.size() + '. Open the workspace for all of them.');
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
    static String first(Map<String, Object> m, List<String> keys) {
        for (String k : keys) if (m.get(k) != null && scalar(m.get(k))) return str(m.get(k));
        return null;
    }
    /** "oneTimeTotal" -> "One time total" */
    @TestVisible static String words(String key) {
        if (String.isBlank(key)) return '';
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
