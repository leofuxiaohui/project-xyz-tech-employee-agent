# XYZ Tech Employee Agent

Salesforce Agentforce employee assistant (`XYZ_Tech_Employee_Agent`) that helps employees search and update CRM records, summarize leads, draft emails, and answer knowledge-based policy questions.

- **Target Org:** `my-org` (`storm-d3a7a31f2f733b.my.salesforce.com`, API v66.0)
- **Agent Type:** `AgentforceServiceAgent`
- **Agent User:** `agentforce_service_agent@00dwt000006gwkx.ext`

## Architecture

Hub-and-spoke routing with a central topic selector that dispatches to two functional topics:

```
topic_selector (router)
├── general_crm          — 9 actions: search, query, update, email, knowledge
└── single_record_summary — 4 actions: identify, query, aggregate, summarize
```

All actions use custom `apex://XYZT_*` Apex wrappers (not `standardInvocableAction://`). Apex classes use `Request`/`Response` inner classes with JSON I/O.

## Capabilities

| Capability | Actions Used |
|---|---|
| **Record lookup** — Find contacts, leads, accounts, opportunities by name | `identify_record` → `get_record_details` |
| **SOQL queries** — Run custom queries against CRM data | `query_records`, `query_records_with_aggregate` |
| **Record updates** — Modify CRM record fields | `extract_fields_and_values` → `update_record` |
| **Email drafting** — Search recipients and compose emails | `draft_or_revise_email` |
| **Knowledge search** — Answer policy, pricing, and product questions | `answer_with_knowledge` |
| **Activity timeline** — View tasks and events for a record | `get_activities_timeline` |
| **Record summaries** — Comprehensive single-record summaries | `identify_record` → `summarize_record` |

## Project Structure

```
project-xyz-tech-employee-agent/
├── CLAUDE.md                           # Project instructions & conventions
├── sfdx-project.json                   # Salesforce DX project config
├── force-app/main/default/
│   ├── aiAuthoringBundles/
│   │   └── XYZ_Tech_Employee_Agent/
│   │       └── XYZ_Tech_Employee_Agent.agent   # Agent Script DSL definition
│   ├── classes/
│   │   └── XYZT_*.cls                  # 10 Apex action wrappers
│   └── permissionsets/
│       └── XYZT_Agent_CRM_Access.permissionset-meta.xml
├── sop/                                # Standard Operating Procedures
│   ├── gotchas.md                      # Known issues & workarounds
│   ├── building-specs.md               # Agent build specification
│   ├── testing-specs.md                # Batch testing SOP
│   ├── observing-specs.md              # Session observation pipeline
│   └── pdf-to-knowledge-article.md     # Knowledge article creation SOP
├── specs/                              # YAML test specifications
├── batch-test/                         # Golden/real test cases & reports
├── smoke-test/                         # Interactive preview test logs
└── test-results/                       # Raw Testing Center JSON output
```

## Apex Actions

| # | Class | Apex Target | Purpose |
|---|---|---|---|
| 1 | `XYZT_IdentifyRecord` | `apex://XYZT_IdentifyRecord` | SOSL search across Lead, Contact, Account, Opportunity by name |
| 2 | `XYZT_GetRecordDetails` | `apex://XYZT_GetRecordDetails` | Retrieve all accessible fields for a record by ID |
| 3 | `XYZT_ExtractFieldValues` | `apex://XYZT_ExtractFieldValues` | Prepare record data for updates (pre-update step) |
| 4 | `XYZT_QueryRecords` | `apex://XYZT_QueryRecords` | Execute SOQL queries, return results as JSON |
| 5 | `XYZT_QueryRecordsAggregate` | `apex://XYZT_QueryRecordsAggregate` | Run SOQL aggregate queries (COUNT, SUM, MIN, MAX, AVG) |
| 6 | `XYZT_UpdateRecord` | `apex://XYZT_UpdateRecord` | Update CRM record fields via DML |
| 7 | `XYZT_GetActivitiesTimeline` | `apex://XYZT_GetActivitiesTimeline` | Retrieve Tasks and Events (up to 50 each) for a record |
| 8 | `XYZT_DraftEmail` | `apex://XYZT_DraftEmail` | Search for recipient contacts and compose email drafts |
| 9 | `XYZT_AnswerWithKnowledge` | `apex://XYZT_AnswerWithKnowledge` | Search knowledge articles (SOSL) for policies, pricing, products |
| 10 | `XYZT_SummarizeRecord` | `apex://XYZT_SummarizeRecord` | Retrieve all fields for comprehensive record summaries |

## Setup & Prerequisites

1. **Salesforce CLI** — Install `sf` CLI (v2+)
2. **Org authentication** — Authenticate to the target org:
   ```bash
   sf org login web -a my-org
   ```
3. **Permission set** — `XYZT_Agent_CRM_Access` must include `<classAccesses>` for all 10 `XYZT_*` classes (missing entries silently hide actions from the agent)
4. **System permission set** — `AgentforceServiceAgentUser` must be assigned to the agent user before publishing

## Deploy & Publish

### Deploy Apex classes

```bash
sf project deploy start --source-dir force-app/main/default/classes -o my-org --json
```

