"""The voice extras import, at the versions Hermes's pyproject pins.

Run with the Hermes venv interpreter and the wrapper's PYTHONPATH (checks/extras.nix):

  PYTHONPATH=... python3 -s voice-imports.py PYPROJECT

-s keeps PYTHONPATH honoured; -I would drop it and hide the extraPythonPackages.
sherpa-onnx ships no dist-info, so its version comes from the module (sherpa_onnx.version).
"""

from __future__ import annotations

import importlib
import importlib.metadata
import re
import sys
import tomllib

# (import name, distribution name, Hermes dependency group, version from the module?)
CHECKS = [
    ("sherpa_onnx", "sherpa-onnx", "wake", True),
    ("sentencepiece", "sentencepiece", "wake", False),
    ("pypinyin", "pypinyin", "wake", False),
    ("piper", "piper-tts", "piper", False),
]

PIN = re.compile(r"([A-Za-z0-9._-]+)==([^;\s]+)")


def pins(pyproject: dict, group: str) -> dict[str, str]:
    """Exact ``name==version`` pins of ``group``, keyed by distribution name."""
    out = {}
    for spec in pyproject["project"]["optional-dependencies"][group]:
        m = PIN.match(spec)
        if m:
            out[m.group(1)] = m.group(2)
    return out


def main(argv: list[str]) -> int:
    with open(argv[1], "rb") as f:
        pyproject = tomllib.load(f)
    failed = False
    for import_name, dist, group, from_module in CHECKS:
        label = dist
        try:
            expected = pins(pyproject, group)[dist]
            module = importlib.import_module(import_name)
            installed = module.version if from_module else importlib.metadata.version(dist)
        except (KeyError, ImportError, importlib.metadata.PackageNotFoundError) as e:
            print(f"[-] {label}: {e!r}", file=sys.stderr)
            failed = True
            continue
        if installed != expected:
            print(f"[-] {label}: {installed} installed, pinned {expected}", file=sys.stderr)
            failed = True
        else:
            print(f"[+] {label} {installed} imports (pinned in {group})")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
