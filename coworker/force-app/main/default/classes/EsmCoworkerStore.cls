/**
 * ESM Coworker short-term memory: one ESM_Coworker_Request__c per request. Holds context, status, reply and proposals.
 * No ESM logic lives here; figures stored in proposals are snapshots of ESM results.
 */
public with sharing class EsmCoworkerStore {
    public class StoreException extends Exception {}

    public static ESM_Coworker_Request__c load(String requestId) {
        if (String.isBlank(requestId)) throw new StoreException('Missing request id.');
        String rid = requestId.trim().removeStart('[').removeEnd(']');
        List<ESM_Coworker_Request__c> rs = [
            SELECT Id, Name, Quote__c, Quote__r.Name, Request_Text__c, Context__c, Status__c, Status_Text__c, Reply__c,
                   Agent_Session_Id__c, Proposals__c, Result__c, Job_Ids__c, Ms__c, CreatedDate, OwnerId
            FROM ESM_Coworker_Request__c WHERE Id = :rid OR Name = :rid LIMIT 1];
        if (rs.isEmpty()) throw new StoreException('Request not found: ' + rid);
        return rs[0];
    }

    public static Map<String, Object> context(ESM_Coworker_Request__c r) {
        return String.isBlank(r.Context__c) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(r.Context__c);
    }

    /** Merges keys into the request context and saves it. */
    public static Map<String, Object> mergeContext(ESM_Coworker_Request__c r, Map<String, Object> patch) {
        Map<String, Object> ctx = context(r);
        ctx.putAll(patch);
        r.Context__c = JSON.serialize(ctx);
        update new ESM_Coworker_Request__c(Id = r.Id, Context__c = r.Context__c);
        return ctx;
    }

    /** Updates the live status line shown in the coworker panel. Never throws. */
    /** True while the turn is prepared before the agent call: no writes then (they would block the call). */
    public static Boolean quiet = false;
    public static void status(Id requestId, String text) {
        if (quiet) return;
        try {
            ESM_Coworker_Request__c u = new ESM_Coworker_Request__c(Id = requestId, Status_Text__c = text == null ? null : text.left(120));
            if (text != null) {
                // a short trail of the steps run in this turn, to see which actions answered
                String cur = [SELECT Result__c FROM ESM_Coworker_Request__c WHERE Id = :requestId].Result__c;
                Map<String, Object> res = String.isBlank(cur) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(cur);
                List<Object> trail = res.get('trail') instanceof List<Object> ? (List<Object>) res.get('trail') : new List<Object>();
                if (trail.size() < 20) trail.add(text.left(80));
                res.put('trail', trail);
                u.Result__c = JSON.serialize(res);
            }
            update u;
        } catch (Exception e) { System.debug(LoggingLevel.WARN, e.getMessage()); }
    }

    public static List<Object> proposals(ESM_Coworker_Request__c r) {
        return String.isBlank(r.Proposals__c) ? new List<Object>() : (List<Object>) JSON.deserializeUntyped(r.Proposals__c);
    }

    /** Adds a proposal (kind, title, facts, payload...) and returns its id. */
    public static String addProposal(ESM_Coworker_Request__c r, Map<String, Object> p) {
        List<Object> ps = proposals(r);
        String pid = 'p' + (ps.size() + 1);
        p.put('id', pid);
        if (!p.containsKey('state')) p.put('state', 'Open');
        p.put('createdAt', System.now().getTime());
        ps.add(p);
        r.Proposals__c = JSON.serialize(ps);
        update new ESM_Coworker_Request__c(Id = r.Id, Proposals__c = r.Proposals__c);
        return pid;
    }


    public static Map<String, Object> proposal(ESM_Coworker_Request__c r, String pid) {
        for (Object o : proposals(r)) if (((Map<String, Object>) o).get('id') == pid) return (Map<String, Object>) o;
        throw new StoreException('Proposal not found: ' + pid);
    }

    /** Re-reads the request and merges the patch into one proposal; optionally sets the status line. */
    public static void updateProposal(Id requestId, String pid, Map<String, Object> patch, String statusText) {
        ESM_Coworker_Request__c r = load(requestId);
        List<Object> ps = proposals(r);
        for (Object o : ps) {
            Map<String, Object> p = (Map<String, Object>) o;
            if (p.get('id') == pid) { p.putAll(patch); p.put('changedAt', System.now().getTime()); }
        }
        update new ESM_Coworker_Request__c(Id = r.Id, Proposals__c = JSON.serialize(ps), Status_Text__c = statusText == null ? null : statusText.left(120));
    }

    // ---------- helpers shared by the actions ----------
    public static List<String> strs(Object o) {
        List<String> out = new List<String>();
        if (o == null) return out;
        if (o instanceof List<Object>) { for (Object x : (List<Object>) o) if (x != null && String.isNotBlank(String.valueOf(x))) out.add(String.valueOf(x)); }
        else for (String s : String.valueOf(o).split('[,;\\n]')) if (String.isNotBlank(s)) out.add(s.trim());
        return out;
    }

    /** Locations the turn is about: what the user has selected in the screen now, else what the coworker found earlier in this conversation. */
    public static Map<String, List<String>> scope(Map<String, Object> ctx) {
        Map<String, Object> sel = ctx.get('selection') == null ? new Map<String, Object>() : (Map<String, Object>) ctx.get('selection');
        List<String> selMembers = strs(sel.get('memberIds')), selGroups = strs(sel.get('groupIds'));
        if (ctx.get('foundNow') == true) return new Map<String, List<String>>{ 'groupIds' => new List<String>(), 'memberIds' => strs(ctx.get('foundIds')) };
        if (!selMembers.isEmpty() || !selGroups.isEmpty()) return new Map<String, List<String>>{ 'groupIds' => selGroups, 'memberIds' => selMembers };
        return new Map<String, List<String>>{ 'groupIds' => new List<String>(), 'memberIds' => strs(ctx.get('foundIds')) };
    }

    /** True when the user's current selection, not the earlier find, is what the turn is about. */
    public static Boolean usesSelection(Map<String, Object> ctx) {
        Map<String, Object> sel = ctx.get('selection') == null ? new Map<String, Object>() : (Map<String, Object>) ctx.get('selection');
        if (ctx.get('foundNow') == true) return false;
        return !strs(sel.get('memberIds')).isEmpty() || !strs(sel.get('groupIds')).isEmpty();
    }

    public static String money(Object v) {
        if (v == null) return '–';
        Decimal d = v instanceof Decimal ? (Decimal) v : Decimal.valueOf(String.valueOf(v));
        d = d.setScale(2);
        String s = String.valueOf(d.abs());
        String whole = s.substringBefore('.'), frac = s.substringAfter('.');
        String grouped = '';
        while (whole.length() > 3) { grouped = ',' + whole.right(3) + grouped; whole = whole.left(whole.length() - 3); }
        return (d < 0 ? '−' : '') + whole + grouped + '.' + frac;
    }
}
