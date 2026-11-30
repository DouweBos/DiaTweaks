# Dia agent protocol

How Dia talks to its chat helper ("agent"), as of Dia's agent-server build `7f77e9ad430` (2026-11-24, bundling Claude Code 2.1.310).

Source: read-only reading of `/Applications/Dia.app/Contents/Resources/agent-server-resources/dist/`
(`agent-server.map` and `handler.map` carry the bundled JS) plus the protocol strings in `Dia.app/Contents/MacOS/Dia`.
The examples are rebuilt from that code, not captured from a live session. Prompts, page text, IDs and tokens are placeholders.

## Processes and transport

```
Dia (Swift client)  ⇄  unix socket  ⇄  agent-server (Bun)  ⇄  stdin/stdout  ⇄  handler (Bun, one per RUN)  →  Dia's bundled `claude`
```

- Dia launches `Dia.app/Contents/Resources/agent-server-resources/dist/agent-server` with `AGENT_SERVER_SOCKET_PATH=/tmp/dia-agent.server.<profile>.sock`.
  DiaTweaks' relay sits on that socket and forwards to the real agent. This is where `DPSetAgentFilters` sees frames.
- Each frame is one JSON object on one line, ending in `\n`. Both directions.
- The agent accepts **one** client connection at a time (a second gets "Already connected"). Dia reconnects after a drop
  with a new `HELLO`, then `RESUME`s handlers that were still running.
- A `RUN` gets its own `handler` ID. Everything the agent sends about that run carries `handler`. Requests that expect an answer
  carry `msg`, and the answer is an `ACK` with the same `msg`.
- The agent never sees the LLM directly: the handler sends `LLM_REQUEST` frames, Dia makes the HTTP call and streams the
  response back in `ACK`s. Tools (`TOOL`, `CHECK`) also run in Dia.

ID formats (prefix, process-unique part, base-62 counter): handler `h-…`, message `m-…`, agent `a-…`, context `ctx-…`, turn `t-…`.

## Dia → agent

### HELLO
First frame on every connection. Anything else first gets an error `ACK` and a disconnect.
```json
{"type":"HELLO","msg":"<msg-id>","client_id":"<client-id>","protocol_version":"1.0"}
```
Answered by an `ACK` (below) listing the agent's specs and any handlers still alive for this `client_id`.

### RUN
Starts a chat turn. The fields we care about are `payload.agent`, `payload.prompt`, `payload.context_id` and `payload.spec_override.settings.model`.
```json
{"type":"RUN","msg":"<msg-id>",
 "client_headers":{"X-BCNY-Session-Id":"<redacted>","X-BCNY-Message-Id":"<redacted>"},
 "payload":{
   "agent":"default",
   "prompt":"<redacted: the user's message and the page context Dia attaches>",
   "context_id":"ctx-…",
   "namespaces":["…"], "capabilities":["…"], "upsell_capabilities":[], "upsell_namespaces":[],
   "prompt_set":{…}, "cache_offset_bytes":1234, "replace_last_user_turn":false, "retries_failed_run":false,
   "user_message":"<redacted>",
   "dlp_reporting":{"enabled":false},
   "spec_override":{"settings":{"model":"<model>","env":{}}}}}
```
- `context_id` is absent on a new chat. On a follow-up it's the ID from the previous run's `ACK`/`DONE`: the conversation
  history lives in the agent's context directory, so `prompt` is only the new turn.
- Answered by an `ACK` with the new `handler` and `context_id`, or an error `ACK`.

### CANCEL
```json
{"type":"CANCEL","msg":"<msg-id>","handler":"h-…"}
```
The agent stops the handler, sends its final `EVENT` (`state:"cancelled"`) and `DONE` (`code:"cancelled"`), then `ACK`s the cancel.
Dia gives up waiting for `DONE` after a while and completes locally ("Timed out waiting for DONE after CANCEL").

