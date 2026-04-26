# Apple Foundation Sidecar Protocol

The sidecar is intentionally boring: JSON in, JSON or JSONL out.

## Commands

```bash
rzn-apple-foundation "Say hello"
rzn-apple-foundation availability
rzn-apple-foundation ask --prompt "Say hello"
rzn-apple-foundation embed "Private text stays local."
rzn-apple-foundation embed-batch < chunks.jsonl
rzn-apple-foundation similarity "local AI" "on-device intelligence"
rzn-apple-foundation generate --prompt "Say hello"
rzn-apple-foundation structured --prompt "Classify this" --schema '{"type":"object","properties":{"category":{"type":"string"}},"required":["category"]}'
rzn-apple-foundation adapter-info --adapter-file ./task.fmadapter
rzn-apple-foundation adapter-compile --adapter-file ./task.fmadapter
rzn-apple-foundation stream --prompt "Write one sentence"
rzn-apple-foundation serve
rzn-apple-foundation mcp
```

Direct prompt and `ask` are human-facing and print plain text.
`availability`, `embed-info`, `embed`, `embed-batch`, `similarity`, `generate`, `structured`, `adapter-info`, `adapter-compile`, and `stream` are machine-facing one-shot commands.
`serve` reads newline-delimited JSON requests from stdin and writes newline-delimited events to stdout.
`mcp` reads newline-delimited JSON-RPC 2.0 messages from stdin and writes MCP responses to stdout.

## Requests

```json
{"id":"req-1","type":"availability"}
{"id":"req-2","type":"generate","prompt":"Reply with one word","instructions":"Be concise.","options":{"temperature":0,"maximum_response_tokens":16}}
{"id":"req-3","type":"structured","prompt":"Classify: The app crashes when I tap save.","schema_name":"Ticket","schema":{"type":"object","properties":{"title":{"type":"string"},"category":{"type":"string","enum":["bug","feature","question"]},"urgent":{"type":"boolean"}},"required":["title","category","urgent"]}}
{"id":"req-4","type":"adapter_info","adapter_file":"./task.fmadapter"}
{"id":"req-5","type":"generate","prompt":"Say hello","adapter_file":"./task.fmadapter","compile_adapter":true}
{"id":"req-6","type":"stream","prompt":"Write one sentence about local AI."}
{"id":"req-7","type":"embed_info"}
{"id":"req-8","type":"embed","text":"Private text stays local.","language":"en"}
{"id":"req-9","type":"embed_batch","items":[{"id":"a","text":"hello"},{"id":"b","text":"world"}],"language":"en"}
{"id":"req-10","type":"similarity","left":"local AI","right":"on-device intelligence","language":"en"}
```

## Events

Availability:

```json
{"availability":"available","checked_at_ms":1777119943762,"model_id":"system-language-model","ok":true,"protocol_version":1,"provider_id":"apple-foundation","supported_languages_count":23,"type":"availability"}
```

Streaming:

```json
{"model_id":"system-language-model","protocol_version":1,"provider_id":"apple-foundation","request_id":"req-3","ts_ms":1777119943762,"type":"stream_start"}
{"accumulated_length":42,"content":"Local AI keeps private work on-device","delta":"Local AI keeps private work on-device","model_id":"system-language-model","provider_id":"apple-foundation","request_id":"req-3","sequence":0,"ts_ms":1777119944115,"type":"snapshot"}
{"content":"Local AI keeps private work on-device.","duration_ms":933,"model_id":"system-language-model","provider_id":"apple-foundation","request_id":"req-3","ts_ms":1777119944695,"type":"stream_end"}
```

Foundation Models streams partial snapshots, not token deltas. The sidecar includes both:

- `content`: current full snapshot
- `delta`: suffix diff from the previous snapshot when the new snapshot extends the previous one

The host should append `delta` to the visible assistant message. If a snapshot rewrites previous text, `delta` falls back to the full current content; the host can replace the accumulated text in that case.

Structured output:

