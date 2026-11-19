/**
 * Builds the HXL cards for the UC-8 quoting steps from the details each tool already returns.
 * Each step has its own card design (UI widget), built around the decision the user makes at that step:
 *   site file review (start_multisite_quote, add_sites) - serviceability (qualify_sites) - proposed groups (group_sites)
 *   offer preview (configure_offer_for_sites) - price / discount now vs after (price_multisite_quote)
 *   fix list (get_quote_errors) - order tracker (generate_orders_for_sites) - what's running (track_quote_jobs)
 * The cards share one data type (ESMCard); each design uses the parts it needs.
 * Buttons open the quote or send a message to the assistant, so every change still goes through preview -> yes -> commit.
 * Never fails the tool: if a card cannot be built, a simple card from the result text is returned instead.
 */
public with sharing class ESMCards {

    public static final Integer MAX_ROWS = 12;
    public static final Integer MAX_ITEMS = 10;

    /** Adds a card to every result of a tool. */
    public static void attach(String tool, List<ESMIntentResult> results) {
        for (ESMIntentResult r : results) {
            try {
                r.card = build(tool, r);
            } catch (Exception e) {
                r.card = basic(r, toolTitle(tool));
            }
        }
    }

    public static ESMCard build(String tool, ESMIntentResult r) {
        Map<String, Object> d = String.isBlank(r.resultJson) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(r.resultJson);
        if (r.success != true) return basic(r, toolTitle(tool));
        if (tool == 'start_multisite_quote' || tool == 'add_sites') return intake(tool, r, d);
        if (tool == 'qualify_sites') return qualification(r);
        if (tool == 'group_sites') return grouping(r, d);
        if (tool == 'configure_offer_for_sites') return offer(r, d);
        if (tool == 'price_multisite_quote') return pricing(r, d);
        if (tool == 'get_quote_errors') return errors(r, d);
        if (tool == 'generate_orders_for_sites') return orders(r, d);
        if (tool == 'track_quote_jobs') return jobs(r, d);
        return basic(r, toolTitle(tool));
    }

    // ================================================================ shared pieces

    static String toolTitle(String tool) {
        Map<String, String> t = new Map<String, String>{
            'start_multisite_quote' => 'New enterprise quote', 'add_sites' => 'Review site file', 'qualify_sites' => 'Serviceability',
            'group_sites' => 'Site groups', 'configure_offer_for_sites' => 'Offer preview', 'price_multisite_quote' => 'Pricing change',
            'get_quote_errors' => 'Fix list', 'generate_orders_for_sites' => 'Order tracker', 'track_quote_jobs' => 'What\'s running' };
        return t.containsKey(tool) ? t.get(tool) : 'ESM quote';
    }

    static String toolIcon(String tool) {
        Map<String, String> t = new Map<String, String>{
            'start_multisite_quote' => 'upload', 'add_sites' => 'upload', 'qualify_sites' => 'wifi', 'group_sites' => 'layers',
            'configure_offer_for_sites' => 'package', 'price_multisite_quote' => 'tag', 'get_quote_errors' => 'list-checks',
            'generate_orders_for_sites' => 'shopping-cart', 'track_quote_jobs' => 'activity' };
        return t.containsKey(tool) ? t.get(tool) : 'file-text';
    }

    /** Fallback / failure card: message, fix and next step (every card design shows these parts). */
    public static ESMCard basic(ESMIntentResult r, String title) {
        ESMCard c = new ESMCard();
        c.title = title;
        c.icon = 'file-text';
        c.subtitle = quoteName(r.quoteId);
        if (r.success != true) {
            badge(c, 'Needs attention', 'error');
            callout(c, 'Not done', String.isNotBlank(r.message) ? r.message : 'The request could not be completed.', 'error');
            if (String.isNotBlank(r.fix)) note(c, 'How to fix: ' + r.fix);
        } else {
            badge(c, r.mode == 'preview' ? 'Preview' : (r.mode == 'commit' ? 'Started' : 'Status'), r.mode == 'preview' ? 'info' : 'success');
            callout(c, ' ', r.message, 'info');
            if (String.isNotBlank(r.nextStep)) note(c, 'Next: ' + r.nextStep);
        }
        linkButton(c, r.quoteId);
        return c;
    }

    static ESMCard start(String tool, ESMIntentResult r) {
        ESMCard c = new ESMCard();
        c.title = toolTitle(tool);
        c.icon = toolIcon(tool);
        c.subtitle = quoteName(r.quoteId);
        if (r.mode == 'preview') badge(c, 'Preview - nothing changed yet', 'info');
        else if (r.mode == 'commit') badge(c, String.isNotBlank(r.jobId) ? 'Running in the background' : 'Done', 'success');
        return c;
    }

    static void finish(ESMCard c, ESMIntentResult r, String confirmLabel, String confirmVariant) {
        if (r.mode == 'preview' && String.isNotBlank(r.previewToken) && confirmLabel != null) {
            messageButton(c, confirmLabel, confirmVariant == null ? 'primary' : confirmVariant, 'Yes, go ahead: ' + confirmLabel + '.');
            messageButton(c, 'Cancel', 'secondary', 'No, cancel this change.');
        }
        if (r.mode == 'commit' && String.isNotBlank(r.jobId)) messageButton(c, 'Check progress', 'secondary', 'Check the background jobs for this quote.');
        if (String.isNotBlank(r.nextStep) && !c.hasNote) note(c, 'Next: ' + r.nextStep);
        linkButton(c, r.quoteId);
    }

    static void badge(ESMCard c, String label, String variant) { c.hasBadge = true; c.badgeLabel = label; c.badgeVariant = variant; }
    static void stat(ESMCard c, String label, Object value, String detail) {
        ESMCardStat s = new ESMCardStat();
        s.label = label; s.value = value == null ? '-' : String.valueOf(value); s.detail = String.isBlank(detail) ? ' ' : detail;
        c.stats.add(s); c.hasStats = true;
    }
    static void table(ESMCard c, String title, String h1, String h2, String h3, String h4) { c.tableTitle = title; c.h1 = h1; c.h2 = nz(h2); c.h3 = nz(h3); c.h4 = nz(h4); }
    static void row(ESMCard c, Object a, Object b, Object x, Object y) {
        if (c.rows.size() >= MAX_ROWS) return;
        ESMCardRow w = new ESMCardRow();
        w.c1 = str(a); w.c2 = str(b); w.c3 = str(x); w.c4 = str(y);
        c.rows.add(w); c.hasRows = true;
    }
    static void more(ESMCard c, Integer total, Integer shown, String noun) {
        if (total > shown) { c.hasMore = true; c.moreLabel = '... and ' + (total - shown) + ' more ' + noun; }
    }
    static void chip(ESMCard c, String label, String variant) {
        ESMCardChip ch = new ESMCardChip(); ch.label = label; ch.variant = variant == null ? 'secondary' : variant;
        c.chips.add(ch); c.hasChips = true;
    }
    static ESMCardItem item(ESMCard c, String icon, String iconColor, String title, String subtitle, String value, String detail) {
        ESMCardItem it = new ESMCardItem();
        it.icon = icon; it.iconColor = iconColor == null ? 'default' : iconColor; it.title = nz(title); it.subtitle = nz(subtitle); it.value = nz(value); it.detail = nz(detail);
        it.badgeLabel = ' '; it.badgeVariant = 'secondary'; it.percent = 0; it.barColor = 'primary';
        if (c.items.size() < MAX_ITEMS) { c.items.add(it); c.hasItems = true; }
        return it;
    }
    static void bar(ESMCardItem it, Decimal percent, String color) { it.hasBar = true; it.percent = percent == null ? 0 : percent.setScale(0); it.barColor = color == null ? 'primary' : color; }
    static void itemBadge(ESMCardItem it, String label, String variant) { it.hasBadge = true; it.badgeLabel = label; it.badgeVariant = variant; }
    static void section(ESMCard c, String title, String subtitle, String icon, String body, String actionLabel, String actionMessage) {
        ESMCardSection s = new ESMCardSection();
        s.title = title; s.subtitle = nz(subtitle); s.icon = icon == null ? 'info' : icon; s.body = String.isBlank(body) ? ' ' : body.left(1500);
        if (actionLabel != null) { s.hasAction = true; s.actionLabel = actionLabel; s.actionMessage = actionMessage; } else { s.actionLabel = ' '; s.actionMessage = ' '; }
        if (c.sections.size() < MAX_ITEMS) { c.sections.add(s); c.hasSections = true; }
    }
    static void progress(ESMCard c, String label, Decimal value, String color) { c.hasProgress = true; c.progressLabel = label; c.progressValue = value == null ? 0 : value.setScale(0); c.progressColor = color == null ? 'primary' : color; }
    static void highlight(ESMCard c, String label, String value, String detail) { c.hasHighlight = true; c.highlightLabel = label; c.highlightValue = value; c.highlightDetail = nz(detail); }
    static void callout(ESMCard c, String title, String text, String variant) {
        if (String.isBlank(text)) return;
        c.hasCallout = true; c.calloutTitle = String.isBlank(title) ? ' ' : title; c.calloutText = text.left(1500); c.calloutVariant = variant;
    }
    static void note(ESMCard c, String text) { if (String.isNotBlank(text)) { c.hasNote = true; c.note = text.left(600); } }
    static void messageButton(ESMCard c, String label, String variant, String message) {
        ESMCardButton b = new ESMCardButton();
        b.label = label; b.variant = variant; b.isMessage = true; b.message = message; b.url = ' ';
        c.buttons.add(b); c.hasButtons = true;
    }
    static void linkButton(ESMCard c, String quoteId) {
        if (String.isBlank(quoteId)) return;
        ESMCardButton b = new ESMCardButton();
        b.label = 'Open in Salesforce'; b.variant = 'secondary'; b.isLink = true; b.url = URL.getOrgDomainUrl().toExternalForm() + '/' + quoteId; b.message = ' ';
        c.buttons.add(b); c.hasButtons = true;
    }
    static String quoteName(String quoteId) {
        if (String.isBlank(quoteId)) return 'Enterprise quote';
        List<Quote> qs = [SELECT Name FROM Quote WHERE Id = :quoteId WITH USER_MODE LIMIT 1];
        return qs.isEmpty() ? 'Enterprise quote' : qs[0].Name;
    }
    static Decimal pct(Integer part, Integer whole) { return whole == null || whole == 0 ? 0 : (100.0 * part / whole).setScale(0); }
    static String str(Object o) { return o == null || String.valueOf(o).length() == 0 ? ' ' : String.valueOf(o).left(120); }
    static String nz(String s) { return String.isBlank(s) ? ' ' : s; }
    static Integer i(Object o) { return o == null ? 0 : Integer.valueOf(String.valueOf(o)); }
    static Decimal dec(Object o) { return o == null ? 0 : Decimal.valueOf(String.valueOf(o)); }
    static String money(Object o) { return ESMIntentCore.money(dec(o)); }
    static Map<String, Object> m(Object o) { return o instanceof Map<String, Object> ? (Map<String, Object>) o : new Map<String, Object>(); }
    static List<Object> l(Object o) { return o instanceof List<Object> ? (List<Object>) o : new List<Object>(); }

    // ================================================================ 1. site file review  ("Is my file right before I load it?")
    static ESMCard intake(String tool, ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start(tool, r);
        if (tool == 'start_multisite_quote') {
            c.title = 'New enterprise quote';
            if (d.containsKey('account')) c.subtitle = String.valueOf(m(d.get('account')).get('name')) + ' - ' + d.get('quoteName');
            if (r.mode != 'preview') { callout(c, ' ', r.message, 'info'); finish(c, r, null, null); return c; }
            if (r.message != null && r.message.contains('record type')) note(c, r.message.substringAfter('Note: ').substringBefore(' Confirm'));
        }
        Map<String, Object> s = tool == 'start_multisite_quote' ? m(d.get('sites')) : d;
        Integer newSites = i(s.get('newSites')), invalidRows = i(s.get('invalidRows')), dups = i(s.get('duplicates'));
        stat(c, 'Rows in file', s.get('totalRows'), null);
        stat(c, 'Ready to load', newSites, 'new sites');
        stat(c, 'Skipped', invalidRows + dups, invalidRows + ' invalid, ' + dups + ' duplicates');
        c.chipsTitle = 'Columns recognised';
        Map<String, Object> mapping = m(s.get('columnMapping'));
        for (String k : mapping.keySet()) chip(c, k + ' -> ' + mapping.get(k), 'secondary');
        for (Object u : l(s.get('unmappedColumns'))) chip(c, String.valueOf(u) + ' (ignored)', 'outline');
        table(c, 'First sites', 'Site', 'Street', 'City', 'Postal code');
        for (Object o : l(s.get('sample'))) { Map<String, Object> x = m(o); row(c, x.get('name'), x.get('street'), x.get('city'), x.get('postalCode')); }
        more(c, newSites, c.rows.size(), 'sites');
        c.sectionsTitle = 'Rows that will be skipped';
        List<String> bad = new List<String>();
        for (Object o : l(s.get('invalid'))) { Map<String, Object> x = m(o); if (bad.size() < 30) bad.add('Row ' + x.get('row') + (x.get('name') == null ? '' : ' (' + x.get('name') + ')') + ': ' + x.get('error')); }
        if (!bad.isEmpty()) section(c, invalidRows + ' invalid row(s)', 'fix them in the file and load again', 'alert-triangle', String.join(bad, '\n'), null, null);
        List<String> dupRows = new List<String>();
        for (Object o : l(s.get('duplicateRows'))) { Map<String, Object> x = m(o); dupRows.add('Row ' + x.get('row') + ': ' + x.get('name')); }
        if (!dupRows.isEmpty()) section(c, dups + ' duplicate(s)', 'already on the quote', 'copy', String.join(dupRows, '\n'), null, null);
        finish(c, r, newSites == 0 ? null : (tool == 'start_multisite_quote' ? 'Create quote with ' + newSites + ' sites' : 'Load ' + newSites + ' sites'), null);
        return c;
    }

    // ================================================================ 2. serviceability  ("Where can we sell what?")
    static ESMCard qualification(ESMIntentResult r) {
        ESMCard c = start('qualify_sites', r);
        Integer total = 0, checked = 0, valid = 0, partial = 0, invalid = 0, served = 0, notServed = 0;
        Map<String, Integer> byTech = new Map<String, Integer>();
        Map<String, String> speedByTech = new Map<String, String>();
        List<String> problems = new List<String>();
        for (vlocity_cmt__QuoteMember__c mb : [SELECT Name, vlocity_cmt__AddressValidationResult__c, vlocity_cmt__AddressValidationMessage__c, vlocity_cmt__ServiceabilityData__c,
                                                      vlocity_cmt__ServiceabilityLastCheckedDate__c, vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__BroadbandConnectionType__c
                                               FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :r.quoteId WITH USER_MODE LIMIT 50000]) {
            total++;
            if (mb.vlocity_cmt__ServiceabilityLastCheckedDate__c == null) continue;
            checked++;
            String a = mb.vlocity_cmt__AddressValidationResult__c;
            if (a == 'Valid' || a == 'Success') valid++; else if (a == 'Partial') partial++; else invalid++;
            if (ESMQualifier.isServiceable(mb) == true) {
                served++;
                String t = String.isBlank(mb.vlocity_cmt__BroadbandConnectionType__c) ? 'Unknown' : mb.vlocity_cmt__BroadbandConnectionType__c;
                byTech.put(t, (byTech.containsKey(t) ? byTech.get(t) : 0) + 1);
                if (!speedByTech.containsKey(t)) speedByTech.put(t, mb.vlocity_cmt__MaxDownloadSpeed__c);
            } else {
                notServed++;
                if (problems.size() < 40) problems.add(mb.Name + ': ' + (a != 'Valid' && a != 'Success' && a != null ? 'address ' + a.toLowerCase()
                    + (String.isBlank(mb.vlocity_cmt__AddressValidationMessage__c) ? '' : ' - ' + mb.vlocity_cmt__AddressValidationMessage__c) : 'no service at this address'));
            }
        }
        progress(c, checked + ' of ' + total + ' sites checked', pct(checked, total), checked < total ? 'primary' : 'success');
        if (checked < total) badge(c, 'Still checking', 'warning'); else badge(c, served + ' of ' + total + ' serviceable', served == total ? 'success' : 'info');
        c.chipsTitle = 'Address check';
        chip(c, valid + ' valid', 'success');
        if (partial > 0) chip(c, partial + ' partial', 'warning');
        if (invalid > 0) chip(c, invalid + ' invalid', 'error');
        c.itemsTitle = 'Serviceable sites by technology';
        for (String t : byTech.keySet()) {
            ESMCardItem it = item(c, 'wifi', 'primary', t, 'up to ' + nz(speedByTech.get(t)), byTech.get(t) + ' sites', pct(byTech.get(t), served) + '% of serviceable');
            bar(it, pct(byTech.get(t), served), 'primary');
        }
        if (notServed > 0) { ESMCardItem ns = item(c, 'x-circle', 'muted', 'Not serviceable', 'no product can be sold here', notServed + ' sites', null); bar(ns, pct(notServed, checked), 'warning'); }
        c.sectionsTitle = 'Sites to look at';
        if (!problems.isEmpty()) section(c, notServed + ' site(s) without service or with address issues', 'usually left out of the offer', 'map-pin', String.join(problems, '\n'), 'Show me these sites', 'List the sites on this quote that are not serviceable, with their addresses.');
        if (served > 0 && checked == total) messageButton(c, 'Group by technology', 'primary', 'Propose site groups by technology for this quote.');
        finish(c, r, null, null);
        return c;
    }

    // ================================================================ 3. proposed groups  ("Is this the right grouping?")
    static ESMCard grouping(ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start('group_sites', r);
        Boolean preview = r.mode == 'preview';
        c.title = preview ? 'Proposed site groups' : 'Site groups';
        List<Object> groups = l(d.containsKey('created') ? d.get('created') : d.get('groups'));
        Integer sites = 0;
        for (Object o : groups) sites += i(m(o).get('sites'));
        stat(c, preview ? 'Groups proposed' : 'Groups created', groups.size(), d.get('groupBy') == null ? null : 'by ' + d.get('groupBy'));
        stat(c, 'Sites in groups', sites, null);
        if (i(d.get('skippedNotServiceable')) > 0) stat(c, 'Left out', d.get('skippedNotServiceable'), 'not serviceable');
        c.itemsTitle = preview ? 'Groups that will be created' : 'Groups';
        for (Object o : groups) {
            Map<String, Object> x = m(o);
            ESMCardItem it = item(c, 'layers', 'primary', String.valueOf(x.get('groupName')), pct(i(x.get('sites')), sites) + '% of grouped sites', x.get('sites') + ' sites', null);
            bar(it, pct(i(x.get('sites')), sites), 'primary');
            if (i(x.get('sites')) >= 1400) itemBadge(it, 'ESM maximum', 'warning');
        }
        more(c, groups.size(), c.items.size(), 'groups');
        if (i(d.get('notYetQualified')) > 0) callout(c, 'Not qualified yet', d.get('notYetQualified') + ' site(s) are not qualified yet and are not grouped. Qualify them first if they belong in a group.', 'warning');
        if (!preview) callout(c, ' ', r.message, 'success');
        if (preview) {
            finish(c, r, 'Create ' + groups.size() + ' groups', null);
            messageButton(c, 'By state instead', 'secondary', 'Propose the site groups by state instead.');
            messageButton(c, 'By city instead', 'secondary', 'Propose the site groups by city instead.');
        } else {
            messageButton(c, 'Add an offer', 'primary', 'Which offer should we add to these groups? Show me the offer preview.');
            finish(c, r, null, null);
        }
        return c;
    }

    // ================================================================ 4. offer preview  ("What does each site get, and what does it cost?")
    static ESMCard offer(ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start('configure_offer_for_sites', r);
        if (r.mode != 'preview') { callout(c, ' ', r.message, 'success'); finish(c, r, null, null); return c; }
        Map<String, Object> per = m(d.get('priceListEstimatePerSite')), tot = m(d.get('priceListEstimateTotal'));
        List<Object> lines = l(d.get('priceBreakdownPerSite'));
        String offerName = lines.isEmpty() ? 'Offer' : String.valueOf(m(lines[0]).get('item'));
        c.title = offerName;
        highlight(c, 'Per site (estimate)', money(per.get('recurringMonthly')) + ' per month', money(per.get('oneTime')) + ' one-time');
        stat(c, 'Sites', d.get('targetSites'), null);
        stat(c, 'Total recurring', money(tot.get('recurringMonthly')) + ' per month', 'estimate');
        stat(c, 'Total one-time', money(tot.get('oneTime')), 'estimate');
        c.itemsTitle = 'What each site gets';
        for (Object o : lines) {
            Map<String, Object> x = m(o);
            String level = String.valueOf(x.get('level'));
            Decimal rec = dec(x.get('recurringMonthly')), ot = dec(x.get('oneTime'));
            List<String> price = new List<String>();
            if (rec != 0) price.add(money(rec) + ' per month');
            if (ot != 0) price.add(money(ot) + ' one-time');
            Boolean isOffer = level.startsWith('offer');
            String priced = level.endsWith('attribute price') ? ' (attribute price)' : '';
            ESMCardItem it = item(c, isOffer ? 'package' : 'box', isOffer ? 'primary' : 'default', String.valueOf(x.get('item')),
                (isOffer ? 'the offer' : (level.startsWith('default') ? 'included' : level.removeEnd(', attribute price'))) + priced, price.isEmpty() ? 'included' : String.join(price, ' + '), null);
            if (isOffer) itemBadge(it, 'Offer', 'primary');
        }
        List<Object> notAdded = l(d.get('optionalChildrenNotAdded'));
        List<String> need = new List<String>();
        for (Object o : l(d.get('needsInput'))) { Map<String, Object> x = m(o); need.add(x.get('product') + ': ' + x.get('attribute')); }
        c.sectionsTitle = 'Settings';
        List<String> settingsList = new List<String>();
        for (Object o : l(d.get('attributes'))) { Map<String, Object> x = m(o); if (settingsList.size() < 30) settingsList.add(x.get('product') + ' - ' + x.get('attribute') + ': ' + x.get('value') + (x.get('source') == null ? '' : ' (' + x.get('source') + ')')); }
        if (!settingsList.isEmpty()) section(c, settingsList.size() + ' setting(s) that will be applied', 'defaults and your values', 'settings', String.join(settingsList, '\n'), 'Change a setting', 'I want to change a setting on this offer before adding it.');
        if (!notAdded.isEmpty()) section(c, notAdded.size() + ' optional product(s) not added', 'cannot be added from here yet (ESM limitation)', 'minus-circle', String.valueOf(notAdded).replace('(', '').replace(')', ''), null, null);
        if (!need.isEmpty()) {
            callout(c, 'Needed before adding', String.join(need, '\n'), 'warning');
            messageButton(c, 'Provide the missing values', 'primary', 'I will provide the missing values for: ' + String.join(need, '; ') + '.');
        }
        note(c, 'Price-list estimate (customer prices only). ESM calculates the final prices after the add.');
        finish(c, r, need.isEmpty() ? 'Add to ' + d.get('targetSites') + ' sites' : null, null);
        return c;
    }

    // ================================================================ 5. price / discount  ("What changes if I say yes?")
    static ESMCard pricing(ESMIntentResult r, Map<String, Object> d) {
        String action = String.valueOf(d.get('action'));
        ESMCard c = start('price_multisite_quote', r);
        c.title = action == 'discount' ? 'Quote discount' : (action == 'promotion' ? 'Promotion' : (action == 'attribute' ? 'Change settings' : 'Price override'));
        Map<String, Object> now = m(d.get('currentTotals'));
        Decimal rec = dec(now.get('recurringTotal')), ot = dec(now.get('oneTimeTotal'));
        c.hasComparison = true;
        c.nowRecurring = money(rec) + ' per month';
        c.nowOneTime = money(ot) + ' one-time';
        c.afterRecurring = 'recalculated by ESM';
        c.afterOneTime = 'recalculated by ESM';
        c.itemsTitle = 'What will be applied';
        Map<String, Object> cd = m(d.get('customDiscount'));
        if (action == 'discount' && !cd.isEmpty()) {
            Decimal amount = dec(cd.get('amount'));
            String charges = String.valueOf(cd.get('charges'));
            Boolean onRec = charges.contains('Recurring'), onOt = charges.contains('One-time');
            if (cd.get('method') == 'percent') {
                if (onRec) c.afterRecurring = money(rec * (1 - amount / 100)) + ' per month';
                else c.afterRecurring = c.nowRecurring + ' (unchanged)';
                if (onOt) c.afterOneTime = money(ot * (1 - amount / 100)) + ' one-time';
                else c.afterOneTime = c.nowOneTime + ' (unchanged)';
                c.hasDelta = true; c.deltaLabel = '-' + amount.stripTrailingZeros().toPlainString() + '%'; c.deltaVariant = 'success';
            } else {
                Map<String, Object> w = m(d.get('amountWarning'));
                c.afterRecurring = onRec ? 'about ' + money(rec - (onOt ? dec(w.get('estimatedReduction')) / 2 : dec(w.get('estimatedReduction')))) + ' per month' : c.nowRecurring + ' (unchanged)';
                c.afterOneTime = onOt ? 'about ' + money(ot - (onRec ? dec(w.get('estimatedReduction')) / 2 : dec(w.get('estimatedReduction')))) + ' one-time' : c.nowOneTime + ' (unchanged)';
                c.hasDelta = true; c.deltaLabel = '-' + money(w.get('estimatedReduction')) + ' in total'; c.deltaVariant = 'warning';
                callout(c, 'Amount discounts apply to every line', 'ESM takes ' + money(amount) + ' off each product on each site (' + w.get('linesAffected') + ' line charges), not off the total'
                    + (i(w.get('linesWithoutCharge')) > 0 ? '. ' + w.get('linesWithoutCharge') + ' line(s) with no charge today would become negative' : '') + '. A percent discount avoids this.', 'warning');
                messageButton(c, 'Use a percent instead', 'secondary', 'Make it a percent discount instead of an amount.');
            }
            item(c, 'tag', 'primary', String.valueOf(cd.get('name')), 'custom discount on all lines',
                cd.get('method') == 'percent' ? amount.stripTrailingZeros().toPlainString() + '% off' : money(amount) + ' off per line', charges.replace('(', '').replace(')', ''));
        } else if (action == 'discount') {
            Map<String, Object> t = m(d.get('discountTemplate'));
            ESMCardItem it = item(c, 'tag', 'primary', String.valueOf(t.get('name')), 'predefined discount (' + t.get('type') + ')', t.get('appliesToAllItems') == true ? 'all lines' : 'only its products', null);
            if (t.get('appliesToAllItems') != true) callout(c, 'Limited scope', 'This discount only applies to the products it was designed for; lines with other products keep their price.', 'info');
        } else if (action == 'promotion') {
            item(c, 'star', 'primary', String.valueOf(m(d.get('promotion')).get('name')), 'promotion', null, null);
            callout(c, 'Good to know', 'A promotion can also change settings on the lines it applies to (for example the contract term); removing it changes them back.', 'info');
        } else {
            stat(c, 'Lines affected', d.get('affectedLines'), null);
            table(c, 'Lines that will change (first ' + MAX_ROWS + ')', 'Site', 'Product', 'Recurring now', 'One-time now');
            for (Object o : l(d.get('sampleLines'))) { Map<String, Object> x = m(o); row(c, x.get('site'), x.get('product'), money(x.get('recurring')) + ' per month', money(x.get('oneTime'))); }
            more(c, i(d.get('affectedLines')), c.rows.size(), 'lines');
        }
        if (r.mode != 'preview') callout(c, ' ', r.message, 'success');
        finish(c, r, action == 'discount' ? 'Apply discount' : (action == 'promotion' ? 'Apply promotion' : 'Apply change'), null);
        return c;
    }

    // ================================================================ 6. fix list  ("What do I fix to reach zero errors?")
    static ESMCard errors(ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start('get_quote_errors', r);
        Integer errs = i(d.get('errors')), checkedLines = i(d.get('offerLinesChecked')), allLines = i(d.get('offerLines'));
        if (d.get('validated') != true) badge(c, 'Not validated yet', 'warning');
        else if (d.get('running') == true) badge(c, 'Validation running', 'info');
        else if (errs > 0) badge(c, errs + ' error(s) to fix', 'error');
        else if (d.get('upToDate') != true) badge(c, 'Out of date', 'warning');
        else badge(c, 'Ready for orders', 'success');
        progress(c, checkedLines + ' of ' + allLines + ' offer lines checked' + (d.get('upToDate') == true ? '' : ' (results out of date)'), pct(checkedLines, allLines),
            errs > 0 ? 'error' : (d.get('upToDate') == true ? 'success' : 'warning'));
        stat(c, 'Errors', errs, null);
        stat(c, 'Sites affected', d.get('sitesWithErrors'), null);
        stat(c, 'Warnings', d.get('warnings'), null);
        // errors grouped by message, each with its sites and a fix action
        Map<String, List<String>> byMessage = new Map<String, List<String>>();
        Map<String, String> productOf = new Map<String, String>();
        for (Object o : l(d.get('messages'))) {
            Map<String, Object> x = m(o);
            String msg = String.valueOf(x.get('message'));
            if (!byMessage.containsKey(msg)) { byMessage.put(msg, new List<String>()); productOf.put(msg, String.valueOf(x.get('product'))); }
            byMessage.get(msg).add(String.valueOf(x.get('site')));
        }
        c.sectionsTitle = 'Errors by type';
        for (String msg : byMessage.keySet()) {
            List<String> sitesFor = byMessage.get(msg);
            String fixMsg = msg.containsIgnoreCase('no offer line') ? 'Add the offer again to the sites that have no offer.'
                : 'Help me fix "' + msg.left(150) + '" on ' + sitesFor.size() + ' site(s).';
            List<String> shown = new List<String>();
            for (String sn : sitesFor) if (shown.size() < 40) shown.add(sn);
            section(c, msg.left(120), productOf.get(msg) + ' - ' + sitesFor.size() + ' site(s)', 'alert-circle',
                String.join(shown, '\n') + (sitesFor.size() > 40 ? '\n...' : ''), 'Fix this', fixMsg);
        }
        if (errs == 0 && d.get('validated') == true && d.get('upToDate') == true) callout(c, 'All clear', 'No errors. The quote can go to proposal and orders.', 'success');
        if (d.get('running') != true) messageButton(c, 'Validate again', errs > 0 ? 'secondary' : 'primary', 'Validate this quote again.');
        if (errs == 0 && d.get('upToDate') == true) messageButton(c, 'Create orders', 'primary', 'Create the orders for this quote (show me the preview first).');
        finish(c, r, null, null);
        return c;
    }

    // ================================================================ 7. order tracker  ("Where are my orders?")
    static ESMCard orders(ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start('generate_orders_for_sites', r);
        if (d.containsKey('subOrders')) {
            Map<String, Object> master = m(d.get('masterOrder'));
            Integer subs = i(d.get('subOrders')), draft = i(d.get('draft'));
            c.title = 'Master order ' + master.get('number');
            badge(c, draft > 0 ? draft + ' draft(s) to submit' : 'With fulfilment', draft > 0 ? 'warning' : 'success');
            stat(c, 'Sub-orders', subs, null);
            stat(c, 'Draft', draft, draft > 0 ? 'not yet submitted' : null);
            stat(c, 'Submitted', subs - draft, null);
            c.itemsTitle = 'Sub-orders by status';
            Map<String, Object> bs = m(d.get('byStatus'));
            for (String k : bs.keySet()) {
                ESMCardItem it = item(c, k == 'Draft' ? 'file-edit' : 'send', k == 'Draft' ? 'warning' : 'success', k, null, bs.get(k) + ' sub-orders', null);
                bar(it, pct(i(bs.get(k)), subs), k == 'Draft' ? 'warning' : 'success');
            }
            table(c, 'Sub-orders (first ' + MAX_ROWS + ')', 'Order', 'Order status', 'Fulfilment', 'Last update');
            for (Object o : l(d.get('sample'))) { Map<String, Object> x = m(o); row(c, x.get('number'), x.get('orderStatus') != null ? x.get('orderStatus') : x.get('status'), x.get('fulfilment') != null ? x.get('fulfilment') : x.get('status'), x.get('updated') == null ? null : ago(x.get('updated'))); }
            more(c, subs, c.rows.size(), 'sub-orders');
            if (r.mode == 'preview') {
                callout(c, 'This cannot be undone', r.message, 'error');
                finish(c, r, 'Submit ' + draft + ' sub-orders', 'destructive');
            } else {
                if (draft > 0) {
                    callout(c, 'Before you submit', 'Submitting sends the draft sub-orders to fulfilment and cannot be undone from here.', 'warning');
                    messageButton(c, 'Submit ' + draft + ' drafts', 'destructive', 'Submit the draft sub-orders of this quote (show me the preview first).');
                }
                messageButton(c, 'Refresh status', 'secondary', 'Show the order status for this quote again.');
                finish(c, r, null, null);
            }
            return c;
        }
        // create preview / started
        Map<String, Object> sites = m(d.get('sites')), totals = m(d.get('totals'));
        c.title = 'Create orders';
        stat(c, 'Product lines', d.get('rootLines'), null);
        stat(c, 'Sites', sites.get('total'), null);
        if (!totals.isEmpty()) highlight(c, 'Quote value', String.valueOf(totals.get('recurringPerMonth')), String.valueOf(totals.get('oneTimeCharges')));
        if (d.get('existingMasterOrder') != null) callout(c, 'Existing master order', 'Master order ' + d.get('existingMasterOrder') + ' already exists; only missing sub-orders are added, nothing is duplicated.', 'info');
        else callout(c, ' ', r.message, 'info');
        finish(c, r, 'Create orders', null);
        return c;
    }

    // ================================================================ 8. what's running  ("When will it be done?")
    static ESMCard jobs(ESMIntentResult r, Map<String, Object> d) {
        ESMCard c = start('track_quote_jobs', r);
        Boolean running = d.get('running') == true;
        badge(c, running ? 'Still running' : 'All done', running ? 'warning' : 'success');
        Map<String, Object> p = m(d.get('progress'));
        stat(c, 'Sites', p.get('sites'), null);
        stat(c, 'Qualified', p.get('sitesQualified'), null);
        stat(c, 'Quote lines', p.get('quoteLines'), null);
        // one row per activity (latest run), not one per technical job; internal steps hidden unless running or failed
        Set<String> active = new Set<String>{ 'Queued', 'Processing', 'Preparing', 'Holding', 'InProgress', 'In Progress', 'Running' };
        Map<String, Map<String, Object>> byActivity = new Map<String, Map<String, Object>>();
        List<String> order = new List<String>();
        for (Object o : l(d.get('jobs'))) {
            Map<String, Object> x = m(o);
            String st = String.valueOf(x.get('status'));
            Boolean isActive = active.contains(st), failed = st == 'Failed' || st == 'Aborted' || i(x.get('errors')) > 0;
            String type = String.valueOf(x.get('type'));
            if (type == 'ESMBackgroundRunner' && !isActive && !failed) continue;
            String activity = type == 'ESM process' ? String.valueOf(x.get('name')) : friendly(type);
            Map<String, Object> a = byActivity.get(activity);
            if (a == null) {
                a = new Map<String, Object>{ 'active' => false, 'failed' => false, 'runs' => 0 };
                byActivity.put(activity, a);
                order.add(activity);
            }
            a.put('runs', i(a.get('runs')) + 1);
            if (isActive) { a.put('active', true); if (x.get('percent') != null) a.put('percent', x.get('percent')); a.put('step', x.get('step')); }
            if (a.get('when') == null) { // jobs arrive newest first: the first one decides the result
                a.put('failed', failed && !isActive);
                a.put('when', x.get('completed') != null ? x.get('completed') : (x.get('updated') != null ? x.get('updated') : x.get('started')));
                a.put('detail', x.get('detail') != null ? x.get('detail') : x.get('message'));
            }
        }
        List<String> sorted = new List<String>();
        for (String k : order) if (byActivity.get(k).get('active') == true) sorted.add(k);
        for (String k : order) if (byActivity.get(k).get('active') != true) sorted.add(k);
        Integer shown = 0;
        for (String k : sorted) {
            if (shown == 5) break;
            Map<String, Object> a = byActivity.get(k);
            Boolean isActive = a.get('active') == true, failed = a.get('failed') == true;
            String sub = isActive ? (a.get('step') != null ? 'Running: ' + a.get('step') : 'Running now')
                : (failed ? 'Failed ' + ago(a.get('when')) + (a.get('detail') == null ? '' : ' - ' + String.valueOf(a.get('detail')).left(80)) : 'Finished ' + ago(a.get('when')));
            ESMCardItem it = item(c, isActive ? 'loader' : (failed ? 'x-circle' : 'check-circle'), isActive ? 'primary' : (failed ? 'error' : 'success'), k,
                sub, isActive && a.get('percent') != null ? a.get('percent') + '%' : null, null);
            if (isActive && a.get('percent') != null) bar(it, dec(a.get('percent')), 'primary');
            itemBadge(it, isActive ? 'Running' : (failed ? 'Failed' : 'Done'), isActive ? 'info' : (failed ? 'error' : 'success'));
            shown++;
        }
        c.itemsTitle = running ? 'Activity' : 'Last finished';
        if (c.items.isEmpty()) callout(c, ' ', 'No background work on this quote in the last day.', 'info');
        else if (!running) callout(c, 'Nothing is running', 'You can continue. Each background job also sends you a Slack message when it finishes.', 'success');
        if (running) messageButton(c, 'Check again', 'primary', 'Check the background jobs for this quote again.');
        else messageButton(c, 'What\'s next?', 'primary', 'What is the next step for this quote?');
        finish(c, r, null, null);
        return c;
    }

    /** "3 min ago" style time (avoids time zones). */
    @TestVisible
    static String ago(Object at) {
        if (at == null) return '';
        Datetime t;
        try { t = at instanceof Datetime ? (Datetime) at : (Datetime) JSON.deserialize('"' + String.valueOf(at) + '"', Datetime.class); } catch (Exception e) { return ''; }
        Long mins = (System.now().getTime() - t.getTime()) / 60000;
        if (mins < 1) return 'just now';
        if (mins < 60) return mins + ' min ago';
        if (mins < 48 * 60) return (mins / 60) + ' h ago';
        return (mins / 1440) + ' days ago';
    }

    static String friendly(String cls) {
        Map<String, String> n = new Map<String, String>{ 'ESMSiteLoader' => 'Loading sites', 'ESMQualifier' => 'Checking addresses and serviceability', 'ESMBackgroundRunner' => 'Applying your change',
            'ESMQuoteValidation' => 'Validating the quote', 'B2BCmexAddProductsInBatch' => 'Adding products', 'B2BCmexMoveQLIsWcToEC' => 'Adding products' };
        return n.containsKey(cls) ? n.get(cls) : cls;
    }
}