### RESUME
After a reconnect, for a handler listed in the `HELLO` ACK.
```json
{"type":"RESUME","msg":"<msg-id>","handler":"h-…"}
```
`ACK` success, then the agent replays the frames it buffered while disconnected. Unknown handler: `ACK` with `"error":"Handler not found"`.

### ACK (answer to an agent request)
Answers `TOOL`, `CHECK`, `LLM_REQUEST`, `DLP_TOOL_START`, `DLP_TOOL_OUTCOME`.
```json
{"type":"ACK","msg":"<msg-id from the request>","success":true,"payload":{"output":"<redacted tool result>"}}
```
For `LLM_REQUEST` Dia streams: several `ACK`s with the same `msg`, `payload` holding `status_code`/`headers`, then `data` chunks, the last with `"done":true`.

### Others
```json
{"type":"SET_SENTRY_USER","user_id":"<redacted>","user_email":"<redacted>"}
{"type":"SET_TOOL_GROUPS","msg":"<msg-id>","payload":{"yaml":"<tool group catalog>"}}
{"type":"TOOL_SCHEMAS_UPDATED","namespaces":["…"]}
```

## Agent → Dia

### ACK (answer to a Dia request)
To `HELLO`:
```json
{"type":"ACK","msg":"<HELLO msg-id>","success":true,
 "payload":{"server_id":"<container-id>","protocol_version":"1.0","features":["dlp_tool_reporting_v1","set_tool_groups"],
            "agents":["default","…"],"handlers":[{"handler":"h-…","agent":"default","buffered_count":0}]}}
```
To `RUN` (sent as soon as the handler is allocated, before any output):
```json
{"type":"ACK","msg":"<RUN msg-id>","success":true,"payload":{"handler":"h-…","context_id":"ctx-…"}}
```
Failure, to any request:
```json
{"type":"ACK","msg":"<msg-id>","success":false,"payload":{"error":"Unknown agent: foo"}}
```
To `CANCEL`: `{"type":"ACK","msg":"<CANCEL msg-id>","success":true}`.

### EVENT
```json
{"type":"EVENT","handler":"h-…","event":"<name>","timestamp":1764500000000,"payload":{…}}
```
Events a plain text answer produces, in order:

| `event` | `payload` |
|---|---|
| `lifecycle` | `{"entity":"handler","id":"h-…","state":"created"}`, right after the RUN `ACK` |
| `lifecycle` | `{"entity":"context","id":"ctx-…","state":"created","spec":"default"}`, only for a new context |
| `lifecycle` | `{"entity":"agent","id":"a-…","state":"created","parent":null,"spec":"default","harness":"claude-sdk"}` |
| `turn` | `{"turn":1,"turn_id":"t-…","agent":"a-…","agent_spec":"default","state":"started","model":"<model>","reasoning_effort":"<effort>"}` |
| `turn` | `{"turn":1,"turn_id":"t-…","agent":"a-…","agent_spec":"default","state":"completed","model":"<model>","input_tokens":0,"cache_read_tokens":0,"cache_creation_tokens":0,"output_tokens":0,"stop_reason":"end_turn"}` |
| `lifecycle` | `{"entity":"agent","id":"a-…","state":"stopped"}` |
| `lifecycle` | `{"entity":"handler","id":"h-…","state":"completed"}` (or `"cancelled"`, or `"failed"` with `"reason":"<message>"`) |

Others seen in the code: `tool` (tool calls), `todo`, `subagent_dispatch`, `compaction`, `report`, `replay`, `error`.

### UPDATE
Streamed text. `agent` is the `a-…` ID from the agent's `lifecycle created` event.
```json
{"type":"UPDATE","handler":"h-…","agent":"a-…","payload":{"delta":"<redacted text chunk>","done":false,"kind":"text"}}
```
- `kind` is `"text"` or `"thinking"`.
- The agent-server batches deltas: the first chunk of a block goes out at once, later ones every 256 bytes or 250 ms.
  When the run ends, any buffered remainder goes out with `"done":true`. There is no separate end-of-text frame:
  `DONE` ends the run.
