/** An expandable section on a UC-8 card, with an optional action button. */
global class ESMCardSection {
    @AuraEnabled global String title;
    @AuraEnabled global String subtitle;
    @AuraEnabled global String icon;
    @AuraEnabled global String body;
    @AuraEnabled global Boolean hasAction = false;
    @AuraEnabled global String actionLabel;
    @AuraEnabled global String actionMessage;
}