#!/usr/bin/env python3
"""Scan exported Operator artifacts for free/paid compile-time isolation.

Usage:
  python3 tools/scan_artifact.py <artifact> --edition free
  python3 tools/scan_artifact.py <artifact> --edition paid

<artifact> may be an APK/AAB (zip), a PCK (raw bytes), or a directory.
Free artifacts must contain none of the paid-only paths, class names,
sentinels, endpoints or IDs. Paid artifacts must contain the expected paid
sentinels/paths. Exit code 0 = pass, 1 = isolation failure.
"""
import argparse
import pathlib
import sys
import zipfile

PAID_SENTINELS = [
    b"src/paid/",
    b"data/packs/paid.json",
    b"data/levels/paid/",
    b"OPERATOR_PAID_SENTINEL_v1",
    b"operator-paid-sentinel-game-id",
    b"leaderboards.operator.invalid",
    b"LeaderboardPortPaid",
    b"pendingLeaderboardScores",
]

# Tokens that must be present in a paid artifact to prove it is not accidentally
# a free build with only the package id changed.
PAID_REQUIRED = [
    b"src/paid/",
    b"data/packs/paid.json",
    b"OPERATOR_PAID_SENTINEL_v1",
    b"operator-paid-sentinel-game-id",
    b"leaderboards.operator.invalid",
    b"pendingLeaderboardScores",
]


def scan_bytes(data: bytes, source: str, needles: list[bytes], hits: list[str]) -> None:
    for needle in needles:
        if needle in data:
            try:
                label = needle.decode("utf-8")
            except UnicodeDecodeError:
                label = repr(needle)
            hits.append(f"{source}: {label}")


def scan_artifact(path: pathlib.Path, needles: list[bytes]) -> tuple[list[str], list[str]]:
    """Return (hits, entry_names_or_notes)."""
    hits: list[str] = []
    names: list[str] = []
    if path.is_dir():
        for child in sorted(path.rglob("*")):
            if child.is_file():
                rel = str(child.relative_to(path))
                names.append(rel)
                rel_bytes = rel.encode("utf-8")
                scan_bytes(rel_bytes, f"{rel} (name)", needles, hits)
                scan_bytes(child.read_bytes(), rel, needles, hits)
        return hits, names
    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path, "r") as zf:
            for info in zf.infolist():
                if info.is_dir():
                    continue
                names.append(info.filename)
                scan_bytes(info.filename.encode("utf-8"), f"{info.filename} (name)", needles, hits)
                # Read decompressed content; scan large entries in chunks.
                with zf.open(info, "r") as handle:
                    tail = b""
                    while True:
                        chunk = handle.read(1024 * 1024)
                        if not chunk:
                            break
                        data = tail + chunk
                        scan_bytes(data, info.filename, needles, hits)
                        maxlen = max((len(n) for n in needles), default=1)
                        tail = data[-(maxlen - 1):] if maxlen > 1 else b""
        # Deduplicate hits from chunk overlapping.
        hits = sorted(set(hits))
        return hits, names
    raw = path.read_bytes()
    names.append(f"{path.name} (raw {len(raw)} bytes)")
    scan_bytes(raw, path.name, needles, hits)
    return hits, names


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("artifact")
    parser.add_argument("--edition", choices=["free", "paid"], required=True)
    args = parser.parse_args()
    path = pathlib.Path(args.artifact)
    if not path.exists():
        print(f"scan error: artifact not found: {path}")
        return 1

    if args.edition == "free":
        hits, names = scan_artifact(path, PAID_SENTINELS)
        if hits:
            print(f"FAIL free artifact scan: {path}")
            for hit in hits:
                print(f"  forbidden token in {hit}")
            return 1
        print(f"OK   free artifact scan passed: {path} ({len(names)} archive entries/paths scanned)")
        return 0

    hits, names = scan_artifact(path, PAID_REQUIRED)
    found = set()
    for hit in hits:
        for needle in PAID_REQUIRED:
            if needle.decode("utf-8") in hit:
                found.add(needle)
    missing = [n.decode("utf-8") for n in PAID_REQUIRED if n not in found]
    if missing:
        print(f"FAIL paid artifact scan: {path}")
        for token in missing:
            print(f"  missing required paid token: {token}")
        return 1
    print(f"OK   paid artifact scan passed: {path} (paid sentinels/paths present)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
