#!/usr/bin/env python3
"""Expose patched DSH packages under the KH import names used by the guest runtime.

The locked npm prefix still installs @deepseek-ai/dsh-*. Guest and OHOS process
code imports @kinetick-labs/kh-*. These aliases keep both names resolvable
without rewriting the patched DSH files that iOS specialization verifies.
"""
import os
from pathlib import Path
import sys


def kh_name(dsh_name: str) -> str | None:
    if dsh_name == "dsh":
        return "kh"
    if dsh_name.startswith("dsh-"):
        return "kh-" + dsh_name[4:]
    return None


def install_aliases(prefix: Path) -> int:
    source = prefix / "node_modules" / "@deepseek-ai"
    if not source.is_dir():
        raise SystemExit(f"missing DSH packages: {source}")
    target_root = prefix / "node_modules" / "@kinetick-labs"
    target_root.mkdir(parents=True, exist_ok=True)
    created = 0
    for package in sorted(source.iterdir()):
        alias = kh_name(package.name)
        if alias is None:
            continue
        destination = target_root / alias
        if destination.exists() or destination.is_symlink():
            continue
        relative = os.path.relpath(package, destination.parent)
        destination.symlink_to(relative, target_is_directory=True)
        created += 1
    return created


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: kh-package-aliases.py <prefix>")
    print(install_aliases(Path(sys.argv[1]).resolve()))
