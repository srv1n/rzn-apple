# Apple Embeddings for `rzn-apple`

Status: Draft for implementation handoff  
Date: 2026-04-26  
Owner: RZN Apple runtime team  
Target repo: `srv1n/rzn-apple`

## Summary

Add local text embedding support to `rzn-apple` using Apple's built-in `NaturalLanguage` framework.

This is separate from the current Apple Intelligence LLM path:

```text
rzn-apple
├─ ask/chat/generate/stream  -> FoundationModels
├─ embed/similarity/batch    -> NaturalLanguage
└─ serve/mcp                 -> expose both surfaces to other apps
```

The useful API is `NLEmbedding.sentenceEmbedding(for:)`. It returns a fixed-size vector for a sentence or text string and is suitable for similarity, clustering, semantic search, lightweight RAG indexing, and local privacy-preserving workflows.

The important caveat: Apple sentence/contextual embeddings do not appear to have public MTEB leaderboard entries. We should not claim leaderboard-grade quality until we run our own reproducible benchmark harness.

## Goals

- Expose Apple-provided sentence embeddings from the CLI.
- Support direct text, stdin, and JSONL batch input.
- Support cosine similarity for quick smoke tests and scripts.
- Expose embedding tools through JSONL sidecar and MCP stdio modes.
- Provide a benchmark harness that compares Apple embeddings against common leaderboard models.
- Keep the public project positioned as a standalone CLI for Apple Intelligence and Apple local semantic vectors.

## Non-Goals

- Do not ship a vector database in v1.
- Do not build a full clustering product in v1.
- Do not claim Apple embeddings beat OpenAI, Qwen, BGE, Voyage, or Jina without benchmarks.
- Do not depend on network inference.
- Do not make Apple Intelligence LLM availability a hard requirement for embedding-only commands.

## Background

`rzn-apple` currently exposes Apple's on-device LLM through `FoundationModels`.

Apple also ships local NLP and embedding APIs through `NaturalLanguage`:

- `NLEmbedding.wordEmbedding(for:)`
- `NLEmbedding.sentenceEmbedding(for:)`
- `NLContextualEmbedding(language:)`
- tokenization, language ID, tagging, lemmatization, named entity recognition

Apple's WWDC Natural Language session describes built-in word and sentence embeddings and explicitly frames sentence embeddings as useful for nearest-neighbor FAQ/search-style applications. The local macOS 26.2 SDK confirms the public APIs.

## Current Apple API Inventory

| Capability | Framework | API | Notes |
| --- | --- | --- | --- |
| LLM generation | `FoundationModels` | `LanguageModelSession.respond` | Already implemented. |
| LLM streaming | `FoundationModels` | `LanguageModelSession.streamResponse` | Already implemented; snapshots are diffed into deltas. |
| Structured output | `FoundationModels` | `Generable`, `GenerationSchema` | Future CLI/API extension. |
| Tool calling | `FoundationModels` | `Tool` | Future deeper app integration. |
| Sentence embeddings | `NaturalLanguage` | `NLEmbedding.sentenceEmbedding(for:)` | Primary target for v1 embeddings. |
| Word embeddings | `NaturalLanguage` | `NLEmbedding.wordEmbedding(for:)` | Useful for word similarity, not retrieval chunks. |
| Contextual embeddings | `NaturalLanguage` | `NLContextualEmbedding` | Token-vector sequence, useful later; assets may be missing. |
| Image feature vectors | `Vision` | feature prints | Out of scope for this spec. |

## Locally Verified Facts

Environment used for inspection:

```text
Xcode: 26.2.0
SDK: MacOSX26.2.sdk
Swift: Apple Swift 6.2.3
Host: arm64 Apple Silicon
```

Local `NLEmbedding` probe:

| Language | Word embedding | Sentence embedding |
| --- | ---: | ---: |
| English | 300d, vocab 57,171 | 512d |
| Spanish | 300d, vocab 42,337 | 640d |
| French | 300d, vocab 44,523 | 640d |
| German | 300d, vocab 49,315 | 640d |
| Italian | 200d, vocab 49,620 | 640d |
| Portuguese | 200d, vocab 75,926 | 640d |
| Russian | unavailable | unavailable |
| Chinese/Japanese/Korean | unavailable through `NLEmbedding.sentenceEmbedding` in this probe | unavailable through `NLEmbedding.sentenceEmbedding` in this probe |

