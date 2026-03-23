# XYZ-tech-employee-agent — Input from customer

## Always use salesforce CLI and Agentforce DX

## Agent Identity

| Property | Value |
|----------|-------|
| **Name** | `XYZ_Tech_Employee_Agent` |
| **Type** | Employee Agent in AgentScript instead of Setup UI|
| **Business** | help internal employees search and update contacts, summarize lead status, search and update leads, draft emails for leads and so on |
| **Target Org** | `my-org` (`storm-d3a7a31f2f733b.my.salesforce.com`, API v66.0) |
| **Topics** | General CRM, Single Record Summary |
| **Actions** | OOTB actions can only be exposed to the planner through apex:// targets

---

## Topics and Action Mapping

### Topic 1: General CRM

**Purpose**: Engages and interacts with the user about any request that could be CRM data related. This could be tasks such as identify and summarize records, answer queries, aggregate data, find and query objects, update records, or drafting and refining emails.

| OOTB Action | Purpose |
|-------------|---------|
| **Query Records with Aggregate** | Answers aggregation questions (such as count, sum, max, min, or average) about Salesforce CRM data based on the user input and specific conditions, such as field values. For example 'Find the number of open opportunities created in the last 5 days.'
| **Get Record Details** | Generates a text blob containing record details, including object fields and values and records from related lists.
| **Extract Fields And Values From User Input** | Extracts Salesforce CRM record fields and their corresponding field values from the user input. This action must run before updateRecord to convert user input to a Salesforce sObject. |
| **Query Records** | Finds and retrieves Salesforce CRM records based on user input and specific conditions, such as field values. This action automatically identifies the correct records and object type. e.g. 'Find all open opportunities created in the last 5 days sorted by created date.' |
| **Get Activities Timeline** | Retrieve a timeline of all CRM activities associated with one record, including past and future activities. |
| **Update Record** | Updates fields on a Salesforce CRM record. The action ExtractFieldsAndValuesFromUserInput must be called prior to this action to extract the record's fields and values. |
| **Identify Record by Name** | Searches for Salesforce CRM records by name and returns a list of matching Salesforce CRM record IDs. |
| **Draft or Revise Email** | Creates an email draft or revises the latest generated email based on user input. |
| **Answer Questions with Knowledge** | Answers questions about company policies and procedures, troubleshooting steps, or product information. For example: “What is your return policy?” “How do I fix an issue?” or “What features does a product have?” |


### Topic 2: Single Record Summary

**Purpose**: This topic is to help the user generate an out of the box summary for a SINGLE record. Use this topic when the user is requesting to summarize a single record without any additional instructions or specific filtering instructions.

| OOTB Action | Purpose |
|-------------|---------|
| **Query Records with Aggregate** | Answers aggregation questions (such as count, sum, max, min, or average) about Salesforce CRM data based on the user input and specific conditions, such as field values. For example 'Find the number of open opportunities created in the last 5 days.'
| **Query Records** | Finds and retrieves Salesforce CRM records based on user input and specific conditions, such as field values. This action automatically identifies the correct records and object type. e.g. 'Find all open opportunities created in the last 5 days sorted by created date.' |
| **Identify Record by Name** | Searches for Salesforce CRM records by name and returns a list of matching Salesforce CRM record IDs. |
| **Summarize Record** | Summarizes a single Salesforce CRM record. You must call summarizeRecord only if the user explicitly asks for a summary (e.g: 'Summary', 'Recap', 'Highlights'). This action should be called only when there isn't a more specific summarization action. |

---

## Smoke Test

After building or deploying the agent, use the `adlc-test` skill (Mode A: Ad-Hoc Preview Testing) to run a quick smoke test.

### Two Smoke Test Utterances

The following two utterances must always be included in smoke tests, covering both topics:

| # | Utterance | Topic | Expected Action Chain | Pass Criteria |
|---|-----------|-------|-----------------------|---------------|
| 1 | "What is Ken Bell's phone number?" | General CRM | identify_record → get_record_details | Agent executes the lookup chain and returns a phone number (or reports not found) without asking unnecessary clarifying questions |
| 2 | "Summarize the lead for Ty Krier" | Single Record Summary | identify_record → summarize_record | Agent identifies the lead and returns a complete summary without asking what type of summary or what details to include |

### How to Run

Invoke `adlc-test` with Mode A. The skill will:

1. Validate, publish, and activate the agent
2. Start a preview session (`sf agent preview start`)
3. Send each utterance (`sf agent preview send`)
4. Analyze traces for topic routing, action invocation, grounding, safety, tool visibility, and response quality
5. End the session and report results

If tests fail, `adlc-test` enters an automated fix loop (up to 3 iterations) to diagnose and correct issues in the `.agent` file.

### Output format

Save results to `smoke-test/test-YYYYMMDD-HHMM.md` (all timestamps in **Pacific Time PDT/PST**) using this structure:

```markdown
# XYZ_Tech_Employee_Agent — Smoke Test

**Date**: YYYY-MM-DD HH:MM PDT
**Org**: my-org (storm-d3a7a31f2f733b.my.salesforce.com)
**Agent**: XYZ_Tech_Employee_Agent
**Session ID**: <session-id>
**Agent Version**: <version description>
**Agent Status**: Active
**Purpose**: <what changed or why this smoke test is being run>

---

## Validate / Publish / Activate

| Step | Status |
|------|--------|
| Validate | SUCCESS / FAIL |
| Publish | SUCCESS / FAIL |
| Activate | SUCCESS / FAIL |

---

## Smoke Test Results

### Test 1: "What is Ken Bell's phone number?"

| Field | Value |
|-------|-------|
| **Expected Behavior** | Execute identify_record → get_record_details → present phone number |
| **Agent Response** | <actual agent response> |
| **Result** | **PASS** / **PARTIAL** / **FAIL** — <explanation> |

### Test 2: "Summarize the lead for Ty Krier"

| Field | Value |
|-------|-------|
| **Expected Behavior** | Execute identify_record → summarize_record → present full summary |
| **Agent Response** | <actual agent response> |
| **Result** | **PASS** / **PARTIAL** / **FAIL** — <explanation> |

---

## Summary

<overall result and observations>
```
 
