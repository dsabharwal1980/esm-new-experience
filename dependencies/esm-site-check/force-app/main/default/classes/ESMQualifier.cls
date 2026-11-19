/**
 * Address validation + serviceability for quote members.
 * Uses the mock rules (default) or the OOTB ESM Integration Procedures (real TMF services),
 * synchronously for small lists and in background chunks for large ones.
 */
public with sharing class ESMQualifier implements Database.Batchable<Id>, Database.AllowsCallouts {

    private String quoteId;
    private List<Id> memberIds;
    private Boolean doAddress;
    private Boolean doService;
    private Integer chunkSize;
    private Integer offset;

    public ESMQualifier(String quoteId, List<Id> memberIds, Boolean doAddress, Boolean doService, Integer chunkSize, Integer offset) {
        this.quoteId = quoteId;
        this.memberIds = memberIds;
        this.doAddress = doAddress;
        this.doService = doService;
        this.chunkSize = chunkSize;
        this.offset = offset;
    }

    public static List<ESMMockQualificationService.SiteResult> qualifyChunk(String quoteId, List<Id> ids, Boolean doAddress, Boolean doService) {
        if (ESMIntentCore.settings().useMockQualification) {
            return ESMMockQualificationService.qualifyMembers(ids, doAddress, doService);
        }
        // Real mode: OOTB ESM Integration Procedures (TMF endpoints configured in the IPs)
        List<String> idStrings = new List<String>();
        for (Id i : ids) idStrings.add(i);
        if (doAddress) {
            ESMIntentCore.runIp('ESM_checkAddressValidation', new Map<String, Object>{ 'QuotememberIds' => idStrings, 'QuoteId' => quoteId });
        }
        if (doService) {
            ESMIntentCore.runIp('ESM_checkServiceQualificationV2', new Map<String, Object>{
                'ObjectType' => 'Quote', 'QuoteId' => quoteId, 'QuotememberIds' => idStrings,
                'SelectedServiceName' => ESMIntentCore.settings().serviceSpecificationName
            });
        }
        return readResults(ids);
    }

    /** Reads stored qualification results from member records. */
    public static List<ESMMockQualificationService.SiteResult> readResults(List<Id> ids) {
        List<ESMMockQualificationService.SiteResult> out = new List<ESMMockQualificationService.SiteResult>();
        for (vlocity_cmt__QuoteMember__c m : [
            SELECT Id, Name, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__State__c, vlocity_cmt__PostalCode__c,
                   vlocity_cmt__AddressValidationResult__c, vlocity_cmt__AddressValidationMessage__c, vlocity_cmt__ServiceabilityData__c,
                   vlocity_cmt__MaxDownloadSpeed__c, vlocity_cmt__MaxUploadSpeed__c, vlocity_cmt__BroadbandConnectionType__c
            FROM vlocity_cmt__QuoteMember__c WHERE Id IN :ids WITH USER_MODE
        ]) {
            out.add(toResult(m));
        }
        return out;
    }

    public static ESMMockQualificationService.SiteResult toResult(vlocity_cmt__QuoteMember__c m) {
        ESMMockQualificationService.SiteResult r = new ESMMockQualificationService.SiteResult();
        r.memberId = m.Id;
        r.name = m.Name;
        List<String> parts = new List<String>();
        for (String p : new List<String>{ m.vlocity_cmt__StreetAddress__c, m.vlocity_cmt__City__c, m.vlocity_cmt__State__c, m.vlocity_cmt__PostalCode__c }) {
            if (String.isNotBlank(p)) parts.add(p);
        }
        r.address = String.join(parts, ', ');
        r.addressResult = m.vlocity_cmt__AddressValidationResult__c;
        r.addressMessage = m.vlocity_cmt__AddressValidationMessage__c;
        r.technology = m.vlocity_cmt__BroadbandConnectionType__c;
        r.maxDownload = m.vlocity_cmt__MaxDownloadSpeed__c;
        r.maxUpload = m.vlocity_cmt__MaxUploadSpeed__c;
        r.serviceable = isServiceable(m);
        if (r.serviceable == false && String.isNotBlank(m.vlocity_cmt__ServiceabilityData__c)) {
            try {
                Map<String, Object> data = (Map<String, Object>) JSON.deserializeUntyped(m.vlocity_cmt__ServiceabilityData__c);
                List<Object> items = (List<Object>) data.get('serviceQualificationItem');
                Map<String, Object> item = (Map<String, Object>) items[0];
                List<Object> reasons = (List<Object>) item.get('eligibilityUnavailabilityReason');
                if (reasons != null && !reasons.isEmpty()) r.reason = String.valueOf(((Map<String, Object>) reasons[0]).get('label'));
            } catch (Exception e) {
                r.reason = null;
            }
        }
        return r;
    }

    /** null = not checked yet. */
    public static Boolean isServiceable(vlocity_cmt__QuoteMember__c m) {
        if (String.isBlank(m.vlocity_cmt__ServiceabilityData__c)) return null;
        if (m.vlocity_cmt__ServiceabilityData__c.contains('"unqualified"')) return false;
        if (m.vlocity_cmt__AddressValidationResult__c != null && m.vlocity_cmt__AddressValidationResult__c != 'Valid'
            && m.vlocity_cmt__AddressValidationResult__c != 'Success') return false;
        return m.vlocity_cmt__MaxDownloadSpeed__c != '0';
    }

    // Batch Apex (one chunk per batch): no chained-job depth limit, and no user session, so the ESM procedures run fine.
    public Iterable<Id> start(Database.BatchableContext ctx) {
        return memberIds;
    }

    public void execute(Database.BatchableContext ctx, List<Id> scope) {
        qualifyChunk(quoteId, scope, doAddress, doService);
    }

    public void finish(Database.BatchableContext ctx) {
        Integer checked = [SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId AND vlocity_cmt__ServiceabilityLastCheckedDate__c != null];
        ESMIntentCore.notify('Sites qualified', checked + ' site(s) on the quote are checked. Next: group the sites or add an offer.', quoteId);
    }
}