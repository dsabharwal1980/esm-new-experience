@IsTest
private class EsmCwMatchTest {
    /** a catalog that has nothing to do with the BT demo */
    static List<Object> catalog() {
        List<Object> c = new List<Object>();
        String[][] rows = new String[][]{
            new String[]{ 'SD-WAN Branch 100M', 'SD-WAN', 'Enterprise Networking' }, new String[]{ 'SD-WAN Branch 1G', 'SD-WAN', 'Enterprise Networking' },
            new String[]{ 'Dedicated Internet Access 1 Gbps', 'Internet', 'Connectivity' }, new String[]{ 'Dedicated Internet Access 10 Gbps', 'Internet', 'Connectivity' },
            new String[]{ 'Business Fiber 300', 'Internet', 'Connectivity' }, new String[]{ 'Business Fiber 1000', 'Internet', 'Connectivity' },
            new String[]{ 'Managed Wi-Fi Standard', 'Wi-Fi', 'Managed Services' }, new String[]{ 'Managed Wi-Fi Premium', 'Wi-Fi', 'Managed Services' },
            new String[]{ 'Cloud Voice', 'Voice', 'Collaboration' } };
        Integer i = 0;
        for (String[] r : rows) c.add(new Map<String, Object>{ 'id' => 'p' + (i++), 'name' => r[0], 'family' => r[1], 'catalog' => r[2], 'pricebookEntryId' => 'pbe' + i });
        return c;
    }
    static String names(List<Map<String, Object>> l) { List<String> o = new List<String>(); for (Map<String, Object> p : l) o.add(String.valueOf(p.get('name'))); return String.join(o, ' | '); }

    @IsTest
    static void ranksAnyCatalogWithoutConfiguration() {
        EsmCwMatch.wordingOverride = new List<ESM_Coworker_Wording__mdt>();
        List<Object> cat = catalog();
        System.assertEquals('SD-WAN Branch 1G', names(EsmCwMatch.rank('SD-WAN 1 Gbps', '', cat)), 'speed decides between the SD-WAN offers');
        System.assertEquals('Business Fiber 300', names(EsmCwMatch.rank('Business fiber internet 300 Mbps', '', cat)), 'bare number in the name is a speed');
        System.assertEquals('Business Fiber 1000', names(EsmCwMatch.rank('Business fiber 1 Gbps', '', cat)), '1 Gbps = 1000');
        System.assertEquals('Dedicated Internet Access 10 Gbps', names(EsmCwMatch.rank('dedicated internet access', '10G', cat)), 'speed from the bandwidth column');
        String wifi = names(EsmCwMatch.rank('Managed Wi-Fi', '', cat));
        System.assert(wifi.contains('Standard') && wifi.contains('Premium'), 'two tiers stay a choice: ' + wifi);
        System.assertEquals('Managed Wi-Fi Premium', names(EsmCwMatch.rank('Managed Wi-Fi', 'premium coverage', cat)), 'a tier word in the extras decides');
        System.assertEquals('Cloud Voice', names(EsmCwMatch.rank('cloud voice', '', cat)), 'exact name');
        System.assert(EsmCwMatch.lastConfident);
        System.assertEquals('Managed Wi-Fi Standard | Managed Wi-Fi Premium', names(EsmCwMatch.rank('Managed Wi-Fi', '', cat)));
        EsmCwMatch.rank('Managed network', '', cat);
        System.assertEquals(false, EsmCwMatch.lastConfident, 'a match on one word of the wording is not picked without asking');
        System.assertEquals('Business Fiber 300', names(EsmCwMatch.rank('business fiber 300', '', cat)), 'a bare number is a speed the catalog sells');
        System.assertEquals('', names(EsmCwMatch.rank('satellite backup', '', cat)), 'nothing matches: the user is asked');
        cat.add(new Map<String, Object>{ 'id' => 'ip', 'name' => 'Additional IP Range', 'family' => 'Internet', 'pricebookEntryId' => 'pbeip' });
        System.assertEquals('Dedicated Internet Access 1 Gbps', names(EsmCwMatch.rank('Dedicated internet', '1000 Mbps Static IP', cat)), 'notes words do not outweigh the service wording');
    }

