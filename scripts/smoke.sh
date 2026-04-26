#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="${1:-$ROOT/.build/release/rzn-apple-foundation}"

if [[ ! -x "$BIN" ]]; then
  echo "Binary not found: $BIN" >&2
  echo "Run scripts/build.sh first." >&2
  exit 1
fi

SCHEMA='{"type":"object","properties":{"title":{"type":"string"},"category":{"type":"string","enum":["bug","feature","question"]},"urgent":{"type":"boolean"}},"required":["title","category","urgent"]}'

"$BIN" availability
"$BIN" embed-info
"$BIN" embed "A private model runs on-device." --language en
printf 'A private model runs on-device.' | "$BIN" embed --stdin --language en
"$BIN" similarity "local private AI" "on-device intelligence" --language en
"$BIN" "Describe local AI in one short sentence."
"$BIN" ask --prompt "Describe private local AI in one short sentence." --temperature 0 --max-tokens 48
"$BIN" generate --prompt "Describe local AI in one short sentence." --temperature 0 --max-tokens 48
"$BIN" structured --prompt "Classify: The app crashes when I tap save." --schema "$SCHEMA" --temperature 0 --max-tokens 96
"$BIN" stream --prompt "Write one short sentence about local AI." --temperature 0 --max-tokens 48

ADAPTER_ARGS=()
if [[ -n "${RZN_APPLE_ADAPTER_FILE:-}" ]]; then
  ADAPTER_ARGS=(--adapter-file "$RZN_APPLE_ADAPTER_FILE")
elif [[ -n "${RZN_APPLE_ADAPTER_NAME:-}" ]]; then
  ADAPTER_ARGS=(--adapter-name "$RZN_APPLE_ADAPTER_NAME")
fi

if [[ "${#ADAPTER_ARGS[@]}" -gt 0 ]]; then
  "$BIN" adapter-info "${ADAPTER_ARGS[@]}"
  "$BIN" adapter-compile "${ADAPTER_ARGS[@]}"
  "$BIN" generate --prompt "Describe local AI in one short sentence." "${ADAPTER_ARGS[@]}" --temperature 0 --max-tokens 48
fi

printf '%s\n' \
  '{"id":"serve-availability","type":"availability"}' \
  '{"id":"serve-embed","type":"embed","text":"A private model runs on-device.","language":"en"}' \
  "{\"id\":\"serve-structured\",\"type\":\"structured\",\"prompt\":\"Classify: The app crashes when I tap save.\",\"schema\":$SCHEMA,\"options\":{\"temperature\":0,\"maximum_response_tokens\":96}}" \
  '{"id":"serve-generate","type":"generate","prompt":"Describe private on-device AI in one sentence.","options":{"temperature":0,"maximum_response_tokens":48}}' \
  | "$BIN" serve
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"rzn-apple-smoke","version":"0.1.0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"apple_availability","arguments":{}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"apple_embed","arguments":{"text":"A private model runs on-device.","language":"en"}}}' \
  "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"apple_generate_structured\",\"arguments\":{\"prompt\":\"Classify: The app crashes when I tap save.\",\"schema\":$SCHEMA,\"temperature\":0,\"maximum_response_tokens\":96}}}" \
  | "$BIN" mcp
