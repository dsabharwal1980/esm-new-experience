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
    public String workspaceUrl;
    /** How workflows reach Agentforce Operations: Stand-in (in org, until the tenant is connected), API, Email or Flow. */
    public String workflowChannel = 'Stand-in';
    public String workflowEndpoint;
    public String workflowIntakeEmail;
    /** Quotes above this monthly total need bid governance before orders. */
    public Decimal governanceOver = 10000;
    /** For how many days a site survey's access wins over the supplier's answer in ESM's site check. */
    public Integer surveyValidDays = 90;

    @TestVisible static EsmHarnessSettings cached;
    public static EsmHarnessSettings get() {
        if (cached != null) return cached;
        EsmHarnessSettings s = new EsmHarnessSettings();
        List<ESM_Harness_Setting__mdt> rs = [SELECT Authority_Percent__c, Graduate_After__c, Preview_Hours__c, Max_Edit_Lines__c, Batch_Apply_Over__c, Postcode_Pattern__c, Currency_Code__c, Workspace_Url__c,
                                                    Workflow_Channel__c, Workflow_Endpoint__c, Workflow_Intake_Email__c, Governance_Over__c, Survey_Valid_Days__c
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
            s.workspaceUrl = r.Workspace_Url__c;
            if (String.isNotBlank(r.Workflow_Channel__c)) s.workflowChannel = r.Workflow_Channel__c;
            s.workflowEndpoint = r.Workflow_Endpoint__c;
            s.workflowIntakeEmail = r.Workflow_Intake_Email__c;
            if (r.Governance_Over__c != null) s.governanceOver = r.Governance_Over__c;
            if (r.Survey_Valid_Days__c != null) s.surveyValidDays = Integer.valueOf(r.Survey_Valid_Days__c);
        }
        if (String.isBlank(s.currencyCode)) s.currencyCode = UserInfo.getDefaultCurrency();
        cached = s;
        return s;
    }

    /** An amount in the org's currency, for the plain-language facts (screens format their own). */
    public static String money(Decimal d) {
        String code = get().currencyCode;
        Map<String, String> sym = new Map<String, String>{ 'GBP' => '£', 'EUR' => '€', 'USD' => '$' };
        Decimal v = d == null ? 0 : d;
        // a negative amount reads −€495.00, not €-495.00
        String amount = grouped(v.abs()), sign = v < 0 ? '−' : '';
        return sym.containsKey(code) ? sign + sym.get(code) + amount : sign + amount + ' ' + code;
    }

    /** 36531.5 -> "36,531.50"; negative amounts keep their sign. */
    public static String grouped(Decimal d) {
        String raw = String.valueOf(d.abs().setScale(2));
        String whole = raw.substringBefore('.'), cents = raw.substringAfter('.');
        String out = '';
        while (whole.length() > 3) { out = ',' + whole.right(3) + out; whole = whole.left(whole.length() - 3); }
        return (d < 0 ? '-' : '') + whole + out + '.' + cents;
    }

    /** "Open in workspace": the configured workspace page for a quote (and a prepared change), or the quote record. */
    public static String workspaceLink(String quoteId, String runId) {
        // the ESM Agentic Workspace (this org's app domain), opened at the quote and, when given, the change
        if (String.isBlank(get().workspaceUrl)) {
            String app = 'https://' + System.DomainCreator.getOrgMyDomainHostname().substringBefore('.my.salesforce.com') + '--c.my.salesforce.app/app/c__ESM_Agentic_Workspace';
            return String.isBlank(quoteId) ? app : app + '?quoteId=' + quoteId + (String.isBlank(runId) ? '' : '&run=' + runId);
        }
        String base = URL.getOrgDomainUrl().toExternalForm();
        return base + get().workspaceUrl.replace('{quoteId}', quoteId == null ? '' : quoteId).replace('{runId}', runId == null ? '' : runId);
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
