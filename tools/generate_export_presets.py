#!/usr/bin/env python3
"""Generate ignored export_presets.cfg from tools/export_presets.template.cfg.
Secrets/version values come from environment variables at build time and are
never stored in the repository."""
import os
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEMPLATE = ROOT / "tools" / "export_presets.template.cfg"
OUT = ROOT / "export_presets.cfg"


def main() -> None:
    text = TEMPLATE.read_text(encoding="utf-8")
    replacements = {
        "@VERSION_CODE@": os.environ.get("OPERATOR_VERSION_CODE", "1"),
        "@VERSION_NAME@": os.environ.get("OPERATOR_VERSION_NAME", "0.1.0"),
        "@KEYSTORE_RELEASE@": os.environ.get("OPERATOR_KEYSTORE_RELEASE", ""),
        "@KEYSTORE_RELEASE_USER@": os.environ.get("OPERATOR_KEYSTORE_RELEASE_USER", ""),
        "@KEYSTORE_RELEASE_PASSWORD@": os.environ.get("OPERATOR_KEYSTORE_RELEASE_PASSWORD", ""),
        "@PERF_EXTRA_ARGS@": os.environ.get("OPERATOR_PERF_EXTRA_ARGS", ""),
    }
    for key, value in replacements.items():
        text = text.replace(key, value)
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
