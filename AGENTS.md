# Instructions for AI coding assistants

This folder is the full deployment package of the ESM New Experience (Add Products and Working Cart for Enterprise Sales Management).
Read `.kiro/steering/product.md`, `tech.md` and `structure.md` first; task procedures are in `.kiro/skills/`.

- Target sandboxes. Ask before touching any production org, and confirm the org alias with the user.
- Always validate before deploying: `bash app/scripts/deploy.sh <alias> --validate-only`.
- Load data only with `deploy-all.sh`, `data/seed/seed.py` and `data/seed/reset.py`; preview with `ESM_DRY_RUN=1`.
- Do not hard-code Ids, codes or URLs; do not add custom objects; keep to the standard ESM integration procedures and cart API.
- Keep scenarios A to M working (see `.kiro/steering/product.md`).
