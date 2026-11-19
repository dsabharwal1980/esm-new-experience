/**
 * Mock response generator for address validation and serviceability (UC-8).
 * Rules live in ESM_Mock_Qualification_Rule__mdt so admins can change outcomes without code.
 * Results are written to the standard ESM quote member fields, in the same TMF format the
 * ESM serviceability Integration Procedure stores, so ESM screens show them too.
 */
public with sharing class ESMMockQualificationService {

    public class Rule {
        public String name;
        public String matchField;
        public String matchType;
        public String pattern;
        public Decimal priority;
        public Boolean isDefault;
        public Decimal serviceablePercent;
        public String addressResult;
        public String addressMessage;
        public Boolean serviceable;
        public String technology;
        public String maxDownload;
        public String maxUpload;
        public String reason;
    }

    public class Outcome {
        public String ruleName;
        public String addressResult;
        public String addressMessage;
        public Boolean serviceable;
        public String technology;
        public String maxDownload;
        public String maxUpload;
        public String reason;
    }

    public class SiteResult {
        public String memberId;
        public String name;
        public String address;
        public String addressResult;
        public String addressMessage;
        public Boolean serviceable;
        public String technology;
        public String maxDownload;
        public String maxUpload;
        public String reason;
    }

    @TestVisible
    static List<Rule> testRules;

    public static List<Rule> rules() {
        if (testRules != null) return testRules;
        List<Rule> out = new List<Rule>();
        for (ESM_Mock_Qualification_Rule__mdt r : ESM_Mock_Qualification_Rule__mdt.getAll().values()) {
            Rule x = new Rule();
            x.name = r.DeveloperName;
            x.matchField = r.MatchField__c;
            x.matchType = r.MatchType__c;
            x.pattern = r.Pattern__c;
            x.priority = r.Priority__c == null ? 500 : r.Priority__c;
            x.isDefault = r.IsDefault__c == true;
            x.serviceablePercent = r.ServiceablePercent__c;
            x.addressResult = r.AddressResult__c;
            x.addressMessage = r.AddressMessage__c;
            x.serviceable = r.Serviceable__c == true;
            x.technology = r.Technology__c;
            x.maxDownload = r.MaxDownload__c;
            x.maxUpload = r.MaxUpload__c;
            x.reason = r.Reason__c;
            out.add(x);
        }
        sortRules(out);
        return out;
    }

    static void sortRules(List<Rule> rs) {
        // simple insertion sort by priority (small lists)
        for (Integer i = 1; i < rs.size(); i++) {
            Rule key = rs[i];
            Integer j = i - 1;
            while (j >= 0 && rs[j].priority > key.priority) {
                rs[j + 1] = rs[j];
                j--;
            }
            rs[j + 1] = key;
        }
    }

    /** Evaluate one site. Keys: SiteName, Street, City, State, PostalCode, Country. */
    public static Outcome evaluate(Map<String, String> site) {
        Rule fallback;
        for (Rule r : rules()) {
            if (r.isDefault) {
                if (fallback == null) fallback = r;
                continue;
            }
            if (matches(r, site)) {
                return fromRule(r, site, false);
            }
        }
        if (fallback != null) {
            return fromRule(fallback, site, true);
        }
        Outcome o = new Outcome();
        o.ruleName = 'NoRule';
        o.addressResult = 'Valid';
        o.serviceable = true;
        o.technology = 'Fiber';
        o.maxDownload = '500Mbps';
        o.maxUpload = '100Mbps';
        o.reason = 'No mock rules configured';
        return o;
    }

    @TestVisible
    static Boolean matches(Rule r, Map<String, String> site) {
        String value = site.get(r.matchField);
        value = value == null ? '' : value.trim();
        String pat = r.pattern == null ? '' : r.pattern.trim();
        String v = value.toLowerCase();
        String p = pat.toLowerCase();
        String t = r.matchType == null ? 'Equals' : r.matchType;
        if (t == 'Equals') return v == p;
        if (String.isBlank(p)) return false;
        if (t == 'StartsWith') return v.startsWith(p);
        if (t == 'Contains') return v.contains(p);
        if (t == 'Regex') {
            try {
                return Pattern.compile('(?i)' + pat).matcher(value).find();
            } catch (Exception e) {
                return false;
            }
        }
        return false;
    }

    static Outcome fromRule(Rule r, Map<String, String> site, Boolean isDefault) {
        Outcome o = new Outcome();
        o.ruleName = r.name;
        o.addressResult = String.isBlank(r.addressResult) ? 'Valid' : r.addressResult;
        o.addressMessage = r.addressMessage;
        o.serviceable = r.serviceable;
        o.technology = r.technology;
        o.maxDownload = r.maxDownload;
        o.maxUpload = r.maxUpload;
        o.reason = r.reason;
        if (isDefault && r.serviceablePercent != null) {
            String key = String.isNotBlank(site.get('PostalCode')) ? site.get('PostalCode') : String.valueOf(site.get('SiteName'));
            Integer bucket = Math.mod(Math.abs(String.valueOf(key).hashCode()), 100);
            if (bucket >= r.serviceablePercent) {
                o.serviceable = false;
                o.technology = 'None';
                o.maxDownload = '0';
                o.maxUpload = '0';
                o.reason = 'Outside current network footprint (mock)';
            } else if (bucket < 15) {
                o.technology = 'Copper';
                o.maxDownload = '100Mbps';
                o.maxUpload = '20Mbps';
                o.reason = 'Copper access only (mock)';
            }
        }
        return o;
    }

    /** TMF CheckServiceQualification-style payload, as stored by ESM in ServiceabilityData__c. */
    public static String serviceabilityJson(Outcome o, String siteName, String serviceName) {
        Map<String, Object> item = new Map<String, Object>{
            '@type' => 'ServiceQualificationItem',
            'id' => '1',
            'qualificationResult' => o.serviceable ? 'qualified' : 'unqualified',
            'eligibilityUnavailabilityReason' => o.serviceable ? new List<Object>() : new List<Object>{ new Map<String, Object>{ 'label' => o.reason } },
            'service' => new Map<String, Object>{
                '@type' => 'Service',
                'serviceSpecification' => new Map<String, Object>{ '@type' => 'ServiceSpecification', 'name' => serviceName },
                'serviceCharacteristic' => new List<Object>{
                    new Map<String, Object>{ 'id' => '1', 'name' => 'BroadcastQuality', 'valueType' => 'string', 'value' => o.serviceable ? 'HD' : 'None' },
                    new Map<String, Object>{ 'id' => '2', 'name' => 'BroadcastConnectiontype', 'valueType' => 'string', 'value' => o.technology },
                    new Map<String, Object>{ 'id' => '3', 'name' => 'upstreamSpeed', 'valueType' => 'string', 'value' => o.maxUpload },
                    new Map<String, Object>{ 'id' => '4', 'name' => 'downstreamSpeed', 'valueType' => 'string', 'value' => o.maxDownload }
                },
                'place' => new List<Object>{ new Map<String, Object>{ '@referredType' => 'GeographicSite', 'role' => 'Installation place', 'name' => siteName } }
            }
        };
        Map<String, Object> payload = new Map<String, Object>{
            '@type' => 'CheckServiceQualification',
            'description' => 'Mock service qualification (UC-8)',
            'checkServiceQualificationDate' => System.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''),
            'serviceQualificationItem' => new List<Object>{ item }
        };
        return JSON.serialize(payload);
    }

    /** Qualifies the given quote members and writes results to the member records. */
    public static List<SiteResult> qualifyMembers(List<Id> memberIds, Boolean doAddress, Boolean doService) {
        List<SiteResult> results = new List<SiteResult>();
        if (memberIds == null || memberIds.isEmpty()) return results;
        String serviceName = ESMIntentCore.settings().serviceSpecificationName;
        List<vlocity_cmt__QuoteMember__c> members = [
            SELECT Id, Name, vlocity_cmt__StreetAddress__c, vlocity_cmt__City__c, vlocity_cmt__State__c,
                   vlocity_cmt__PostalCode__c, vlocity_cmt__Country__c
            FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds WITH USER_MODE
        ];
        List<vlocity_cmt__QuoteMember__c> updates = new List<vlocity_cmt__QuoteMember__c>();
        for (vlocity_cmt__QuoteMember__c m : members) {
            Map<String, String> site = new Map<String, String>{
                'SiteName' => m.Name,
                'Street' => m.vlocity_cmt__StreetAddress__c,
                'City' => m.vlocity_cmt__City__c,
                'State' => m.vlocity_cmt__State__c,
                'PostalCode' => m.vlocity_cmt__PostalCode__c,
                'Country' => m.vlocity_cmt__Country__c
            };
            Outcome o = evaluate(site);
            vlocity_cmt__QuoteMember__c u = new vlocity_cmt__QuoteMember__c(Id = m.Id);
            if (doAddress) {
                u.vlocity_cmt__AddressValidationResult__c = o.addressResult;
                u.vlocity_cmt__AddressValidationMessage__c = o.addressMessage == null ? null : o.addressMessage.left(255);
                u.vlocity_cmt__AddressValidationDate__c = System.now();
            }
            Boolean addressOk = o.addressResult == 'Valid';
            if (doService) {
                Outcome svc = o;
                if (!addressOk) {
                    svc.serviceable = false;
                    if (String.isBlank(svc.reason)) svc.reason = 'Address not validated';
                }
                u.vlocity_cmt__ServiceabilityData__c = serviceabilityJson(svc, m.Name, serviceName);
                u.vlocity_cmt__ServiceabilityLastCheckedDate__c = System.now();
                u.vlocity_cmt__MaxDownloadSpeed__c = svc.maxDownload;
                u.vlocity_cmt__MaxUploadSpeed__c = svc.maxUpload;
                u.vlocity_cmt__BroadbandConnectionType__c = svc.technology;
            }
            updates.add(u);

            SiteResult r = new SiteResult();
            r.memberId = m.Id;
            r.name = m.Name;
            r.address = String.join(new List<String>{ m.vlocity_cmt__StreetAddress__c, m.vlocity_cmt__City__c, m.vlocity_cmt__State__c, m.vlocity_cmt__PostalCode__c }, ', ').replace('null, ', '').replace(', null', '');
            r.addressResult = o.addressResult;
            r.addressMessage = o.addressMessage;
            r.serviceable = o.serviceable && addressOk;
            r.technology = o.technology;
            r.maxDownload = o.maxDownload;
            r.maxUpload = o.maxUpload;
            r.reason = o.reason;
            results.add(r);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, true, AccessLevel.USER_MODE);
        }
        return results;
    }
}