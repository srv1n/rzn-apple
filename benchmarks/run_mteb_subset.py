#!/usr/bin/env python3
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

import numpy as np


QUICK_TASKS = ["STSBenchmark", "SICK-R", "SciFact", "NFCorpus", "TwentyNewsgroupsClustering"]


class AppleCLIEmbeddingModel:
    def __init__(self, binary: str, language: str, batch_size: int):
        self.binary = binary
        self.language = language
        self.batch_size = batch_size
        self.latencies_ms = []

    def encode(self, sentences, **kwargs):
        if isinstance(sentences, str):
            sentences = [sentences]

        vectors = []
        for start in range(0, len(sentences), self.batch_size):
            batch = sentences[start : start + self.batch_size]
            payload = "\n".join(
                json.dumps({"id": str(index), "text": text, "language": self.language})
                for index, text in enumerate(batch)
            )
            started = time.perf_counter()
            result = subprocess.run(
                [self.binary, "embed-batch", "--language", self.language],
                input=payload + "\n",
                text=True,
                capture_output=True,
                check=False,
            )
            elapsed = (time.perf_counter() - started) * 1000.0
            if batch:
                self.latencies_ms.append(elapsed / len(batch))
            if result.returncode != 0:
                raise RuntimeError(result.stderr or result.stdout)

            by_id = {}
            for line in result.stdout.splitlines():
                if not line.strip():
                    continue
                event = json.loads(line)
                if event.get("type") == "error":
                    raise RuntimeError(event.get("message", "embedding failed"))
                by_id[event["id"]] = event["embedding"]
            vectors.extend(by_id[str(index)] for index in range(len(batch)))

        return np.asarray(vectors, dtype=np.float32)


def latency_summary(samples):
    if not samples:
        return {"p50_ms": 0.0, "p95_ms": 0.0}
    values = np.asarray(samples, dtype=np.float64)
    return {
        "p50_ms": float(np.percentile(values, 50)),
        "p95_ms": float(np.percentile(values, 95)),
    }


def jsonable(value):
    if hasattr(value, "to_dict"):
        return jsonable(value.to_dict())
    if isinstance(value, dict):
        return {str(key): jsonable(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [jsonable(item) for item in value]
    if isinstance(value, np.ndarray):
        return value.tolist()
    if isinstance(value, (np.floating, np.integer)):
        return value.item()
    return value


def main() -> int:
    parser = argparse.ArgumentParser(description="Run a small MTEB subset through rzn-apple embeddings.")
    parser.add_argument("--binary", default="rzn-apple-foundation")
    parser.add_argument("--language", default="en")
    parser.add_argument("--batch-size", type=int, default=64)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--tasks", nargs="*", default=None)
    parser.add_argument("--output", default="benchmarks/results/apple-quick.json")
    args = parser.parse_args()

    try:
        import mteb
    except ImportError:
        print("Install dependencies first: pip install mteb numpy", file=sys.stderr)
        return 2

    tasks = args.tasks or (QUICK_TASKS if args.quick else QUICK_TASKS)
    model = AppleCLIEmbeddingModel(args.binary, args.language, args.batch_size)
    benchmark = mteb.MTEB(tasks=tasks)
    results = benchmark.run(model, output_folder=None)

    payload = {
        "date": time.strftime("%Y-%m-%d"),
        "model": f"apple-nl-sentence-{args.language}",
        "binary": args.binary,
        "tasks": jsonable(results),
        "latency": latency_summary(model.latencies_ms),
    }

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