Local `NLContextualEmbedding` probe:

| Script/language group | Dimension | Max sequence length | Assets on this Mac |
| --- | ---: | ---: | --- |
| Latin group: `cs, da, de, en, es, fi, fr, hr, hu, id, it, nb, nl, pl, pt, ro, sk, sv, tr, vi` | 512 | 256 | yes |
| Cyrillic group: `bg, uk, ru, kk` | 512 | 256 | no |
| CJK group: `ja, ko, zh-Hans, zh-Hant` | 512 | 256 | no |
| Arabic group: `ar, ars` | 512 | 256 | no |
| Indic group: `hi, mr, bn, ur, pa-Guru, ta, te, gu, kn, ml` | 512 | 256 | no |

Implication:

- v1 should default to `NLEmbedding.sentenceEmbedding`.
- v1 should support English, Spanish, French, German, Italian, Portuguese where available.
- v1 should not assume all Apple Intelligence languages have sentence embeddings.
- Contextual embeddings are interesting but should be optional/experimental because assets can be missing and output requires pooling.

## Context Window / Input Length

There are three separate limits to track.

| Surface | Limit status | What to do |
| --- | --- | --- |
| `FoundationModels` LLM | Public Swift interface exposes `exceededContextWindowSize` errors but no `contextSize` property in the local SDK. | Add an empirical `llm-probe-context` later; do not document a hard number unless Apple exposes one or we measure reliably. |
| `NLEmbedding.sentenceEmbedding` | No explicit token/window limit surfaced in the header. API is conceptually sentence-level, but it accepts arbitrary strings. | For paragraphs/chunks, support direct embedding plus optional sentence-split averaging. Recommend chunks around 300-1,500 words only after benchmarking. |
| `NLContextualEmbedding` | Local SDK exposes `maximumSequenceLength`; locally it is `256`. | Treat as token-sequence embeddings, not a direct paragraph embedding replacement. |

For retrieval, the practical v1 approach is:

- embed a chunk directly with sentence embedding
- normalize vectors
- use cosine similarity
- if chunk text is long, optionally split into sentences and mean-pool vectors

## Benchmark / Leaderboard Reality

MTEB is the standard public benchmark family for embeddings. The MTEB paper describes 8 embedding task types across 58 datasets and 112 languages.

Current public leaderboard/model-card context:

| Model | Public MTEB-style signal | Context length | Dimension | Notes |
| --- | ---: | ---: | ---: | --- |
| Qwen3-Embedding-8B | Qwen reports multilingual MTEB mean task score `70.58`, English v2 `75.22` | 32k | 4096 | Strong current open model; not built into OS. |
| Qwen3-Embedding-0.6B | Qwen reports multilingual `64.33`, English v2 `70.70` | 32k | up to 1024 | Good small baseline. |
| BGE-M3 | Qwen comparison table reports multilingual `59.56`; BGE card emphasizes 8192-token input and hybrid retrieval modes | 8192 | 1024 | Strong local/offline baseline, but needs model download/runtime. |
| OpenAI `text-embedding-3-large` | OpenAI docs list 3072 dimensions and MTEB around `64.6`; Qwen comparison table lists multilingual `58.93` | ~8192 | 3072 | Hosted, paid, not local. |
| Apple `NLEmbedding.sentenceEmbedding` | No public MTEB leaderboard result found | not documented | 512/640 depending on language | Built-in, free, local, private. Must benchmark ourselves. |
| Apple `NLContextualEmbedding` | No public MTEB leaderboard result found | 256 token vectors locally | 512 | Needs pooling; assets may need download. |

Interpretation:

- Apple embeddings are compelling because they are local, free, instant, private, and already on supported Macs.
- They should not be marketed as state-of-the-art retrieval embeddings until benchmarked.
- The most honest product copy is: "local semantic vectors for quick search, similarity, clustering, and private scripts."

## Product Surface

### CLI Commands

Add:

```bash
rzn-apple embed "A private model runs on-device."
rzn-apple embed --stdin
rzn-apple embed-batch < chunks.jsonl
rzn-apple similarity "local private AI" "on-device intelligence"
rzn-apple embed-info
```

Optional later:

