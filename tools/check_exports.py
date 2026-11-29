#!/usr/bin/env python3
"""Validate concrete native and Web export outputs. No Godot installation needed."""
import gzip
import json
import pathlib
import platform
import subprocess
import sys

web = pathlib.Path("build/web")
linux = pathlib.Path("build/linux/action5-demo.x86_64")
required = [
    web / "index.html",
    web / "index.js",
    web / "index.wasm",
    web / "index.pck",
    linux,
]
errors = [f"Missing/empty export: {p}" for p in required if not p.is_file() or p.stat().st_size <= 0]
if linux.exists() and not (linux.stat().st_mode & 0o111):
    errors.append(f"Native export lacks executable bit: {linux}")
if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
print("ACTION5_EXPORT_CHECK_OK")
for p in required:
    print(f"  {p}: {p.stat().st_size} bytes")

# Measure a reproducible gzip transfer estimate, not actual HTTP traffic.
# Include every exported file, not just the minimum startup set.
files = []
for path in sorted(web.rglob("*")):
    if path.is_file():
        raw = path.read_bytes()
        files.append({
            "path": path.relative_to(web).as_posix(),
            "bytes": len(raw),
            "gzip_bytes": len(gzip.compress(raw, compresslevel=6, mtime=0)),
        })
total = sum(item["gzip_bytes"] for item in files)
revision = subprocess.run(
    ["git", "rev-parse", "HEAD"], capture_output=True, text=True, check=False
).stdout.strip() or "unknown"
report = {
    "revision": revision,
    "host": platform.platform(),
    "architecture": platform.machine(),
    "compression": "gzip level 6; per-file estimate",
    "web_files": files,
    "web_raw_bytes": sum(item["bytes"] for item in files),
    "web_gzip_bytes": total,
    "native_executable_bytes": linux.stat().st_size,
    "target_bytes": 50_000_000,
    "review_threshold_bytes": 100_000_000,
    "status": "review_required" if total > 100_000_000 else (
        "above_target" if total > 50_000_000 else "within_target"
    ),
}
output = pathlib.Path("build/logs/export-size.json")
output.parent.mkdir(parents=True, exist_ok=True)
output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print("ACTION5_EXPORT_SIZE", json.dumps(report, sort_keys=True))
if total > report["target_bytes"]:
    print("WARNING: Web gzip estimate exceeds provisional target; review report.")
