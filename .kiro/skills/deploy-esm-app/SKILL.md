---
name: deploy-esm-app
description: Deploy or validate the ESM New Experience application (screens, Apex service, Lightning app, permission set) to a Salesforce org that already has ESM. Use when asked to install, deploy, upgrade or validate the ESM working cart app.
---
# Deploy the ESM New Experience application

1. Confirm the target org alias with the user (`sf org list`). Never deploy to production without explicit approval; sandboxes are the intended target.
2. Validate first, nothing is saved: `bash app/scripts/deploy.sh <alias> --validate-only`
   - The pre-check prints PASS/FAIL lines. Any FAIL stops the run: report it to the user (see Troubleshooting in the README).
   - The Apex tests EsmCartApiTest must pass.
3. Deploy: `bash app/scripts/deploy.sh <alias>` (add `--rebuild-ui` only if files under `src/` were changed; needs Node.js 22+).
4. Read the post-check: every line PASS and `RESULT DEPLOYED`.
5. Give other users access: `sf org assign permset --name ESM_Working_Cart_Access --on-behalf-of <username> --target-org <alias>`.
6. Tell the user to open the App Launcher, search "ESM New Experience (Preview)" and pick an Enterprise Quote.

Upgrading is the same command; it replaces the app's own components only and never touches quotes or catalog data.