### Deploy full metadata (Apex + agent + permission sets)

```bash
sf project deploy start --source-dir force-app -o my-org --json
```

### Validate and publish the agent

```bash
sf agent validate authoring-bundle --api-name XYZ_Tech_Employee_Agent -o my-org --json
sf agent publish authoring-bundle --api-name XYZ_Tech_Employee_Agent -o my-org --json
```

> **Note:** The sf CLI may return exit code 1 even on success. Always parse the JSON output and check the `status` field.

> **Note:** Brand-new agents require a two-step publish: bootstrap with 1 action first, then publish the full version.

## Testing

### Smoke testing (interactive preview)

Start a preview session and send test utterances:

```bash
sf agent preview start --authoring-bundle --api-name XYZ_Tech_Employee_Agent --use-live-actions -o my-org --json
sf agent preview send --session-id <id> --authoring-bundle --api-name XYZ_Tech_Employee_Agent --utterance "What is Ken Bell's phone number?" -o my-org --json
```

Two mandatory smoke test utterances:
1. `"What is Ken Bell's phone number?"` — validates `general_crm` → `identify_record` → `get_record_details`
2. `"Summarize the lead for Ty Krier"` — validates `single_record_summary` → `identify_record` → `summarize_record`

**Windows workaround:** The sf CLI has a path bug on Windows. Use the `node -e` wrapper:

```bash
node -e "const {execSync} = require('child_process'); const r = execSync('sf agent preview send --session-id <id> --authoring-bundle --api-name XYZ_Tech_Employee_Agent --utterance \"What is Ken Bell phone number?\" -o my-org --json', {encoding:'utf8', stdio:['pipe','pipe','pipe']}); console.log(r);"
```

### Batch testing (Testing Center)

Golden test cases are stored in `batch-test/golden-test-cases-*.csv` with columns: `utterance`, `expectedTopic`, `expectedActions`, `expectedOutcome`.

```bash
# Create test set from YAML spec
sf agent test create --spec specs/XYZ_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml \
  --api-name XYZ_Tech_Employee_Agent_Test_YYYYMMDD_HHMM -o my-org --json

# Run test set
sf agent test run --name XYZ_Tech_Employee_Agent_Test_YYYYMMDD_HHMM -o my-org --json

# Get results
sf agent test results --job-id <jobId> -o my-org --json
```

Reports are generated in both Markdown and HTML to `batch-test/report-YYYYMMDD-HHMM.{md,html}` with sections: Executive Summary, Metrics, Error Analysis, Root Cause Deep Triage, A/B Testing, Uplift Analysis, and Appendix.

See `sop/testing-specs.md` for the full batch testing SOP.

## Standard Operating Procedures

Detailed SOPs live in the `sop/` directory:

| SOP | Description |
|---|---|
| **[`sop/building-specs.md`](sop/building-specs.md)** | Agent build specification: identity, topic/action mapping (General CRM with 9 actions, Single Record Summary with 4), and smoke test requirements (2 mandatory utterances) |
| **[`sop/testing-specs.md`](sop/testing-specs.md)** | Batch testing workflow: golden CSV format, YAML spec generation, Testing Center CLI commands (`sf agent test create/run/results`), and report generation (MD + HTML) with root cause categories and A/B comparison |
| **[`sop/observing-specs.md`](sop/observing-specs.md)** | Session observation pipeline: queries last 7 days of real agent sessions from Data Cloud's STDM, extracts per-turn data (sessionId, timestamp, utterance, topic, actions, response) into `batch-test/real-test-cases-*.csv` for regression baselines |
| **[`sop/pdf-to-knowledge-article.md`](sop/pdf-to-knowledge-article.md)** | Knowledge article creation: extract PDF content, check for duplicates, create `Knowledge__kav` records, publish via `KbManagement.PublishingService`, and verify with agent preview |
| **[`sop/gotchas.md`](sop/gotchas.md)** | Full catalog of known issues, workarounds, and platform quirks (P0-P2) |

## Key Gotchas

These are the most critical issues developers must know. See [`sop/gotchas.md`](sop/gotchas.md) for the full list.

### P0 — Blocks everything

| ID | Issue | Workaround |
|---|---|---|
| A2 | `standardInvocableAction://` fails on publish | Always use `apex://XYZT_*` targets |
| B1 | Missing `<classAccesses>` silently hides actions | Ensure permission set includes all 10 `XYZT_*` classes |
| C6 | `agent_type` in config block crashes server compiler | Omit `agent_type` from the config block entirely |
| C8 | No Level 1 actions = zero tools | Level 1 `actions:` with `target:` are required to create `GenAiFunction` entries |

### P1 — Blocks core functionality

| ID | Issue | Workaround |
|---|---|---|
| C7 | Agent Script syntax divergence (local vs server) | Use `start_agent topic:` (not `start_agent: topic`), 4-space indent, no `agent_type` |
| E1 | Windows path bug in sf CLI | Use `node -e` wrapper for preview send/end and data query commands |
| F2 | Action assertion names in tests | Use bare Level 2 action names (e.g., `identify_record`), not `invoke_` prefixed |