    @IsTest
    static void configuredPhrasesWidenTheWording() {
        EsmCwMatch.wordingOverride = new List<ESM_Coworker_Wording__mdt>{ new ESM_Coworker_Wording__mdt(Phrase__c = 'DIA', Means__c = 'Dedicated Internet Access', Kind__c = 'Catalog'),
            new ESM_Coworker_Wording__mdt(Phrase__c = 'diverse', Means__c = 'Dual', Kind__c = 'Setting') };
        System.assertEquals('Dedicated Internet Access 1 Gbps', names(EsmCwMatch.rank('DIA 1Gbps', '', catalog())));
        System.assertEquals(0, EsmCwMatch.catalogTerms('social media wall').size(), 'phrases match whole words only');
        EsmCwMatch.Pick p = EsmCwMatch.settingValue('Resilience', new List<String>{ 'Single', 'Dual' }, 'two diverse paths');
        System.assertEquals('Dual', p.value);
        EsmCwMatch.Pick none = EsmCwMatch.settingValue('Resilience', new List<String>{ 'Single', 'Dual' }, 'triple');
        System.assertEquals(null, none.value); System.assert(none.asked, 'a value the setting does not have becomes a question');
    }

    @IsTest
    static void settingsAreMatchedToTheirOwnValues() {
        EsmCwMatch.wordingOverride = new List<ESM_Coworker_Wording__mdt>();
        System.assertEquals('36 Months', EsmCwMatch.settingValue('Contract Term', new List<String>{ '12 Months', '36 Months' }, '3 years').value);
        System.assertEquals('60 months', EsmCwMatch.settingValue('Commitment', new List<String>{ '24 months', '60 months' }, '60 mths').value);
        EsmCwMatch.Pick t = EsmCwMatch.settingValue('Contract term', new List<String>{ '12 months', '24 months' }, '48 months');
        System.assertEquals(null, t.value); System.assertEquals('48 months', t.want);
        System.assertEquals('1 Gbps', EsmCwMatch.settingValue('Port speed', new List<String>{ '100 Mbps', '1 Gbps', '10 Gbps' }, '1000 Mbps').value);
        System.assertEquals('Premium', EsmCwMatch.settingValue('Support level', new List<String>{ 'Standard', 'Premium' }, 'premium support with 4h fix').value);
        System.assertEquals(null, EsmCwMatch.settingValue('Support level', new List<String>{ 'Standard', 'Premium' }, '').value);
    }

    @IsTest
    static void postcodesByCountry() {
        System.assertEquals(null, EsmCwMatch.postcodeProblem('LS1 4AB', 'United Kingdom'));
        System.assertNotEquals(null, EsmCwMatch.postcodeProblem('HU1 XYZ', 'UK'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('94105', 'United States'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('94105-1234', 'USA'));
        System.assertNotEquals(null, EsmCwMatch.postcodeProblem('LS1 4AB', 'United States'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('10115', 'Germany'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('560001', 'India'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('D02 X285', 'Ireland'));
        System.assertEquals(null, EsmCwMatch.postcodeProblem('1000-205', 'Portugal'), 'unknown country: any plausible code');
        System.assertEquals(null, EsmCwMatch.postcodeProblem('', 'United Arab Emirates'), 'no postcodes there');
        System.assertEquals('postcode missing', EsmCwMatch.postcodeProblem('', null));
    }

    @IsTest
    static void speedsAndTokens() {
        System.assertEquals(1600, EsmCwMatch.mbps('1.6G'));
        System.assertEquals(500, EsmCwMatch.mbps('up to 500 Mbps'));
        System.assertEquals(null, EsmCwMatch.mbps('36 months'));
        System.assert(EsmCwMatch.offerSpeeds(new Map<String, Object>{ 'name' => 'Fibre 900 Pro' }).contains(900));
        System.assert(EsmCwMatch.offerSpeeds(new Map<String, Object>{ 'name' => 'Net', 'attributes' => new Map<String, Object>{ 'Speed' => new List<Object>{ '100 Mbps', '1 Gbps' } } }).contains(1000));
        System.assertEquals(new List<String>{ 'leased', 'line' }, EsmCwMatch.tokens('A leased line for each site'));
    }
}