```bash
rzn-apple cluster < vectors.jsonl
rzn-apple benchmark-embeddings --quick
```

### `embed-info`

Purpose: show what embedding models are available on the machine.

Example:

```json
{
  "type": "embedding_info",
  "providers": [
    {
      "id": "apple-nl-sentence-en-rev1",
      "framework": "NaturalLanguage",
      "kind": "sentence",
      "language": "en",
      "dimension": 512,
      "revision": 1,
      "available": true
    }
  ],
  "contextual": [
    {
      "id": "5C45D94E-BAB4-4927-94B6-8B5745C46289",
      "framework": "NaturalLanguage",
      "kind": "contextual",
      "languages": ["en", "es", "fr", "de"],
      "dimension": 512,
      "maximum_sequence_length": 256,
      "has_assets": true
    }
  ]
}
```

### `embed`

Purpose: return a vector for one input.

Options:

```bash
--text <text>
--stdin
--language en
--model sentence | contextual
--pooling direct | mean_sentence | contextual_mean
--format json | vector | base64
--precision float32 | float64
--normalize
```

Default:

```text
model=sentence
language=auto, fallback=en
pooling=direct
format=json
precision=float32
normalize=true
```

JSON output:

```json
{
  "type": "embedding",
  "provider_id": "apple-naturallanguage",
  "model_id": "apple-nl-sentence-en-rev1",
  "framework": "NaturalLanguage",
  "kind": "sentence",
  "language": "en",
  "dimension": 512,
  "normalized": true,
  "text_length": 37,
  "embedding": [0.0123, -0.0441]
}
```

### `embed-batch`

Input JSONL:

```json
{"id":"chunk-1","text":"Apple Intelligence can run local models.","language":"en"}
{"id":"chunk-2","text":"Embeddings support similarity search.","language":"en"}
```

Output JSONL:

```json
{"id":"chunk-1","type":"embedding","model_id":"apple-nl-sentence-en-rev1","dimension":512,"embedding":[0.1,0.2]}
{"id":"chunk-2","type":"embedding","model_id":"apple-nl-sentence-en-rev1","dimension":512,"embedding":[0.2,0.3]}
```

Error output should be per-row, not process-fatal:

```json
{"id":"chunk-3","type":"error","code":"embedding_unavailable","message":"No sentence embedding is available for language ru."}
```

### `similarity`

Purpose: quick terminal comparison.

```bash
rzn-apple similarity "local private AI" "on-device intelligence"
```

Output:

```json
{
  "type": "similarity",
  "metric": "cosine",
  "score": 0.7831,
  "distance": 0.2169,
  "model_id": "apple-nl-sentence-en-rev1"
}
```

## Protocol Extensions

### JSONL `serve`

Add request types:

```json
{"id":"1","type":"embed","text":"A private model runs on-device.","language":"en"}
{"id":"2","type":"embed_batch","items":[{"id":"a","text":"hello"},{"id":"b","text":"world"}]}
{"id":"3","type":"similarity","left":"local AI","right":"on-device intelligence"}
{"id":"4","type":"embed_info"}
```

Add response/event types:

- `embedding_info`
- `embedding`
- `embedding_batch_item`
- `similarity`
- `error`

### MCP Stdio

Add tools:

- `apple_embedding_info`
- `apple_embed`
- `apple_similarity`

MCP tool schemas should avoid enormous inline vectors by default. Provide a `return_embedding` flag:

```json
{
  "name": "apple_embed",
  "arguments": {
    "text": "A private model runs on-device.",
    "language": "en",
    "return_embedding": true
  }
}
```

If `return_embedding=false`, return metadata and a short preview only. This prevents accidental giant tool messages.

## Implementation Plan

### Phase 1: Core Embedding Types

Add to `RznAppleFoundationCore`:

- `EmbeddingOptionsWire`
- `EmbeddingRequest`
- `EmbeddingEvent`
- `EmbeddingInfoEvent`
- `SimilarityEvent`
- `EmbeddingBatchItemEvent`

Add helpers:

- vector normalization
- cosine similarity
- language parsing from BCP-47-ish strings to `NLLanguage`
- model ID builder:
  - `apple-nl-sentence-en-rev1`
  - `apple-nl-word-en-rev1`
  - `apple-nl-contextual-latn-rev1`

### Phase 2: CLI Implementation

