# Adapter Training Proof Plan

This is the proof path for Apple Foundation Models adapters. The goal is to show a useful behavioral improvement that is hard to dismiss as "just prompt it better."

## Short Take

Do not demo a style adapter. A pirate/persona adapter is theatre.

Use an intent-classification or clause-classification task with fixed labels, a held-out eval split, and a short prompt. The win condition is better label discipline and fewer confused neighboring labels compared with the base model using the same short prompt.

## Public Demo Dataset: TweetEval Emoji

Use `tweet_eval`, config `emoji`.

This is the best public demo because everyone understands it in five seconds:

> Given a short social post, predict the single best emoji.

Why it works:

- It is fun without being fake.
- Labels are visible and memorable.
- The task is harder than it looks because it depends on tone, context, and slang.
- A base model can do it with a long prompt, but an adapter should improve label discipline with a short prompt.
- The output is easy to demo in a terminal.

Example labels:

- `😂`
- `😍`
- `🔥`
- `✨`
- `📷`
- `☀`

Example record shape:

```json
{"messages":[{"role":"system","content":"Pick the single best emoji label for this short social post. Respond as compact JSON."},{"role":"user","content":"Sunday afternoon walking through Venice in the sun"},{"role":"assistant","content":"{\"label\":\"☀\"}"}]}
```

Generate it:

```bash
make adapter-proof-fun-dataset
```

Or:

```bash
python3 scripts/prepare-adapter-proof-dataset.py --dataset tweet_emoji --train-limit 2000 --eval-limit 500
```

## Stronger Product Dataset: Banking77

Use `mteb/banking77` from Hugging Face.

Why this is the best serious proof:

- Small enough to iterate quickly.
- Public and popular.
- Domain-specific enough that the base model can confuse close labels.
- Labels are practical product labels, not toy sentiment labels.
- Easy to evaluate with exact-match accuracy.

Example labels:

- `card_arrival`
- `cash_withdrawal_not_recognised`
- `declined_transfer`
- `verify_source_of_funds`
- `wrong_exchange_rate_for_cash_withdrawal`

Example record shape:

```json
{"messages":[{"role":"system","content":"Classify the user's banking support message into exactly one known Banking77 intent label. Respond as compact JSON."},{"role":"user","content":"I am still waiting on my card?"},{"role":"assistant","content":"{\"label\":\"card_arrival\"}"}]}
```

## Good Second Dataset: CLINC OOS

Use `clinc_oos`, config `plus`.

Why it is useful:

- Covers assistant-style intent routing.
- Includes `oos`, which tests out-of-scope behavior.
- Good demo for local automation and tool routing.

This is broader and noisier than Banking77, so use it second.

## Harder Demo: LEDGAR

Use `lex_glue`, config `ledgar`.

Why it is compelling:

- Contract clause classification is genuinely domain-specific.
- Prompt-only baselines can be flaky on semantically close legal labels.
- Good enterprise demo.

Why not first:

- Longer examples.
- More labels.
- Higher chance of ambiguous ground truth.

## Other Fun Datasets

| Dataset key | Source | Task | Public Demo Value |
| --- | --- | --- | --- |
| `tweet_emoji` | `tweet_eval`, `emoji` | Predict one emoji for a social post | Best public demo. Fun and obvious. |
| `go_emotions` | `go_emotions` | Multi-label emotion tagging | More nuanced; good for “local mood router.” |
| `emotion6` | `dair-ai/emotion` | Six-way emotion classification | Simple, fast, easy to explain. |
| `tweet_irony` | `tweet_eval`, `irony` | Detect irony | Fun, but irony labels can be subjective. |
| `banking77` | `mteb/banking77` | Banking intent classification | Best serious/product proof. |
| `ledgar` | `lex_glue`, `ledgar` | Contract clause classification | Strong enterprise proof. |

## Dataset Prep

Generate reproducible JSONL:

```bash
python3 scripts/prepare-adapter-proof-dataset.py --dataset tweet_emoji --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset go_emotions --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset emotion6 --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset tweet_irony --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset banking77 --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset clinc_oos --train-limit 2000 --eval-limit 500
python3 scripts/prepare-adapter-proof-dataset.py --dataset ledgar --train-limit 5000 --eval-limit 1000
```

Default output:

```text
examples/adapter-proof/data/<dataset>/train.jsonl
examples/adapter-proof/data/<dataset>/eval.jsonl
examples/adapter-proof/data/<dataset>/labels.json
examples/adapter-proof/data/<dataset>/manifest.json
```

The generated data is intentionally ignored by git.

## What We Can Prove Today

The repo can:

- prepare public train/eval JSONL
- load local `.fmadapter` files
- compile adapters through Apple's runtime API
- run generation, structured output, and streaming with an adapter
- run smoke tests with `RZN_APPLE_ADAPTER_FILE=/path/to/task.fmadapter`

Xcode 26.2 includes:

```text
fmadaptercompiler
fmadapterc
```

Those tools appear to validate/compile adapter bundles containing `metadata.json` and `adapter_weights.bin`. They are not, by themselves, a public LoRA trainer.

## Missing Piece

We still need the Apple adapter training/export workflow that turns training data into a valid `.fmadapter` bundle. Once we have that, the proof loop is:

```mermaid
flowchart LR
  A["Public dataset"] --> B["JSONL train/eval"]
  B --> C["Apple adapter training/export"]
  C --> D["task.fmadapter"]
  D --> E["rzn-apple adapter-compile"]
  E --> F["Base vs adapter eval"]
```

## Evaluation Contract

For each eval row:

1. Ask the base model with the same short prompt.
2. Ask the adapter model with the same short prompt.
3. Parse compact JSON.
4. Compare `label` with ground truth.

Metrics:

- exact-match accuracy
- invalid JSON rate
- unknown label rate
- confusion matrix for the top 10 confused labels
- latency per row

Winning proof:

- adapter improves exact-match accuracy
- adapter lowers unknown/invalid label rate
- adapter works with a shorter prompt than the base model

## Command Shape After Training

```bash
rzn-apple adapter-info --adapter-file ./banking77.fmadapter
rzn-apple adapter-compile --adapter-file ./banking77.fmadapter
rzn-apple structured \
  --prompt "I am still waiting on my card?" \
  --schema '{"type":"object","properties":{"label":{"type":"string"}},"required":["label"]}' \
  --adapter-file ./banking77.fmadapter
```

Or full smoke:

```bash
RZN_APPLE_ADAPTER_FILE=/path/to/banking77.fmadapter make smoke
```
