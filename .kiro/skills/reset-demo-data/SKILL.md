---
name: reset-demo-data
description: Return the Northgate Retail demo quotes to their starting state so the scenarios can be run again. Use when asked to clean up, reset or prepare the BT demo.
---
# Reset the demo quotes

1. Preview: `cd data/seed && ESM_TARGET_ORG=<alias> ESM_DRY_RUN=1 python3 reset.py`
2. Reset: `cd data/seed && ESM_TARGET_ORG=<alias> python3 reset.py`
   - "Northgate Retail - New Sites (demo)": all quote lines removed.
   - "Northgate Retail Estate": lines removed and its three setup lines rebuilt (Full Fibre 500 Pro on Retail stores with the launch promotion, Full Fibre 300 Enhanced on Regional offices on 36 months, BT Net 1G Dual on Distribution centres with a -20.50 adjustment, net 425.00).
   - Temporary working carts removed. Quote discounts, promotions, templates, catalog and locations are kept.
3. It only touches the two quotes named in `config.json`.
