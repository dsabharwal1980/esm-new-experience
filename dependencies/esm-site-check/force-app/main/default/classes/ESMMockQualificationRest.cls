/**
 * Optional REST mock endpoints backed by ESMMockQualificationService, so the ESM UI
 * Integration Procedures can return the same mock results as the chat tools.
 *   GET /services/apexrest/esm/mock/addressValidation?street=&city=&state=&postalCode=&name=
 *   GET /services/apexrest/esm/mock/serviceQualification?street=&city=&state=&postalCode=&name=&service=
 */
@RestResource(urlMapping='/esm/mock/*')
global with sharing class ESMMockQualificationRest {

    @HttpGet
    global static void doGet() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        Map<String, String> p = req.params == null ? new Map<String, String>() : req.params;
        Map<String, String> site = new Map<String, String>{
            'SiteName' => p.get('name'),
            'Street' => p.get('street'),
            'City' => p.get('city'),
            'State' => p.get('state'),
            'PostalCode' => p.get('postalCode'),
            'Country' => p.get('country')
        };
        ESMMockQualificationService.Outcome o = ESMMockQualificationService.evaluate(site);
        String path = req.requestURI == null ? '' : req.requestURI.toLowerCase();
        if (path.endsWith('servicequalification')) {
            String svc = String.isNotBlank(p.get('service')) ? p.get('service') : ESMIntentCore.settings().serviceSpecificationName;
            res.statusCode = 200;
            res.responseBody = Blob.valueOf(ESMMockQualificationService.serviceabilityJson(o, p.get('name'), svc));
            return;
        }
        if (path.endsWith('addressvalidation')) {
            Map<String, Object> body = new Map<String, Object>{
                'status' => 'done',
                'validationResult' => o.addressResult == null ? 'valid' : o.addressResult.toLowerCase(),
                'validationMessage' => o.addressMessage,
                'validationDate' => System.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''),
                'provideAlternative' => o.addressResult == 'Partial'
            };
            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(body));
            return;
        }
        res.statusCode = 404;
        res.responseBody = Blob.valueOf('{"error":"Use /esm/mock/addressValidation or /esm/mock/serviceQualification"}');
    }
}