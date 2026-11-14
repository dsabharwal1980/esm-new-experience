## What changes

<!-- one or two sentences, in business words -->

## Does it deviate from standard ESM / CME?

- [ ] No: every write and every read goes through ESM procedures, Cart APIs, packaged actions or reads only what ESM calculated.
- [ ] Yes: register ID(s) in `docs/DEVIATIONS.md`: ____

If yes, for each deviation:

| Register ID | Standard ESM alternative | Why custom (performance / functional gap / UX / workaround) | Evidence (measurement or test) |
|---|---|---|---|
| | | | |

- [ ] The code carries `ESM-DEVIATION <ID>` next to the change.
- [ ] `python3 tools/check_esm_writes.py` passes.
- [ ] Reviewed by an ESM solution architect: @____

## Tests

- [ ] Apex tests pass (app and coworker).
- [ ] For document reading: `npx vitest run src/coworker/readFile.test.ts` and `tools/run_document_plans.py` on a test quote.