In `RznAppleFoundation/main.swift`:

- import `NaturalLanguage`
- add commands:
  - `embed-info`
  - `embed`
  - `embed-batch`
  - `similarity`
- keep existing `ask/generate/stream/chat` behavior unchanged
- ensure embedding commands do not call `SystemLanguageModel.default.availability`

Key function sketch:

```swift
func sentenceEmbedding(text: String, language: NLLanguage?) throws -> EmbeddingEvent {
    let resolvedLanguage = language ?? NLLanguageRecognizer.dominantLanguage(for: text) ?? .english
    guard let model = NLEmbedding.sentenceEmbedding(for: resolvedLanguage) else {
        throw EmbeddingFailure.unavailable(language: resolvedLanguage.rawValue)
    }
    guard let vector = model.vector(for: text) else {
        throw EmbeddingFailure.vectorUnavailable
    }
    return EmbeddingEvent(...)
}
```

### Phase 3: Batch + Streaming Protocol

- Add JSONL serve handlers.
- Add MCP tools.
- Add `scripts/smoke.sh` coverage for:
  - `embed-info`
  - `embed`
  - `embed --stdin`
  - `similarity`
  - JSONL `serve` embed request
  - MCP `tools/list` contains embedding tools

### Phase 4: Installer Adjustment

Current public installer checks Apple Intelligence LLM availability before install. That is correct for `ask`, but too strict for embedding-only users.

Change installer behavior:

- Always check platform: macOS 26+, arm64.
- Download binary.
- Run `rzn-apple availability`.
- If LLM unavailable, warn but still install unless `RZN_APPLE_REQUIRE_LLM=1`.
- Run `rzn-apple embed-info`.
- If no sentence embeddings are available, warn but still install.

Suggested installer copy:

```text
Apple Intelligence LLM is not ready, so ask/chat may not work yet.
Embedding commands are still available if NaturalLanguage sentence embeddings exist.
```

### Phase 5: Benchmark Harness

Add:

```text
benchmarks/
  README.md
  run_mteb_subset.py
  baselines.yml
  results/
```

Use Python's `mteb` package with a wrapper that shells out to:

```bash
rzn-apple embed-batch
```

Benchmark candidates:

| Candidate | Purpose |
| --- | --- |
| `apple-nl-sentence-en` | Primary v1 embedding. |
| `apple-nl-contextual-en-mean` | Optional contextual pooling experiment. |
| `sentence-transformers/all-MiniLM-L6-v2` | Cheap local baseline. |
| `BAAI/bge-m3` | Strong open local baseline. |
| `Qwen/Qwen3-Embedding-0.6B` | Current strong small embedding model. |
| OpenAI `text-embedding-3-large` | Optional hosted baseline when `OPENAI_API_KEY` exists. |

Quick benchmark subset:

- STSBenchmark
- SICK-R
- ArguAna or SciFact retrieval
- NFCorpus retrieval
- TwentyNewsgroups clustering

Full benchmark:

- MTEB English v2
- selected multilingual tasks for languages Apple supports through sentence embeddings

Metrics:

- STS: Spearman correlation
- Retrieval: nDCG@10, recall@10
- Clustering: V-measure
- Classification: accuracy or average precision, depending on MTEB task
- Latency: p50/p95 per text and per batch
- Memory: peak RSS
- Binary size impact

Benchmark output:

```json
{
  "date": "2026-04-26",
  "host": "MacBook Pro M-series",
  "os": "macOS 26.2",
  "model": "apple-nl-sentence-en-rev1",
  "dimension": 512,
  "tasks": {
    "STSBenchmark": {"spearman": 0.0},
    "SciFact": {"ndcg_at_10": 0.0}
  },
  "latency": {
    "p50_ms": 0.0,
    "p95_ms": 0.0
  }
}
```

CI should not run full benchmarks. Use:

- normal GitHub CI: compile/test/package only
- manual workflow: `workflow_dispatch` benchmark smoke
- self-hosted Apple Silicon runner: full benchmark with Apple assets present

## Public Docs Copy

Add a section to the README after the LLM usage:

> ## Local Embeddings
>
> `rzn-apple` can also generate local semantic vectors using Apple's Natural Language framework:
>
> ```bash
> rzn-apple embed "A private model runs on-device."
> rzn-apple similarity "local AI" "on-device intelligence"
> ```
>
> These vectors are useful for search, clustering, deduplication, and local scripts. They are private and run on your Mac. They are not advertised as leaderboard-leading embeddings; benchmark results will be published separately.

