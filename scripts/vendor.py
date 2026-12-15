#!/usr/bin/env python3
"""Install or verify a pinned distribution of HashSigTools in a consumer's `formal` directory."""

import argparse
import io
from pathlib import Path
import subprocess
import tarfile

ROOT = Path(__file__).resolve().parents[1]
FILES = ("HashSigTools", "python", "lakefile.toml", "lake-manifest.json", "lean-toolchain",
         "LICENSE-APACHE", "LICENSE-MIT", ".gitignore")


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args])


def snapshot(rev):
    archive = git("archive", rev, "--", *FILES)
    with tarfile.open(fileobj=io.BytesIO(archive)) as files:
        return {member.name: files.extractfile(member).read() for member in files if member.isfile()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("formal", type=Path, help="the consumer's formal directory")
    parser.add_argument("--rev", help="Git revision to install, defaults to HEAD")
    parser.add_argument("--check", action="store_true", help="check sources against the recorded revision")
    args = parser.parse_args()
    if args.check and args.rev:
        parser.error("--check reads the revision from UPSTREAM_REVISION")
    if not (args.formal / "lakefile.toml").is_file():
        parser.error("the formal directory must contain lakefile.toml")
    vendor = args.formal / "vendor/hashsig-tools"
    pin = vendor / "UPSTREAM_REVISION"

    def modified(contents):
        return [name for name, data in contents.items()
                if not (vendor / name).is_file() or (vendor / name).read_bytes() != data]

    current = {}
    if pin.exists():
        previous = pin.read_text().strip()
        current = snapshot(previous)
        if differences := modified(current):
            parser.error(f"vendored files differ from {previous}: {', '.join(differences)}")
    if args.check:
        if not current:
            parser.error("UPSTREAM_REVISION is missing")
        print(f"HashSigTools files match {previous}")
        return

    rev = git("rev-parse", "--verify", "--end-of-options", f"{args.rev or 'HEAD'}^{{commit}}").decode().strip()
    new = snapshot(rev)
    for name in new.keys() - current.keys():
        output = vendor / name
        if output.exists() and output.read_bytes() != new[name]:
            parser.error(f"refusing to overwrite {output}")
    for name in current.keys() - new.keys():
        (vendor / name).unlink()
    for name, data in new.items():
        output = vendor / name
        output.parent.mkdir(parents=True, exist_ok=True)
        if not output.exists() or output.read_bytes() != data:
            output.write_bytes(data)
    pin.write_text(rev + "\n")
    print(f"Installed HashSigTools {rev} in {vendor}")


if __name__ == "__main__":
    main()
