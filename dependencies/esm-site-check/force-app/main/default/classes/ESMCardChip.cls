/** A small tag on a UC-8 card (e.g. a recognised column or an address-quality count). */
global class ESMCardChip {
    @AuraEnabled global String label;
    @AuraEnabled global String variant;
}