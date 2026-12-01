/**
 * Harness adapter: quick add, for the simple deal without a site list (Ivelin's and Ankit's "save to quote with defaults").
 * The seller names an offer; the working cart stays out of sight. As in the native ESM app, a product can go on the Enterprise Quote
 * itself, with no site: ESM's own copy, given no sites and no groups. Settings the seller did not give are filled in: the offer's
 * defaults, and for a required setting without a default the first value ESM allows, said in the card.
 *   site     (ground)  where it goes: the quote itself (no sites, or asked), its only site, or a question
 *   settings (ground)  what was asked plus the values picked for required settings, each said
 *   prepare  (try)     ESM builds and prices the offer in a working cart
 *   apply              ESM copies the cart to the quote (or the site)
 *   undo               ESM removes the lines it added
 *   verify / discard   read back; the working cart is removed through ESM
 */
public with sharing class EsmHA_Quick implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (String.isBlank(quoteId)) throw new EsmHarness.HarnessException('Open the quote to add it to, or ask for a new quote.');
        if (op == 'site') return site(quoteId, input);
        if (op == 'settings') return settings(input);
        if (op == 'prepare') return prepare(quoteId, input);
        if (op == 'apply') return apply(quoteId, input);
        if (op == 'undo') return undo(quoteId, input);
        if (op == 'verify') return verify(quoteId, input);
        if (op == 'discard') return new EsmHA_Offer().run('discard', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => input.get('cart') }, null);
        throw new EsmHarness.HarnessException('EsmHA_Quick has no operation ' + op);
    }

    /** Where the offer goes: on the Enterprise Quote itself (no site, as the native ESM app adds products), or the quote's only site. */
    Map<String, Object> site(String quoteId, Map<String, Object> input) {
        List<vlocity_cmt__QuoteMember__c> ms = [SELECT Id, Name, vlocity_cmt__Title__c FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__MemberType__c != 'Subscriber' WITH USER_MODE ORDER BY CreatedDate LIMIT 3];
        String placement = str(input.get('placement'));
        Map<String, Object> onQuote = new Map<String, Object>{ 'memberIds' => new List<Object>(), 'groupIds' => new List<Object>(), 'locations' => 1, 'label' => 'the quote (no site)', 'quoteLevel' => true };
        if (ms.isEmpty() || (placement != null && placement.containsIgnoreCase('quote'))) return onQuote;
        if (ms.size() == 1) return new Map<String, Object>{ 'memberIds' => new List<Object>{ ms[0].Id }, 'groupIds' => new List<Object>(), 'locations' => 1, 'label' => (ms[0].vlocity_cmt__Title__c == null ? ms[0].Name : ms[0].vlocity_cmt__Title__c) };
        return new Map<String, Object>{ 'questions' => new List<Object>{ new Map<String, Object>{ 'kind' => 'Clarify', 'input' => 'placement',
            'prompt' => 'This quote has sites. Add it to the quote itself, not to a site? (To put it on particular sites, use Add an offer to sites.)',
            'options' => new List<Object>{ new Map<String, Object>{ 'label' => 'On the quote itself (no site)', 'value' => 'quote' } } } } };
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
        Boolean onQuote = site.get('quoteLevel') == true;
        // the same working cart and pricing as Add an offer to sites, for the quote itself or its one site
        Map<String, Object> elig = new Map<String, Object>{ 'memberIds' => onQuote ? new List<Object>{ 'quote' } : site.get('memberIds'), 'groupIds' => site.get('groupIds'), 'locations' => 1, 'ineligible' => 0 };
        Map<String, Object> cart = new EsmHA_Offer().run('prepare', new Map<String, Object>{ 'quoteId' => quoteId, 'offer' => offer, 'sites' => site, 'eligible' => elig,
            'settings' => settings, 'promotion' => input.get('promotion') }, null);
        if (onQuote) { cart.put('memberIds', new List<Object>()); cart.put('groupIds', new List<Object>()); cart.put('quoteLevel', true); }
        List<Object> facts = cart.get('facts') instanceof List<Object> ? (List<Object>) cart.get('facts') : new List<Object>();
        if (onQuote) facts.add('Added to the Enterprise Quote itself, with no site, as the native ESM app adds products');
        List<Object> picked = settings.get('picked') instanceof List<Object> ? (List<Object>) settings.get('picked') : new List<Object>();
        if (!picked.isEmpty()) facts.add('Picked for you, as nothing was said: ' + String.join(toStrings(picked), '; ') + '. Change it on the card or in the Simple view');
        List<Object> defs = settings.get('defaults') instanceof List<Object> ? (List<Object>) settings.get('defaults') : new List<Object>();
        if (!defs.isEmpty()) facts.add('ESM defaults: ' + String.join(toStrings(defs), ', '));
        facts.add('No working cart to open: ESM builds and prices it out of sight, and copies it to the quote on apply');
        // a product normally designed by the specialist team: say so, with the way to hand it over
        if (Pattern.matches('(?i).*(sd-?wan|ip ?vpn|mpls|sase|managed wan).*', String.valueOf(offer.get('name'))))
            facts.add(offer.get('name') + ' is usually designed by the specialist team: ask "hand this quote over to a specialist" to pass it to them');
        cart.put('facts', facts);
        cart.put('title', 'Quick add ' + offer.get('name') + ' · ' + (onQuote ? 'on the quote' : String.valueOf(site.get('label'))));
        cart.put('quick', true);
        return cart;
    }

    Map<String, Object> apply(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart'));
        // on the quote itself: ESM's copy with no sites and no groups
        return new EsmHA_Offer().run('apply', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => cart }, null);
    }

    Map<String, Object> undo(String quoteId, Map<String, Object> input) {
        return new EsmHA_Offer().run('removeLines', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => input.get('cart'), 'applied' => input.get('applied') }, null);
    }

    /** Read back: the lines ESM said it created are on the quote (for the quote itself), else as Add an offer to sites checks. */
    Map<String, Object> verify(String quoteId, Map<String, Object> input) {
        Map<String, Object> cart = EsmHA_Offer.mapOf(input.get('cart')), applied = EsmHA_Offer.mapOf(input.get('applied'));
        if (cart.get('quoteLevel') != true) return new EsmHA_Offer().run('verify', new Map<String, Object>{ 'quoteId' => quoteId, 'cart' => cart }, null);
        Id productId = (Id) String.valueOf(cart.get('productId'));
        List<String> made = EsmHA_Offer.strs(applied.get('createdRootIds'));
        Integer found = made.isEmpty() ? [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :quoteId AND Product2Id = :productId AND vlocity_cmt__ParentItemId__c = null AND vlocity_cmt__QuoteMemberId__c = null AND vlocity_cmt__QuoteGroupId__c = null WITH USER_MODE]
            : [SELECT COUNT() FROM QuoteLineItem WHERE Id IN :made AND QuoteId = :quoteId WITH USER_MODE];
        return new Map<String, Object>{ 'ok' => found > 0, 'details' => cart.get('offer') + ': ' + (found > 0 ? 'on the quote' : 'not found on the quote') };
    }

    static List<String> toStrings(List<Object> xs) { List<String> o = new List<String>(); for (Object x : xs) o.add(String.valueOf(x)); return o; }
    static String str(Object o) { return o == null || String.isBlank(String.valueOf(o)) ? null : String.valueOf(o); }
}
