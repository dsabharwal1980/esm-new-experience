"""Builds documents that have nothing to do with the BT / Northgate demo, to prove the coworker's document reading is generic.
Run: python3 make_generic_docs.py (writes next to this file)."""
import os
from openpyxl import Workbook
from reportlab.lib.pagesizes import A4
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, PageBreak
from reportlab.lib.styles import getSampleStyleSheet

HERE = os.path.dirname(os.path.abspath(__file__))

# 1. US bank branches: title rows, a notes sheet first, address line 2, state, ZIP, own column names, a total line
wb = Workbook(); notes = wb.active; notes.title = 'Read me'
notes.append(['Harbor Federal Credit Union – branch connectivity tender']); notes.append(['Contact: procurement@harborfcu.example'])
ws = wb.create_sheet('Branches')
ws.append(['Harbor Federal Credit Union']); ws.append(['Branch network – connectivity requirements 2027']); ws.append([])
ws.append(['Branch ID', 'Branch Name', 'Address Line 1', 'Address Line 2', 'City', 'State', 'ZIP', 'Country', 'Connectivity', 'Bandwidth (Mbps)', 'Redundancy', 'Contract Term', 'Notes'])
rows = [
    ['HB-001', 'Harbor Main Street', '120 Main Street', 'Suite 100', 'Portland', 'ME', '04101', 'United States', 'Dedicated internet', '1000', 'Dual', '36 months', 'Static IP'],
    ['HB-002', 'Harbor Riverside', '44 River Road', '', 'Bangor', 'ME', '04401', 'United States', 'Business broadband', '500', '', '36 months', ''],
    ['HB-003', 'Harbor Mall Kiosk', '1 Mall Plaza', 'Unit 12', 'South Portland', 'ME', '04106', 'United States', 'Business broadband', '300', '', '24 months', ''],
    ['HB-004', 'Harbor Data Center', '9 Tech Park Drive', '', 'Augusta', 'ME', '04330-1234', 'United States', 'Dedicated internet', '10 Gbps', 'Diverse paths', '60 months', ''],
    ['HB-005', 'Harbor Drive-thru', '77 Route 1', '', 'Saco', 'ME', '4072', 'United States', 'Business broadband', '300', '', '36 months', 'ZIP looks short'],
    ['', 'Total branches: 5', '', '', '', '', '', '', '', '', '', '', ''],
]
for r in rows: ws.append(r)
wb.save(os.path.join(HERE, 'HarborFCU_branches_US.xlsx'))

# 2. European semicolon CSV: Irish Eircodes and Dutch postcodes, country per row
with open(os.path.join(HERE, 'Lumen_hotels_sites_EU_semicolon.csv'), 'w', encoding='utf-8') as f:
    f.write('Site Code;Site Name;Street Address;Town/City;Postal Code;Country;Service Required;Speed;Resilience;Term\n')
    f.write('LH-DUB1;Lumen Hotel Dublin;12 Grafton Street;Dublin;D02 X285;Ireland;Business broadband;500 Mbps;;36 months\n')
    f.write('LH-COR1;Lumen Hotel Cork;5 Patrick Street;Cork;T12 W8KX;Ireland;Business broadband;500 Mbps;;36 months\n')
    f.write('LH-AMS1;Lumen Hotel Amsterdam;Damrak 1;Amsterdam;1012 LG;Netherlands;Dedicated internet;1 Gbps;dual;36 months\n')
    f.write('LH-AMS2;Lumen Hotel Amsterdam Zuid;Zuidas 50;Amsterdam;9999;Netherlands;Dedicated internet;1 Gbps;dual;36 months\n')

# 3. A list without a site-name column: the reference names the site
wb = Workbook(); ws = wb.active; ws.title = 'Sites'
ws.append(['Ref', 'Address', 'Postcode', 'Town', 'Product'])
ws.append(['CL-7001', '3 Canal Wharf', 'LS11 5PS', 'Leeds', 'Business Internet Pro'])
ws.append(['CL-7002', '18 Quay Street', 'M3 3HN', 'Manchester', 'Business Internet Pro'])
ws.append(['CL-7003', '2 Dock Road', 'L3 4AA', 'Liverpool', 'Unknown satellite link'])
wb.save(os.path.join(HERE, 'Canalside_sites_no_name_column.xlsx'))

# 4. RFP from a hotel group: requirements by site type, a site table, services this catalog may not sell
st = getSampleStyleSheet(); story = []
doc = SimpleDocTemplate(os.path.join(HERE, 'Lumen_Hotels_RFP_network.pdf'), pagesize=A4)
story += [Paragraph('Lumen Hotels Group – Request for Proposal: Network Services', st['Title']), Spacer(1, 12),
          Paragraph('1. Introduction', st['Heading2']), Paragraph('Lumen Hotels operates hotels and a central office. This RFP covers connectivity for all sites listed in section 3.', st['Normal']),
          Paragraph('2. Requirements', st['Heading2']),
          Paragraph('Hotels: Business broadband 500 Mbps, 36 months, with managed Wi-Fi for guests.', st['Normal']),
          Paragraph('Head office: Dedicated internet access 1 Gbps with two diverse paths, 60 months.', st['Normal']),
          Paragraph('All sites: cloud voice for reception, 24 months.', st['Normal']),
          PageBreak(), Paragraph('3. Site list', st['Heading2'])]
t = [['#', 'Site', 'Type', 'Street', 'City', 'Postcode'],
     ['1', 'Lumen Hotel Edinburgh', 'Hotel', '20 Princes Street', 'Edinburgh', 'EH2 2AN'],
     ['2', 'Lumen Hotel Glasgow', 'Hotel', '8 Buchanan Street', 'Glasgow', 'G1 3HL'],
     ['3', 'Lumen Head Office', 'Head office', '1 Exchange Square', 'London', 'EC2A 2BR'],
     ['4', 'Lumen Hotel Bath', 'Hotel', '', 'Bath', '']]
story.append(Table(t))
doc.build(story)
print('written to', HERE)
