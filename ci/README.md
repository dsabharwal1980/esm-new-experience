# Pipeline check (to enable)

`esm-governance.yml` runs the write check (`tools/check_esm_writes.py`) on every pull request: it fails when code writes
ESM data directly without an `ESM-DEVIATION` marker that points to the register (`docs/DEVIATIONS.md`).

It is kept here because the tool that pushed it may not change GitHub workflow files. To switch it on, move it once:
on GitHub, open `ci/esm-governance.yml`, choose Edit, and change the path to `.github/workflows/esm-governance.yml`
(or run `git mv ci/esm-governance.yml .github/workflows/` and push with your own account).
