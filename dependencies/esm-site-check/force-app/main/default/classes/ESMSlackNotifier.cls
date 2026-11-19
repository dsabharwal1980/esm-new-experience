/**
 * Tells Slack users about their UC-8 background jobs (done or failed).
 *
 * With the "ESM Slack Bot" connection set up (bot token entered by an admin in Setup, never in code or chat) and
 * ESM Intent Setting "Slack Bot Enabled" on:
 *   - a personal DM to the user who started the job (Slack user found by the Salesforce user's e-mail), and
 *   - a reply in the team channel, in ONE thread per quote, mentioning that user, so a deal's history stays together.
 * Otherwise: one message in the team channel through the incoming webhook ("ESM Slack Webhook").
 * Runs in its own future call so it never fails or slows the job that triggered it.
 */
public with sharing class ESMSlackNotifier {

    public static final String NAMED_CREDENTIAL = 'ESM_Slack_Webhook';
    public static final String BOT_CREDENTIAL = 'ESM_Slack_Bot';

    @TestVisible static Boolean configuredOverride;
    @TestVisible static Boolean botOverride;

    /** Webhook address entered (placeholder replaced). */
    public static Boolean isConfigured() {
        if (configuredOverride != null) return configuredOverride;
        List<NamedCredential> ncs = [SELECT Endpoint FROM NamedCredential WHERE DeveloperName = :NAMED_CREDENTIAL LIMIT 1];
        return !ncs.isEmpty() && String.isNotBlank(ncs[0].Endpoint) && ncs[0].Endpoint.startsWith('https://hooks.slack.com/')
            && !ncs[0].Endpoint.contains('REPLACE_ME');
    }

    public static Boolean botEnabled() {
        return botOverride != null ? botOverride : ESMIntentCore.settings().slackBotEnabled == true;
    }

    /** Queues the Slack messages for a job result. Never throws. */
    public static void post(String title, String body, Id targetId) {
        try {
            if (Limits.getFutureCalls() >= Limits.getLimitFutureCalls() || System.isFuture() || System.isBatch()) return;
            if (botEnabled()) sendBot(title, body, targetId == null ? null : String.valueOf(targetId));
            else if (isConfigured()) send(title, body, targetId == null ? null : String.valueOf(targetId));
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Slack post not queued: ' + e.getMessage());
        }
    }

    // ---------------------------------------------------------------- webhook (team channel only)
    @future(callout=true)
    static void send(String title, String body, String targetId) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:' + NAMED_CREDENTIAL);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(10000);
        req.setBody(JSON.serialize(new Map<String, Object>{ 'text' => message(title, body, targetId) }));
        try {
            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() != 200) System.debug(LoggingLevel.WARN, 'Slack webhook returned ' + res.getStatusCode() + ': ' + res.getBody());
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Slack webhook failed: ' + e.getMessage());
        }
    }

    // ---------------------------------------------------------------- bot: personal DM + threaded channel post with mention
    @future(callout=true)
    static void sendBot(String title, String body, String targetId) {
        ESMIntentCore.Settings s = ESMIntentCore.settings();
        Quote q;
        if (String.isNotBlank(targetId) && targetId.startsWith('0Q0')) {
            List<Quote> qs = [SELECT Id, Name, ESM_Slack_Thread__c FROM Quote WHERE Id = :targetId LIMIT 1];
            if (!qs.isEmpty()) q = qs[0];
        }
        String quoteName = q == null ? 'your quote' : q.Name;
        String link = String.isBlank(targetId) ? null : URL.getOrgDomainUrl().toExternalForm() + '/' + targetId;
        Boolean failed = title != null && title.startsWithIgnoreCase('Failed');
        String slackUser;
        try { slackUser = slackUserFor(UserInfo.getUserId(), UserInfo.getUserEmail()); } catch (Exception e) { System.debug(LoggingLevel.WARN, 'Slack user lookup failed: ' + e.getMessage()); }
        String who = slackUser == null ? UserInfo.getName() : '<@' + slackUser + '>';

        // 1. personal DM
        if (s.slackDirectMessages && slackUser != null) {
            try {
                call('chat.postMessage', new Map<String, Object>{ 'channel' => slackUser, 'text' => title + ' - ' + quoteName,
                    'blocks' => blocks(title, body, quoteName, link, failed, 'Ask Slackbot "what\'s next for ' + quoteName + '?" to continue.') });
            } catch (Exception e) { System.debug(LoggingLevel.WARN, 'Slack DM failed: ' + e.getMessage()); }
        }

        // 2. team channel: one thread per quote, reply mentions the user
        String newThread;
        if (s.slackChannelThreads && String.isNotBlank(s.slackChannel)) {
            try {
                String channel = s.slackChannel, ts;
                if (q != null && String.isNotBlank(q.ESM_Slack_Thread__c) && q.ESM_Slack_Thread__c.contains('|')) {
                    channel = q.ESM_Slack_Thread__c.substringBefore('|');
                    ts = q.ESM_Slack_Thread__c.substringAfter('|');
                } else if (q != null) {
                    Map<String, Object> parent = call('chat.postMessage', new Map<String, Object>{ 'channel' => s.slackChannel,
                        'text' => quoteName + ' - job updates',
                        'blocks' => new List<Object>{ section('*' + esc(quoteName) + '* - job updates' + (link == null ? '' : '\n<' + link + '|Open the quote in Salesforce>')) } });
                    channel = String.valueOf(parent.get('channel'));
                    ts = String.valueOf(parent.get('ts'));
                    newThread = channel + '|' + ts;
                }
                Map<String, Object> reply = new Map<String, Object>{ 'channel' => channel, 'text' => who + ' ' + title,
                    'blocks' => blocks(title, body, quoteName, link, failed, 'Started by ' + who) };
                if (ts != null) reply.put('thread_ts', ts);
                call('chat.postMessage', reply);
            } catch (Exception e) { System.debug(LoggingLevel.WARN, 'Slack channel post failed: ' + e.getMessage()); }
        }
        if (newThread != null) {
            q.ESM_Slack_Thread__c = newThread.left(100);
            Database.update(q, false);
        }
    }

    /** Slack user for a Salesforce user: the Slack Member ID on the user record, else lookup by e-mail (also without a +tag). */
    @TestVisible
    static String slackUserFor(Id userId, String email) {
        List<User> us = [SELECT ESM_Slack_Member_Id__c FROM User WHERE Id = :userId LIMIT 1];
        if (!us.isEmpty() && String.isNotBlank(us[0].ESM_Slack_Member_Id__c)) return us[0].ESM_Slack_Member_Id__c.trim();
        String found = lookupUser(email);
        if (found == null && email != null && email.contains('+')) found = lookupUser(email.replaceAll('\\+[^@]*@', '@'));
        return found;
    }

    /** Slack user id for an e-mail address (null if not found). */
    @TestVisible
    static String lookupUser(String email) {
        if (String.isBlank(email)) return null;
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:' + BOT_CREDENTIAL + '/users.lookupByEmail?email=' + EncodingUtil.urlEncode(email, 'UTF-8'));
        req.setMethod('GET');
        req.setHeader('Authorization', 'Bearer {!$Credential.Password}');
        req.setTimeout(10000);
        Map<String, Object> res = (Map<String, Object>) JSON.deserializeUntyped(new Http().send(req).getBody());
        if (res.get('ok') != true) return null;
        return String.valueOf(((Map<String, Object>) res.get('user')).get('id'));
    }

    @TestVisible
    static Map<String, Object> call(String method, Map<String, Object> payload) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:' + BOT_CREDENTIAL + '/' + method);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json; charset=utf-8');
        req.setHeader('Authorization', 'Bearer {!$Credential.Password}');
        req.setTimeout(10000);
        req.setBody(JSON.serialize(payload));
        Map<String, Object> res = (Map<String, Object>) JSON.deserializeUntyped(new Http().send(req).getBody());
        if (res.get('ok') != true) throw new ESMIntentCore.ToolException('Slack ' + method + ' error: ' + res.get('error'));
        return res;
    }

    @TestVisible
    static List<Object> blocks(String title, String body, String quoteName, String link, Boolean failed, String context) {
        List<Object> b = new List<Object>{
            section((failed ? ':x: ' : ':white_check_mark: ') + '*' + esc(title) + '*' + (String.isBlank(body) || body == title ? '' : '\n' + esc(body).left(2500))),
            new Map<String, Object>{ 'type' => 'context', 'elements' => new List<Object>{ new Map<String, Object>{ 'type' => 'mrkdwn', 'text' => 'Quote: *' + esc(quoteName) + '* | ' + context } } }
        };
        if (link != null) {
            b.add(new Map<String, Object>{ 'type' => 'actions', 'elements' => new List<Object>{
                new Map<String, Object>{ 'type' => 'button', 'text' => new Map<String, Object>{ 'type' => 'plain_text', 'text' => 'Open quote' }, 'url' => link, 'action_id' => 'open_quote' } } });
        }
        return b;
    }

    static Map<String, Object> section(String mrkdwn) {
        return new Map<String, Object>{ 'type' => 'section', 'text' => new Map<String, Object>{ 'type' => 'mrkdwn', 'text' => mrkdwn } };
    }

    @TestVisible
    static String message(String title, String body, String targetId) {
        String recordName = '';
        if (String.isNotBlank(targetId) && targetId.startsWith('0Q0')) {
            List<Quote> qs = [SELECT Name FROM Quote WHERE Id = :targetId WITH USER_MODE LIMIT 1];
            if (!qs.isEmpty()) recordName = qs[0].Name;
        }
        String link = String.isBlank(targetId) ? '' : '\n<' + URL.getOrgDomainUrl().toExternalForm() + '/' + targetId + '|Open ' + (String.isBlank(recordName) ? 'record' : recordName) + ' in Salesforce>';
        return '*' + esc(title) + '*' + (String.isBlank(body) || body == title ? '' : '\n' + esc(body)) + link;
    }

    static String esc(String s) {
        return s == null ? '' : s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;');
    }
}