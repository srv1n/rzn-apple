# Embedding Benchmarks

This harness is intentionally separate from CI. Apple NaturalLanguage embeddings depend on local OS assets, and serious MTEB runs are too slow for normal package checks.

## Quick Run

```bash
python3 -m venv .venv-bench
. .venv-bench/bin/activate
pip install mteb sentence-transformers pyyaml numpy
python benchmarks/run_mteb_subset.py --quick --binary .build/release/rzn-apple-foundation --output benchmarks/results/apple-quick.json
```

The Apple adapter shells out to `rzn-apple-foundation embed-batch`, so it benchmarks the shipped CLI path instead of a separate Python implementation.

## Candidates

See `baselines.yml` for the intended comparison set. OpenAI is optional and should only run when `OPENAI_API_KEY` is present.

## Output

Results are written as JSON with task metrics plus simple latency measurements. Do not publish quality claims from this project until the benchmark command and raw result files are committed with enough host/OS details to reproduce them.
