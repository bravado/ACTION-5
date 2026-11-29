"""Build a provisional addon archive from tracked files at HEAD."""
import hashlib
import json
import subprocess
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "packages"

def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)

def digest(data):
    return hashlib.sha256(data).hexdigest()

def main():
    sha = git("rev-parse", "HEAD").decode().strip()
    paths = sorted(git("ls-tree", "-r", "--name-only", "-z", sha,
                       "--", "addons/action5", "LICENSE").decode().strip("\0").split("\0"))
    if "LICENSE" not in paths or not any(p.startswith("addons/action5/") for p in paths):
        raise RuntimeError("Missing addon or license")
    OUT.mkdir(parents=True, exist_ok=True)
    archive = OUT / f"action5-preview-{sha[:12]}.zip"
    files = {}
    with ZipFile(archive, "w", compression=ZIP_DEFLATED) as z:
        for path in paths:
            mode = git("ls-tree", sha, "--", path).split()[0]
            if mode not in (b"100644", b"100755"):
                raise RuntimeError(f"Unsupported file mode: {path}")
            data = git("show", f"{sha}:{path}")
            if data.startswith(b"version https://git-lfs.github.com/spec/v1"):
                raise RuntimeError(f"Unresolved LFS object: {path}")
            info = ZipInfo(path)
            info.compress_type = ZIP_DEFLATED
            info.external_attr = int(mode, 8) << 16
            z.writestr(info, data)
            files[path] = digest(data)
    manifest = {"status": "provisional", "commit": sha, "godot": "4.7.2",
                "archive": archive.name, "sha256": digest(archive.read_bytes()), "files": files}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    (OUT / "SHA256SUMS").write_text(f"{manifest['sha256']}  {archive.name}\n")
    print(archive)

if __name__ == "__main__":
    main()
