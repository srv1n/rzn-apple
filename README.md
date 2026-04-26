# rzn-apple

A tiny Swift CLI for using Apple Intelligence from your terminal.

It talks to Apple's on-device Foundation Models runtime, so prompts stay local and there is no API key to manage.

```bash
rzn-apple "Summarize Apple Intelligence in one sentence."
```

## What It Does

`rzn-apple` exposes two local Apple AI capabilities:

<a href="docs/visuals/capabilities.svg"><img src="docs/visuals/capabilities.svg" alt="rzn-apple capabilities: two backing Apple APIs (Foundation Models for LLMs, NaturalLanguage for Embeddings) with seven local commands. Tap to view full-size."></a>

| Area | Backing Apple API | Use it for |
| --- | --- | --- |
| LLMs | `FoundationModels.SystemLanguageModel` | quick answers, summaries, rewrites, extraction, schema-shaped JSON, local agent tools |
| Embeddings | `NaturalLanguage.NLEmbedding` | semantic search, clustering, deduplication, similarity checks, private local scripts |

It is intentionally small. It is not a frontier coding model, a hosted API, or a giant local model manager.

Upcoming work: LoRA-style adapter workflows.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/srv1n/rzn-apple/main/scripts/install.sh | bash
```

The installer checks your Mac before installing:

| Check | Why it matters |
| --- | --- |
| macOS 26 or newer | Apple's Foundation Models framework ships there. |
| Apple Silicon | Apple Intelligence local model support depends on supported Apple hardware. |
| Apple Intelligence availability | Required for `ask`, `chat`, `generate`, `structured`, and `stream`. |
| Natural Language embeddings | Required for `embed`, `embed-batch`, and `similarity`. |

Apple Intelligence must already be enabled and set up in **System Settings -> Apple Intelligence & Siri**. That setup is what downloads Apple's local model assets. If Apple Intelligence is off, or the model is still downloading, LLM commands will fail until the Mac reports the model as ready.

The installer still installs by default when only the LLM is unavailable, because embedding-only workflows can still work. Set `RZN_APPLE_REQUIRE_LLM=1` to make LLM availability mandatory during install.

Check readiness any time:

```bash
rzn-apple availability
rzn-apple embed-info
```

## Quick Use

Ask once:

```bash
rzn-apple "Rewrite this in plainer English: on-device inference preserves prompt locality."
```

Read a prompt from stdin:

```bash
printf "Rewrite this so it is shorter and clearer." | rzn-apple ask --stdin
```

Open a chat loop:

```bash
rzn-apple chat
```

Generate structured JSON:

```bash
rzn-apple structured \
  --prompt "Classify: The app crashes when I tap save." \
  --schema '{"type":"object","properties":{"title":{"type":"string"},"category":{"type":"string","enum":["bug","feature","question"]},"urgent":{"type":"boolean"}},"required":["title","category","urgent"]}'
```

Stream machine-readable events:

```bash
rzn-apple stream --prompt "Write one sentence about private local AI."
```

Create an embedding:

```bash
rzn-apple embed "A private model runs on-device."
```

Compare two texts:

```bash
rzn-apple similarity "local AI" "on-device intelligence"
```

## Models And Vectors

### LLM

`rzn-apple` uses Apple's default system language model:

```text
provider: apple-foundation
model:    system-language-model
```

Apple does not expose this like a normal downloadable model with public parameter counts, context windows, or weights. Treat it as the Apple Intelligence model currently available on that Mac. Availability can vary by device, OS version, region, language support, account state, and whether the local assets have finished downloading.

Useful knobs:

| Option | Applies to | Notes |
| --- | --- | --- |
| `--instructions <text>` | `ask`, `generate`, `structured`, `stream` | Sets session instructions. |
| `--temperature <n>` | `ask`, `generate`, `structured`, `stream` | Optional sampling temperature. |
| `--max-tokens <n>` | `ask`, `generate`, `structured`, `stream` | Optional response length cap. |
| `--adapter-file <path.fmadapter>` | generation commands | Uses an Apple Foundation Models adapter file. |

### Embeddings

Embeddings use Apple's Natural Language sentence embeddings:

```text
provider: apple-naturallanguage
default model kind: sentence
default precision: float32
default normalization: enabled
```

The actual vector dimension is reported by the local Apple embedding asset. Run:

```bash
rzn-apple embed-info
```

`embed-info` lists available sentence embedding providers and their dimensions, revisions, and languages. The CLI currently generates vectors with the `sentence` model kind; contextual embedding metadata is reported for visibility, but contextual vectors are not the default vector path in this release.

Embedding options:

| Option | Values | Default |
| --- | --- | --- |
| `--language` | language code such as `en`, `es`, `fr`, `de`, `it`, `pt` | auto-detected, falling back to English |
| `--format` | `json`, `vector`, `base64` | `json` |
| `--precision` | `float32`, `float64` | `float32` |
| `--normalize` / `--no-normalize` | normalized or raw vector | normalized |
| `--pooling` | `direct`, `mean_sentence` | `direct` |

These vectors are private and useful. They are not being advertised as leaderboard-leading embeddings; use the benchmark harness if you need evidence for a specific retrieval workload.

## Command Map

| Command | Output | Best for |
| --- | --- | --- |
| `rzn-apple "prompt"` | plain text | fastest one-off prompt |
| `ask` | plain text | human-facing generation |
| `chat` | terminal loop | interactive prompting |
| `availability` | JSON | checking Apple Intelligence readiness |
| `generate` | JSON | app-facing generation |
| `structured` | JSON matching a schema subset | extraction, classification, tool-style payloads |
| `stream` | JSONL events | app and agent streaming |
| `embed-info` | JSON | inspecting local embedding assets |
| `embed` | JSON, vector, or base64 | one semantic vector |
| `embed-batch` | JSONL events | many semantic vectors |
| `similarity` | JSON score | cosine similarity |
| `serve` | JSONL stdin/stdout | sidecar integration |
| `mcp` | MCP stdio server | agent tool integration |

Full command sketch:

```bash
rzn-apple "prompt"
rzn-apple ask --prompt "prompt"
rzn-apple ask --stdin
rzn-apple chat
rzn-apple availability
rzn-apple generate --prompt "prompt"
rzn-apple structured --prompt "prompt" --schema-file schema.json
rzn-apple stream --prompt "prompt"
rzn-apple embed-info
rzn-apple embed "A private model runs on-device."
rzn-apple embed --stdin
rzn-apple embed-batch < chunks.jsonl
rzn-apple similarity "local AI" "on-device intelligence"
rzn-apple serve
rzn-apple mcp
```

## Structured Output

Use `structured` when you want predictable JSON instead of prose:

```bash
rzn-apple structured \
  --prompt "Extract the task: Email Sam tomorrow about the launch checklist." \
  --schema-file schema.json
