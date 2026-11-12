# Scenarios N6 and N7 – sample to test

Quote: **Northgate Retail Estate** (1,242 locations: 1,240 in three quote groups, plus two new Leeds sites that are not in a group yet, Store 0821 Leeds and Store 0822 Leeds).
Open: https://esm264--c.my.salesforce.app/app/c__esmWorkingCart?c__quoteId=0Q0Ws00000ARgi9KAD&c__tab=locations

## N6 – Paste a list from Excel
1. Open **N6_N7_paste_list_Estate.xlsx** and copy cells A4:A8, or copy these five lines:
   ```
   Store 0821 Leeds
   Store 0822 Leeds
   DC 0001 London
   EC1A 4AA
   Store 9999 Nowhere
   ```
2. On the Location tab click **Paste a list**, paste, and click **Find these locations**.
3. Expected: **"Found 10 locations for 4 of 5 pasted values. Not found: Store 9999 Nowhere."** The postcode EC1A 4AA finds 7 London sites (Store 0121, 0301, 0481, 0661 London; Office 0021, 0201 London; DC 0021 London). Select all matching and Export work on the result.

## N7 – Save as quote group
1. With the 10 found locations, click **Save as quote group** and type a name, for example "Pasted sites".
2. Expected: **"2 of these 10 locations are not in a quote group yet and will go into the new group … Left out: 8 already in a group (Retail stores: 4, Regional offices: 2, Distribution centres: 2)"**. The two are Store 0821 and Store 0822 Leeds. The new group starts without products.
3. Click **Cancel** to keep the data ready for the next run. (If you create the group, the two Leeds sites move into it; to rerun N7 they must be taken out of the group again.)
