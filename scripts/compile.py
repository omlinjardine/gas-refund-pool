"""Compile GasRefundPool.sol with solc and write ABI and bytecode artifacts."""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path


def locate_solc(explicit: str | None) -> str:
    if explicit:
        return explicit
    found = shutil.which("solc")
    if found is None:
        raise SystemExit("solc not on PATH; pass --solc /path/to/solc")
    return found


def run_solc(solc: str, source: Path) -> dict:
    completed = subprocess.run(
        [solc, "--combined-json", "abi,bin", str(source)],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(completed.stdout)


def write_artifacts(payload: dict, out_dir: Path) -> list[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for key, entry in sorted(payload.get("contracts", {}).items()):
        name = key.rsplit(":", 1)[-1]
        abi = entry["abi"]
        if isinstance(abi, str):
            abi = json.loads(abi)
        target = out_dir / f"{name}.json"
        target.write_text(json.dumps({"abi": abi, "bin": entry["bin"]}, indent=2) + "\n")
        written.append(target)
    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="compile one Solidity source file")
    parser.add_argument("source", nargs="?", type=Path, default=Path("GasRefundPool.sol"))
    parser.add_argument("--solc", default=None)
    parser.add_argument("--out", type=Path, default=Path("out"))
    args = parser.parse_args(argv)
    if not args.source.is_file():
        print(f"source not found: {args.source}", file=sys.stderr)
        return 2
    solc = locate_solc(args.solc)
    payload = run_solc(solc, args.source)
    targets = write_artifacts(payload, args.out)
    for target in targets:
        print(target)
    return 0 if targets else 1


if __name__ == "__main__":
    raise SystemExit(main())
