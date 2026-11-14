/**
 * Bulk Eligibility API – ESM-DEVIATION R-02 (see docs/DEVIATIONS.md).
 *
 * Answers "of these locations, how many cannot take each offer, and why" for thousands of locations in one call, from ESM's
 * product eligibility matrix (CPQ setting B2BCmexEligibilityMatrixName, enabled version).
 *
 * Why it evaluates the matrix itself: ESM's evaluator for this matrix (ESMCustomMatrixEligibilityImpl, B2BCmexAppHandler) is not
 * callable from outside the managed package, and EligibilityMatrixAction returns only pass / fail for a context supplied by a
 * DataRaptor (no per-product answer). ESM's standard apply (AddQMQGToWC_CopyToEQ) does not enforce the matrix (tested in esm264),
 * so the screens also use this API as a gate before applying.
 *
 * How it stays fast: eligibility depends only on the location fields the matrix uses. Locations are grouped by the distinct values
 * of those fields (one grouped query) and each distinct context is evaluated once; 1,240 locations had 20 contexts.
 *
 * What it supports: rows of the form FUNCTION('<impl>', 'containsAny', <Field>, '<v1,v2>'), the only form in the matrix today.
 * Any other expression is returned under "unsupported" (never silently ignored) and a contract test fails, so a new rule form is
 * noticed before it reaches users. Field names come from the matrix itself and are resolved against the location object.
 */
