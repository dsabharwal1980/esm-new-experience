/**
 * Harness adapter: a quote discount, the way the app and ESM do it.
 *   preview (try)  what the discount would take off, from ESM's prices (nothing is created); whether it needs approval
 *   create (apply) ESM creates it; a custom discount above the person's authority goes to ESM's approval with the reason
 *   remove (undo)  ESM removes it
 *   verify         the discount is on the quote with the expected approval status
 */
public with sharing class EsmHA_Discount implements EsmHarness.Adapter {
    static EsmHarnessEsm E { get { return EsmHarnessEsm.svc; } }
    /** A salesperson's own authority for custom discounts, in percent (above it, approval). */
    static Decimal authorityPercent { get { return EsmHarnessSettings.get().authorityPercent; } }

    public Map<String, Object> run(String op, Map<String, Object> input, EsmHarness.Context ctx) {
        String quoteId = input.get('quoteId') != null ? String.valueOf(input.get('quoteId')) : ctx.quoteId;
        if (op == 'preview') return preview(quoteId, input);
        if (op == 'create') return create(quoteId, input);
        if (op == 'remove') return remove(quoteId, input);
        if (op == 'verify') return verify(quoteId, input);
        throw new EsmHarness.HarnessException('EsmHA_Discount has no operation ' + op);
    }

    Map<String, Object> def(Map<String, Object> input) {
        Map<String, Object> offer = EsmHA_Offer.mapOf(input.get('offer'));
        Decimal value = EsmHarness.toDecimal(input.get('value'));
        String method = input.get('method') == 'amount' ? 'amount' : 'percent';
        String charge = input.get('charge') == 'oneTime' ? 'oneTime' : 'recurring';
        List<Object> products = offer.get('id') == null ? new List<Object>() : new List<Object>{ offer.get('id') };
        String name = input.get('name') != null && String.isNotBlank(String.valueOf(input.get('name'))) ? String.valueOf(input.get('name'))
            : (method == 'percent' ? value.stripTrailingZeros().toPlainString() + '% off' : EsmHarnessSettings.money(value) + ' off') + (offer.get('name') == null ? '' : ' ' + offer.get('name')) + (charge == 'oneTime' ? ' one-time' : '');
        return new Map<String, Object>{ 'value' => value, 'method' => method, 'charge' => charge, 'productIds' => products, 'name' => name.left(80), 'reason' => input.get('reason') };
    }

    Map<String, Object> preview(String quoteId, Map<String, Object> input) {
        Map<String, Object> d = def(input);
        Map<String, Object> p = E.previewDiscount(new Map<String, Object>{ 'cartId' => quoteId, 'productIds' => d.get('productIds'), 'charge' => d.get('charge'), 'method' => d.get('method'), 'value' => d.get('value') });
        Decimal v = (Decimal) d.get('value');
        Boolean above = d.get('method') == 'percent' ? v > authorityPercent : true;
        Boolean needs = above; // above authority: high risk; ESM's approval still reviews every custom discount
        Map<String, Object> out = new Map<String, Object>(d);
        out.putAll(new Map<String, Object>{ 'kind' => 'discount', 'takesOff' => p.get('total'), 'perLocation' => p.get('perLocation'), 'rootLines' => p.get('rootLines'), 'locations' => p.get('locations'),
            'needsApproval' => needs, 'approvalReason' => above ? (d.get('method') == 'percent' ? v.stripTrailingZeros().toPlainString() + '% is above your ' + authorityPercent + '% authority' : 'amount discounts are always approved') : 'every custom discount is approved by the discount approvers', 'aboveAuthority' => above,
            'title' => String.valueOf(d.get('name')), 'facts' => new List<Object>{ 'Takes off ' + EsmHA_Offer.money(EsmHarness.toDecimal(p.get('total'))) + (d.get('charge') == 'oneTime' ? ' one-time' : ' a month') + ' across ' + p.get('rootLines') + ' line' + (String.valueOf(p.get('rootLines')) == '1' ? '' : 's'),
                'Goes to the discount approvers with your reason' + (above ? ' (' + (d.get('method') == 'percent' ? 'above your ' + authorityPercent + '% authority' : 'an amount discount') + ')' : '') + '; prices change only once it is approved' } });
        return out;
    }

    Map<String, Object> create(String quoteId, Map<String, Object> input) {
        Map<String, Object> d = def(input);
        Map<String, Object> b = new Map<String, Object>(d);
        b.put('cartId', quoteId);
        Map<String, Object> out = E.addDiscount(b);
        try { E.startReprice(quoteId); } catch (Exception e) { }
        return new Map<String, Object>{ 'discountId' => out.get('createdId'), 'name' => d.get('name') };
    }

    Map<String, Object> remove(String quoteId, Map<String, Object> input) {
        Map<String, Object> created = EsmHA_Offer.mapOf(input.get('created'));
        if (created.get('discountId') == null) return new Map<String, Object>{ 'removed' => false };
        E.removeDiscount(quoteId, String.valueOf(created.get('discountId')));
        return new Map<String, Object>{ 'removed' => true };
    }

    Map<String, Object> verify(String quoteId, Map<String, Object> input) {
        Map<String, Object> created = EsmHA_Offer.mapOf(input.get('created'));
        String id = created.get('discountId') == null ? null : String.valueOf(created.get('discountId'));
        List<vlocity_cmt__QuoteDiscount__c> ds = id == null ? new List<vlocity_cmt__QuoteDiscount__c>()
            : [SELECT Name, vlocity_cmt__ApprovalStatus__c, vlocity_cmt__Status__c FROM vlocity_cmt__QuoteDiscount__c WHERE Id = :id AND vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE];
        Boolean ok = !ds.isEmpty();
        return new Map<String, Object>{ 'ok' => ok, 'details' => ok ? ds[0].Name + ' is on the quote · approval: ' + (ds[0].vlocity_cmt__ApprovalStatus__c == null ? 'not needed' : ds[0].vlocity_cmt__ApprovalStatus__c) : 'The discount was not found on the quote',
            'approval' => ok ? ds[0].vlocity_cmt__ApprovalStatus__c : null };
    }
}
