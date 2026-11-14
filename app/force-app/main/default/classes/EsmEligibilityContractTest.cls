/**
 * Contract test against the org's own eligibility matrix (reads org data on purpose).
 * Fails when ESM's matrix contains a rule the Bulk Eligibility API cannot evaluate (new function, compound expression or a context
 * word that is not a location field), so the gap is seen in the pipeline before users rely on the counts.
 */
@IsTest(SeeAllData=true)
private class EsmEligibilityContractTest {
    @IsTest
    static void everyMatrixRuleIsEvaluated() {
        EsmEligibility.Matrix m = EsmEligibility.matrix();
        if (m.versionId == null) return;   // org without an eligibility matrix
        System.assertEquals('[]', JSON.serialize(m.unsupported), 'Rules the Bulk Eligibility API cannot evaluate: ' + JSON.serialize(m.unsupported));
    }
}
