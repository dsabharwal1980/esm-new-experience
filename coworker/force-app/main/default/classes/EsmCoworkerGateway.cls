/** Sends a message to the ESM_Coworker agent in the running user's context through the standard generateAiAgentResponse action. */
public with sharing class EsmCoworkerGateway {
    public static final String AGENT = 'ESM_Coworker';
    public class Reply { public String sessionId; public String text; public Long ms; }
    public class AgentException extends Exception {}
    public interface Invoker { Map<String, Object> invoke(String agentName, String sessionId, String message); }
    @TestVisible static Invoker invoker = new LiveInvoker();

    /** Continues the agent session when there is one; starts a new one when it has expired. */
    public static Reply send(String sessionId, String message) {
        Long started = System.currentTimeMillis();
        Map<String, Object> out;
        try {
            out = invoker.invoke(AGENT, sessionId, message);
        } catch (AgentException e) {
            if (String.isBlank(sessionId)) throw e;
            out = invoker.invoke(AGENT, null, message);
        }
        Reply r = new Reply();
        r.sessionId = (String) out.get('sessionId');
        r.text = text(out.get('agentResponse'));
        r.ms = System.currentTimeMillis() - started;
        return r;
    }

    @TestVisible static String text(Object raw) {
        if (raw == null) return null;
        String s = (raw instanceof String ? (String) raw : JSON.serialize(raw)).trim();
        if (!s.startsWith('{')) return s;
        try {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(s);
            for (String key : new List<String>{ 'value', 'message', 'text' }) if (m.get(key) instanceof String && String.isNotBlank((String) m.get(key))) return (String) m.get(key);
        } catch (Exception e) { return s; }
        return s;
    }

    class LiveInvoker implements Invoker {
        public Map<String, Object> invoke(String agentName, String sessionId, String message) {
            Invocable.Action action = Invocable.Action.createCustomAction('generateAiAgentResponse', agentName);
            action.setInvocationParameter('userMessage', message);
            if (String.isNotBlank(sessionId)) action.setInvocationParameter('sessionId', sessionId);
            List<Invocable.Action.Result> results = action.invoke();
            if (results == null || results.isEmpty()) throw new AgentException('The agent returned nothing');
            if (!results[0].isSuccess()) {
                List<String> errors = new List<String>();
                for (Invocable.Action.Error e : results[0].getErrors()) errors.add(e.getMessage());
                throw new AgentException(String.join(errors, '; '));
            }
            return results[0].getOutputParameters();
        }
    }
}
