# Session-to-CSV Pipeline — Observing Real Agent Sessions

## 1. Overview

Query the last 7 days of real agent sessions from Salesforce Data Cloud's Session Trace Data Model (STDM), extract per-turn data, and write a CSV file capturing what *actually happened* in production.

- **Output:** `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` (Pacific Time in filename)
- **STDM querying** delegated to `/adlc-optimize` skill (Phases 0–1.2)
- **Sessions ordered** most-recent-first (descending by `start_time`)
- **Each turn** in a multi-turn session = separate CSV row
- This captures *actual* behavior (not expected/golden values), so real conversations become ground truth for future regression testing

## 2. Prerequisites

| Requirement | How to Verify |
|-------------|---------------|
| Org authenticated | `sf org display -o my-org --json` |
| `/adlc-optimize` skill installed | Skill is available in your Claude Code environment |
| `batch-test/` directory exists | `ls batch-test/` (create with `mkdir -p batch-test/` if missing) |

## 3. Output CSV Schema

6 columns extracted from `ConversationData` JSON:

| Column | Source in ConversationData | Description |
|--------|---------------------------|-------------|
| `sessionId` | `session_id` (top-level) | STDM session ID |
| `timestamp` | `turn.start_time` | UTC timestamp when the turn began |
| `utterance` | First `message_type == "Input"` message `.text` in the turn | User's input message |
| `actualTopic` | `turn.topic` | Topic the agent routed to |
| `actualActions` | `steps` filtered to `step_type == "ACTION_STEP"`, comma-joined `.name` | ACTION_STEP names in execution order |
| `actualAgentResponse` | Last `message_type == "Output"` message `.text` in the turn | Agent's response |

**Header line:**
```csv
"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"
```

## 4. Step 0 — Discover Data Space & Verify STDM

Invoke `/adlc-optimize` **Phase 0**.

| Parameter | Value |
|-----------|-------|
| Org alias | `my-org` |

**Expected outputs:**
- `DATA_SPACE` — the API name of the active Data Space (e.g., `default`). Store this value; Steps 1–2 will pass it through automatically.
- STDM verified — the skill confirms that `ssot__AiAgentSession__dlm` is queryable.

If STDM verification fails, the skill will surface the error and remediation steps. Do not proceed to Step 1 until STDM is confirmed.

## 5. Step 1 — Find Sessions (Last 7 Days)

Invoke `/adlc-optimize` **Phase 1.1**.

| Parameter | Value |
|-----------|-------|
| Agent API name | `XYZ_Tech_Employee_Agent` |
| Time window | Last 7 days |
| Limit | 50 sessions |

**Expected output:** A list of `session_id` values (most-recent-first), each representing a real agent session from the last 7 days.

**If zero sessions returned:** No sessions exist for this agent in the last 7 days. Inform the user and stop.

## 6. Step 2 — Get Conversation Details

Invoke `/adlc-optimize` **Phase 1.2**.

| Parameter | Value |
|-----------|-------|
| Session IDs | List from Step 1 |

**Expected output:** A JSON array of `ConversationData` objects — one per session. The JSON shape is unchanged from what Step 3 expects:

```json
{
  "session_id": "abc123",
  "start_time": "...", "end_time": "...",
  "turn_count": 2,
  "action_error_count": 0,
  "turns": [
    {
      "interaction_id": "...",
      "topic": "general_crm",
      "messages": [
        { "message_type": "Input",  "text": "What is Ken Bell's phone number?" },
        { "message_type": "Output", "text": "Ken Bell's phone number is (425) 555-0001." }
      ],
      "steps": [
        { "step_type": "TOPIC_STEP",  "name": "general_crm" },
        { "step_type": "ACTION_STEP", "name": "identify_record", "error": null },
        { "step_type": "ACTION_STEP", "name": "get_record_details", "error": null }
      ]
    }
  ]
}
```

The skill handles batching (≤10 session IDs per Apex execution) and merging automatically.

## 7. Step 3 — Extract CSV Rows

Transform each `ConversationData` → rows using this logic:

```
For each ConversationData (ordered by start_time descending — most recent session first):
  For each turn (ordered chronologically within the session):

    utterance = first message where message_type == "Input" → .text
    IF no Input message exists → SKIP this turn (no user utterance)

    actualTopic = turn.topic
    IF null → empty string ""

    timestamp = turn.start_time
    IF null → empty string ""

    actualActions = steps filtered to step_type == "ACTION_STEP"
                    → comma-join their .name values in order
    IF no ACTION_STEPs → empty string ""

    actualAgentResponse = last message where message_type == "Output" → .text
    IF no Output message → empty string ""

    Emit CSV row: sessionId, timestamp, utterance, actualTopic, actualActions, actualAgentResponse
```

