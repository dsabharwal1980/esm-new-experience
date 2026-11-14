# Document reading – test results (2026-11-14)

Plans only (nothing applied), run with `tools/run_document_plans.py` on the quote "Northgate Retail - New Sites (demo)" in esm264. Spreadsheets and CSVs were read by the panel's own reader (`readFile.test.ts`). Generic files are in `data/test-documents/generic` (US branches, EU semicolon CSV, a list without a name column, a hotel RFP).

```

### Northgate_attribute_check.xlsx  (8s, Done)
  · 24 rows read from Northgate_attribute_check.xlsx
  · 24 on the quote · 0 new · 0 need your input
  · BT Net 1G · 6 sites; Full Fibre 300 Enhanced · 10 sites; "Full Fibre 500" (choose) · 8 sites
  · 3 items need your choice
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 3 sites · Sites sheet, rows 5, 7, 9
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 3 sites · Sites sheet, rows 6, 8, 10
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps'} · 4 sites · Sites sheet, rows 11–14
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '24 months'} · 6 sites · Sites sheet, rows 15–20
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '12 months'} · 8 sites · Sites sheet, rows 21–28
  question: "60 months" is not offered for contract term · Sites sheet, rows 11–14 | choices: 12 months, 24 months, 36 months, Leave unset (default 24 months)
  question: "Full Fibre 500" 500 Mbps · 8 sites · Sites sheet, rows 21–28 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: 6 of the 6 sites for BT Net 1G already have BT Net Managed (quote group line, Distribution centres) (6), Additional IP Range (quote group line, Distribution centres) (6) · Sites sheet, rows 5, 7, 9, Sites sheet, rows 6, 8, 10 | choices: Add alongside: they keep what they have and also get BT Net 1G, Skip these 6 sites: only the others get BT Net 1G

### Northgate_full_estate_1300_rows.xlsx  (6s, Done)
  · 1300 rows read from Northgate_full_estate_1300_rows.xlsx
  · 1240 on the quote · 52 new · 8 need your input
  · "1G leased line" (choose) · 30 sites; BT Net 1G · 30 sites; "Digital Voice" (choose) · 120 sites; Full Fibre 300 Enhanced · 240 sites; +1 more
  · 5 items need your choice
  need input: Store 0001 London – listed twice in the file (Site schedule sheet, row 1300 · NG-1296)
  need input: Store 1311 Coventry – postcode missing (Site schedule sheet, row 1297 · NG-1293)
  need input: Unit 7, Thorpe Park – partial address (Site schedule sheet, row 1298 · NG-1294)
  need input: Store 1312 Hull – postcode not valid for United Kingdom (Site schedule sheet, row 1299 · NG-1295)
  need input: Store 999 – partial address (Site schedule sheet, row 1301 · NG-1297)
  need input: Store 1499 – postcode not valid for United Kingdom (Site schedule sheet, row 1302 · NG-1298)
  line: "1G leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 30 sites · Site schedule sheet, rows 5, 7, 9, 11, 13, 15, … and 24 more · NG-0001, NG-0003 … NG-0059
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 30 sites · Site schedule sheet, rows 6, 8, 10, 12, 14, 16, … and 24 more · NG-0002, NG-0004 … NG-0060
  line: "Digital Voice" -> (choose)  · 120 sites · Site schedule sheet, rows 65, 68, 71, 74, 77, 80, … and 114 more · NG-0061, NG-0064 … NG-0418
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '36 months'} · 240 sites · Site schedule sheet, rows 66, 67, 69, 70, 72, 73, 75, 76, 78, 79, 81, 82, … and 228 more · NG-0062, NG-0063 … NG-0420
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps'} · 164 sites · Site schedule sheet, rows 425, 430, 435, 440, 445, 450, … and 158 more · NG-0421, NG-0426 … NG-1236
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 656 sites · Site schedule sheet, rows 426–429, 431–434, 436–439, 441–444, 446–449, 451–454, … and 632 more · NG-0422, NG-0423 … NG-1240
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps'} · 11 sites · Site schedule sheet, rows 1245, 1250, 1255, 1260, 1265, 1270, … and 5 more · NG-1241, NG-1246 … NG-1291
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 41 sites · Site schedule sheet, rows 1246–1249, 1251–1254, 1256–1259, 1261–1264, 1266–1269, 1271–1274, … and 17 more · NG-1242, NG-1243 … NG-1292
  question: "1G leased line" 1 Gbps · 30 sites · Site schedule sheet, rows 5, 7, 9, 11, 13, 15, … and 24 more · NG-0001, NG-0003 … NG-0059 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out
  question: "Digital Voice" · 120 sites · Site schedule sheet, rows 65, 68, 71, 74, 77, 80, … and 114 more · NG-0061, NG-0064 … NG-0418 | choices: Digital Voice Essential, Digital Voice Premium, Digital Voice Standard, Leave these sites out
  question: "Full Fibre 500" 500 Mbps · 872 sites · Site schedule sheet, rows 425, 430, 435, 440, 445, 450, … and 158 more · NG-0421, NG-0426 … NG-1236 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "48 months" is not offered for contract term · Site schedule sheet, rows 425, 430, 435, 440, 445, 450, … and 158 more · NG-0421, NG-0426 … NG-1236 | choices: 12 months, 24 months, 36 months, Leave unset (default 24 months)
  question: 30 of the 30 sites for BT Net 1G already have BT Net Managed (quote group line, Distribution centres) (30), Additional IP Range (quote group line, Distribution centres) (30) · Site schedule sheet, rows 6, 8, 10, 12, 14, 16, … and 24 more · NG-0002, NG-0004 … NG-0060 | choices: Add alongside: they keep what they have and also get BT Net 1G, Skip these 30 sites: only the others get BT Net 1G

### Northgate_new_openings_2027.xlsx  (5s, Done)
  · 26 rows read from Northgate_new_openings_2027.xlsx
  · 0 on the quote · 24 new · 2 need your input
  · Full Fibre 500 Pro · 18 sites; Full Fibre 300 Enhanced · 3 sites; BT Net 1G · 3 sites
  need input: Store 1519 Perth – postcode not valid for United Kingdom (New sites sheet, row 29 · NEW-025)
  need input: Store 1520 Ely – town missing (New sites sheet, row 30 · NEW-026)
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 18 sites · New sites sheet, rows 5–22 · NEW-001, NEW-002 … NEW-018
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '36 months'} · 3 sites · New sites sheet, rows 23–25 · NEW-019, NEW-020, NEW-021
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 3 sites · New sites sheet, rows 26–28 · NEW-022, NEW-023, NEW-024

### Northgate_quick_start_12_stores.csv  (5s, Done)
  · 12 rows read from Northgate_quick_start_12_stores.csv
  · 12 on the quote · 0 new · 0 need your input
  · Full Fibre 500 Pro · 12 sites
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 12 sites · rows 2–13

### Northgate_site_schedule.xlsx  (5s, Done)
  · 220 rows read from Northgate_site_schedule.xlsx
  · 201 on the quote · 15 new · 4 need your input
  · "1G leased line" (choose) · 6 sites; BT Net 1G · 6 sites; Full Fibre 300 Enhanced · 38 sites; "Digital Voice" (choose) · 18 sites; +1 more
  · 5 items need your choice
  need input: Store 1311 Coventry – postcode missing (Site schedule sheet, row 220 · NG-0216)
  need input: Unit 7, Thorpe Park – partial address (Site schedule sheet, row 221 · NG-0217)
  need input: Store 1312 Hull – postcode not valid for United Kingdom (Site schedule sheet, row 222 · NG-0218)
  need input: Store 999 – partial address (Site schedule sheet, row 224 · NG-0220)
  line: "1G leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 5 sites · Site schedule sheet, rows 5, 7, 9, 11, 13 · NG-0001, NG-0003 … NG-0009
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 5 sites · Site schedule sheet, rows 6, 8, 10, 12, 14 · NG-0002, NG-0004 … NG-0010
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '36 months'} · 36 sites · Site schedule sheet, rows 15, 16, 18, 19, 21, 22, 24, 25, 27, 28, 30, 31, … and 24 more · NG-0011, NG-0012 … NG-0063
  line: "Digital Voice" -> (choose)  · 17 sites · Site schedule sheet, rows 17, 20, 23, 26, 29, 32, … and 11 more · NG-0013, NG-0016 … NG-0061
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 110 sites · Site schedule sheet, rows 68, 69, 71–74, 76–79, 81–84, 86–89, 91–94, … and 88 more · NG-0064, NG-0065 … NG-0200
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps'} · 28 sites · Site schedule sheet, rows 70, 75, 80, 85, 90, 95, … and 22 more · NG-0066, NG-0071 … NG-0219
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps'} · 2 sites · Site schedule sheet, rows 205, 210 · NG-0201, NG-0206
  line: "Full Fibre 500" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 8 sites · Site schedule sheet, rows 206–209, 211–214 · NG-0202, NG-0203 … NG-0210
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '36 months'} · 2 sites · Site schedule sheet, rows 215, 216 · NG-0211, NG-0212
  line: "Digital Voice" -> (choose)  · 1 sites · Site schedule sheet, row 217 · NG-0213
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · Site schedule sheet, row 218 · NG-0214
  line: "1G leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · Site schedule sheet, row 219 · NG-0215
  question: "1G leased line" 1 Gbps · 6 sites · Site schedule sheet, rows 5, 7, 9, 11, 13 · NG-0001, NG-0003 … NG-0009 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out
  question: "Digital Voice" · 18 sites · Site schedule sheet, rows 17, 20, 23, 26, 29, 32, … and 11 more · NG-0013, NG-0016 … NG-0061 | choices: Digital Voice Essential, Digital Voice Premium, Digital Voice Standard, Leave these sites out
  question: "Full Fibre 500" 500 Mbps · 148 sites · Site schedule sheet, rows 68, 69, 71–74, 76–79, 81–84, 86–89, 91–94, … and 88 more · NG-0064, NG-0065 … NG-0200 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "48 months" is not offered for contract term · Site schedule sheet, rows 70, 75, 80, 85, 90, 95, … and 22 more · NG-0066, NG-0071 … NG-0219 | choices: 12 months, 24 months, 36 months, Leave unset (default 24 months)
  question: 5 of the 5 sites for BT Net 1G already have BT Net Managed (quote group line, Distribution centres) (5), Additional IP Range (quote group line, Distribution centres) (5) · Site schedule sheet, rows 6, 8, 10, 12, 14 · NG-0002, NG-0004 … NG-0010 | choices: Add alongside: they keep what they have and also get BT Net 1G, Skip these 5 sites: only the others get BT Net 1G

### Northgate_tender_workbook_multi_sheet.xlsx  (5s, Done)
  · 42 rows read from Northgate_tender_workbook_multi_sheet.xlsx
  · 42 on the quote · 0 new · 0 need your input
  · "1G leased line" (choose) · 6 sites; Full Fibre 300 Enhanced · 36 sites
  · 1 item needs your choice
  line: "1G leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps'} · 6 sites · Sites sheet, rows 5–10
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_TERM': '36 months'} · 36 sites · Sites sheet, rows 11–46
  question: "1G leased line" · 6 sites · Sites sheet, rows 5–10 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out

### Northgate_three_offers_by_site_type.xlsx  (5s, Done)
  · 124 rows read from Northgate_three_offers_by_site_type.xlsx
  · 124 on the quote · 0 new · 0 need your input
  · BT Net 1G · 6 sites; Full Fibre 300 Enhanced · 36 sites; Full Fibre 500 Pro · 82 sites
  · 1 item needs your choice
  line: "BT Net 1G" -> BT Net 1G {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 6 sites · Sites sheet, rows 5–10
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '36 months'} · 36 sites · Sites sheet, rows 11–46
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '24 months'} · 82 sites · Sites sheet, rows 47–128
  question: 6 of the 6 sites for BT Net 1G already have BT Net Managed (quote group line, Distribution centres) (6), Additional IP Range (quote group line, Distribution centres) (6) · Sites sheet, rows 5–10 | choices: Add alongside: they keep what they have and also get BT Net 1G, Skip these 6 sites: only the others get BT Net 1G

### Northgate_unknown_products.xlsx  (5s, Done)
  · 15 rows read from Northgate_unknown_products.xlsx
  · 15 on the quote · 0 new · 0 need your input
  · Meraki MX SD-WAN · 5 sites; BT Net Managed · 5 sites; Full Fibre 500 Pro · 5 sites
  line: "SD-WAN" -> Meraki MX SD-WAN {'VEPC_ATTR_CONTRACT_TERM': '3 Years'} · 5 sites · Sites sheet, rows 5–9
  line: "Managed Wi-Fi" -> BT Net Managed {'BT_ATTR_MN_TERM': '36 months'} · 5 sites · Sites sheet, rows 10–14
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 5 sites · Sites sheet, rows 15–19

### northgate_branch_export_messy.csv  (5s, Done)
  · 21 rows read from northgate_branch_export_messy.csv
  · 20 on the quote · 0 new · 1 need your input
  · Full Fibre 300 Enhanced · 4 sites; Full Fibre 500 Pro · 16 sites
  need input: Store 0060 Newcastle upon Tyne – listed twice in the file (row 26)
  line: "FTTP 300Mb Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TECHNOLOGY': 'FTTP', 'BT_ATTR_TERM': '36 months'} · 4 sites · rows 5–8
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 16 sites · rows 9–14, 16–25

### northgate_scotland_sites.csv  (5s, Done)
  · 40 rows read from northgate_scotland_sites.csv
  · 30 on the quote · 0 new · 10 need your input
  · "full fibre 500" (choose) · 15 sites; Full Fibre 500 Pro · 15 sites
  · 1 item needs your choice
  need input: Store 1301 York – partial address (row 32)
  need input: Store 1302 York – partial address (row 33)
  need input: Store 1303 Sheffield – partial address (row 34)
  need input: Store 1304 Sheffield – partial address (row 35)
  need input: Store 1305 Nottingham – partial address (row 36)
  need input: Store 1306 Nottingham – partial address (row 37)
  line: "full fibre 500" -> (choose) {'BT_ATTR_TERM': '36 months'} · 8 sites · rows 2, 6, 10, 14, 18, 22, 26, 30
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 15 sites · rows 3, 5, 7, 9, 11, 13, … and 9 more
  line: "full fibre 500" -> (choose) {'BT_ATTR_TERM': '36 months'} · 7 sites · rows 4, 8, 12, 16, 20, 24, 28
  question: "full fibre 500" · 15 sites · rows 2, 6, 10, 14, 18, 22, 26, 30 | choices: Full Fibre 1.6G Enhanced, Full Fibre 1.6G Essential, Full Fibre 1.6G Pro, Full Fibre 150 Enhanced, Leave these sites out

### Northgate_RFP_connectivity_refresh.pdf  (42s, Done)
  · 34 rows read from Northgate_RFP_connectivity_refresh.pdf
  · 30 on the quote · 3 new · 1 need your input
  · "1 Gbps leased line" (choose) · 14 sites; Full Fibre 300 Enhanced · 9 sites; "Digital voice for 2 lines" (choose) · 9 sites; "Full fibre broadband" (choose) · 10 sites
  · 4 items need your choice
  need input: Bristol store – postcode missing (page 2, section 4, row 34)
  line: "1 Gbps leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 14 sites · requirement page 1, section 2 · sites page 2, section 4, rows 1–12, 31, 32
  line: "Full fibre broadband" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_EXTRAS': 'Complete Wi-Fi', 'BT_ATTR_TERM': '36 months'} · 9 sites · requirement page 1, section 2 · sites page 2, section 4, rows 13–20, 33
  line: "Digital voice for 2 lines" -> (choose)  · 9 sites · requirement page 1, section 2 · sites page 2, section 4, rows 13–20, 33
  line: "Full fibre broadband" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps'} · 10 sites · requirement page 1, section 2 · sites page 2, section 4, rows 21–30
  question: "1 Gbps leased line" · 14 sites · requirement page 1, section 2 · sites page 2, section 4, rows 1–12, 31, 32 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out
  question: "Digital voice for 2 lines" · 9 sites · requirement page 1, section 2 · sites page 2, section 4, rows 13–20, 33 | choices: Digital Voice Essential, Digital Voice Premium, Digital Voice Standard, Leave these sites out
  question: "Full fibre broadband" 500 Mbps · 10 sites · requirement page 1, section 2 · sites page 2, section 4, rows 21–30 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "48 months" is not offered for contract term · requirement page 1, section 2 · sites page 2, section 4, rows 21–30 | choices: 12 months, 24 months, 36 months, Leave unset (default 24 months)

### Northgate_RFP_scanned.pdf  (5s, Failed)
  reply: There is no readable text in this document. If it is a scanned PDF, attach the Excel or a text PDF instead.

### Northgate_email_request.pdf  (15s, Done)
  · 5 rows read from Northgate_email_request.pdf
  · 4 on the quote · 1 new · 0 need your input
  · "1 Gbps leased line" (choose) · 2 sites; Full Fibre 300 Enhanced · 2 sites; Full Fibre 500 Pro · 1 sites
  · 1 item needs your choice
  line: "1 Gbps leased line" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 2 sites · rows 1, 2
  line: "Full Fibre 300 Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_TERM': '36 months'} · 2 sites · rows 3, 4
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 1 sites · row 5
  question: "1 Gbps leased line" · 2 sites · rows 1, 2 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out


### Canalside_sites_no_name_column.xlsx  (22s, Done)
  · 3 rows read from Canalside_sites_no_name_column.xlsx
  · 0 on the quote · 3 new · 0 need your input
  · Business Internet Pro · 2 sites; "Unknown satellite link" (choose) · 1 sites
  · 1 item needs your choice
  line: "Business Internet Pro" -> Business Internet Pro  · 2 sites · Sites sheet, rows 2, 3
  line: "Unknown satellite link" -> (choose)  · 1 sites · Sites sheet, row 4
  question: "Unknown satellite link" · 1 sites · Sites sheet, row 4 | choices: Leave these sites out

### HarborFCU_branches_US.xlsx  (5s, Done)
  · 5 rows read from HarborFCU_branches_US.xlsx
  · 0 on the quote · 4 new · 1 need your input
  · "Dedicated internet" (choose) · 1 sites; "Business broadband" (choose) · 2 sites; BT Net 10G · 1 sites
  · 3 items need your choice
  need input: Harbor Drive-thru – postcode not valid for United States (Branches sheet, row 9 · HB-005)
  line: "Dedicated internet" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · Branches sheet, row 5 · HB-001
  line: "Business broadband" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 1 sites · Branches sheet, row 6 · HB-002
  line: "Business broadband" -> (choose) {'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TERM': '24 months'} · 1 sites · Branches sheet, row 7 · HB-003
  line: "Dedicated internet" -> BT Net 10G {'BT_ATTR_ACCESS_SPEED': '10 Gbps', 'BT_ATTR_PORT_SPEED': '10 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · Branches sheet, row 8 · HB-004
  question: "Dedicated internet" 1000 Mbps · 1 sites · Branches sheet, row 5 · HB-001 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out
  question: "Business broadband" 500 Mbps · 1 sites · Branches sheet, row 6 · HB-002 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "Business broadband" 300 Mbps · 1 sites · Branches sheet, row 7 · HB-003 | choices: Full Fibre 300 Enhanced, Full Fibre 300 Essential, Full Fibre 300 Pro, Leave these sites out

### Lumen_hotels_sites_EU_semicolon.csv  (5s, Done)
  · 4 rows read from Lumen_hotels_sites_EU_semicolon.csv
  · 0 on the quote · 3 new · 1 need your input
  · "Business broadband" (choose) · 2 sites; "Dedicated internet" (choose) · 1 sites
  · 2 items need your choice
  need input: Lumen Hotel Amsterdam Zuid – postcode not valid for Netherlands (row 5 · LH-AMS2)
  line: "Business broadband" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 2 sites · rows 2, 3 · LH-DUB1, LH-COR1
  line: "Dedicated internet" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · row 4 · LH-AMS1
  question: "Business broadband" 500 Mbps · 2 sites · rows 2, 3 · LH-DUB1, LH-COR1 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "Dedicated internet" 1 Gbps · 1 sites · row 4 · LH-AMS1 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out

### Northgate_unknown_products.xlsx  (5s, Done)
  · 15 rows read from Northgate_unknown_products.xlsx
  · 15 on the quote · 0 new · 0 need your input
  · Meraki MX SD-WAN · 5 sites; "Managed Wi-Fi" (choose) · 5 sites; Full Fibre 500 Pro · 5 sites
  · 1 item needs your choice
  line: "SD-WAN" -> Meraki MX SD-WAN {'VEPC_ATTR_CONTRACT_TERM': '3 Years'} · 5 sites · Sites sheet, rows 5–9
  line: "Managed Wi-Fi" -> (choose) {'BT_ATTR_MN_TERM': '36 months'} · 5 sites · Sites sheet, rows 10–14
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 5 sites · Sites sheet, rows 15–19
  question: "Managed Wi-Fi" · 5 sites · Sites sheet, rows 10–14 | choices: BT Net Managed, Leave these sites out

### northgate_branch_export_messy.csv  (5s, Done)
  · 21 rows read from northgate_branch_export_messy.csv
  · 20 on the quote · 0 new · 1 need your input
  · Full Fibre 300 Enhanced · 4 sites; Full Fibre 500 Pro · 16 sites
  need input: Store 0060 Newcastle upon Tyne – listed twice in the file (row 26)
  line: "FTTP 300Mb Enhanced" -> Full Fibre 300 Enhanced {'BT_ATTR_BB_PLAN': 'Enhanced', 'BT_ATTR_DOWNLOAD': '300 Mbps', 'BT_ATTR_TECHNOLOGY': 'FTTP', 'BT_ATTR_TERM': '36 months'} · 4 sites · rows 5–8
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 16 sites · rows 9–14, 16–25

### northgate_scotland_sites.csv  (5s, Done)
  · 40 rows read from northgate_scotland_sites.csv
  · 30 on the quote · 0 new · 10 need your input
  · "full fibre 500" (choose) · 15 sites; Full Fibre 500 Pro · 15 sites
  · 1 item needs your choice
  need input: Store 1301 York – partial address (row 32)
  need input: Store 1302 York – partial address (row 33)
  need input: Store 1303 Sheffield – partial address (row 34)
  need input: Store 1304 Sheffield – partial address (row 35)
  need input: Store 1305 Nottingham – partial address (row 36)
  need input: Store 1306 Nottingham – partial address (row 37)
  line: "full fibre 500" -> (choose) {'BT_ATTR_TERM': '36 months'} · 8 sites · rows 2, 6, 10, 14, 18, 22, 26, 30
  line: "Full Fibre 500 Pro" -> Full Fibre 500 Pro {'BT_ATTR_BB_PLAN': 'Pro', 'BT_ATTR_TERM': '36 months'} · 15 sites · rows 3, 5, 7, 9, 11, 13, … and 9 more
  line: "full fibre 500" -> (choose) {'BT_ATTR_TERM': '36 months'} · 7 sites · rows 4, 8, 12, 16, 20, 24, 28
  question: "full fibre 500" · 15 sites · rows 2, 6, 10, 14, 18, 22, 26, 30 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out

### Lumen_Hotels_RFP_network.pdf  (12s, Done)
  · 4 rows read from Lumen_Hotels_RFP_network.pdf
  · 0 on the quote · 3 new · 1 need your input
  · "Business broadband 500 Mbps" (choose) · 2 sites; "cloud voice for reception" (choose) · 3 sites; "Dedicated internet access 1 Gbps" (choose) · 1 sites
  · 3 items need your choice
  need input: Lumen Hotel Bath – postcode missing (page 2, section 3)
  line: "Business broadband 500 Mbps" -> (choose) {'BT_ATTR_DOWNLOAD': '500 Mbps', 'BT_ATTR_TERM': '36 months'} · 2 sites · requirement page 1, section 2 · sites rows 1, 2
  line: "cloud voice for reception" -> (choose)  · 3 sites · requirement page 1, section 2 · sites rows 1–3
  line: "Dedicated internet access 1 Gbps" -> (choose) {'BT_ATTR_ACCESS_SPEED': '1 Gbps', 'BT_ATTR_PORT_SPEED': '1 Gbps', 'BT_ATTR_RESILIENCE': 'Dual'} · 1 sites · requirement page 1, section 2 · sites row 3
  question: "Business broadband 500 Mbps" · 2 sites · requirement page 1, section 2 · sites rows 1, 2 | choices: Full Fibre 500 Enhanced, Full Fibre 500 Essential, Full Fibre 500 Pro, Leave these sites out
  question: "cloud voice for reception" · 3 sites · requirement page 1, section 2 · sites rows 1–3 | choices: Digital Voice Essential, Digital Voice Premium, Digital Voice Standard, Leave these sites out
  question: "Dedicated internet access 1 Gbps" · 1 sites · requirement page 1, section 2 · sites row 3 | choices: BT Net 1G, BT Net 1G Resilient, Leave these sites out

```