global with sharing class EsmEligibility {
    public class Rule {
        public String productCode; public String fn; public String token; public String field; public List<String> values = new List<String>();
        public String message; public String expression;
    }
    public class Matrix {
        public String name; public Id versionId; public Decimal versionNumber;
        public List<Rule> rules = new List<Rule>(); public List<Map<String, Object>> unsupported = new List<Map<String, Object>>();
    }

    private static final Map<String, String> ALIAS = new Map<String, String>{ 'connectiontype' => 'BroadbandConnectionType' };
    private static final Pattern FN = Pattern.compile('(?i)^\\s*FUNCTION\\s*\\(\\s*\'([^\']+)\'\\s*,\\s*\'([^\']+)\'\\s*,\\s*([A-Za-z_][A-Za-z0-9_]*)\\s*,\\s*\'([^\']*)\'\\s*\\)\\s*$');
    private static final Set<String> SUPPORTED = new Set<String>{ 'containsany' };
    @TestVisible private static Matrix matrixOverride;

    /** The location field a matrix context word refers to (vlocity_cmt__X__c, X__c or X on the quote member), or null. */
    @TestVisible static String fieldFor(String token) {
        if (String.isBlank(token)) return null;
        String t = ALIAS.containsKey(token.toLowerCase()) ? ALIAS.get(token.toLowerCase()) : token;
        Map<String, Schema.SObjectField> fs = Schema.SObjectType.vlocity_cmt__QuoteMember__c.fields.getMap();
        for (String c : new List<String>{ 'vlocity_cmt__' + t + '__c', t + '__c', t }) if (fs.containsKey(c.toLowerCase())) return fs.get(c.toLowerCase()).getDescribe().getName();
        return null;
    }

    /** Reads the enabled version of ESM's product eligibility matrix and parses its rows. */
    public static Matrix matrix() {
        if (matrixOverride != null) return matrixOverride;
        Matrix m = new Matrix(); m.name = 'ProductEligibilityMatrix';
        for (vlocity_cmt__CpqConfigurationSetup__c c : [SELECT vlocity_cmt__SetupValue__c FROM vlocity_cmt__CpqConfigurationSetup__c WHERE Name = 'B2BCmexEligibilityMatrixName' LIMIT 1])
            if (String.isNotBlank(c.vlocity_cmt__SetupValue__c)) m.name = c.vlocity_cmt__SetupValue__c;
        List<vlocity_cmt__CalculationMatrixVersion__c> vs = [SELECT Id, vlocity_cmt__VersionNumber__c FROM vlocity_cmt__CalculationMatrixVersion__c
            WHERE vlocity_cmt__CalculationMatrixId__r.Name = :m.name AND vlocity_cmt__IsEnabled__c = true ORDER BY vlocity_cmt__VersionNumber__c DESC LIMIT 1];
        if (vs.isEmpty()) return m;
        m.versionId = vs[0].Id; m.versionNumber = vs[0].vlocity_cmt__VersionNumber__c;
        for (vlocity_cmt__CalculationMatrixRow__c r : [SELECT vlocity_cmt__InputData__c, vlocity_cmt__OutputData__c FROM vlocity_cmt__CalculationMatrixRow__c
                                                       WHERE vlocity_cmt__CalculationMatrixVersionId__c = :m.versionId AND Name != 'Header' LIMIT 5000]) {
            if (r.vlocity_cmt__OutputData__c == null || r.vlocity_cmt__InputData__c == null) continue;
            Map<String, Object> inp = (Map<String, Object>) JSON.deserializeUntyped(r.vlocity_cmt__InputData__c);
            Map<String, Object> outp = (Map<String, Object>) JSON.deserializeUntyped(r.vlocity_cmt__OutputData__c);
            Rule ru = parse((String) inp.get('ProductCode'), (String) outp.get('Expression'), (String) outp.get('ErrorMessage'));
            if (ru.field != null && ru.productCode != null && SUPPORTED.contains(ru.fn)) m.rules.add(ru);
            else m.unsupported.add(new Map<String, Object>{ 'productCode' => ru.productCode, 'expression' => ru.expression,
                'why' => ru.fn == null ? 'Expression form not supported' : (!SUPPORTED.contains(ru.fn) ? 'Function ' + ru.fn + ' not supported' : 'Field ' + ru.token + ' not found on locations') });
        }
        return m;
    }

    @TestVisible static Rule parse(String productCode, String expression, String message) {
        Rule r = new Rule(); r.productCode = productCode; r.expression = expression; r.message = message;
        if (expression == null) return r;
        Matcher mt = FN.matcher(expression);
        if (!mt.matches()) return r;
        r.fn = mt.group(2).toLowerCase(); r.token = mt.group(3); r.field = fieldFor(r.token);
        for (String v : mt.group(4).split(',')) if (String.isNotBlank(v)) r.values.add(v.trim());
        return r;
    }

    /** containsAny: the location's value is one of the rule's values (case-insensitive; empty never matches). */
    @TestVisible static Boolean passes(Rule r, String value) {
        if (String.isBlank(value)) return false;
        Set<String> have = new Set<String>();
        for (String v : value.split(';')) have.add(v.trim().toLowerCase());
        for (String v : r.values) if (have.contains(v.toLowerCase())) return true;
        return false;
    }

    /**
     * Evaluates the matrix for the locations in scope.
     * Returns: total, products {code: {ineligible, reasons[{message, count, field, required, found}], memberIds?}}, rules, matrix,
     * version, contexts, unsupported, evaluatedBy, ms, cached.
     * withMembers = true also returns the ineligible location ids per product (used by the apply gate).
     */
    public static Map<String, Object> evaluate(String quoteId, List<Id> groupIds, List<Id> memberIds, List<Id> targetGroupIds,
                                               String connectionType, String city, Set<String> productCodes, Boolean withMembers) {
        Long t0 = System.currentTimeMillis();
        groupIds = groupIds == null ? new List<Id>() : groupIds; memberIds = memberIds == null ? new List<Id>() : memberIds;
        targetGroupIds = targetGroupIds == null ? new List<Id>() : targetGroupIds;
        withMembers = withMembers == true;
        String w = 'vlocity_cmt__QuoteId__c = :quoteId';
        if (!groupIds.isEmpty() && !memberIds.isEmpty()) w += ' AND (vlocity_cmt__QuoteGroupId__c IN :groupIds OR Id IN :memberIds)';
        else if (!groupIds.isEmpty()) w += ' AND vlocity_cmt__QuoteGroupId__c IN :groupIds';
        else if (!memberIds.isEmpty()) w += ' AND Id IN :memberIds';
        if (!targetGroupIds.isEmpty()) w += ' AND vlocity_cmt__QuoteGroupId__c IN :targetGroupIds';
        if (String.isNotBlank(connectionType)) w += ' AND vlocity_cmt__BroadbandConnectionType__c = :connectionType';
        if (String.isNotBlank(city)) w += ' AND vlocity_cmt__City__c = :city';

        Matrix mx = matrix();
        // cache: same scope, products, matrix version and location data gives the same answer
        Datetime lastChange = null;
        for (AggregateResult ar : Database.query('SELECT MAX(LastModifiedDate) d, COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE ' + w)) lastChange = (Datetime) ar.get('d');
        List<String> pc = productCodes == null ? new List<String>() : new List<String>(productCodes); pc.sort();
        String key = 'elig' + EncodingUtil.convertToHex(Crypto.generateDigest('MD5', Blob.valueOf(String.join(new List<Object>{ quoteId, groupIds, memberIds, targetGroupIds,
            connectionType, city, String.join(pc, ','), mx.versionId, lastChange, withMembers }, '|'))));
        Map<String, Object> hit = (Map<String, Object>) EsmCache.get(key);
        if (hit != null) { hit.put('cached', true); hit.put('ms', System.currentTimeMillis() - t0); return hit; }

        List<Rule> rules = new List<Rule>();
        for (Rule r : mx.rules) if (productCodes == null || productCodes.isEmpty() || productCodes.contains(r.productCode)) rules.add(r);
        List<String> fields = new List<String>();
        for (Rule r : rules) if (!fields.contains(r.field)) fields.add(r.field);

        Integer total = Database.countQuery('SELECT COUNT() FROM vlocity_cmt__QuoteMember__c WHERE ' + w);
        // one grouped query: the distinct contexts and how many locations each has
        List<Map<String, Object>> contexts = new List<Map<String, Object>>();
        if (!fields.isEmpty()) {
            List<String> sel = new List<String>();
            for (Integer i = 0; i < fields.size(); i++) sel.add(fields[i] + ' f' + i);
            for (AggregateResult ar : Database.query('SELECT ' + String.join(sel, ', ') + ', COUNT(Id) n FROM vlocity_cmt__QuoteMember__c WHERE ' + w +
                                                     ' GROUP BY ' + String.join(fields, ', ') + ' LIMIT 2000')) {
                Map<String, String> vals = new Map<String, String>();
                for (Integer i = 0; i < fields.size(); i++) vals.put(fields[i], ar.get('f' + i) == null ? '' : String.valueOf(ar.get('f' + i)));
                contexts.add(new Map<String, Object>{ 'values' => vals, 'n' => (Integer) ar.get('n') });
            }
        }

        // each distinct context evaluated once per product; a location is ineligible when any of the product's rules fails
        Map<String, List<Rule>> byProduct = new Map<String, List<Rule>>();
        for (Rule r : rules) { if (!byProduct.containsKey(r.productCode)) byProduct.put(r.productCode, new List<Rule>()); byProduct.get(r.productCode).add(r); }
        Map<String, Object> products = new Map<String, Object>();
        for (String code : byProduct.keySet()) {
            Integer blocked = 0;
            List<Map<String, String>> failing = new List<Map<String, String>>();
            Map<Integer, Map<String, Integer>> foundBy = new Map<Integer, Map<String, Integer>>();
            List<Rule> prules = byProduct.get(code);
            for (Map<String, Object> c : contexts) {
                Map<String, String> vals = (Map<String, String>) c.get('values'); Integer n = (Integer) c.get('n');
                Boolean fail = false;
                for (Integer ri = 0; ri < prules.size(); ri++) {
                    Rule r = prules[ri];
                    String v = vals.get(r.field);
                    if (!passes(r, v)) {
                        fail = true;
                        if (!foundBy.containsKey(ri)) foundBy.put(ri, new Map<String, Integer>());
                        String label = String.isBlank(v) ? 'Not set' : v;
                        Map<String, Integer> f = foundBy.get(ri); f.put(label, (f.containsKey(label) ? f.get(label) : 0) + n);
                    }
                }
                if (fail) { blocked += n; failing.add(vals); }
            }
            List<Object> reasons = new List<Object>();
            for (Integer ri = 0; ri < prules.size(); ri++) if (foundBy.containsKey(ri)) {
                Rule r = prules[ri];
                Integer cnt = 0; for (Integer x : foundBy.get(ri).values()) cnt += x;
                reasons.add(new Map<String, Object>{ 'message' => r.message, 'count' => cnt, 'field' => r.field, 'required' => r.values, 'found' => foundBy.get(ri) });
            }
            Map<String, Object> entry = new Map<String, Object>{ 'ineligible' => blocked, 'reasons' => reasons };
            if (withMembers && blocked > 0) entry.put('memberIds', idsFor(w, quoteId, groupIds, memberIds, targetGroupIds, connectionType, city, failing));
            products.put(code, entry);
        }
        Map<String, Object> out = new Map<String, Object>{
            'total' => total, 'products' => products, 'rules' => rules.size(), 'matrix' => mx.name, 'version' => mx.versionNumber,
            'contexts' => contexts.size(), 'unsupported' => mx.unsupported, 'cached' => false,
            'evaluatedBy' => 'ESM eligibility matrix ' + mx.name + (mx.versionNumber == null ? '' : ' v' + mx.versionNumber.stripTrailingZeros().toPlainString()) + ', evaluated per distinct location context' };
        EsmCache.put(key, out, 600);
        out.put('ms', System.currentTimeMillis() - t0);
        return out;
    }

    /** Ids of the locations in scope whose context is one of the failing contexts. */
    private static List<Id> idsFor(String w, String quoteId, List<Id> groupIds, List<Id> memberIds, List<Id> targetGroupIds,
                                   String connectionType, String city, List<Map<String, String>> failing) {
        List<String> ors = new List<String>();
        for (Map<String, String> vals : failing) {
            List<String> ands = new List<String>();
            for (String f : vals.keySet()) ands.add(String.isBlank(vals.get(f)) ? f + ' = null' : f + ' = \'' + String.escapeSingleQuotes(vals.get(f)) + '\'');
            ors.add('(' + String.join(ands, ' AND ') + ')');
        }
        List<Id> out = new List<Id>();
        if (ors.isEmpty()) return out;
        for (vlocity_cmt__QuoteMember__c m : Database.query('SELECT Id FROM vlocity_cmt__QuoteMember__c WHERE ' + w + ' AND (' + String.join(ors, ' OR ') + ') LIMIT 10000')) out.add(m.Id);
        return out;
    }
}
