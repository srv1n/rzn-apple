#!/usr/bin/env python3
"""Prepare public datasets for Apple Foundation Models adapter proof runs.

This script intentionally stops at neutral JSONL. Apple's adapter training tools
may require a different final manifest, but keeping this layer explicit makes
the dataset choice and evaluation set reproducible.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


DATASETS = {
    "tweet_emoji": {
        "hf_name": "tweet_eval",
        "hf_config": "emoji",
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "label",
        "label_text_field": None,
        "task": "tweet_emoji_prediction",
        "system": (
            "Pick the single best emoji label for this short social post. "
            "Respond as compact JSON."
        ),
        "output_key": "label",
    },
    "go_emotions": {
        "hf_name": "go_emotions",
        "hf_config": None,
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "labels",
        "label_text_field": None,
        "task": "reddit_emotion_tagging",
        "system": (
            "Tag the emotions expressed in this short message. Choose only known "
            "GoEmotions labels. Respond as compact JSON."
        ),
        "output_key": "labels",
    },
    "emotion6": {
        "hf_name": "dair-ai/emotion",
        "hf_config": None,
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "label",
        "label_text_field": None,
        "task": "six_way_emotion_classification",
        "system": (
            "Classify the emotion in this message as exactly one of sadness, joy, "
            "love, anger, fear, or surprise. Respond as compact JSON."
        ),
        "output_key": "label",
    },
    "tweet_irony": {
        "hf_name": "tweet_eval",
        "hf_config": "irony",
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "label",
        "label_text_field": None,
        "task": "tweet_irony_detection",
        "system": (
            "Classify whether this short post is ironic. Respond as compact JSON."
        ),
        "output_key": "label",
    },
    "banking77": {
        "hf_name": "mteb/banking77",
        "hf_config": None,
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "label",
        "label_text_field": "label_text",
        "task": "banking_intent_classification",
        "system": (
            "Classify the user's banking support message into exactly one "
            "known Banking77 intent label. Respond as compact JSON."
        ),
        "output_key": "label",
    },
    "clinc_oos": {
        "hf_name": "clinc_oos",
        "hf_config": "plus",
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "intent",
        "label_text_field": None,
        "task": "assistant_intent_classification",
        "system": (
            "Classify the user's assistant request into exactly one CLINC150 "
            "intent label, including oos for out-of-scope requests. Respond as compact JSON."
        ),
        "output_key": "label",
    },
    "ledgar": {
        "hf_name": "lex_glue",
        "hf_config": "ledgar",
        "train_split": "train",
        "eval_split": "test",
        "text_field": "text",
        "label_field": "label",
        "label_text_field": None,
        "task": "contract_clause_classification",
        "system": (
            "Classify the contract clause into exactly one LEDGAR provision label. "
            "Respond as compact JSON."
        ),
        "output_key": "label",
    },
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dataset",
        choices=sorted(DATASETS),
        default="banking77",
        help="Public dataset to prepare.",
    )
    parser.add_argument(
        "--output-dir",
        default="examples/adapter-proof/data",
        help="Directory for generated JSONL and metadata.",
    )
    parser.add_argument("--train-limit", type=int, default=2000)
    parser.add_argument("--eval-limit", type=int, default=500)
    parser.add_argument("--seed", type=int, default=7)
    return parser.parse_args()


def label_name_from_value(features: Any, label_field: str, value: Any) -> str:
    feature = features[label_field]
    names = getattr(feature, "names", None)
    if names is not None:
        return str(names[int(value)])

    feature = getattr(feature, "feature", None)
    names = getattr(feature, "names", None) if feature is not None else None
    if names is not None:
        return str(names[int(value)])

    return str(value)


def label_output(features: Any, row: dict[str, Any], config: dict[str, Any]) -> str | list[str]:
    label_field = config["label_field"]
    label_text_field = config["label_text_field"]

    if label_text_field and row.get(label_text_field) is not None:
        return str(row[label_text_field])

    value = row[label_field]
    if isinstance(value, list):
        return [label_name_from_value(features, label_field, item) for item in value]
    return label_name_from_value(features, label_field, value)


def compact_json(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def convert_rows(
    dataset: Any,
    *,
    config: dict[str, Any],
    split_name: str,
    limit: int,
    seed: int,
) -> list[dict[str, Any]]:
    if limit <= 0:
        return []

    shuffled = dataset.shuffle(seed=seed)
    selected = shuffled.select(range(min(limit, len(shuffled))))
    rows: list[dict[str, Any]] = []
    labels: set[str] = set()

    for index, row in enumerate(selected):
        text = str(row[config["text_field"]]).strip()
        label = label_output(selected.features, row, config)
        if isinstance(label, list):
            labels.update(label)
        else:
            labels.add(label)
        output = {config["output_key"]: label}
        rows.append(
            {
                "id": f"{config['task']}:{split_name}:{index}",
                "dataset": config["hf_name"],
                "task": config["task"],
                "split": split_name,
                "input": text,
                "output": output,
                "messages": [
                    {"role": "system", "content": config["system"]},
                    {"role": "user", "content": text},
                    {"role": "assistant", "content": compact_json(output)},
                ],
            }
        )

    return rows


def write_jsonl(path: Path, rows: list[dict[str, Any]]) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for row in rows:
            handle.write(compact_json(row) + "\n")


def main() -> None:
    args = parse_args()
    config = DATASETS[args.dataset]

    try:
        from datasets import load_dataset
    except ImportError as exc:
        raise SystemExit(
            "Missing Python dependency: datasets. Install with `python3 -m pip install datasets`."
        ) from exc

    dataset = load_dataset(config["hf_name"], config["hf_config"])
    train_rows = convert_rows(
        dataset[config["train_split"]],
        config=config,
        split_name="train",
        limit=args.train_limit,
        seed=args.seed,
    )
    eval_rows = convert_rows(
        dataset[config["eval_split"]],
        config=config,
        split_name="eval",
        limit=args.eval_limit,
        seed=args.seed + 1,
    )

    labels = sorted(
        {
            label
            for row in train_rows + eval_rows
            for label in (
                row["output"][config["output_key"]]
                if isinstance(row["output"][config["output_key"]], list)
                else [row["output"][config["output_key"]]]
            )
        }
    )
    output_dir = Path(args.output_dir) / args.dataset
    output_dir.mkdir(parents=True, exist_ok=True)

    write_jsonl(output_dir / "train.jsonl", train_rows)
    write_jsonl(output_dir / "eval.jsonl", eval_rows)
    (output_dir / "labels.json").write_text(
        json.dumps(labels, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (output_dir / "manifest.json").write_text(
        json.dumps(
            {
                "dataset": args.dataset,
                "hf_name": config["hf_name"],
                "hf_config": config["hf_config"],
                "task": config["task"],
                "train_rows": len(train_rows),
                "eval_rows": len(eval_rows),
                "label_count": len(labels),
                "format": "jsonl.messages",
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )

    print(f"Wrote {output_dir / 'train.jsonl'}")
    print(f"Wrote {output_dir / 'eval.jsonl'}")
    print(f"Wrote {output_dir / 'labels.json'}")
    print(f"Wrote {output_dir / 'manifest.json'}")


if __name__ == "__main__":
    main()
