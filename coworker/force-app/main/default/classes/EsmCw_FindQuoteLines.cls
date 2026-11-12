/**
 * Coworker action (read only): which offers are already on the quote and where (quote group lines and lines per location),
 * with the monthly and one-time price per location including the offer's items, as the Summary tab shows them.
 */
public with sharing class EsmCw_FindQuoteLines {
    public class Input {
        @InvocableVariable(required=true description='The request id from the [request ...] tag.') public String requestId;
        @InvocableVariable(description='Offer name or words, for example BT Net Managed. Empty for every offer on the quote.') public String offerName;
        @InvocableVariable(description='Quote group or location name to narrow the lines, for example Regional offices. Empty when not given.') public String groupOrSite;
        @InvocableVariable(description='True when the user asks about the locations selected or found earlier ("these", "those sites").') public Boolean forTheseLocations;
    }
    public class Output {
        @InvocableVariable(description='The offers on the quote and where, one per line, or that the offer is not on the quote.') public String lines;
    }

    @InvocableMethod(label='ESM Coworker: Find Quote Lines' description='Lists which offers are on the quote and where, with prices per location as the Summary tab shows them.')
    public static List<Output> run(List<Input> inputs) {
        List<Output> outs = new List<Output>();
        for (Input i : inputs) {
            Output o = new Output();
            try { o.lines = find(i); } catch (Exception e) { o.lines = 'Could not read the quote lines: ' + e.getMessage(); }
            outs.add(o);
        }
        return outs;
    }

    class Agg {
        String offer, place; Boolean isGroup; Integer locations = 0; Decimal recMin, recMax, otMin, otMax, recTotal = 0, otTotal = 0;
        void price(Decimal rec, Decimal ot, Integer n) {
            rec = rec == null ? 0 : rec; ot = ot == null ? 0 : ot;
            recMin = recMin == null || rec < recMin ? rec : recMin; recMax = recMax == null || rec > recMax ? rec : recMax;
            otMin = otMin == null || ot < otMin ? ot : otMin; otMax = otMax == null || ot > otMax ? ot : otMax;
            recTotal += rec * n; otTotal += ot * n;
        }
        String text() {
            return offer + ' · ' + (isGroup ? place + ' (one quote group line for ' + locations + ' location' + (locations == 1 ? '' : 's') + ')'
                : locations + ' location' + (locations == 1 ? '' : 's') + ' with their own line' + (place == null ? ' (not in a group)' : ' in ' + place))
                + ' · ' + range(recMin, recMax) + ' a month and ' + range(otMin, otMax) + ' one-time per location, with its items'
                + ' · ' + EsmCoworkerStore.money(recTotal) + ' a month and ' + EsmCoworkerStore.money(otTotal) + ' one-time in total';
        }
    }
    static String range(Decimal a, Decimal b) { return a == b ? EsmCoworkerStore.money(a) : EsmCoworkerStore.money(a) + ' to ' + EsmCoworkerStore.money(b); }

    static String find(Input i) {
        ESM_Coworker_Request__c r = EsmCoworkerStore.load(i.requestId);
        String quoteId = r.Quote__c;
        EsmCoworkerStore.status(r.Id, 'Reading the quote lines…');
        String offer = String.isBlank(i.offerName) ? null : i.offerName.trim();
        String place = String.isBlank(i.groupOrSite) ? null : i.groupOrSite.trim();

        // locations the user means ("these"): the selection, else what was found earlier
        Set<Id> scopeMembers, scopeGroups;
        if (i.forTheseLocations == true) {
            Map<String, List<String>> sc = EsmCoworkerStore.scope(EsmCoworkerStore.context(r));
            scopeMembers = new Set<Id>(); scopeGroups = new Set<Id>();
            for (String s : sc.get('memberIds')) scopeMembers.add(s);
            for (String s : sc.get('groupIds')) scopeGroups.add(s);
            if (!scopeGroups.isEmpty()) for (vlocity_cmt__QuoteMember__c m : [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteGroupId__c IN :scopeGroups]) scopeMembers.add(m.Id);
            if (!scopeMembers.isEmpty()) for (vlocity_cmt__QuoteMember__c m : [SELECT vlocity_cmt__QuoteGroupId__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :scopeMembers AND vlocity_cmt__QuoteGroupId__c != null]) scopeGroups.add(m.vlocity_cmt__QuoteGroupId__c);
            if (scopeMembers.isEmpty()) { scopeMembers = null; scopeGroups = null; }
        }

        Map<Id, Integer> groupSize = new Map<Id, Integer>();
        for (AggregateResult a : [SELECT vlocity_cmt__QuoteGroupId__c g, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__QuoteGroupId__c != null GROUP BY vlocity_cmt__QuoteGroupId__c])
            groupSize.put((Id) a.get('g'), (Integer) a.get('n'));

        Map<String, Agg> aggs = new Map<String, Agg>();
        Set<String> offersOnQuote = new Set<String>();
        Integer scanned = 0;
        for (QuoteLineItem l : [SELECT Product2.Name, vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteGroupId__r.Name, vlocity_cmt__QuoteMemberId__c,
                                       vlocity_cmt__QuoteMemberId__r.Name, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__QuoteGroupId__c, vlocity_cmt__QuoteMemberId__r.vlocity_cmt__QuoteGroupId__r.Name,
                                       vlocity_cmt__EffectiveRecurringTotal__c, vlocity_cmt__EffectiveOneTimeTotal__c
                                FROM QuoteLineItem WHERE QuoteId = :quoteId AND vlocity_cmt__ParentItemId__c = null ORDER BY vlocity_cmt__LineNumber__c LIMIT 20000]) {
            scanned++;
            String name = l.Product2.Name;
            offersOnQuote.add(name);
            if (offer != null && !name.containsIgnoreCase(offer)) continue;
            Boolean isGroup = l.vlocity_cmt__QuoteGroupId__c != null;
            String groupName = isGroup ? l.vlocity_cmt__QuoteGroupId__r.Name : l.vlocity_cmt__QuoteMemberId__r?.vlocity_cmt__QuoteGroupId__r?.Name;
            String site = l.vlocity_cmt__QuoteMemberId__r?.Name;
            if (place != null && !(groupName != null && groupName.containsIgnoreCase(place)) && !(site != null && site.containsIgnoreCase(place))) continue;
            if (scopeMembers != null) {
                if (isGroup && !scopeGroups.contains(l.vlocity_cmt__QuoteGroupId__c)) continue;
                if (!isGroup && (l.vlocity_cmt__QuoteMemberId__c == null || !scopeMembers.contains(l.vlocity_cmt__QuoteMemberId__c))) continue;
            }
            String key = name + '|' + isGroup + '|' + groupName;
            Agg a = aggs.get(key);
            if (a == null) { a = new Agg(); a.offer = name; a.place = groupName; a.isGroup = isGroup; aggs.put(key, a); }
            Integer n = isGroup ? (groupSize.containsKey(l.vlocity_cmt__QuoteGroupId__c) ? groupSize.get(l.vlocity_cmt__QuoteGroupId__c) : 0) : 1;
            a.locations += n;
            a.price(l.vlocity_cmt__EffectiveRecurringTotal__c, l.vlocity_cmt__EffectiveOneTimeTotal__c, n);
        }

        String scopeText = scopeMembers == null ? '' : ' for the ' + scopeMembers.size() + ' location' + (scopeMembers.size() == 1 ? '' : 's') + ' the user means';
        if (aggs.isEmpty()) {
            EsmCoworkerStore.status(r.Id, null);
            if (scanned == 0) return 'There are no lines on this quote yet.';
            List<String> onQuote = new List<String>(offersOnQuote); onQuote.sort();
            return (offer == null ? 'No lines' : offer + ' is not on this quote') + (place == null ? '' : ' at "' + place + '"') + scopeText + '. Offers on the quote: ' + String.join(onQuote, ', ') + '.';
        }
        List<String> out = new List<String>();
        if (scopeText != '') out.add('Lines' + scopeText + ' (a quote group line covers every location of its group):');
        for (Agg a : aggs.values()) { out.add(a.text()); if (out.size() >= 15) { out.add('… and more; the Summary tab lists them all.'); break; } }
        EsmCoworkerStore.status(r.Id, null);
        return String.join(out, '\n');
    }
}