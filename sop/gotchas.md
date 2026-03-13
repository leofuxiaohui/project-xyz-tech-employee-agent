# Gotchas & Key Learnings

**Last updated**: 2026-03-12

Hard-won lessons from the XYZ_Tech_Employee_Agent publish + smoke test cycle.

**Priority key**: P0 = blocks everything, P1 = blocks core functionality, P2 = causes incorrect behavior, P3 = nuisance / workaround needed

---

## Category A: Apex & Action Execution

### A1. `createStandardAction()` does NOT work for Einstein Copilot actions — **P0**

Actions like `identifyRecordByName`, `queryRecords`, `getDataForGrounding` are **internal Agentforce planner actions**, not standard invocable actions. Calling `createStandardAction()` throws `"isn't a valid action type."`.

**Workaround:** Implement directly in Apex: SOSL for search, dynamic SOQL for details, DML for updates.

### A2. `standardInvocableAction://` fails on Agent Script publish — **P0**

Agent Script DSL files referencing `standardInvocableAction://` cause **"Internal Error"** on publish. This format appears in round-tripped `.agent` files but is output-only.

**Workaround:** Always use `apex://` wrapper classes.

### A3. OOTB action names and I/O fields differ from documentation — **P2**

Documentation action names don't always match API target names (e.g., "GetRecordDetails" maps to `getDataForGrounding`). Always verify from retrieved `GenAiPlannerBundle` metadata.

### A4. LLM-generated SOQL can use invalid picklist values — **P2**

The agent LLM may generate SOQL with incorrect field values (e.g., `Status = 'Open'` instead of `Status = 'Open - Not Contacted'`).

**Mitigation:** Add valid picklist values to reasoning instructions or action descriptions.

### A6. `XYZT_SummarizeRecord` may not support all object types — **P2**

Opportunity summarization fails silently — the agent identifies the record but never invokes `summarize_record`. May only work reliably for Leads and Contacts.

**Mitigation:** Test explicitly per object type. Consider a custom wrapper for unsupported types.

### A7. `XYZT_DraftEmail` SOSL searches full utterance, not extracted recipient — **P3**

The SOSL query runs against the entire input string rather than an extracted name, so recipient lookup often returns empty. The LLM still composes a reasonable email (graceful degradation).

### A8. Knowledge search discoverability depends on query-to-article term matching — **P2**

SOSL depends on indexed terms matching the query. Articles whose titles/summaries don't contain the user's phrasing won't be found.

**Mitigation:** Include common query phrasings and synonyms in article titles, summaries, and keyword metadata.

### A9. `StreamKnowledgeSearch` requires a Data Library association (UI-only) — **P1**

The semantic/vector search action requires a Data Library association that can only be created in Setup UI — no API or CLI support.

**Workaround:** Use Apex SOSL (`XYZT_AnswerWithKnowledge`) instead. SOSL is keyword-based (not semantic), but works end-to-end without UI dependencies. Knowledge articles can be created/published entirely via CLI.

---

## Category B: Permissions & Agent User Setup

### B1. Missing `<classAccesses>` causes actions to silently disappear from LLM tools — **P0**

Without `<classAccesses>` entries in the permission set, the runtime **does not send custom actions as tools to the LLM**. Only guardrail tools appear in `tools_sent`. The failure is completely silent.

**Diagnostic:** Check `tools_sent` in `LLMStep` trace entries. If custom actions are missing, add `<classAccesses>` for every `apex://` class and redeploy.

### B2. Einstein Agent User profile has minimal object access — **P1**

The profile ships with almost no CRM permissions. Add Read/Edit object permissions to your custom permission set. Note: the license does not support `viewAllRecords` on Account, Case, or Opportunity.

### B3. `AgentforceServiceAgentUser` PS must be assigned before publish — **P1**

Publishing without this system permission set assigned causes "Internal Error".

---

## Category C: Agent Script DSL & Behavior

### C1. Einstein Trust Layer guardrails can override your actions — **P1**

The runtime injects guardrail topics (`Prompt_Injection`, etc.) alongside custom actions. When custom actions are missing from `tools_sent` (see B1), the guardrail is the ONLY tool and always fires.

**Key insight:** If the agent refuses legitimate CRM queries, check `tools_sent` (B1) before tuning reasoning instructions.

### C2. Passive reasoning instructions cause unnecessary clarifying questions — **P2**

Without explicit action-chaining sequences and negative constraints, the LLM over-asks (e.g., "Do you want specific details?").

**Fix:** Include multi-step workflows in reasoning instructions (e.g., `identify_record → get_record_details → present answer`) AND explicit negative constraints like `NEVER ask 'Do you want specific details?'`.

### C3. Two-step publish required for new agents — **P2**

A new agent can't publish with its full action set in one shot. First publish a bootstrap version with one `apex://` action to create the `BotDefinition`, then publish the full version.

### C4. Agent type affects publish behavior — **P3**

`AgentforceServiceAgent` works for publish via Agent Script DSL. `AgentforceEmployeeAgent` may behave differently.

### C6. `agent_type` in config block crashes server compiler — **P0**

Including `agent_type: "AgentforceEmployeeAgent"` (or any value) causes `Cannot read properties of null (reading 'globalConfiguration')`. The boilerplate from `sf agent generate authoring-bundle --no-spec` does NOT include `agent_type`. Omit it entirely.

### C7. Agent Script syntax: local validator vs server compiler divergence — **P1**

