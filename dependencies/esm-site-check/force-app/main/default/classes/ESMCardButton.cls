/** A card button: either opens a link or sends a message back to the assistant (which then follows the normal preview / confirm rules). */
global class ESMCardButton {
    @AuraEnabled global String label;
    @AuraEnabled global String variant;
    @AuraEnabled global Boolean isLink = false;
    @AuraEnabled global Boolean isMessage = false;
    @AuraEnabled global String url;
    @AuraEnabled global String message;
}