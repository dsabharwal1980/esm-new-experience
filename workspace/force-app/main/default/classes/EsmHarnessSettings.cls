/**
 * Org settings of the harness, from ESM_Harness_Setting__mdt "Default" (with safe defaults when the record is missing). Every value that
 * differs between organisations or customers is here or in the definitions, never in the code.
 */
public with sharing class EsmHarnessSettings {
    public Decimal authorityPercent = 5;
    public Integer graduateAfter = 3;
    public Integer previewHours = 4;
    public Integer maxEditLines = 200;
    public Integer batchApplyOver = 50;
    public String postcodePattern;
    public String currencyCode;

    @TestVisible static EsmHarnessSettings cached;
    public static EsmHarnessSettings get() {
        if (cached != null) return cached;
        EsmHarnessSettings s = new EsmHarnessSettings();
        List<ESM_Harness_Setting__mdt> rs = [SELECT Authority_Percent__c, Graduate_After__c, Preview_Hours__c, Max_Edit_Lines__c, Batch_Apply_Over__c, Postcode_Pattern__c, Currency_Code__c
                                             FROM ESM_Harness_Setting__mdt WHERE DeveloperName = 'Default' LIMIT 1];
        if (!rs.isEmpty()) {
            ESM_Harness_Setting__mdt r = rs[0];
            if (r.Authority_Percent__c != null) s.authorityPercent = r.Authority_Percent__c;
            if (r.Graduate_After__c != null) s.graduateAfter = Integer.valueOf(r.Graduate_After__c);
            if (r.Preview_Hours__c != null) s.previewHours = Integer.valueOf(r.Preview_Hours__c);
            if (r.Max_Edit_Lines__c != null) s.maxEditLines = Integer.valueOf(r.Max_Edit_Lines__c);
            if (r.Batch_Apply_Over__c != null) s.batchApplyOver = Integer.valueOf(r.Batch_Apply_Over__c);
            s.postcodePattern = r.Postcode_Pattern__c;
            s.currencyCode = r.Currency_Code__c;
        }
        if (String.isBlank(s.currencyCode)) s.currencyCode = UserInfo.getDefaultCurrency();
        cached = s;
        return s;
    }

    /** An amount in the org's currency, for the plain-language facts (screens format their own). */
    public static String money(Decimal d) {
        String code = get().currencyCode;
        Map<String, String> sym = new Map<String, String>{ 'GBP' => '£', 'EUR' => '€', 'USD' => '$' };
        String amount = d == null ? '0.00' : String.valueOf(d.setScale(2));
        return sym.containsKey(code) ? sym.get(code) + amount : amount + ' ' + code;
    }

    /**
     * The value of ESM's access field on Quote Members for a word ("fibre" finds "Fiber"). The field is free text in some orgs and a
     * picklist in others, so the known values are the picklist values plus the values actually held on Quote Members.
     */
    public static String accessValue(String words) {
        if (String.isBlank(words)) return null;
        String w = normalise(words);
        if (w == 'notchecked' || w == 'unchecked') return 'Not checked';
        for (String v : accessValues()) if (normalise(v) == w) return v;
        if (w == 'noaccess') return accessValue('none');
        return null;
    }
    static List<String> knownAccess;
    public static List<String> accessValues() {
        if (knownAccess != null) return knownAccess;
        Set<String> vals = new Set<String>();
        Schema.DescribeFieldResult f = vlocity_cmt__QuoteMember__c.vlocity_cmt__BroadbandConnectionType__c.getDescribe();
        for (Schema.PicklistEntry e : f.getPicklistValues()) if (e.isActive()) vals.add(e.getValue());
        for (AggregateResult ar : [SELECT vlocity_cmt__BroadbandConnectionType__c v FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__BroadbandConnectionType__c != null GROUP BY vlocity_cmt__BroadbandConnectionType__c LIMIT 50])
            vals.add(String.valueOf(ar.get('v')));
        knownAccess = new List<String>(vals);
        return knownAccess;
    }
    static String normalise(String s) { return s.toLowerCase().replaceAll('[^a-z0-9]', '').replace('fibre', 'fiber'); }
}
