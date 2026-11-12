# Instructions for AI coding assistants

This folder is the one installer of the ESM New Experience for Enterprise Sales Management: the app (`app/`), the ESM Coworker (`coworker/`) and the BT catalog and demo data (`data/`).
Read `.kiro/steering/product.md`, `tech.md` and `structure.md` first; task procedures are in `.kiro/skills/`.

- Target sandboxes. Ask before touching any production org, and confirm the org alias with the user.
- Always validate before deploying: `bash app/scripts/deploy.sh <alias> --validate-only`.
- Install only with `install.sh` (or `app/scripts/deploy.sh`, then `coworker/scripts/deploy.sh`); load data only with `data/seed/seed.py` and `data/seed/reset.py`; preview with `ESM_DRY_RUN=1`.
- The coworker is an Agent Script agent (`coworker/force-app/main/default/aiAuthoringBundles/ESM_Coworker`): publish it with `sf agent publish authoring-bundle`, never as Bot/GenAiPlanner metadata.
- Do not hard-code Ids, codes or URLs; do not add custom objects; keep to the standard ESM integration procedures and cart API.
- Keep scenarios A to Q working (see `.kiro/steering/product.md`).
