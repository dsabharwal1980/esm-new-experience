/** A list entry on a UC-8 card: icon, title, subtitle, value, optional share bar, status tag and action. */
global class ESMCardItem {
    @AuraEnabled global String icon;
    @AuraEnabled global String iconColor;
    @AuraEnabled global String title;
    @AuraEnabled global String subtitle;
    @AuraEnabled global String value;
    @AuraEnabled global String detail;
    @AuraEnabled global Boolean hasBar = false;
    @AuraEnabled global Decimal percent;
    @AuraEnabled global String barColor;
    @AuraEnabled global Boolean hasBadge = false;
    @AuraEnabled global String badgeLabel;
    @AuraEnabled global String badgeVariant;
}