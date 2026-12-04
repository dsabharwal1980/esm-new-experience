/**
 * Site surveys and ESM's site check: a recent survey wins over the supplier's answer.
 *
 * The survey result is kept on the site (ESM_Survey_Access__c, ESM_Surveyed_On__c, ESM_Survey_Ref__c). One rule, keep(), puts it into the
 * site's access field (vlocity_cmt__BroadbandConnectionType__c) while the survey is recent (Survey valid days, default 90). The rule runs
 *   - as a step in ESM's own site check (checkServiceQualification and checkServiceQualificationV2, straight after ESM writes the
 *     supplier's answer), called through invokeMethod / call, so every site check, in the old screens too, keeps recent surveys;
 *   - when a survey result is recorded (Record access results), so the field is always written by the same rule.
 * The step never fails ESM's check: any problem leaves the supplier's answer as it is.
 */
global with sharing class EsmSiteSurvey implements vlocity_cmt.VlocityOpenInterface, System.Callable {

    public static final String FIELD = 'vlocity_cmt__BroadbandConnectionType__c';

    /** The sites among memberIds whose recent survey differs from their access now get the survey's access. Returns those sites. */
    public static List<vlocity_cmt__QuoteMember__c> keep(Set<Id> memberIds) {
        List<vlocity_cmt__QuoteMember__c> changed = new List<vlocity_cmt__QuoteMember__c>();
        if (memberIds == null || memberIds.isEmpty()) return changed;
        Datetime since = Datetime.now().addDays(-EsmHarnessSettings.get().surveyValidDays);
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, vlocity_cmt__BroadbandConnectionType__c, ESM_Survey_Access__c FROM vlocity_cmt__QuoteMember__c
                                              WHERE Id IN :memberIds AND ESM_Survey_Access__c != null AND ESM_Surveyed_On__c >= :since])
            if (m.vlocity_cmt__BroadbandConnectionType__c != m.ESM_Survey_Access__c)
                changed.add(new vlocity_cmt__QuoteMember__c(Id = m.Id, vlocity_cmt__BroadbandConnectionType__c = m.ESM_Survey_Access__c));
        // ESM-DEVIATION D-11: a recent site survey keeps its access on the location after ESM's site check
        if (!changed.isEmpty()) update changed;
        return changed;
    }

    /** The surveys in force on these sites: id -> access. */
    public static Map<Id, String> inForce(Set<Id> memberIds) {
        Map<Id, String> out = new Map<Id, String>();
        if (memberIds == null || memberIds.isEmpty()) return out;
        Datetime since = Datetime.now().addDays(-EsmHarnessSettings.get().surveyValidDays);
        for (vlocity_cmt__QuoteMember__c m : [SELECT Id, ESM_Survey_Access__c FROM vlocity_cmt__QuoteMember__c WHERE Id IN :memberIds AND ESM_Survey_Access__c != null AND ESM_Surveyed_On__c >= :since])
            out.put(m.Id, m.ESM_Survey_Access__c);
        return out;
    }

    /* ================================================================== the step in ESM's site check */

    global Boolean invokeMethod(String methodName, Map<String, Object> input, Map<String, Object> output, Map<String, Object> options) {
        if (methodName == 'keepSurveyed') output.putAll(keepSurveyed(input));
        return true;
    }
    global Object call(String action, Map<String, Object> args) {
        Map<String, Object> input = args != null && args.get('input') instanceof Map<String, Object> ? (Map<String, Object>) args.get('input') : args;
        Map<String, Object> out = keepSurveyed(input == null ? new Map<String, Object>() : input);
        if (args != null && args.get('output') instanceof Map<String, Object>) ((Map<String, Object>) args.get('output')).putAll(out);
        return out;
    }

    /**
     * Input: MemberIds (the sites checked), Members (what ESM's writer returned, for the screen), ObjectType (Quote or Order).
     * Output: members (the same, with recent surveys' access), surveyedKept (how many sites kept their survey).
     */
    @TestVisible static Map<String, Object> keepSurveyed(Map<String, Object> input) {
        Object members = input.get('Members');
        Map<String, Object> out = new Map<String, Object>{ 'members' => members, 'surveyedKept' => 0 };
        try {
            if (input.get('ObjectType') != null && String.valueOf(input.get('ObjectType')) == 'Order') return out;
            Set<Id> ids = idsOf(input.get('MemberIds'));
            if (ids.isEmpty()) ids = idsOf(members);
            Map<Id, String> surveys = inForce(ids);
            if (surveys.isEmpty()) return out;
            out.put('surveyedKept', keep(surveys.keySet()).size());
            out.put('members', patch(members, surveys));
        } catch (Exception e) {
            out.put('surveyNote', 'Surveys not applied: ' + e.getMessage());
        }
        return out;
    }

    /** Ids from a list of ids, a comma-separated string, or a list of member maps (Id / id / QuoteMemberId). */
    @TestVisible static Set<Id> idsOf(Object o) {
        Set<Id> out = new Set<Id>();
        if (o == null) return out;
        List<Object> items = o instanceof List<Object> ? (List<Object>) o : (List<Object>) String.valueOf(o).split(',');
        for (Object i : items) {
            Object v = i;
            if (i instanceof SObject) v = ((SObject) i).get('Id');
            else if (i instanceof Map<String, Object>) { Map<String, Object> m = (Map<String, Object>) i; v = m.get('Id') != null ? m.get('Id') : m.get('id') != null ? m.get('id') : m.get('QuoteMemberId'); }
            if (v == null) continue;
            String s = String.valueOf(v).trim();
            if (s.length() == 15 || s.length() == 18) { try { out.add((Id) s); } catch (Exception e) { continue; } }
        }
        return out;
    }

    /**
     * The writer's members with the survey's access where a survey is in force. ESM's writer returns the site records themselves; they are
     * corrected in place so ESM's own answer (and its screen) shows the survey, with its shape unchanged. Plain maps are handled too.
     */
    static Object patch(Object members, Map<Id, String> surveys) {
        if (!(members instanceof List<Object>)) return members;
        for (Object i : (List<Object>) members) {
            if (i instanceof SObject) {
                SObject r = (SObject) i;
                Id id = (Id) r.get('Id');
                if (id != null && surveys.containsKey(id)) r.put(FIELD, surveys.get(id));
                continue;
            }
            if (!(i instanceof Map<String, Object>)) continue;
            Map<String, Object> m = (Map<String, Object>) i;
            Set<Id> one = idsOf(new List<Object>{ m });
            if (one.isEmpty()) continue;
            Id id = new List<Id>(one)[0];
            if (!surveys.containsKey(id)) continue;
            for (String k : m.keySet()) if (k.equalsIgnoreCase(FIELD) || k.equalsIgnoreCase('BroadcastConnectiontype') || k.equalsIgnoreCase('BroadbandConnectionType')) m.put(k, surveys.get(id));
            m.put('surveyed', true);
        }
        return members;
    }
}
