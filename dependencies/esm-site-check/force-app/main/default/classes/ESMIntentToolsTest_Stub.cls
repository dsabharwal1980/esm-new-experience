/** Test-only stubs shared by the UC-8 intent tool tests. */
@isTest
public class ESMIntentToolsTest_Stub implements ESMIntentCore.ActionInvoker, ESMIntentCore.IpRunner {

    public static Id created;

    public static void install() {
        ESMIntentToolsTest_Stub s = new ESMIntentToolsTest_Stub();
        ESMIntentCore.invoker = s;
        ESMIntentCore.ipRunner = s;
    }

    public Map<String, Object> invoke(String actionName, Map<String, Object> params) {
        if (actionName == 'B2BCmexAsyncJobStatusInvocable') return new Map<String, Object>{ 'status' => 'success', 'asyncJobFound' => false };
        if (actionName == 'B2BCmexCreateQuoteInvocable') return new Map<String, Object>{ 'quoteId' => created };
        if (actionName == 'B2BCmexAddProductsToECInvocable') return new Map<String, Object>{ 'success' => true, 'batchJobId' => '707000000000001AAA' };
        return new Map<String, Object>{ 'isSuccess' => true };
    }

    public Map<String, Object> run(String ipName, Map<String, Object> input) {
        return new Map<String, Object>();
    }
}