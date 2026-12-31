#!/usr/bin/env python3
"""Expose patched DSH packages under the KH import names used by the guest runtime.

The locked npm prefix still installs @deepseek-ai/dsh-*. Guest and OHOS process
code imports @kinetick-labs/kh-*. These aliases keep both names resolvable
without rewriting the patched DSH files that iOS specialization verifies.
"""
import os
from pathlib import Path
import shutil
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


def materialize_copies(prefix: Path) -> int:
    """Copy patched DSH packages to real KH directories.

    OHOS composition rejects symlinks and hardlinks, and patch-dsh writes
    dsh-go-deletion.mjs into the DSH package after npm ci. Copy after that
    patch so the KH path used by guest composition contains the same file.
    """
    source = prefix / "node_modules" / "@deepseek-ai"
    if not source.is_dir():
        raise SystemExit(f"missing DSH packages: {source}")
    target_root = prefix / "node_modules" / "@kinetick-labs"
    target_root.mkdir(parents=True, exist_ok=True)
    created = 0
    for package in sorted(source.iterdir()):
        alias_name = kh_name(package.name)
        if alias_name is None or not package.is_dir() or package.is_symlink():
            continue
        destination = target_root / alias_name
        if destination.exists() or destination.is_symlink():
            continue
        shutil.copytree(package, destination, symlinks=False)
        created += 1
    return created

if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--copies":
        print(materialize_copies(Path(sys.argv[2]).resolve()))
    elif len(sys.argv) == 2:
        print(install_aliases(Path(sys.argv[1]).resolve()))
    else:
        raise SystemExit("usage: kh-package-aliases.py [--copies] <prefix>")
