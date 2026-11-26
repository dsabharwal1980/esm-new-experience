/**
 * Harness adapter: tidying and maintaining a quote, the way the app does it, always through ESM's own operations.
 *   find:     discount (by name), template (approved for the quote's price list), lines (an offer's root lines, optionally at some sites),
 *             members (the sites behind a scope, with their lines)
 *   preview:  removeLinesPreview, removeSitesPreview, removeDiscountPreview, repricePreview, groupPreview, templatePreview
 *             (nothing changes; the money before and after comes from the lines ESM priced)
 *   apply:    removeLines, removeSites (cannot be undone), removeDiscount (undo: ESM creates it again), reprice,
 *             createGroup (undo: ESM removes the group, its sites stay), applyTemplate (undo: ESM removes the lines it added)
 *   verify:   the matching read-back for each
 */
public with sharing class EsmHA_Manage implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }
    @TestVisible static final Integer MAX_REMOVE = 200;

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        switch on op {
            when 'discount' { return findDiscount(quoteId, str(input.get('discount'))); }
            when 'template' { return findTemplate(quoteId, str(input.get('template'))); }
            when 'lines' { return findLines(quoteId, EsmHA_Offer.mapOf(input.get('offer')), String.isBlank(str(input.get('only'))) ? new Map<String, Object>() : EsmHA_Offer.mapOf(input.get('sites'))); }
            when 'members' { return findMembers(quoteId, EsmHA_Offer.mapOf(input.get('sites'))); }
            when 'removeLinesPreview' { return removeLinesPreview(quoteId, EsmHA_Offer.mapOf(input.get('lines'))); }
            when 'removeSitesPreview' { return removeSitesPreview(quoteId, EsmHA_Offer.mapOf(input.get('members'))); }
            when 'removeDiscountPreview' { return removeDiscountPreview(quoteId, EsmHA_Offer.mapOf(input.get('discount'))); }
            when 'repricePreview' { return repricePreview(quoteId); }
            when 'groupPreview' { return groupPreview(quoteId, str(input.get('name')), EsmHA_Offer.mapOf(input.get('members'))); }
            when 'templatePreview' { return templatePreview(quoteId, EsmHA_Offer.mapOf(input.get('template'))); }
            when 'removeLines' { return removeLines(quoteId, EsmHA_Offer.mapOf(input.get('lines'))); }
            when 'removeSites' { return removeSites(quoteId, EsmHA_Offer.mapOf(input.get('members'))); }
            when 'removeDiscount' { return removeDiscount(quoteId, EsmHA_Offer.mapOf(input.get('discount'))); }
            when 'restoreDiscount' { return restoreDiscount(quoteId, EsmHA_Offer.mapOf(input.get('removed'))); }
            when 'reprice' { return E.startReprice(quoteId); }
            when 'createGroup' { return createGroup(quoteId, str(input.get('name')), EsmHA_Offer.mapOf(input.get('members'))); }
            when 'removeGroup' { return removeGroup(quoteId, EsmHA_Offer.mapOf(input.get('group'))); }
            when 'applyTemplate' { return applyTemplate(quoteId, EsmHA_Offer.mapOf(input.get('template'))); }
            when 'removeTemplateLines' { return removeTemplateLines(quoteId, EsmHA_Offer.mapOf(input.get('applied'))); }
            when 'verifyLinesGone' { return verifyLinesGone(quoteId, EsmHA_Offer.mapOf(input.get('lines'))); }
            when 'verifySitesGone' { return verifySitesGone(quoteId, EsmHA_Offer.mapOf(input.get('members'))); }
            when 'verifyDiscountGone' { return verifyDiscountGone(quoteId, EsmHA_Offer.mapOf(input.get('discount'))); }
            when 'verifyReprice' { return verifyReprice(EsmHA_Offer.mapOf(input.get('started'))); }
            when 'verifyGroup' { return verifyGroup(quoteId, EsmHA_Offer.mapOf(input.get('group')), EsmHA_Offer.mapOf(input.get('members'))); }
            when 'verifyTemplate' { return verifyTemplate(quoteId, EsmHA_Offer.mapOf(input.get('applied'))); }
        }
        throw new EsmHarness.HarnessException('EsmHA_Manage has no operation ' + op);
    }

    /* ================================================================ find */

    Map<String, Object> findDiscount(String quoteId, String words) {
        List<vlocity_cmt__QuoteDiscount__c> all = [SELECT Id, Name, vlocity_cmt__ApprovalStatus__c FROM vlocity_cmt__QuoteDiscount__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE ORDER BY Name LIMIT 50];
        if (all.isEmpty()) return question('Fix', 'discount', 'This quote has no discounts to remove.', new List<Object>());
        List<vlocity_cmt__QuoteDiscount__c> hits = new List<vlocity_cmt__QuoteDiscount__c>();
        String w = words == null ? '' : words.trim().toLowerCase();
        for (vlocity_cmt__QuoteDiscount__c d : all) if (d.Name.toLowerCase() == w) hits = new List<vlocity_cmt__QuoteDiscount__c>{ d };
        if (hits.isEmpty() && String.isNotBlank(w)) for (vlocity_cmt__QuoteDiscount__c d : all) if (d.Name.toLowerCase().contains(w)) hits.add(d);
        if (hits.size() == 1 || all.size() == 1 && String.isBlank(w)) {
            vlocity_cmt__QuoteDiscount__c d = hits.isEmpty() ? all[0] : hits[0];
            return new Map<String, Object>{ 'id' => d.Id, 'name' => d.Name, 'approval' => d.vlocity_cmt__ApprovalStatus__c, 'label' => d.Name };
        }
        List<Object> options = new List<Object>();
        for (vlocity_cmt__QuoteDiscount__c d : hits.isEmpty() ? all : hits)
            options.add(new Map<String, Object>{ 'label' => d.Name, 'value' => d.Name, 'detail' => d.vlocity_cmt__ApprovalStatus__c == null ? 'on the quote' : 'approval: ' + d.vlocity_cmt__ApprovalStatus__c });
        return question('Clarify', 'discount', String.isBlank(w) ? 'Which discount should go?' : 'Which discount do you mean by "' + words + '"?', options);
    }

    Map<String, Object> findTemplate(String quoteId, String words) {
        List<Map<String, Object>> found = E.templates(quoteId, words);
        Map<String, Object> t = null;
        for (Map<String, Object> x : found) if (String.valueOf(x.get('name')).equalsIgnoreCase(words == null ? '' : words.trim())) t = x;
        if (t == null && found.size() == 1) t = found[0];
        if (t != null) {
            List<String> products = new List<String>();
            if (t.get('products') instanceof List<Object>) for (Object p : (List<Object>) t.get('products')) products.add(String.valueOf(((Map<String, Object>) p).get('name')));
            return new Map<String, Object>{ 'id' => t.get('id'), 'name' => t.get('name'), 'products' => products, 'label' => String.valueOf(t.get('name')) };
        }
        List<Object> options = new List<Object>();
        Set<String> seen = new Set<String>();
        for (Map<String, Object> x : (found.isEmpty() ? E.templates(quoteId, null) : found)) if (seen.add(String.valueOf(x.get('name')))) options.add(new Map<String, Object>{ 'label' => x.get('name'), 'value' => x.get('name'), 'detail' => x.get('category') });
        if (options.size() > 8) { List<Object> top = new List<Object>(); for (Integer i = 0; i < 8; i++) top.add(options[i]); options = top; }
        return question(options.isEmpty() ? 'Fix' : 'Clarify', 'template', options.isEmpty() ? 'No approved cart templates fit this quote\'s price list.'
            : (String.isBlank(words) ? 'Which cart template?' : 'Which cart template do you mean by "' + words + '"?'), options);
    }

    /** The offer's root lines on the quote; at some sites when given (lines on those sites or on their groups). */
    Map<String, Object> findLines(String quoteId, Map<String, Object> offer, Map<String, Object> sites) {
        Id productId = (Id) String.valueOf(offer.get('id'));
        List<String> memberIds = EsmHA_Offer.strs(sites.get('memberIds')), groupIds = EsmHA_Offer.strs(sites.get('groupIds'));
        Boolean scoped = !memberIds.isEmpty() || !groupIds.isEmpty();
        List<QuoteLineItem> ls = scoped
            ? [SELECT Id, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null
               AND (vlocity_cmt__QuoteMemberId__c IN :memberIds OR vlocity_cmt__QuoteGroupId__c IN :groupIds) WITH USER_MODE LIMIT 2000]
            : [SELECT Id, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE LIMIT 2000];
        if (ls.isEmpty()) return question('Fix', 'offer', String.valueOf(offer.get('name')) + (scoped ? ' is not on those sites.' : ' is not on this quote.'), new List<Object>());
        if (ls.size() > MAX_REMOVE) return question('Restructure', 'sites', ls.size() + ' lines is more than ' + MAX_REMOVE + ' at once. Which sites first?', new List<Object>());
        List<String> ids = new List<String>(); Decimal rec = 0, one = 0;
        for (QuoteLineItem l : ls) { ids.add(l.Id); rec += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); one += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c); }
        return new Map<String, Object>{ 'rootIds' => ids, 'offer' => offer.get('name'), 'productId' => productId, 'recurring' => rec, 'oneTime' => one,
            'where' => scoped ? str(sites.get('label')) : 'the whole quote', 'label' => ls.size() + ' ' + offer.get('name') + ' line' + (ls.size() == 1 ? '' : 's') };
    }

    /** The sites behind a scope (groups expanded), with the lines that are on them. */
    Map<String, Object> findMembers(String quoteId, Map<String, Object> sites) {
        List<String> memberIds = EsmHA_Offer.strs(sites.get('memberIds')), groupIds = EsmHA_Offer.strs(sites.get('groupIds'));
        Set<String> ids = new Set<String>(memberIds);
        if (!groupIds.isEmpty()) for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c IN :groupIds WITH USER_MODE LIMIT 5000]) ids.add(m.Id);
        if (ids.isEmpty()) return question('Restructure', 'sites', 'Which sites?', new List<Object>());
        if (ids.size() > MAX_REMOVE) return question('Restructure', 'sites', ids.size() + ' sites is more than ' + MAX_REMOVE + ' at once. Which sites first?', new List<Object>());
        Decimal rec = 0, one = 0; Integer lines = 0;
        for (QuoteLineItem l : [SELECT vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c IN :ids WITH USER_MODE LIMIT 5000]) {
            lines++; rec += nz(l.vlocity_cmt__EffectiveRecurringTotal__c); one += nz(l.vlocity_cmt__EffectiveOneTimeTotal__c);
        }
        // sites in a quote group get the group's offers from its shared line; ESM takes them off it (seen on ESM: 3 sites at €495 became
        // 2 sites, €990), so the line's price per site times the sites leaving is part of the change
        Map<Id, Integer> leaving = new Map<Id, Integer>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE])
            leaving.put(m.vlocity_cmt__QuoteGroupId__c, (leaving.containsKey(m.vlocity_cmt__QuoteGroupId__c) ? leaving.get(m.vlocity_cmt__QuoteGroupId__c) : 0) + 1);
        List<Object> groupEffects = new List<Object>();
        if (!leaving.isEmpty())
            for (QuoteLineItem l : [SELECT Product2.Name, Quantity, vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c
                                    FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :leaving.keySet() WITH USER_MODE LIMIT 500]) {
                Decimal q = l.Quantity == null || l.Quantity == 0 ? 1 : l.Quantity; Integer k = leaving.get(l.vlocity_cmt__QuoteGroupId__c);
                Decimal r = nz(l.vlocity_cmt__EffectiveRecurringTotal__c) / q * k, o = nz(l.vlocity_cmt__EffectiveOneTimeTotal__c) / q * k;
                rec += r; one += o;
                Integer before = l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c == null ? Integer.valueOf(q) : Integer.valueOf(l.vlocity_cmt__QuoteGroupId__r.vlocity_cmt__MemberCount__c);
                groupEffects.add(l.vlocity_cmt__QuoteGroupId__r.Name + ': ' + l.Product2.Name + ' goes from ' + before + ' to ' + Math.max(before - k, 0) + ' site' + (before - k == 1 ? '' : 's')
                    + ' (' + EsmHarnessSettings.money(-r.setScale(2)) + ' a month' + (o != 0 ? ', ' + EsmHarnessSettings.money(-o.setScale(2)) + ' one-time' : '') + ')');
            }
        return new Map<String, Object>{ 'memberIds' => new List<String>(ids), 'count' => ids.size(), 'lines' => lines, 'recurring' => rec, 'oneTime' => one, 'groupEffects' => groupEffects,
            'where' => str(sites.get('label')), 'label' => ids.size() + ' site' + (ids.size() == 1 ? '' : 's') };
    }

    /* ================================================================ preview */

    Map<String, Object> removeLinesPreview(String quoteId, Map<String, Object> lines) {
        Integer n = EsmHA_Offer.strs(lines.get('rootIds')).size();
        Map<String, Object> out = money(quoteId, -nz(dec(lines.get('recurring'))), -nz(dec(lines.get('oneTime'))));
        out.putAll(new Map<String, Object>{ 'kind' => 'removeLines', 'title' => 'Remove ' + n + ' ' + lines.get('offer') + ' line' + (n == 1 ? '' : 's'),
            'facts' => new List<Object>{ 'ESM removes ' + n + ' ' + lines.get('offer') + ' line' + (n == 1 ? '' : 's') + ' from ' + lines.get('where') + ', with their promotions',
                'The sites stay on the quote', 'This cannot be undone: adding the offer again prices it afresh' } });
        return out;
    }

    Map<String, Object> removeSitesPreview(String quoteId, Map<String, Object> members) {
        Integer n = Integer.valueOf(members.get('count')), lines = Integer.valueOf(members.get('lines'));
        Map<String, Object> out = money(quoteId, -nz(dec(members.get('recurring'))), -nz(dec(members.get('oneTime'))));
        List<Object> effects = members.get('groupEffects') instanceof List<Object> ? (List<Object>) members.get('groupEffects') : new List<Object>();
        List<Object> facts = new List<Object>{ 'ESM removes ' + n + ' site' + (n == 1 ? '' : 's') + (String.isBlank(str(members.get('where'))) || str(members.get('where')).startsWith('Sites') ? '' : ' (' + members.get('where') + ')') };
        if (lines > 0) facts.add('with the ' + lines + ' offer' + (lines == 1 ? '' : 's') + ' of ' + (n == 1 ? 'its' : 'their') + ' own and their components');
        facts.addAll(effects);
        if (lines == 0 && effects.isEmpty()) facts.add('No offers are on ' + (n == 1 ? 'it' : 'them'));
        facts.add('This cannot be undone: the sites would have to be added and quoted again');
        out.putAll(new Map<String, Object>{ 'kind' => 'removeSites', 'locations' => n, 'title' => 'Remove ' + n + ' site' + (n == 1 ? '' : 's') + ' from the quote',
            'facts' => facts });
        return out;
    }

    Map<String, Object> removeDiscountPreview(String quoteId, Map<String, Object> d) {
        String approval = str(d.get('approval'));
        Map<String, Object> out = money(quoteId, null, null);
        out.putAll(new Map<String, Object>{ 'kind' => 'removeDiscount', 'title' => 'Remove the discount ' + d.get('name'),
            'facts' => new List<Object>{ 'ESM removes ' + d.get('name') + ' and reprices the quote',
                approval == 'Pending' || approval == 'Submitted' ? 'Its approval request is recalled, so nothing is left with the approver' : 'Prices go back to what they were without it',
                'Undo creates the same discount again (it goes to approval again if it needs it)' } });
        return out;
    }

    Map<String, Object> repricePreview(String quoteId) {
        Integer roots = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE];
        Map<String, Object> out = money(quoteId, null, null);
        out.putAll(new Map<String, Object>{ 'kind' => 'reprice', 'title' => 'Reprice the quote',
            'facts' => new List<Object>{ 'ESM prices all ' + roots + ' lines again with today\'s price list, promotions and discounts',
                roots > 20 ? 'Over 20 lines, ESM prices them in the background; you can close the screen' : 'Done at once', 'Nothing else on the quote changes' } });
        return out;
    }

    Map<String, Object> groupPreview(String quoteId, String name, Map<String, Object> members) {
        Integer n = Integer.valueOf(members.get('count'));
        Integer same = [SELECT COUNT() FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name WITH USER_MODE];
        if (same > 0) throw new EsmHarness.HarnessException('This quote already has a group called "' + name + '". Choose another name.');
        // a site is in one quote group: sites taken from a group whose line carries an offer leave that offer behind, and ESM keeps
        // pricing the old group's line for its earlier number of sites (seen on ESM: the count and the price stay as they were)
        List<String> ids = EsmHA_Offer.strs(members.get('memberIds'));
        Map<Id, Integer> leaving = new Map<Id, Integer>(); Map<Id, String> gName = new Map<Id, String>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE]) {
            leaving.put(m.vlocity_cmt__QuoteGroupId__c, (leaving.containsKey(m.vlocity_cmt__QuoteGroupId__c) ? leaving.get(m.vlocity_cmt__QuoteGroupId__c) : 0) + 1);
            gName.put(m.vlocity_cmt__QuoteGroupId__c, m.vlocity_cmt__QuoteGroupId__r.Name);
        }
        List<Object> facts = new List<Object>{ 'ESM creates the group and moves ' + n + ' site' + (n == 1 ? '' : 's') + ' into it' + (String.isBlank(str(members.get('where'))) || str(members.get('where')).startsWith('Sites') ? '' : ' (' + members.get('where') + ')') };
        Boolean priced = false;
        if (!leaving.isEmpty()) {
            Map<Id, Set<String>> offers = new Map<Id, Set<String>>();
            for (QuoteLineItem l : [SELECT vlocity_cmt__QuoteGroupId__c, Product2.Name FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteGroupId__c IN :leaving.keySet() WITH USER_MODE]) {
                if (!offers.containsKey(l.vlocity_cmt__QuoteGroupId__c)) offers.put(l.vlocity_cmt__QuoteGroupId__c, new Set<String>());
                offers.get(l.vlocity_cmt__QuoteGroupId__c).add(l.Product2.Name);
            }
            for (Id g : leaving.keySet()) {
                Integer k = leaving.get(g);
                if (offers.containsKey(g)) { priced = true;
                    facts.add(k + ' of them leave ' + gName.get(g) + ' and its ' + String.join(new List<String>(offers.get(g)), ', ') + ': they no longer get it from that group\'s line, and ESM keeps pricing that line for the sites it had before. Add the offer to the new group, or keep these sites where they are.'); }
                else facts.add(k + ' of them leave ' + gName.get(g));
            }
        }
        facts.add(priced ? 'Prices on the quote do not change until the lines are changed' : 'Sites keep their own lines; prices do not change');
        facts.add('Undo removes the group and puts the sites back in their previous groups');
        Map<String, Object> out = new Map<String, Object>{ 'kind' => 'group', 'locations' => n, 'title' => 'New quote group "' + name + '"', 'facts' => facts };
        if (priced) out.put('warning', 'These sites leave a group that carries an offer: the offer stays on the old group\'s line, priced as before.');
        return out;
    }

    Map<String, Object> templatePreview(String quoteId, Map<String, Object> t) {
        List<String> products = EsmHA_Offer.strs(t.get('products'));
        Map<String, Object> out = money(quoteId, null, null);
        out.putAll(new Map<String, Object>{ 'kind' => 'template', 'title' => 'Apply the cart template ' + t.get('name'),
            'facts' => new List<Object>{ 'ESM adds ' + (products.isEmpty() ? 'the template\'s offers' : String.join(products, ', ')) + ' with the template\'s settings',
                'ESM checks the configuration, then prices the new lines', 'Undo removes the lines the template added' } });
        return out;
    }

    /* ================================================================ apply and undo */

    Map<String, Object> removeLines(String quoteId, Map<String, Object> lines) {
        List<String> ids = EsmHA_Offer.strs(lines.get('rootIds'));
        E.deleteLines(quoteId, ids);
        return new Map<String, Object>{ 'removed' => ids.size() };
    }

    Map<String, Object> removeSites(String quoteId, Map<String, Object> members) {
        List<String> ids = EsmHA_Offer.strs(members.get('memberIds'));
        E.deleteMembers(quoteId, ids, true);
        return new Map<String, Object>{ 'removed' => ids.size() };
    }

    /** Keeps the discount's definition so undo can create it again. */
    Map<String, Object> removeDiscount(String quoteId, Map<String, Object> d) {
        Map<String, Object> out = E.removeDiscount(quoteId, String.valueOf(d.get('id')));
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'definition' => out.get('removed'), 'name' => d.get('name') };
    }

    Map<String, Object> restoreDiscount(String quoteId, Map<String, Object> removed) {
        Map<String, Object> def = EsmHA_Offer.mapOf(removed.get('definition'));
        if (def.isEmpty()) return new Map<String, Object>{ 'restored' => false };
        Map<String, Object> b = new Map<String, Object>(def);
        b.put('cartId', quoteId);
        E.addDiscount(b);
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'restored' => true };
    }

    /** Remembers each site's previous group, so undo can put the sites back where they were. */
    Map<String, Object> createGroup(String quoteId, String name, Map<String, Object> members) {
        List<String> ids = EsmHA_Offer.strs(members.get('memberIds'));
        Map<String, Object> previous = new Map<String, Object>();
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids AND vlocity_cmt__QuoteGroupId__c != null WITH USER_MODE]) {
            String g = m.vlocity_cmt__QuoteGroupId__c;
            if (!previous.containsKey(g)) previous.put(g, new List<Object>());
            ((List<Object>) previous.get(g)).add(m.Id);
        }
        E.createGroup(quoteId, name, ids);
        List<vlocity_cmt__QuoteGroup__c> g = [SELECT Id FROM vlocity_cmt__QuoteGroup__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND Name = :name WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        return new Map<String, Object>{ 'groupId' => g.isEmpty() ? null : g[0].Id, 'name' => name, 'previous' => previous };
    }

    Map<String, Object> removeGroup(String quoteId, Map<String, Object> g) {
        if (g.get('groupId') == null) return new Map<String, Object>{ 'removed' => false };
        E.removeGroup(quoteId, String.valueOf(g.get('groupId')));
        Map<String, Object> previous = EsmHA_Offer.mapOf(g.get('previous'));
        for (String old : previous.keySet()) E.addToGroup(quoteId, old, EsmHA_Offer.strs(previous.get(old)));
        return new Map<String, Object>{ 'removed' => true, 'restoredGroups' => previous.size() };
    }

    Map<String, Object> applyTemplate(String quoteId, Map<String, Object> t) {
        Map<String, Object> r = E.applyTemplate(quoteId, String.valueOf(t.get('id')));
        if (r.get('success') != true) throw new EsmHarness.HarnessException('ESM could not apply the template: ' + String.join(EsmHA_Offer.strs(r.get('messages')), '; ').left(300));
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'addedRootLineIds' => r.get('addedRootLineIds'), 'name' => t.get('name') };
    }

    Map<String, Object> removeTemplateLines(String quoteId, Map<String, Object> applied) {
        List<String> ids = EsmHA_Offer.strs(applied.get('addedRootLineIds'));
        if (!ids.isEmpty()) E.deleteLines(quoteId, ids);
        return new Map<String, Object>{ 'removed' => ids.size() };
    }

    /* ================================================================ verify */

    // ESM removes lines and sites in the background: "on its way" counts as done when ESM accepted the job
    Map<String, Object> verifyLinesGone(String quoteId, Map<String, Object> lines) {
        List<String> ids = EsmHA_Offer.strs(lines.get('rootIds'));
        Integer left = [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :ids WITH USER_MODE];
        return new Map<String, Object>{ 'ok' => true, 'details' => left == 0 ? (ids.size() == 1 ? 'The line is gone' : 'All ' + ids.size() + ' lines are gone') : 'ESM is removing them in the background: ' + (ids.size() - left) + ' of ' + ids.size() + ' gone so far' };
    }

    Map<String, Object> verifySitesGone(String quoteId, Map<String, Object> members) {
        List<String> ids = EsmHA_Offer.strs(members.get('memberIds'));
        Integer left = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids WITH USER_MODE];
        return new Map<String, Object>{ 'ok' => true, 'details' => left == 0 ? (ids.size() == 1 ? 'The site is gone' : 'All ' + ids.size() + ' sites are gone') : 'ESM is removing them in the background: ' + (ids.size() - left) + ' of ' + ids.size() + ' gone so far' };
    }

    Map<String, Object> verifyDiscountGone(String quoteId, Map<String, Object> d) {
        String id = String.valueOf(d.get('id'));
        Boolean gone = [SELECT COUNT() FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :id WITH USER_MODE] == 0;
        return new Map<String, Object>{ 'ok' => gone, 'details' => gone ? d.get('name') + ' is no longer on the quote' : d.get('name') + ' is still on the quote' };
    }

    Map<String, Object> verifyReprice(Map<String, Object> started) {
        if (started.get('done') == true) return new Map<String, Object>{ 'ok' => true, 'details' => 'ESM priced ' + started.get('priced') + ' of ' + started.get('total') + ' lines' };
        Map<String, Object> st = E.repriceStatus(String.valueOf(started.get('jobId')));
        Boolean failed = st.get('done') == true && st.get('status') != 'Success';
        return new Map<String, Object>{ 'ok' => !failed, 'details' => failed ? 'ESM pricing stopped: ' + st.get('message')
            : 'ESM is pricing in the background: ' + st.get('priced') + ' of ' + st.get('total') + ' lines so far' };
    }

    Map<String, Object> verifyGroup(String quoteId, Map<String, Object> g, Map<String, Object> members) {
        String id = g.get('groupId') == null ? null : String.valueOf(g.get('groupId'));
        Integer inGroup = id == null ? 0 : [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c = :id WITH USER_MODE];
        Integer want = Integer.valueOf(members.get('count'));
        return new Map<String, Object>{ 'ok' => id != null && inGroup >= want, 'details' => id == null ? 'The group was not found' : inGroup + ' of ' + want + ' sites are in "' + g.get('name') + '"' };
    }

    Map<String, Object> verifyTemplate(String quoteId, Map<String, Object> applied) {
        List<String> ids = EsmHA_Offer.strs(applied.get('addedRootLineIds'));
        return new Map<String, Object>{ 'ok' => !ids.isEmpty(), 'details' => ids.isEmpty() ? 'ESM added no lines' : 'ESM added ' + ids.size() + ' line' + (ids.size() == 1 ? '' : 's') + ' from ' + applied.get('name') };
    }

    /* ================================================================ helpers */

    /** The quote's monthly and one-time totals now and after the change (from the root lines ESM priced). */
    static Map<String, Object> money(String quoteId, Decimal recDelta, Decimal oneDelta) {
        Decimal rec = 0, one = 0;
        for (AggregateResult ar : [SELECT SUM(vlocity_cmt__EffectiveRecurringTotal__c) r, SUM(vlocity_cmt__EffectiveOneTimeTotal__c) o FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null WITH USER_MODE]) {
            rec = nz((Decimal) ar.get('r')); one = nz((Decimal) ar.get('o'));
        }
        if (recDelta == null) return new Map<String, Object>{ 'currentMonthly' => rec };
        return new Map<String, Object>{ 'monthlyBefore' => rec, 'monthlyAfter' => rec + recDelta, 'oneTimeBefore' => one, 'oneTimeAfter' => one + nz(oneDelta) };
    }

    static Map<String, Object> question(String kind, String input, String prompt, List<Object> options) {
        Map<String, Object> q = new Map<String, Object>{ 'kind' => kind, 'input' => input, 'prompt' => prompt, 'options' => options };
        if (!options.isEmpty()) q.put('suggested', ((Map<String, Object>) options[0]).get('value'));
        return new Map<String, Object>{ 'questions' => new List<Object>{ q } };
    }
    static Decimal nz(Decimal d) { return d == null ? 0 : d; }
    static Decimal dec(Object o) { return EsmHarness.toDecimal(o); }
    static String str(Object o) { return o == null ? null : String.valueOf(o); }
}