### Edge cases

| Scenario | Handling |
|----------|----------|
| Turn has no Input message | Skip the turn entirely (no CSV row) |
| Turn has multiple Output messages | Use the **last** Output message |
| Turn has no Output message | `actualAgentResponse` = empty string |
| Turn has no ACTION_STEPs | `actualActions` = empty string |
| `turn.topic` is null | `actualTopic` = empty string |
| Newlines in message text | Replace with single space (CSV-safe) |
| Double quotes in message text | Escape as `""` (standard CSV quoting) |

### Action name format

Action names from STDM `steps[].name` are returned as they appear in the trace (e.g., `identify_record`, `get_record_details`). These do **not** have the `invoke_` prefix — that prefix only appears in Testing Center results. Write the names as-is from the STDM data.

## 8. Step 4 — Write the CSV File

- **Filename:** `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` using Pacific Time (PDT/PST) with timezone-aware formatting
- **Header:** `"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"`
- **All text fields** double-quoted, internal quotes escaped as `""`
- **Row order:** sessions descending by `start_time` (most recent first), turns chronological within each session

Example write:
```javascript
// Pseudocode for CSV generation
const header = '"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"';
const rows = extractedRows.map(r =>
  `"${esc(r.sessionId)}","${esc(r.timestamp)}","${esc(r.utterance)}","${esc(r.actualTopic)}","${esc(r.actualActions)}","${esc(r.actualAgentResponse)}"`
);
const csv = [header, ...rows].join('\n') + '\n';
// esc(s) = s.replace(/"/g, '""').replace(/\n/g, ' ')
```

## 9. Windows CLI Workarounds

### `"C:\Program" is not recognized` error

All `sf` commands may fail on Windows due to spaces in `C:\Program Files\sf\`. Use node.exe directly:

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" apex run -o my-org -f /dev/stdin << 'APEX'
...
APEX
```

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" api request rest "/services/data/v66.0/ssot/data-spaces" -o my-org
```

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" data query --query "SELECT Id, Name FROM ApexClass WHERE Name = 'AgentforceOptimizeService'" -o my-org --json
```

### Temp file alternative for heredocs

If heredoc (`<< 'APEX'`) doesn't work in your shell, write Apex to a temp file first:

```bash
# Write Apex to a temp file
cat > /tmp/stdm_query.apex << 'APEX'
... apex code ...
APEX

# Execute it
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" apex run -o my-org -f /tmp/stdm_query.apex --json
```

### Exit code 1 on success

`sf apex run`, `sf api request rest`, and `sf data query` may return exit code 1 even on success. Always parse the output/JSON and check the actual content rather than relying on exit codes.

## 10. Quick Reference Checklist

1. **Discover Data Space & verify STDM** — `/adlc-optimize` Phase 0 (org alias: `my-org`) → `DATA_SPACE` confirmed
2. **Find sessions** — `/adlc-optimize` Phase 1.1 (agent: `XYZ_Tech_Employee_Agent`, 7 days, limit 50) → `session_id` list
3. **Get conversation details** — `/adlc-optimize` Phase 1.2 (session IDs from step 2) → `ConversationData` JSON array
4. **Extract CSV rows** — for each turn: first Input → utterance, topic, ACTION_STEPs → actions, last Output → response
5. **Write CSV** — `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` (Pacific Time), all fields double-quoted
6. **Verify** — confirm CSV has header + data rows, spot-check a few rows against raw JSON

## 11. Example Output

A realistic 2-session, 3-turn CSV:

```csv
"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"
"sess_abc123","2026-03-10 10:30:15.123 UTC","What is Ken Bell's phone number?","general_crm","identify_record,get_record_details","Ken Bell's phone number is (425) 555-0001."
"sess_abc123","2026-03-10 10:31:02.456 UTC","Update his phone to 425-555-9999","general_crm","identify_record,extract_fields_and_values","I found Ken Bell's record. The current phone number is (425) 555-0001. Would you like me to update it to 425-555-9999?"
"sess_def456","2026-03-10 09:15:33.789 UTC","Summarize the lead for Ty Krier","single_record_summary","identify_record,summarize_record","Here is a summary of Ty Krier's lead record: Ty Krier is a lead from Acme Corp, created on 2026-02-15. Status: Open - Not Contacted. Industry: Technology."
```

Note: `sess_abc123` has 2 turns (2 rows with the same `sessionId`), while `sess_def456` has 1 turn. Sessions are ordered most-recent-first; turns within a session are chronological.
