@isTest
private class ESMCardsTest {

    static ESMIntentResult res(String mode, Id quoteId, Map<String, Object> details) {
        ESMIntentResult r = ESMIntentResult.ok(mode, quoteId, 'Test message', details);
        if (mode == 'preview') r.previewToken = 'tok';
        r.nextStep = 'Do the next thing.';
        return r;
    }

    static ESMCard one(String tool, ESMIntentResult r) {
        ESMCards.attach(tool, new List<ESMIntentResult>{ r });
        System.assertNotEquals(null, r.card, tool);
        System.assert(String.isNotBlank(r.card.title), tool);
        return r.card;
    }

    @isTest
    static void everyStepGetsACard() {
        Account a = new Account(Name = 'UC8 Cards Acct');
        insert a;
        Opportunity o = new Opportunity(Name = 'UC8 Cards', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today());
        insert o;
        Quote q = new Quote(Name = 'UC8 Cards Quote', OpportunityId = o.Id, Pricebook2Id = Test.getStandardPricebookId());
        insert q;
        insert new List<vlocity_cmt__QuoteMember__c>{
            new vlocity_cmt__QuoteMember__c(Name = 'Ok Site', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__ServiceabilityLastCheckedDate__c = Datetime.now(),
                vlocity_cmt__ServiceabilityData__c = '{"status":"qualified"}', vlocity_cmt__AddressValidationResult__c = 'Valid', vlocity_cmt__MaxDownloadSpeed__c = '1Gbps', vlocity_cmt__BroadbandConnectionType__c = 'Fiber'),
            new vlocity_cmt__QuoteMember__c(Name = 'No Service', vlocity_cmt__QuoteId__c = q.Id, vlocity_cmt__MemberType__c = 'Location', vlocity_cmt__ServiceabilityLastCheckedDate__c = Datetime.now(),
                vlocity_cmt__ServiceabilityData__c = '{"status":"unqualified"}', vlocity_cmt__AddressValidationResult__c = 'Valid', vlocity_cmt__MaxDownloadSpeed__c = '0')
        };
        Map<String, Object> sites = new Map<String, Object>{ 'totalRows' => 3, 'newSites' => 2, 'invalidRows' => 1, 'duplicates' => 0,
            'sample' => new List<Object>{ new Map<String, Object>{ 'name' => 'S1', 'street' => '1 Main', 'city' => 'Austin', 'postalCode' => '73301' } },
            'invalid' => new List<Object>{ new Map<String, Object>{ 'row' => 3, 'error' => 'Missing street address' } } };

        Test.startTest();
        ESMCard c1 = one('add_sites', res('preview', q.Id, sites));
        System.assertEquals(2, c1.buttons.size() - 1, 'confirm + cancel (+ open link)');
        System.assert(c1.hasSections, 'skipped rows are listed');
        one('start_multisite_quote', res('preview', null, new Map<String, Object>{ 'account' => new Map<String, Object>{ 'name' => 'Acme' }, 'quoteName' => 'Q', 'sites' => sites }));
        one('start_multisite_quote', res('commit', null, new Map<String, Object>()));

        ESMCard c2 = one('qualify_sites', res('commit', q.Id, null));
        System.assert(c2.progressLabel.startsWith('2 of 2'), c2.progressLabel);
        System.assertEquals(2, c2.items.size(), 'one technology + not serviceable');
        System.assertEquals(1, c2.sections.size(), 'sites to look at');

        one('group_sites', res('preview', q.Id, new Map<String, Object>{ 'groupBy' => 'technology', 'skippedNotServiceable' => 1,
            'groups' => new List<Object>{ new Map<String, Object>{ 'groupName' => 'Fiber', 'sites' => 1 } } }));

        one('configure_offer_for_sites', res('preview', q.Id, new Map<String, Object>{ 'targetSites' => 1,
            'priceListEstimatePerSite' => new Map<String, Object>{ 'recurringMonthly' => 60, 'oneTime' => 500 },
            'priceListEstimateTotal' => new Map<String, Object>{ 'recurringMonthly' => 60, 'oneTime' => 500 },
            'priceBreakdownPerSite' => new List<Object>{ new Map<String, Object>{ 'item' => 'Offer', 'level' => 'offer', 'recurringMonthly' => 30, 'oneTime' => 0 } },
            'needsInput' => new List<Object>{ new Map<String, Object>{ 'product' => 'Installation', 'attribute' => 'Contact E-Mail' } } }));

        Map<String, Object> totals = new Map<String, Object>{ 'recurringTotal' => 1000, 'oneTimeTotal' => 500 };
        ESMCard pct = one('price_multisite_quote', res('preview', q.Id, new Map<String, Object>{ 'action' => 'discount', 'currentTotals' => totals,
            'customDiscount' => new Map<String, Object>{ 'name' => '10% off', 'amount' => 10, 'method' => 'percent', 'charges' => new List<Object>{ 'Recurring' } } }));
        System.assert(pct.afterRecurring.contains('900'), pct.afterRecurring);
        System.assertEquals('-10%', pct.deltaLabel);
        ESMCard amt = one('price_multisite_quote', res('preview', q.Id, new Map<String, Object>{ 'action' => 'discount', 'currentTotals' => totals,
            'customDiscount' => new Map<String, Object>{ 'name' => '5 off', 'amount' => 5, 'method' => 'amount', 'charges' => new List<Object>{ 'One-time' } },
            'amountWarning' => new Map<String, Object>{ 'linesAffected' => 6, 'linesWithoutCharge' => 3, 'estimatedReduction' => 30 } }));
        System.assertEquals('warning', amt.calloutVariant);
        one('price_multisite_quote', res('preview', q.Id, new Map<String, Object>{ 'action' => 'discount', 'currentTotals' => totals,
            'discountTemplate' => new Map<String, Object>{ 'name' => '10% OFF', 'type' => 'Account', 'appliesToAllItems' => true } }));
        one('price_multisite_quote', res('preview', q.Id, new Map<String, Object>{ 'action' => 'promotion', 'currentTotals' => totals, 'promotion' => new Map<String, Object>{ 'name' => 'Holiday' } }));
        one('price_multisite_quote', res('preview', q.Id, new Map<String, Object>{ 'action' => 'price', 'currentTotals' => totals, 'affectedLines' => 1,
            'sampleLines' => new List<Object>{ new Map<String, Object>{ 'site' => 'Ok Site', 'product' => 'Offer', 'recurring' => 30, 'oneTime' => 0 } } }));

        ESMCard e = one('get_quote_errors', res('read', q.Id, new Map<String, Object>{ 'validated' => true, 'upToDate' => true, 'errors' => 1, 'sitesWithErrors' => 1, 'warnings' => 0,
            'offerLines' => 1, 'offerLinesChecked' => 1, 'messages' => new List<Object>{ new Map<String, Object>{ 'site' => 'Ok Site', 'product' => 'Installation', 'message' => 'Required attribute missing' } } }));
        System.assertEquals('error', e.badgeVariant);
        System.assertEquals(1, e.sections.size(), 'errors grouped by type');

        one('generate_orders_for_sites', res('read', q.Id, new Map<String, Object>{ 'masterOrder' => new Map<String, Object>{ 'number' => '00000454', 'status' => 'Draft' },
            'subOrders' => 2, 'draft' => 2, 'byStatus' => new Map<String, Object>{ 'Draft' => 2 },
            'sample' => new List<Object>{ new Map<String, Object>{ 'number' => '00000455', 'status' => 'Draft', 'amount' => 24 } } }));
        one('generate_orders_for_sites', res('preview', q.Id, new Map<String, Object>{ 'rootLines' => 1, 'sites' => new Map<String, Object>{ 'total' => 2 },
            'totals' => new Map<String, Object>{ 'recurringPerMonth' => '€24 per month', 'oneTimeCharges' => '€500 one-time' } }));

        ESMCard j = one('track_quote_jobs', res('read', q.Id, new Map<String, Object>{ 'running' => true, 'progress' => new Map<String, Object>{ 'sites' => 2, 'sitesQualified' => 2, 'quoteLines' => 6 },
            'jobs' => new List<Object>{ new Map<String, Object>{ 'type' => 'ESMQuoteValidation', 'status' => 'Processing', 'percent' => 40, 'started' => '2026-10-18T09:00:00Z' } } }));
        System.assertEquals('Validating the quote', j.items[0].title);

        // failures and unknown tools still get a card
        ESMIntentResult bad = ESMIntentResult.fail('commit', q.Id, 'Something went wrong');
        System.assertEquals('error', one('group_sites', bad).badgeVariant);
        one('something_else', res('read', q.Id, null));
        // a broken detail payload falls back to the simple card
        ESMIntentResult broken = res('read', q.Id, null);
        broken.resultJson = '[1,2,3]';
        one('get_quote_errors', broken);
        Test.stopTest();
    }
}