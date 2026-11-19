/**
 * Parses a site list (CSV text) into quote member field maps.
 * Headers are matched with aliases, so files from different sources load without manual mapping.
 */
public with sharing class ESMSiteParser {

    public class Site {
        public Integer row;
        public String name;
        public String street;
        public String city;
        public String state;
        public String postalCode;
        public String country;
        public String error;
        public Boolean duplicate = false;

        public String key() {
            return (String.valueOf(name) + '|' + String.valueOf(street) + '|' + String.valueOf(postalCode)).toLowerCase();
        }

        public Map<String, Object> toMember(String memberType) {
            Map<String, Object> m = new Map<String, Object>{
                'Name' => name,
                'vlocity_cmt__MemberType__c' => String.isBlank(memberType) ? 'Location' : memberType
            };
            if (String.isNotBlank(street)) m.put('vlocity_cmt__StreetAddress__c', street);
            if (String.isNotBlank(city)) m.put('vlocity_cmt__City__c', city);
            if (String.isNotBlank(state)) m.put('vlocity_cmt__State__c', state);
            if (String.isNotBlank(postalCode)) m.put('vlocity_cmt__PostalCode__c', postalCode);
            if (String.isNotBlank(country)) m.put('vlocity_cmt__Country__c', country);
            return m;
        }
    }

    public class ParseResult {
        public Map<String, String> columnMapping = new Map<String, String>();
        public List<String> unmappedColumns = new List<String>();
        public List<Site> valid = new List<Site>();
        public List<Site> invalid = new List<Site>();
        public List<Site> duplicates = new List<Site>();
        public Integer totalRows = 0;
    }

    static final Map<String, Set<String>> ALIASES = new Map<String, Set<String>>{
        'name' => new Set<String>{ 'name', 'site', 'sitename', 'site name', 'location', 'locationname', 'location name', 'site id', 'siteid', 'store', 'store name', 'branch' },
        'street' => new Set<String>{ 'street', 'address', 'street address', 'streetaddress', 'address1', 'address line 1', 'addressline1', 'addr' },
        'city' => new Set<String>{ 'city', 'town', 'locality' },
        'state' => new Set<String>{ 'state', 'region', 'province', 'county', 'st' },
        'postalCode' => new Set<String>{ 'postalcode', 'postal code', 'zip', 'zipcode', 'zip code', 'postcode', 'post code', 'pin', 'pincode' },
        'country' => new Set<String>{ 'country', 'country code', 'countrycode', 'nation' }
    };

    public static ParseResult parse(String csv, Set<String> existingKeys) {
        ParseResult res = new ParseResult();
        if (String.isBlank(csv)) {
            return res;
        }
        List<List<String>> rows = readCsv(csv);
        if (rows.isEmpty()) return res;
        List<String> header = rows[0];
        Map<Integer, String> colToField = new Map<Integer, String>();
        for (Integer i = 0; i < header.size(); i++) {
            String h = header[i] == null ? '' : header[i].trim().toLowerCase().replace('_', ' ');
            String found;
            for (String f : ALIASES.keySet()) {
                if (ALIASES.get(f).contains(h) || ALIASES.get(f).contains(h.replace(' ', ''))) {
                    found = f;
                    break;
                }
            }
            if (found != null && !colToField.values().contains(found)) {
                colToField.put(i, found);
                res.columnMapping.put(header[i], found);
            } else {
                res.unmappedColumns.add(header[i]);
            }
        }
        Set<String> seen = existingKeys == null ? new Set<String>() : new Set<String>(existingKeys);
        for (Integer r = 1; r < rows.size(); r++) {
            List<String> cells = rows[r];
            Boolean blank = true;
            for (String c : cells) if (String.isNotBlank(c)) blank = false;
            if (blank) continue;
            res.totalRows++;
            Site s = new Site();
            s.row = r + 1;
            for (Integer c = 0; c < cells.size(); c++) {
                String f = colToField.get(c);
                String v = cells[c] == null ? null : cells[c].trim();
                if (f == 'name') s.name = v;
                else if (f == 'street') s.street = v;
                else if (f == 'city') s.city = v;
                else if (f == 'state') s.state = v;
                else if (f == 'postalCode') s.postalCode = v;
                else if (f == 'country') s.country = v;
            }
            if (String.isBlank(s.name)) {
                s.name = String.isNotBlank(s.street) ? (s.street + (String.isNotBlank(s.city) ? ', ' + s.city : '')) : null;
            }
            if (String.isBlank(s.name)) {
                s.error = 'Missing site name and address';
                res.invalid.add(s);
                continue;
            }
            if (s.name.length() > 80) s.name = s.name.left(80);
            if (String.isBlank(s.street) || (String.isBlank(s.city) && String.isBlank(s.postalCode))) {
                // a site needs a street plus a city or postal code, otherwise address checks and serviceability cannot work
                s.error = String.isBlank(s.street) ? 'Missing street address' : 'Missing city or postal code';
                res.invalid.add(s);
                continue;
            }
            if (seen.contains(s.key())) {
                s.duplicate = true;
                res.duplicates.add(s);
                continue;
            }
            seen.add(s.key());
            res.valid.add(s);
        }
        return res;
    }

    /** RFC-4180 style CSV reader: quoted fields, escaped quotes, commas/newlines inside quotes. Also accepts tab or semicolon files. */
    public static List<List<String>> readCsv(String text) {
        String delimiter = ',';
        String firstLine = text.substringBefore('\n');
        if (firstLine.countMatches('\t') > firstLine.countMatches(',')) delimiter = '\t';
        else if (firstLine.countMatches(';') > firstLine.countMatches(',')) delimiter = ';';
        List<List<String>> rows = new List<List<String>>();
        if (!text.contains('"')) {
            // fast path for unquoted files (keeps CPU low for thousands of rows)
            for (String line : text.split('\n')) {
                line = line.removeEnd('\r');
                if (String.isBlank(line)) continue;
                rows.add(line.split(delimiter == '\t' ? '\t' : delimiter, -1));
            }
            return rows;
        }
        List<String> row = new List<String>();
        String field = '';
        Boolean inQuotes = false;
        Integer n = text.length();
        Integer i = 0;
        while (i < n) {
            String ch = text.substring(i, i + 1);
            if (inQuotes) {
                if (ch == '"') {
                    if (i + 1 < n && text.substring(i + 1, i + 2) == '"') {
                        field += '"';
                        i++;
                    } else {
                        inQuotes = false;
                    }
                } else {
                    field += ch;
                }
            } else {
                if (ch == '"') {
                    inQuotes = true;
                } else if (ch == delimiter) {
                    row.add(field);
                    field = '';
                } else if (ch == '\n') {
                    row.add(field);
                    rows.add(row);
                    row = new List<String>();
                    field = '';
                } else if (ch != '\r') {
                    field += ch;
                }
            }
            i++;
        }
        if (field != '' || !row.isEmpty()) {
            row.add(field);
            rows.add(row);
        }
        return rows;
    }

    /** Keys of members already on the quote (for de-duplication). */
    public static Set<String> existingKeys(String quoteId) {
        Set<String> keys = new Set<String>();
        for (vlocity_cmt__QuoteMember__c m : [
            SELECT Name, vlocity_cmt__StreetAddress__c, vlocity_cmt__PostalCode__c
            FROM vlocity_cmt__QuoteMember__c WHERE vlocity_cmt__QuoteId__c = :quoteId WITH USER_MODE LIMIT 10000
        ]) {
            keys.add((String.valueOf(m.Name) + '|' + String.valueOf(m.vlocity_cmt__StreetAddress__c) + '|' + String.valueOf(m.vlocity_cmt__PostalCode__c)).toLowerCase());
        }
        return keys;
    }

    public static Map<String, Object> previewSummary(ParseResult p) {
        List<Object> sample = new List<Object>();
        for (Integer i = 0; i < Math.min(5, p.valid.size()); i++) {
            Site s = p.valid[i];
            sample.add(new Map<String, Object>{ 'row' => s.row, 'name' => s.name, 'street' => s.street, 'city' => s.city, 'state' => s.state, 'postalCode' => s.postalCode, 'country' => s.country });
        }
        List<Object> bad = new List<Object>();
        for (Site s : p.invalid) bad.add(new Map<String, Object>{ 'row' => s.row, 'name' => s.name, 'error' => s.error });
        List<Object> dups = new List<Object>();
        for (Integer i = 0; i < Math.min(20, p.duplicates.size()); i++) dups.add(new Map<String, Object>{ 'row' => p.duplicates[i].row, 'name' => p.duplicates[i].name });
        return new Map<String, Object>{
            'totalRows' => p.totalRows,
            'newSites' => p.valid.size(),
            'invalidRows' => p.invalid.size(),
            'duplicates' => p.duplicates.size(),
            'columnMapping' => p.columnMapping,
            'unmappedColumns' => p.unmappedColumns,
            'sample' => sample,
            'invalid' => bad,
            'duplicateRows' => dups
        };
    }
}