- Deltas are Markdown, appended in order.

### ARTIFACT
Files the agent writes for Dia to show (reports, decks). Not used by a plain answer.
```json
{"type":"ARTIFACT","handler":"h-…","payload":{"state":"started|delta|completed","file_path":"<path>","partial_json":"<…>"}}
```

### DONE
Always the last frame for a handler, success or not.
```json
{"type":"DONE","handler":"h-…","context_id":"ctx-…",
 "payload":{"success":true,"usage":{"input_tokens":0,"output_tokens":0},"output":null,"model":"<model>"}}
```
```json
{"type":"DONE","handler":"h-…","payload":{"success":false,"error":{"code":"cancelled","message":""}}}
```
Error codes: `cancelled`, `preflight_failed` (plus `preflight`), `resource_limit_exceeded`, `unexpected_exit`, `handler_startup`,
`sdk_failure`, `unexpected_error`, `llm_http_error`, `unknown`. Some carry `reported_to_sentry`.

### Requests the agent makes of Dia
Each expects an `ACK` with the same `msg`.
```json
{"type":"TOOL","handler":"h-…","msg":"<msg-id>","agent":"a-…","payload":{"name":"<tool>","input":{…}}}
{"type":"CHECK","handler":"h-…","msg":"<msg-id>","agent":"a-…","check":"permission|user_question","…":"…"}
{"type":"LLM_REQUEST","handler":"h-…","msg":"<msg-id>","agent":"a-…","payload":{"endpoint":"<url>","headers":{…},"body":"<redacted>"}}
{"type":"DLP_TOOL_START","handler":"h-…","msg":"<msg-id>","…":"…"}
{"type":"DLP_TOOL_OUTCOME","handler":"h-…","msg":"<msg-id>","…":"…"}
{"type":"SENTRY_ENVELOPE","envelope":"<…>","ingest_url":"<url>"}
```

## A plain answer, end to end

```
Dia → RUN     {msg:m1, payload:{agent:"default", prompt:"…"}}
    ← ACK     {msg:m1, success:true, payload:{handler:h1, context_id:c1}}
    ← EVENT   lifecycle handler h1 created
    ← EVENT   lifecycle context c1 created            (new chats only)
    ← EVENT   lifecycle agent a1 created
    ← LLM_REQUEST … → ACK …                           (Dia proxies the model call)
    ← EVENT   turn started
    ← UPDATE  {handler:h1, agent:a1, payload:{delta:"Hello", done:false, kind:"text"}}
    ← UPDATE  … more deltas …
    ← EVENT   turn completed
    ← EVENT   lifecycle agent a1 stopped
    ← UPDATE  {…, done:true}                          (only if text was still buffered)
    ← EVENT   lifecycle handler h1 completed
    ← DONE    {handler:h1, context_id:c1, payload:{success:true, …}}
```

## How Dia runs Claude Code

Dia's chat agent *is* Claude Code. Each `RUN` starts a `handler`, which drives the `claude` binary Dia ships
(`dist/claude`, Claude Code 2.1.310) through the Claude Agent SDK. Dia adds the rest:

- **Prompt and skills**: `agents/default/spec.yaml` points at `prompts/chat-base.md` (about 70 KB) plus mixins
  (persona, formatting, citations, YouTube timestamp links) and skills (`ask-on-page`, `latex-formatting`, report and slide kits).
- **Tools**: about 100 `tool:dia:*` tools (`read_tabs`, `search_web`, `fetch_web_content`, tab actions, history, Slack, Gmail, Notion and other
  connectors). Claude Code calls them, the handler sends a `TOOL` frame, and Dia runs them. Claude Code's own Bash, Read, Write, Edit, Glob and Grep
  stay on, confined by the sandbox below.
- **Page context**: Dia builds `payload.prompt` itself, with XML blocks such as `<current-webpage>`, `<selected-text-content>`, `<referenced-webpage>`,
  `<pdf-content>` and `<current-time>`. Large content goes into files under the run's `attachments/` folder, and the prompt only lists them.
  Claude reads them with its Read tool.
