# ESM Agentic Workspace: harness

A governed layer between any AI model (or screen) and ESM. Models and people propose; the harness checks, tries the change in ESM,
decides who may apply it, applies it with undo, reads it back and records every step. It is separate from the existing apps in
`app/` and `coworker/`.

## What is defined, not coded

| Definition (custom metadata) | What it holds |
|---|---|
| `ESM_Harness_Capability__mdt` | One thing the harness can do: inputs, steps (ground, try, apply with undo, verify, discard), checks, policy, agent limit, widget |
| `ESM_Harness_Check__mdt` | Guardrails (block) and scorers (warn), with stage, target, operator and message |
| `ESM_Harness_Setting__mdt` | Org settings: approval authority, learning threshold, preview lifetime, edit limits, postcode format, currency |
| `ESM_Workspace_Widget__mdt` | How a result is shown in the workspace |

A new requirement is usually a new capability record that reuses the existing steps. New code is only needed for a new kind of ESM step.

## Engine (`EsmHarness`)

1. Understand: the inputs are checked against the capability's declared inputs.
2. Find or check (ground): every offer, site, setting value and promotion is looked up in the org. Anything unclear becomes a typed question (Fix, Add, Restructure, Confirm, Clarify) with real options and a suggestion. Nothing is guessed.
3. Checks before trying.
4. Try: ESM builds and prices the change in a working cart, in a background job with ESM's larger limits. If the try fails, any cart ESM had started is removed.
5. Checks after trying, then risk and decision (Allow, Confirm, Block).
6. Apply: only the person who prepared it, or an agent when the decision is Allow and the user has the `ESM_Harness_Agent_Apply` permission. Steps can run "for each" item, a few per background job, with undo item by item.
7. Verify: read back against the preview, then checks after applying.
8. Learn: confirmed answers become learned rules once confirmed enough times (setting).

Every run is an `ESM_Harness_Run__c` record with inputs, preview, checks, risk, decision, result, read-back, undo log and a trace of every stage.

## Pieces

| Class | Role |
|---|---|
| `EsmHarness` | Engine |
| `EsmHarnessEsm` | The ESM calls the harness uses (replaceable in tests) |
| `EsmHarnessScope` | Words for "which sites" to Quote Members and quote groups |
| `EsmHarnessLearning` | Learned rules |
| `EsmHarnessSettings` | Org settings |
| `EsmHA_Ground`, `EsmHA_Quote`, `EsmHA_Offer`, `EsmHA_Edit`, `EsmHA_Sites`, `EsmHA_Discount` | Step adapters over ESM |
| `EsmHX_FindCapabilities`, `EsmHX_Read`, `EsmHX_Prepare`, `EsmHX_Apply`, `EsmHX_Discard`, `EsmHX_Status` | The six generic actions for Agentforce and Hosted MCP |

## Process intelligence and workflows (Apromore, Agentforce Operations)

Both are licensed in esm264; their tenants are not provisioned, so the Salesforce side runs on its own until they are connected.

| Piece | What it does |
|---|---|
| `ESM_Process_Event__c`, `EsmProcessLog`, `EsmProcessInsights`, `ESM_Process_Monitor__mdt` | The quote-to-order event log (every harness step, workflow step and ESM history; unique keys), monitors, scorecard and findings, export as XES or CSV for Apromore |
| `ESM_Workflow__c`, `ESM_Workflow_Task__c`, `EsmWorkflows`, `ESM_Workflow_Blueprint__mdt` | Five workflow blueprints sent through a connector (`Workflow_Channel__c`: Stand-in, API, Email, Flow); answers back on `POST /esmharness/v1/workflowupdate`; results become harness changes |
| `EsmSiteSurvey`, `omniIntegrationProcedures/*_Procedure_14` | A recent site survey wins over the supplier's answer, as a step in ESM's site check (v14, stored inactive: activate it in the standard OmniStudio designer; v12 is the rollback) |

Connecting the tenants is configuration: see `docs/Connecting_Apromore_and_Agentforce_Operations.pdf`.

## Install

Deploy `force-app` with the `EsmHarnessTest` tests, then assign the `ESM_Agentic_Workspace_Access` permission set. Assign `ESM_Harness_Agent_Apply` only to users whose agents may apply changes.