Keep it short. Do not bury the CLI in ML-benchmark jargon on the front page.

## Test Plan

Unit tests:

- cosine similarity identical vectors = `1.0`
- cosine similarity orthogonal vectors = `0.0`
- normalization handles zero vectors safely
- language parser maps `en`, `en-US`, `fr`, etc.
- unsupported language returns typed error

Integration tests:

- `rzn-apple embed "hello"`
- `printf "hello" | rzn-apple embed --stdin`
- `rzn-apple similarity "hello" "hello"` returns high score
- `rzn-apple embed-info` lists at least English on a normal supported Mac
- JSONL `serve` embeds one item
- MCP `apple_embed` returns metadata and optional vector

Manual checks:

- Apple Intelligence disabled: embedding commands still work if `NaturalLanguage` embeddings are present.
- Contextual assets missing: `embed-info` reports `has_assets=false`, no crash.
- Long paragraph: direct embedding returns vector; mean-sentence pooling returns vector.

## Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| No public Apple MTEB score | Marketing claims can become bullshit fast. | Publish our own benchmark results before making quality claims. |
| Sentence embedding quality may trail modern retrieval models | Retrieval/clustering may disappoint on hard corpora. | Position as local/private/convenient; provide benchmark caveats. |
| Language coverage differs by API | Users expect all Apple Intelligence languages. | `embed-info` must show actual local availability. |
| Installer blocks embedding users because LLM unavailable | Bad UX. | Make LLM availability warning-only by default. |
| JSON vectors are large | MCP/tool calls can become noisy. | Default MCP to metadata unless `return_embedding=true`. |
| Contextual embeddings need pooling choices | Inconsistent results. | Keep contextual experimental until benchmarked. |

## Acceptance Criteria

- `rzn-apple embed "text"` returns JSON with a normalized vector.
- `rzn-apple similarity "a" "b"` returns cosine score.
- `rzn-apple embed-batch` processes JSONL and emits per-row JSONL.
- `rzn-apple embed-info` reports sentence and contextual availability.
- Existing LLM commands still pass smoke tests.
- MCP `tools/list` includes `apple_embedding_info`, `apple_embed`, `apple_similarity`.
- Installer no longer blocks embedding-only use when FoundationModels LLM is unavailable.
- Benchmark harness can run a quick MTEB subset and produce JSON results.
- README includes a short local embeddings section without claiming state-of-the-art quality.

## Sources

- Apple Developer Documentation: [`NLEmbedding`](https://developer.apple.com/documentation/naturallanguage/nlembedding), [`NLContextualEmbedding`](https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding), [`FoundationModels`](https://developer.apple.com/documentation/foundationmodels). Apple documentation pages require JavaScript, so API details above were also verified against the local Xcode 26.2 SDK headers and Swift interfaces.
- Apple WWDC20: [Make apps smarter with Natural Language](https://developer.apple.com/videos/play/wwdc2020/10657/). Apple describes built-in word and sentence embeddings, sentence search use cases, and English sentence embeddings as 512-dimensional in that API generation.
- Apple Machine Learning Research: [Introducing Apple's On-Device and Server Foundation Models](https://machinelearning.apple.com/research/introducing-apple-foundation-models), [Apple Intelligence Foundation Language Models Tech Report 2025](https://machinelearning.apple.com/research/apple-foundation-models-tech-report-2025), and [2025 updates](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates).
- MTEB paper: [MTEB: Massive Text Embedding Benchmark](https://arxiv.org/abs/2210.07316).
- MTEB public leaderboard: [Hugging Face Space](https://huggingface.co/spaces/mteb/leaderboard).
- Qwen model card and benchmark snapshot: [Qwen3-Embedding-0.6B](https://huggingface.co/Qwen/Qwen3-Embedding-0.6B).
- BGE model card: [BAAI/bge-m3](https://huggingface.co/BAAI/bge-m3).
- OpenAI embedding model docs: [`text-embedding-3-large`](https://platform.openai.com/docs/models/text-embedding-3-large) and embedding guide references for 3072-dimensional vectors and MTEB/MIRACL context.