- **History**: the conversation lives in the context folder (`…/AgentServer/contexts/<ctx>/`), so a follow-up only sends the new turn.

### Where the model calls go

The agent-server starts with `CLAUDE_CODE_USE_VERTEX=1`, `CLAUDE_CODE_SKIP_VERTEX_AUTH=1`, `CLAUDE_CODE_EXECUTABLE` and `CLAUDE_CODE_SANDBOX_PROFILE`.
For each run, the handler:

1. Starts a local "LLM proxy" on `127.0.0.1:<port>` and sets `ANTHROPIC_VERTEX_BASE_URL` to it, with a random `ANTHROPIC_AUTH_TOKEN` only that proxy accepts.
2. Sets `HOME` and `CLAUDE_CONFIG_DIR` to the run's context folder, `TMPDIR`/`CLAUDE_CODE_TMPDIR` to a temp folder, and
   `BUN_OPTIONS=--preload=./macos/claude-policy-isolation.cjs`. That preload hides machine-wide Claude Code policy and changes into the working folder.
3. Launches `sandbox-exec -f $CLAUDE_CODE_SANDBOX_PROFILE -D CONTEXT_DIR=… -D APP_BUNDLE=… -D BIN_DIR=<dir of the executable> -D AGENT_TMPDIR=… -D GATEWAY_PORT=… claude …`.
   The profile (`agent-claude-code.sb`) denies by default. It allows reads in the context and app folders, writes only in `work/` and parts of `.claude/`,
   running only `BIN_DIR/claude` and a few shell tools, and network only to `localhost:GATEWAY_PORT`.
4. Claude Code sends each model call to the proxy as a Vertex `streamRawPredict` request. The proxy turns it into an `LLM_REQUEST`
   (`{endpoint: "messages"|"count-tokens", headers: {anthropic-version, anthropic-beta, …}, body: "<Messages API JSON>"}`).
   Dia sends it to its servers and streams the answer back as `ACK`s: first `{status_code, headers}`, then `{data}` chunks of raw SSE, then `{done: true}`.

## How ClaudeChat works

The tweak changes none of Dia's files. It uses DiaTweaks' agent-launch hook (`DPSetAgentEnvironment`) to override three agent-server variables:

| Variable | Set to |
|---|---|
| `CLAUDE_CODE_EXECUTABLE` | `$TMPDIR/diatweaks-claude-chat/claude`, a wrapper written at each agent launch |
| `CLAUDE_CODE_SANDBOX_PROFILE` | Dia's profile plus: run your `claude` binary (and Dia's, for the fallback), and open outbound network |
| `CLAUDE_CODE_OAUTH_TOKEN` | the token from `claude setup-token`, kept in the Keychain |

The wrapper:
- runs Dia's own `claude` unchanged if there's no token or no binary, or if Dia's enterprise DLP mode is on;
- otherwise removes the gateway key, the Vertex switches, Dia's model overrides and the preload, and changes into the working folder itself;
- sets `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1`, `ENABLE_CLAUDEAI_MCP_SERVERS=false` and `DISABLE_AUTOUPDATER=1`;
- turns Claude Code's `WebSearch` and `WebFetch` back on: Dia disallows them (`--disallowedTools`) and its permission callback denies
  anything that asks for permission, so the wrapper removes them from `--disallowedTools` and adds them to `--allowedTools`;
- then runs your `claude`.

Not taken over: claude.ai connectors. `setup-token` tokens only carry `user:inference`, and connectors need `user:mcp_servers`;
Dia's own connector tools keep doing that.

Dia's file rules stay: the agent reads only its context and app folders and writes only in its chat folder. The network is open, as
for a normal Claude Code, so web search and fetch work. A page that talks the agent into a shell command can therefore send out
whatever that chat folder holds (the page, attachments, tool results), but not the rest of your files.
