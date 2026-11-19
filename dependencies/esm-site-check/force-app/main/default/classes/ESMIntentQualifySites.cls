/**
 * Intent tool: qualify_sites
 * Validates site addresses and checks serviceability for quote members (mock rules or real TMF via ESM IPs).
 * Writes results to the standard ESM member fields; large lists run in the background.
 */
public with sharing class ESMIntentQualifySites {

    public class Request {
        @InvocableVariable(label='Quote Id' description='Enterprise quote Id (0Q0...) or the quote name. Required.' required=true)
        public String quoteId;
        @InvocableVariable(label='Member Ids' description='Optional comma-separated quote member Ids. Blank = all sites on the quote.')
        public String memberIds;
        @InvocableVariable(label='Checks' description='both (default), address or serviceability')
        public String checks;
        @InvocableVariable(label='Only Unchecked' description='True = only sites not yet checked (default true when Member Ids is blank)')
        public Boolean onlyUnchecked;
    }

    @InvocableMethod(label='qualify_sites' description='Validate addresses and check serviceability for the sites on an enterprise quote. Returns a per-site table (valid/partial/invalid address, serviceable or not, technology, speeds, reason). Large lists run in the background and return a jobId.')
    public static List<ESMIntentResult> run(List<Request> requests) {
        List<ESMIntentResult> out = new List<ESMIntentResult>();
        for (Request r : requests) out.add(handle(r));
        ESMCards.attach('qualify_sites', out);
        return out;
    }

    public static ESMIntentResult handle(Request r) {
        try {
            Quote q = ESMIntentCore.loadQuote(r.quoteId);
            String checks = String.isBlank(r.checks) ? 'both' : r.checks.toLowerCase();
            Boolean doAddress = checks != 'serviceability';
            Boolean doService = checks != 'address';
            List<Id> ids = new List<Id>();
            List<String> explicitIds = ESMIntentCore.splitIds(r.memberIds);
            Boolean onlyUnchecked = r.onlyUnchecked == null ? explicitIds.isEmpty() : r.onlyUnchecked;
            for (vlocity_cmt__QuoteMember__c m : [
                SELECT Id, vlocity_cmt__ServiceabilityLastCheckedDate__c, vlocity_cmt__AddressValidationDate__c
                FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :q.Id WITH USER_MODE LIMIT 10000
            ]) {
                if (!explicitIds.isEmpty() && !explicitIds.contains(String.valueOf(m.Id)) && !explicitIds.contains(String.valueOf(m.Id).left(15))) continue;
                if (onlyUnchecked && m.vlocity_cmt__ServiceabilityLastCheckedDate__c != null && m.vlocity_cmt__AddressValidationDate__c != null) continue;
                ids.add(m.Id);
            }
            if (ids.isEmpty()) {
                ESMIntentResult none = ESMIntentResult.ok('read', q.Id, 'No sites to check (all sites already checked or none on the quote). Pass onlyUnchecked=false to re-check.', null);
                return none;
            }
            ESMIntentCore.Settings s = ESMIntentCore.settings();
            if (ids.size() > s.syncSiteLimit) {
                Id jobId = Database.executeBatch(new ESMQualifier(q.Id, ids, doAddress, doService, s.qualifyChunkSize, 0), s.qualifyChunkSize);
                ESMIntentResult res = ESMIntentResult.ok('commit', q.Id, 'Checking ' + ids.size() + ' sites in the background (' + (s.useMockQualification ? 'mock' : 'TMF') + ' services).',
                    new Map<String, Object>{ 'sites' => ids.size(), 'chunks' => (Integer) Math.ceil(ids.size() / (Decimal) s.qualifyChunkSize) });
                res.jobId = jobId;
                res.nextStep = 'Use track_quote_jobs, then get_multisite_quote_summary for the results.';
                return res;
            }
            List<ESMMockQualificationService.SiteResult> results = ESMQualifier.qualifyChunk(q.Id, ids, doAddress, doService);
            Integer valid = 0, partial = 0, invalid = 0, served = 0;
            for (ESMMockQualificationService.SiteResult x : results) {
                if (x.addressResult == 'Valid' || x.addressResult == 'Success') valid++;
                else if (x.addressResult == 'Partial') partial++;
                else invalid++;
                if (x.serviceable == true) served++;
            }
            Map<String, Object> details = new Map<String, Object>{
                'checked' => results.size(),
                'addressValid' => valid,
                'addressPartial' => partial,
                'addressInvalid' => invalid,
                'serviceable' => served,
                'notServiceable' => results.size() - served,
                'source' => s.useMockQualification ? 'mock' : 'TMF',
                'sites' => results
            };
            ESMIntentResult res = ESMIntentResult.ok('commit', q.Id,
                'Checked ' + results.size() + ' sites: ' + valid + ' valid, ' + partial + ' partial, ' + invalid + ' invalid addresses; '
                + served + ' serviceable, ' + (results.size() - served) + ' not serviceable.', details);
            res.nextStep = 'Fix partial/invalid addresses if needed, then group_sites (for example by technology) and configure_offer_for_sites.';
            return res;
        } catch (Exception e) {
            return ESMIntentResult.fail('commit', r.quoteId, e);
        }
    }
}