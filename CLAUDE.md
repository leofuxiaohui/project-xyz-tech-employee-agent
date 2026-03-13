# CLAUDE.md

## Project Overview

Salesforce Agentforce employee agent (`XYZ_Tech_Employee_Agent`) built with Agent Script DSL and custom Apex wrappers. Helps employees search/update CRM records, summarize leads, draft emails, and answer knowledge-based policy questions.

**Target Org:** `my-org` (`storm-d3a7a31f2f733b.my.salesforce.com`, API v66.0)
**Agent Type:** `AgentforceServiceAgent` (not EmployeeAgent — see gotchas A2/C4)
**Agent User:** `agentforce_service_agent@00dwt000006gwkx.ext`

> See [README.md](README.md) for full documentation (architecture, capabilities, Apex action table, SOPs, setup guide).

## Architecture

Hub-and-spoke routing: **`topic_selector`** → **`general_crm`** (9 actions) | **`single_record_summary`** (4 actions). All actions use custom `apex://XYZT_*` wrappers (not `standardInvocableAction://` — gotcha A2). Apex classes use Request/Response inner classes with JSON I/O.

### Key File Locations

| What | Where |
|------|-------|
| Agent script (DSL) | `force-app/main/default/aiAuthoringBundles/XYZ_Tech_Employee_Agent.agent` |
| Apex wrappers (10 classes) | `force-app/main/default/classes/XYZT_*.cls` |
| Permission set | `force-app/main/default/permissionsets/XYZT_Agent_CRM_Access.permissionset-meta.xml` |
| Test spec YAML | `specs/XYZ_Tech_Employee_Agent-test-*.yaml` |
| Gotchas & SOPs | `sop/gotchas.md`, `sop/*.md` |

## Common Commands

### Deploy & Publish

```bash
# Deploy: use force-app/main/default/classes for Apex-only, force-app for full metadata
sf project deploy start --source-dir <path> -o my-org --json

# Publish: validate → publish (sf CLI returns exit 1 even on success — parse JSON, gotcha E2)
sf agent validate authoring-bundle --api-name XYZ_Tech_Employee_Agent -o my-org --json
sf agent publish authoring-bundle --api-name XYZ_Tech_Employee_Agent -o my-org --json
```

### Smoke Testing (Interactive Preview)

```bash
sf agent preview start --authoring-bundle --api-name XYZ_Tech_Employee_Agent --use-live-actions -o my-org --json
sf agent preview send --session-id <id> --authoring-bundle --api-name XYZ_Tech_Employee_Agent --utterance "What is Ken Bell's phone number?" -o my-org --json
```

**Windows workaround (gotcha E1):** Use `node -e` wrapper:
```bash
node -e "const {execSync} = require('child_process'); const r = execSync('sf agent preview send --session-id <id> --authoring-bundle --api-name XYZ_Tech_Employee_Agent --utterance \"...\" -o my-org --json', {encoding:'utf8', stdio:['pipe','pipe','pipe']}); console.log(r);"
```

### Batch Testing

```bash
# Use golden CSVs (batch-test/golden-test-cases-*.csv); bare action names for expectedActions (F2)
sf agent test create --spec specs/XYZ_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml --api-name Your_Test_Name -o my-org --json
sf agent test run --name Your_Test_Name -o my-org --json
sf agent test results --job-id <jobId> -o my-org --json
```

## Critical Gotchas (full list: sop/gotchas.md)

1. **P0 — Actions silently disappear** if permission set lacks `<classAccesses>` for each Apex class. Check `tools_sent` in authoring bundle traces (B1).
2. **P0 — `standardInvocableAction://` breaks publish.** Always use `apex://XYZT_*` targets (A2).
3. **P0 — `agent_type` crashes server compiler.** Omit `agent_type` from config block entirely (C6).
4. **P0 — No Level 1 actions = zero tools.** Agent publishes but planner has nothing to invoke. Level 1 `actions:` with `target:` create `GenAiFunction` entries (C8).
5. **P1 — Agent Script syntax divergence.** Local validator accepts patterns server rejects: use `start_agent topic:` (not `start_agent: topic`), 4-space indent (not 3), no `agent_type` (C7).
6. **P1 — Action assertions use bare names** (not `invoke_` prefix) in YAML test specs (F2).
7. **P1 — Windows path bug** in sf CLI — use `node -e` wrapper (E1).

## Conventions

- **Timestamps:** All filenames use Pacific Time (PDT/PST) with explicit timezone label (gotcha E4)
- **Apex class naming:** `XYZT_<ActionName>` prefix
- **Two-step publish** required for brand-new agents: bootstrap with 1 action first, then full publish (C3)
