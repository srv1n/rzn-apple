#!/usr/bin/env python3
import hashlib
import json
import sys
from pathlib import Path


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: render-plugin-manifest.py <stage-dir>", file=sys.stderr)
        return 64

    stage = Path(sys.argv[1]).resolve()
    root = Path(__file__).resolve().parents[1]
    version = (root / "VERSION").read_text(encoding="utf-8").strip()
    entries: dict[str, str] = {}
    for path in sorted(stage.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(stage).as_posix()
        if rel in {"plugin.json", "plugin.sig"}:
            continue
        entries[rel] = sha256(path)

    manifest = {
        "v": 1,
        "id": "apple-foundation-runtime",
        "version": version,
        "name": "Apple Intelligence Runtime",
        "description": "First-party local Apple Foundation Models sidecar for RZN AI profiles.",
        "min_host_version": "1.0.9",
        "mcp_protocol_version": "2025-06-18",
        "workers": [
            {
                "id": "apple-foundation",
                "kind": "mcp_stdio",
                "auto_start": False,
                "entrypoint": {
                    "macos_arm64": "bin/macos/arm64/rzn-apple-foundation"
                },
                "args": ["mcp"],
                "env": {
                    "RZN_FEATURE": "apple-foundation"
                },
                "tools_namespace": "plugin:apple-foundation-runtime",
            }
        ],
        "resources": [
            {"path": "bin"},
            {"path": "resources/llm_providers"},
            {"path": "resources/systems"},
            {"path": "README.md"},
        ],
        "sha256": entries,
    }
    print(json.dumps(manifest, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