```json
{"content":{"category":"bug","title":"The app crashes when I tap save","urgent":false},"duration_ms":721,"model_id":"system-language-model","provider_id":"apple-foundation","request_id":"req-3","schema_name":"Ticket","ts_ms":1777119944695,"type":"structured_response"}
```

Supported schema subset:

- root object, array, primitive, or string enum
- object `properties`, `required`, `description`, and `title`
- primitive `type`: `string`, `integer`, `number`, `boolean`
- string `enum` and string `const`
- arrays with `items`, `minItems`, and `maxItems`
- nullable single types such as `["string","null"]`, treated as optional for generated properties

Unsupported schema features return `invalid_schema`: free-form maps, complex `anyOf`/`oneOf`/`allOf`, and multi-type unions.

Adapters:

```json
{"adapter_file":"./task.fmadapter","compatible_identifiers":[],"loaded":true,"metadata":{"task":"classification"},"model_id":"system-language-model","protocol_version":1,"provider_id":"apple-foundation","request_id":"req-4","source":"file","ts_ms":1777119944695,"type":"adapter_info"}
{"adapter_file":"./task.fmadapter","compiled":true,"duration_ms":852,"model_id":"system-language-model","protocol_version":1,"provider_id":"apple-foundation","request_id":"req-4","source":"file","ts_ms":1777119944695,"type":"adapter_compile"}
```

Adapter fields accepted by `generate`, `structured`, `stream`, and `chat`:

- `adapter_file`: local `.fmadapter` path
- `adapter_name`: installed Apple adapter name
- `compile_adapter`: compile before use

Use either `adapter_file` or `adapter_name`, not both. These are Apple Foundation Models adapters, not arbitrary LoRA files.

Embeddings:

```json
{"dimension":512,"embedding":[0.0123,-0.0441],"framework":"NaturalLanguage","kind":"sentence","language":"en","model_id":"apple-nl-sentence-en-rev1","normalized":true,"provider_id":"apple-naturallanguage","request_id":"req-5","text_length":25,"type":"embedding"}
{"id":"a","dimension":512,"embedding":[0.1,0.2],"language":"en","model_id":"apple-nl-sentence-en-rev1","normalized":true,"provider_id":"apple-naturallanguage","type":"embedding_batch_item"}
{"distance":0.2169,"language":"en","metric":"cosine","model_id":"apple-nl-sentence-en-rev1","provider_id":"apple-naturallanguage","request_id":"req-7","score":0.7831,"type":"similarity"}
```

Batch errors are per row:

```json
{"id":"chunk-3","code":"embedding_unavailable","message":"No sentence embedding is available for language ru.","type":"error"}
```

## Availability Reasons

Known unavailable reasons:

- `device_not_eligible`
- `apple_intelligence_not_enabled`
- `model_not_ready`
- `unknown`

These map directly from Apple's `SystemLanguageModel.Availability`.

## MCP Stdio Mode

`mcp` implements the practical subset needed for tool discovery and calls:

- `initialize`
- `ping`
- `tools/list`
- `tools/call`

Tools:

- `apple_availability`: returns the same availability payload as the sidecar command.
- `apple_generate`: accepts `prompt`, optional `instructions`, `temperature`, `maximum_response_tokens`, and adapter fields.
- `apple_generate_structured`: accepts `prompt`, `schema`, optional `schema_name`, `instructions`, `temperature`, `maximum_response_tokens`, and adapter fields.
- `apple_adapter_info`: accepts `adapter_file` or `adapter_name`.
- `apple_adapter_compile`: accepts `adapter_file` or `adapter_name`.
- `apple_embedding_info`: returns NaturalLanguage sentence and contextual embedding availability.
- `apple_embed`: accepts `text`, optional `language`, and optional `return_embedding`; full vectors are omitted by default and a short `embedding_sample` is returned instead.
- `apple_similarity`: accepts `left`, `right`, and optional `language`.

Example:

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"smoke","version":"0.1.0"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"apple_availability","arguments":{}}}' \
  | rzn-apple-foundation mcp
```