```

This is the right mode for lightweight extraction, classification, and tool-calling style payloads. Keep schemas small and explicit. The point is controlled local output, not a general-purpose schema validator.

## Adapters

`rzn-apple` supports Apple Foundation Models adapters through `--adapter-file` and `--adapter-name`.

This is **not** generic Hugging Face LoRA loading. Apple adapters must be exported as `.fmadapter` files by Apple-compatible tooling and must match the system base model version on the target Mac.

```bash
rzn-apple adapter-info --adapter-file ./task.fmadapter
rzn-apple adapter-compile --adapter-file ./task.fmadapter
rzn-apple ask --prompt "Use the specialized behavior." --adapter-file ./task.fmadapter
rzn-apple structured --prompt "Extract the fields." --schema-file schema.json --adapter-file ./task.fmadapter
rzn-apple stream --prompt "Write one sentence." --adapter-file ./task.fmadapter
```

Compile before generation:

```bash
rzn-apple generate --prompt "Hello" --adapter-file ./task.fmadapter --compile-adapter
```

Named adapters are for Apple Background Assets style distribution:

```bash
rzn-apple generate --prompt "Hello" --adapter-name myAdapter
```

Named adapter distribution may require Apple entitlements and app packaging. Local file loading is the practical path for this standalone CLI.

## Build From Source

Requires macOS 26+ and Xcode 26+.

```bash
git clone https://github.com/srv1n/rzn-apple.git
cd rzn-apple
make test
make build
make install
```

Build output:

```text
bin/macos/arm64/rzn-apple-foundation
```

`make install` installs two commands:

```text
rzn-apple
rzn-apple-foundation
```

## Release Builds

CI builds and tests on GitHub's `macos-26` arm64 runner. Pushing a tag like `v0.1.0` creates a GitHub Release with:

```text
rzn-apple-macos-arm64.tar.gz
rzn-apple-macos-arm64.tar.gz.sha256
```

The install script downloads the latest release asset, checks local Apple Intelligence and embedding availability with the downloaded binary, then installs it.

Local install:

```bash
make install
```

User-local install:

```bash
make install-user
```

Cut a new release:

```bash
make release-new
```

`make release-new` bumps the semver patch version by default, updates version strings, asks Claude or Codex to draft release notes when available, runs tests, packages the binary, commits the version bump, creates an annotated tag, and pushes the commit and tag. The tag push triggers GitHub Actions to build the final release asset.

Choose the bump explicitly:

```bash
make release-new BUMP=minor
make release-new BUMP=major
make release-new BUMP=0.2.3
```

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/srv1n/rzn-apple/main/scripts/uninstall.sh | bash
```

Or from a checkout:

```bash
make uninstall
```

## License

MIT. See [LICENSE](LICENSE).

## Addendum

This CLI is also designed to be embedded by larger local-tooling systems, which is why it includes JSONL and MCP stdio modes. You can ignore that completely if you just want the terminal command.
