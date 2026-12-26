#!/usr/bin/env python3
"""Generate ignored export_presets.cfg from tools/export_presets.template.cfg.

Release signing credentials are read from environment variables first, then
from the git-ignored keystore.properties at the repository root (same layout as
the Embers app: absolute storeFile pointing outside the repo). Secrets are
never stored in tracked files."""
import os
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEMPLATE = ROOT / "tools" / "export_presets.template.cfg"
OUT = ROOT / "export_presets.cfg"
KEYSTORE_PROPERTIES = ROOT / "keystore.properties"


def load_keystore_properties() -> dict[str, str]:
    props: dict[str, str] = {}
    if not KEYSTORE_PROPERTIES.exists():
        return props
    for raw in KEYSTORE_PROPERTIES.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        props[key.strip()] = value.strip()
    return props


def main() -> None:
    props = load_keystore_properties()

    keystore = os.environ.get("OPERATOR_KEYSTORE_RELEASE") or props.get("storeFile", "")
    if keystore and not os.path.isabs(keystore):
        keystore = str((ROOT / keystore).resolve())
    keystore_user = os.environ.get("OPERATOR_KEYSTORE_RELEASE_USER") or props.get("keyAlias", "")
    keystore_password = (
        os.environ.get("OPERATOR_KEYSTORE_RELEASE_PASSWORD")
        or props.get("storePassword", "")
    )

    text = TEMPLATE.read_text(encoding="utf-8")
    replacements = {
        "@VERSION_CODE@": os.environ.get("OPERATOR_VERSION_CODE", "2"),
        "@VERSION_NAME@": os.environ.get("OPERATOR_VERSION_NAME", "0.0.1"),
        "@KEYSTORE_RELEASE@": keystore,
        "@KEYSTORE_RELEASE_USER@": keystore_user,
        "@KEYSTORE_RELEASE_PASSWORD@": keystore_password,
        "@PERF_EXTRA_ARGS@": os.environ.get("OPERATOR_PERF_EXTRA_ARGS", ""),
    }
    for key, value in replacements.items():
        text = text.replace(key, value)
    OUT.write_text(text, encoding="utf-8")
    signing = "configured" if keystore and keystore_user and keystore_password else "unsigned"
    print(f"wrote {OUT.relative_to(ROOT)} (release signing: {signing})")


if __name__ == "__main__":
    main()
