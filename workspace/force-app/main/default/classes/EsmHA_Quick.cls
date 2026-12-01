/**
 * Harness adapter: quick add, for the simple deal without a site list (Ivelin's and Ankit's "save to quote with defaults").
 * The seller names an offer; the working cart stays out of sight. ESM's data model keeps every line on a site, so a quote with no
 * sites gets one, the customer's main address, when the change is applied (undo removes it again). Settings the seller did not give
 * are filled in: the offer's defaults, and for a required setting without a default the first value ESM allows, said in the card.
 *   site     (ground)  where it goes: the quote's only site, or the customer's main address (added on apply), or a question
 *   settings (ground)  what was asked plus the values picked for required settings, each said
 *   prepare  (try)     ESM builds and prices the offer in a working cart
 *   apply              the main site is added when needed, then ESM copies the cart to it
 *   undo               ESM removes the lines; the site added for it is removed
 *   verify / discard   read back; the working cart is removed through ESM
 */
public with sharing class EsmHA_Quick implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }
    public static final String MAIN_SITE = 'Main site';

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (String.isBlank(quoteId)) throw new EsmHarness.HarnessException('Open the quote to add it to, or ask for a new quote.');
        if (op == 'site') return site(quoteId, input);
        if (op == 'settings') return settings(input);
        if (op == 'prepare') return prepare(quoteId, input);
        if (op == 'apply') return apply(quoteId, input);
        if (op == 'undo') return undo(quoteId, input);
        if (op == 'verify') return new EsmHA_Offer().run('verify', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => appliedCart(input) }, null);
        if (op == 'discard') return new EsmHA_Offer().run('discard', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => input.get('cart') }, null);
        throw new EsmHarness.HarnessException('EsmHA_Quick has no operation ' + op);
    }

    /** Where the offer goes without a site list. */
    Map<String, Object> site(String quoteId, Map<String, Object> input) {
        List<vlocity_cmt__QuoteMember__c> ms = [SELECT Id, Name, vlocity_cmt__Title__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE ORDER BY CreatedDate LIMIT 3];
        if (ms.size() == 1) return new Map<String, Object>{ 'memberIds' => new List<Object>{ ms[0].Id }, 'groupIds' => new List<Object>(), 'locations' => 1, 'label' => (ms[0].vlocity_cmt__Title__c == null ? ms[0].Name : ms[0].vlocity_cmt__Title__c) };
        if (ms.size() > 1) return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'sites',
            'prompt' => 'This quote has several sites. Use Add an offer to sites to say which ones; quick add is for a quote without a site list.', 'options' => new List<Object>() } } };
        // no sites: the customer's main address becomes the one site when the change is applied
        Quote q = [SELECT Opportunity.Account.Name, Opportunity.Account.BillingStreet, Opportunity.Account.BillingCity, Opportunity.Account.BillingPostalCode, Opportunity.Account.BillingCountry,
                   Opportunity.Account.ShippingStreet, Opportunity.Account.ShippingCity, Opportunity.Account.ShippingPostalCode, Opportunity.Account.ShippingCountry FROM Quote WHERE Id = :quoteId WITH USER_MODE];
        Account a = q.Opportunity?.Account;
        String street = a == null ? null : (String.isNotBlank(a.BillingStreet) ? a.BillingStreet : a.ShippingStreet);
        String post = a == null ? null : (String.isNotBlank(a.BillingPostalCode) ? a.BillingPostalCode : a.ShippingPostalCode);
        String city = a == null ? null : (String.isNotBlank(a.BillingCity) ? a.BillingCity : a.ShippingCity);
        String country = a == null ? null : (String.isNotBlank(a.BillingCountry) ? a.BillingCountry : a.ShippingCountry);
        String given = str(input.get('address'));
        if (given != null) {   // "12 King Street, LS1 2HL, Leeds"
            List<String> p = given.split('\\s*,\\s*');
            street = p[0]; post = p.size() > 1 ? p[1] : null; city = p.size() > 2 ? p[2] : null;
        }
        if (String.isBlank(street) || String.isBlank(post))
            return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'address',
                'prompt' => (a == null ? 'The customer' : a.Name) + ' has no address on record. What is the site\'s address (street, postcode, town)?', 'options' => new List<Object>() } } };
        String addr = street.replace('\n', ' ') + ', ' + post + (String.isBlank(city) ? '' : ', ' + city);
        return new Map<String, Object>{ 'memberIds' => new List<Object>(), 'groupIds' => new List<Object>(), 'locations' => 1, 'label' => MAIN_SITE + ' (' + addr + ')',
            'mainSite' => new Map<String, Object>{ 'name' => MAIN_SITE, 'street' => street.replace('\n', ' '), 'postcode' => post, 'city' => city, 'country' => country }, 'address' => addr };
    }

    /** The settings asked for, plus a value for each required setting with no default (the first ESM allows), each said. */
    Map<String, Object> settings(Map<String, Object> input) {
        Map<String, Object> offer = EsmHA_Offer.mapOf(input.get('offer')), given = EsmHA_Offer.mapOf(input.get('settings'));
        Map<String, Object> chosen = EsmHA_Offer.mapOf(given.get('chosen')).clone(), labels = EsmHA_Offer.mapOf(given.get('labels')).clone();
        List<Object> picked = new List<Object>(), defaults = new List<Object>();
        if (offer.get('id') != null) for (EsmCwSettings.Setting s : E.settingsOf((Id) String.valueOf(offer.get('id')))) {
            if (chosen.containsKey(s.code) || s.values == null || s.values.isEmpty()) continue;
            if (String.isNotBlank(s.defaultValue)) { defaults.add(s.label + ' ' + s.defaultValue); continue; }
            chosen.put(s.code, s.values[0]); labels.put(s.code, s.label);
            picked.add(s.label + ' ' + s.values[0] + ' (of ' + String.join(s.values, ', ') + ')');
        }
        return new Map<String, Object>{ 'chosen' => chosen, 'labels' => labels, 'picked' => picked, 'defaults' => defaults, 'label' => given.get('label') };
    }

    Map<String, Object> prepare(String quoteId, Map<String, Object> input) {
        Map<String, Object> site = EsmHA_Offer.mapOf(input.get('site')), offer = EsmHA_Offer.mapOf(input.get('offer')), settings = EsmHA_Offer.mapOf(input.get('settings'));
        // the same working cart and pricing as Add an offer to sites, for the one site (or the one it will be)
        Map<String, Object> elig = new Map<String, Object>{ 'memberIds' => site.get('memberIds'), 'groupIds' => site.get('groupIds'), 'locations' => 1, 'ineligible' => 0 };
        if (site.get('mainSite') != null) elig.put('memberIds', new List<Object>{ 'pending' });
        Map<String, Object> cart = new EsmHA_Offer().run('prepare', new Map<String, Object>{ 'quoteId' => quoteId, 'offer' => offer, 'sites' => site, 'eligible' => elig,
            'settings' => settings, 'promotion' => input.get('promotion') }, null);
        if (site.get('mainSite') != null) { cart.put('memberIds', new List<Object>()); cart.put('mainSite', site.get('mainSite')); }
        List<Object> facts = cart.get('facts') instanceof List<Object> ? (List<Object>) cart.get('facts') : new List<Object>();
        if (site.get('mainSite') != null) facts.add('The quote has no sites: the customer\'s address, ' + site.get('address') + ', is added as its one site when you apply (Undo removes it)');
        List<Object> picked = settings.get('picked') instanceof List<Object> ? (List<Object>) settings.get('picked') : new List<Object>();
        if (!picked.isEmpty()) facts.add('Picked for you, as nothing was said: ' + String.join(toStrings(picked), '; ') + '. Change it on the card or in the Simple view');
        List<Object> defs = settings.get('defaults') instanceof List<Object> ? (List<Object>) settings.get('defaults') : new List<Object>();
        if (!defs.isEmpty()) facts.add('ESM defaults: ' + String.join(toStrings(defs), ', '));
        facts.add('No working cart to open: ESM builds and prices it out of sight');
        // a product normally designed by the specialist team: say so, with the way to hand it over
        if (Pattern.matches('(?i).*(sd-?wan|ip ?vpn|mpls|sase|managed wan).*', String.valueOf(offer.get('name'))))
            facts.add(offer.get('name') + ' is usually designed by the specialist team: ask "hand this quote over to a specialist" to pass it to them');
        cart.put('facts', facts);
        cart.put('title', 'Quick add ' + offer.get('name') + ' · ' + (site.get('mainSite') != null ? 'the customer\'s main site' : String.valueOf(site.get('label'))));
        cart.put('quick', true);
        return cart;
    }

    Map<String, Object> apply(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart')).clone();
        String added = null;
        if (cart.get('mainSite') != null) {
            // a site may have been added meanwhile (another quick add): use it rather than add a second
            List<vlocity_cmt__QuoteMember__c> now = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE LIMIT 2];
            if (now.size() == 1) cart.put('memberIds', new List<Object>{ now[0].Id });
            else if (now.isEmpty()) {
                E.addMembers(quoteId, new List<Object>{ cart.get('mainSite') });
                List<vlocity_cmt__QuoteMember__c> made = [SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND (Name = :MAIN_SITE OR vlocity_cmt__Title__c = :MAIN_SITE) WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
                if (made.isEmpty()) throw new EsmHarness.HarnessException('ESM did not add the customer\'s main site.');
                added = made[0].Id;
                cart.put('memberIds', new List<Object>{ added });
            } else throw new EsmHarness.HarnessException('The quote has sites now: use Add an offer to sites to say which.');
        }
        Map<String, Object> out = new EsmHA_Offer().run('apply', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => cart }, null);
        out.put('memberIds', cart.get('memberIds'));
        out.put('addedSite', added);
        return out;
    }

    Map<String, Object> undo(String quoteId, Map<String, Object> input) {
        Map<String, Object> applied = EsmHA_Offer.mapOf(input.get('applied'));
        Map<String, Object> r = new EsmHA_Offer().run('removeLines', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => input.get('cart'), 'applied' => applied }, null);
        String added = str(applied.get('addedSite'));
        if (added != null) { E.deleteMembers(quoteId, new List<String>{ added }, true); r.put('siteRemoved', true); }
        return r;
    }

    /** The cart as applied: the site it went to (the main site, once added). */
    static Map<String, Object> appliedCart(Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart')).clone(), applied = EsmHA_Offer.mapOf(input.get('applied'));
        if (applied.get('memberIds') != null) cart.put('memberIds', applied.get('memberIds'));
        return cart;
    }
    static List<String> toStrings(List<Object> xs) { List<String> o = new List<String>(); for (Object x : xs) o.add(String.valueOf(x)); return o; }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
