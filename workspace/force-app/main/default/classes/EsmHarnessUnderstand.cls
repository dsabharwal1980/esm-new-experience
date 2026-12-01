/**
 * The "Ask" box: the AI model only understands. It turns the person's words into one capability from the definitions and its inputs
 * in the person's own words; the harness then checks every value against the org, asks when unsure, tries, decides and records.
 * The model never does the work and cannot invent a capability: anything not in the definitions is refused. The request is data only.
 * The model is the one behind the prompt template ESM_Harness_Understand, so it can be changed without touching the code.
 */
public with sharing class EsmHarnessUnderstand {
    public static final String TEMPLATE = 'ESM_Harness_Understand';
    @TestVisible static String cannedGeneration;

    /** { capability, label, kind, inputs } when understood, or { reply } when no capability fits. */
    public static Map<String, Object> understand(String text, Integer selected) {
        if (String.isBlank(text)) return new Map<String, Object>{ 'reply' => 'Ask about the quote, or say what you would like to change.' };
        Map<String, EsmHarness.Capability> caps = EsmHarness.capabilities();
        String raw = generate(text.left(2000), catalogText(caps.values()), selected == null || selected == 0 ? 'Nothing is selected on screen.' : selected + ' sites or groups are selected on screen; "these" or "selected" means them.');
        Map<String, Object> out;
        try {
            String body = raw.substring(raw.indexOf('{'), raw.lastIndexOf('}') + 1);
            out = (Map<String, Object>) JSON.deserializeUntyped(body);
        } catch (Exception e) {
            return new Map<String, Object>{ 'reply' => 'I could not understand that. Try one of the suggestions, or pick from what I can do.' };
        }
        String name = out.get('capability') == null ? '' : String.valueOf(out.get('capability')).trim();
        if (String.isBlank(name) || !caps.containsKey(name)) {
            String reply = out.get('reply') == null ? '' : String.valueOf(out.get('reply'));
            return new Map<String, Object>{ 'reply' => String.isBlank(reply) ? 'That is not something I can do on a quote yet. Pick from what I can do.' : reply.left(500) };
        }
        EsmHarness.Capability c = caps.get(name);
        Map<String, Object> inputs = out.get('inputs') instanceof Map<String, Object> ? (Map<String, Object>) out.get('inputs') : new Map<String, Object>();
        // only the inputs the definition declares
        Set<String> declared = new Set<String>();
        for (Object o : c.inputs) declared.add(String.valueOf(((Map<String, Object>) o).get('name')));
        for (String k : new List<String>(inputs.keySet())) if (!declared.contains(k) || inputs.get(k) == null || String.isBlank(String.valueOf(inputs.get(k))) || (inputs.get(k) instanceof Map<String, Object> && ((Map<String, Object>) inputs.get(k)).isEmpty()) || (inputs.get(k) instanceof List<Object> && ((List<Object>) inputs.get(k)).isEmpty())) inputs.remove(k);
        // never what the person did not say: an offer, settings or quote name for a new quote must come from their own words
        if (c.name == 'Start_Deal') for (String k : new List<String>{ 'offer', 'settings', 'quoteName' }) {
            if (!inputs.containsKey(k)) continue;
            Boolean said = false;
            for (String w : String.valueOf(inputs.get(k)).toLowerCase().split('[^a-z0-9]+')) if (w.length() > 3 && text.toLowerCase().contains(w)) said = true;
            if (!said) inputs.remove(k);
        }
        return new Map<String, Object>{ 'capability' => c.name, 'label' => c.label, 'kind' => c.kind, 'inputs' => inputs };
    }

    @TestVisible static String catalogText(List<EsmHarness.Capability> caps) {
        List<String> lines = new List<String>();
        for (EsmHarness.Capability c : caps) {
            List<String> ins = new List<String>();
            for (Object o : c.inputs) {
                Map<String, Object> d = (Map<String, Object>) o;
                ins.add(d.get('name') + (d.get('required') == true ? ' (required)' : '') + (d.get('description') == null ? '' : ': ' + d.get('description')));
            }
            lines.add('- ' + c.name + ' [' + c.kind + '] ' + c.description + (ins.isEmpty() ? '' : ' Inputs: ' + String.join(ins, '; ')));
        }
        return String.join(lines, '\n');
    }

    static String generate(String text, String catalog, String context) {
        if (Test.isRunningTest()) return cannedGeneration == null ? '{"capability":"","reply":"x"}' : cannedGeneration;
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.isPreview = false;
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ 'Input:Request_Text' => wrap(text), 'Input:Capabilities' => wrap(catalog), 'Input:Screen_Context' => wrap(context) };
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out = ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(TEMPLATE, input);
        return out.generations[0].text;
    }
    static ConnectApi.WrappedValue wrap(String v) { ConnectApi.WrappedValue w = new ConnectApi.WrappedValue(); w.value = v; return w; }
}
