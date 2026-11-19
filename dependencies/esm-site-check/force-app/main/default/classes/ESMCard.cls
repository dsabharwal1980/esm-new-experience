/** Typed data for the shared UC-8 HXL tool card (header, badge, key figures, table, callout, note, buttons). Filled by ESMCards. */
global class ESMCard {
    @AuraEnabled global String title;
    @AuraEnabled global String subtitle;
    @AuraEnabled global Boolean hasBadge = false;
    @AuraEnabled global String badgeLabel;
    @AuraEnabled global String badgeVariant;
    @AuraEnabled global Boolean hasStats = false;
    @AuraEnabled global List<ESMCardStat> stats = new List<ESMCardStat>();
    @AuraEnabled global Boolean hasRows = false;
    @AuraEnabled global String tableTitle;
    @AuraEnabled global String h1;
    @AuraEnabled global String h2;
    @AuraEnabled global String h3;
    @AuraEnabled global String h4;
    @AuraEnabled global List<ESMCardRow> rows = new List<ESMCardRow>();
    @AuraEnabled global Boolean hasMore = false;
    @AuraEnabled global String moreLabel;
    @AuraEnabled global Boolean hasCallout = false;
    @AuraEnabled global String calloutTitle;
    @AuraEnabled global String calloutText;
    @AuraEnabled global String calloutVariant;
    @AuraEnabled global Boolean hasNote = false;
    @AuraEnabled global String note;
    @AuraEnabled global Boolean hasButtons = false;
    @AuraEnabled global List<ESMCardButton> buttons = new List<ESMCardButton>();
    // progress bar
    @AuraEnabled global Boolean hasProgress = false;
    @AuraEnabled global String progressLabel;
    @AuraEnabled global Decimal progressValue;
    @AuraEnabled global String progressColor;
    // tags (e.g. recognised columns, address quality)
    @AuraEnabled global Boolean hasChips = false;
    @AuraEnabled global String chipsTitle;
    @AuraEnabled global List<ESMCardChip> chips = new List<ESMCardChip>();
    // list items with icon, value and share bar (technologies, groups, products, jobs, order statuses)
    @AuraEnabled global Boolean hasItems = false;
    @AuraEnabled global String itemsTitle;
    @AuraEnabled global List<ESMCardItem> items = new List<ESMCardItem>();
    // expandable sections (skipped rows, sites to look at, errors by type)
    @AuraEnabled global Boolean hasSections = false;
    @AuraEnabled global String sectionsTitle;
    @AuraEnabled global List<ESMCardSection> sections = new List<ESMCardSection>();
    // highlight box (e.g. price per site)
    @AuraEnabled global Boolean hasHighlight = false;
    @AuraEnabled global String highlightLabel;
    @AuraEnabled global String highlightValue;
    @AuraEnabled global String highlightDetail;
    // now -> after comparison
    @AuraEnabled global Boolean hasComparison = false;
    @AuraEnabled global String nowRecurring;
    @AuraEnabled global String nowOneTime;
    @AuraEnabled global String afterRecurring;
    @AuraEnabled global String afterOneTime;
    @AuraEnabled global Boolean hasDelta = false;
    @AuraEnabled global String deltaLabel;
    @AuraEnabled global String deltaVariant;
    @AuraEnabled global String icon;
}