The PostToolUse hook validator accepts patterns the server-side compiler rejects:
- `start_agent: topic_name` (hook OK, server FAIL) → use `start_agent topic_name:` (inline topic)
- 3-space indent (hook OK, server FAIL) → use 4-space indent
- Mixed tabs/spaces (both FAIL)

**Workaround:** Run `sf agent generate authoring-bundle --no-spec` to get a known-working boilerplate, then modify from there.

### C8. Reasoning-only agents (no Level 1 actions) have zero tools — **P0**

If you omit all Level 1 action definitions (no `actions:` block at topic level) and rely purely on reasoning instructions, the agent publishes successfully but the planner has NO tools available. The agent responds conversationally ("I am unable to retrieve...") because it literally cannot call any action.

**Key insight:** Level 1 action definitions with `target:` are what create `GenAiFunction` entries in the org. Without them, the planner has nothing to invoke.

### C5. Non-deterministic, phrasing-sensitive topic routing — **P2**

LLM-based topic routing is sensitive to minor phrasing differences and non-deterministic:
- The same write request (e.g., "Update Ken Bell's phone number") can route to `general_crm` or stay on `topic_selector` across runs
- Singular vs. plural phrasing triggers different topics (e.g., "summarize the lead" → `single_record_summary`, "summarize the leads" → `general_crm`)
- Meta-questions ("What can you do?") route unpredictably

**Mitigation:** Keep test utterances in singular form. Accept either routing path for write operations in test assertions. Consider routing hints in topic descriptions.

---

## Category D: Preview & Testing

### D1. Simulated vs live mode in agent preview — **P1**

- `--use-live-actions` on `preview start` enables real action execution; without it, the LLM simulates (hallucinates) results
- Session mode is set at start time, not per-send
- Authoring bundle sessions provide full traces; published agent traces are empty `{}`

**Key insight:** Use authoring bundle with `--use-live-actions` for both live actions AND traces.

### D2. `preview start` session scope: `--authoring-bundle` vs `--api-name` — **P2**

Use the same flag consistently across start/send/end — sessions aren't interchangeable between modes.

### D3. `sf agent preview send` uses `--utterance`, not `--message` — **P3**

The flag is `--utterance` (`-u`). Also requires `--api-name` or `--authoring-bundle` on every `send` and `end` call.

### D4. Debugging with traces — **P2**

Key trace fields: `tools_sent` (custom actions listed? see B1), `prompt_response` (LLM output), `tool_invocation.name` (action or guardrail?), `topic` (correct routing?). Published agent traces are always empty.

### D5. Activities timeline returns empty when no Task/Event data exists — **P3**

Correct behavior, not a bug. Ensure test data includes actual Task/Event records for meaningful verification.

---

## Category E: Windows & CLI Bugs

### E1. Windows path bug in sf CLI — **P1**

`sf agent preview send` and `sf data query` break on Windows due to unquoted `C:\Program Files` path.

**Workaround (preferred):** Use `node -e` wrapper:
```bash
node -e "const {execSync} = require('child_process'); const r = execSync('sf agent preview send ...', {encoding:'utf8', stdio:['pipe','pipe','pipe']}); console.log(r);"
```

**Workaround (alternative):** Invoke node.exe directly: `"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent preview send ...`

### E2. sf CLI exit code 1 on success — **P2**

`sf agent validate`, `sf agent activate`, and `sf agent preview start` return exit code 1 even on success. Always parse JSON output and check the `status` field.

### E3. `sfdx-project.json` required in project root — **P3**

sf CLI commands fail with `RequiresProjectError` if missing, even for seemingly unrelated commands.

### E4. All report timestamps must use Pacific Time (PDT/PST) — **P2**

Filenames: `report-YYYYMMDD-HHMM.{md,html}` where HHMM is Pacific Time. Inside files: `2026-03-09 5:50 PM PDT` style. Do not use AEDT, UTC, or unlabeled "local time".

---

## Category F: Testing Center CLI (`sf agent test`)

### F1. `sf agent test create` requires `--api-name` flag — **P1**

Running without `--api-name` fails with `MissingRequiredFlagsError`.

**Usage:** `sf agent test create --spec specs/your-spec.yaml --api-name Your_Test_Name -o your-org --json`

### F2. Action assertion names — do NOT use `invoke_` prefix — **P1**

~~Previously documented as "need `invoke_` prefix."~~ Batch test run 20260312-2150 proved the opposite: the Testing Center's `actionsSequence` reports **bare Level 2 names** (e.g., `find_record`, not `invoke_find_record`). Using `invoke_` prefix causes 100% action assertion failures.

STDM traces from the observing pipeline also use bare names — no prefixing is needed when converting observed sessions to test specs.

**Fix:** Use bare Level 2 action names in `expectedActions` in YAML specs. Do NOT add `invoke_` prefix.

### F3. Single-turn tests can't validate multi-step write operations — **P2**

Write operations pause for confirmation, so the action chain appears incomplete. Use `bot_response_rating` as primary pass/fail; treat action assertions as informational. For full validation, use multi-turn tests with `conversationHistory`.

### F5. Use golden test cases, not real-session captures — **P1**

Real-session test cases contain stale expected outcomes that create false failures after agent fixes. Golden test cases with correct expected outcomes improved response pass rate from 50% to 90%.

### F6. Agent efficiency improvements appear as action assertion failures — **P2**

An improved agent may use fewer actions to achieve the same result, causing action sequence assertions to fail. Use `bot_response_rating` as the primary criterion; treat action assertions as informational.

### F8. Parallel test dispatch inflates latency measurements — **P3**

Batch tests dispatched in parallel show inflated latency (33s–195s) due to queue wait time. Not comparable to real user experience latency.
