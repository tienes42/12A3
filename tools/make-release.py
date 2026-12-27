"""Dong goi phat hanh A3: sinh update.json chuan SHA-256 va tu dong upload GitHub Releases neu co token."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parent.parent
PUBSPEC = ROOT / "mobile" / "pubspec.yaml"
APK_DIR = ROOT / "mobile" / "build" / "app" / "outputs" / "flutter-apk"
WEB_UPDATE = ROOT / "mobile" / "web" / "update.json"
REPO = "tienes42/12A3"


def read_version():
    text = PUBSPEC.read_text(encoding="utf-8")
    m = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)", text, re.M)
    if not m:
        raise ValueError("Khong doc duoc version trong mobile/pubspec.yaml")
    return m.group(1), int(m.group(2))


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def upload_github_release(tag: str, version: str, notes: str, files: list[Path], token: str):
    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/vnd.github+json",
        "User-Agent": "A3-Release-Tool",
    }
    api_url = f"https://api.github.com/repos/{REPO}/releases/tags/{tag}"
    release = None
    try:
        req = urllib.request.Request(api_url, headers=headers)
        with urllib.request.urlopen(req, timeout=20) as r:
            release = json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        if e.code != 404:
            raise
    if release is None:
        payload = json.dumps({
            "tag_name": tag,
            "name": f"A3 {version}",
            "body": notes,
            "draft": False,
            "prerelease": False,
        }).encode("utf-8")
        req = urllib.request.Request(
            f"https://api.github.com/repos/{REPO}/releases",
            data=payload,
            headers={**headers, "Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=25) as r:
            release = json.loads(r.read().decode("utf-8"))

    upload_base = release["upload_url"].split("{", 1)[0]
    existing = {a["name"]: a["id"] for a in release.get("assets", [])}
    for f in files:
        if f.name in existing:
            del_req = urllib.request.Request(
                f"https://api.github.com/repos/{REPO}/releases/assets/{existing[f.name]}",
                headers=headers,
                method="DELETE",
            )
            with urllib.request.urlopen(del_req, timeout=20):
                pass
        up_req = urllib.request.Request(
            f"{upload_base}?name={f.name}",
            data=f.read_bytes(),
            headers={**headers, "Content-Type": "application/vnd.android.package-archive"},
            method="POST",
        )
        with urllib.request.urlopen(up_req, timeout=180) as r:
            res = json.loads(r.read().decode("utf-8"))
            print("Uploaded to GitHub Releases:", res.get("browser_download_url"))


def main():
    version, build = read_version()
    tag = f"v{version}"
    notes = sys.argv[1] if len(sys.argv) > 1 else f"Cap nhat A3 {version}"
    out_dir = ROOT / "output" / f"release-{tag}"
    out_dir.mkdir(parents=True, exist_ok=True)

    mapping = {
        "arm64-v8a": (APK_DIR / "app-arm64-v8a-release.apk", f"A3-{version}-arm64-v8a.apk"),
        "armeabi-v7a": (APK_DIR / "app-armeabi-v7a-release.apk", f"A3-{version}-armeabi-v7a.apk"),
        "universal": (APK_DIR / "app-release.apk", f"A3-{version}.apk"),
    }
    apks = {}
    packaged = []
    for abi, (src, dst_name) in mapping.items():
        if not src.is_file():
            continue
        dst = out_dir / dst_name
        shutil.copy2(src, dst)
        digest = sha256_file(dst)
        size = dst.stat().st_size
        apks[abi] = {
            "url": f"https://github.com/{REPO}/releases/download/{tag}/{dst_name}",
            "sha256": digest,
            "size": size,
        }
        packaged.append(dst)
        print(f"Packaged {abi}: {dst.name} ({size / 1048576:.1f} MiB) sha256={digest}")

    if not apks:
        raise FileNotFoundError("Khong tim thay APK nao trong mobile/build/app/outputs/flutter-apk")

    manifest = {
        "version": version,
        "build_number": build,
        "notes": notes,
        "apks": apks,
    }
    WEB_UPDATE.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("Wrote", WEB_UPDATE)

    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or ""
    if token:
        upload_github_release(tag, version, notes, packaged, token)
    else:
        print(f"Chua co GH_TOKEN: hay tai {len(packaged)} tep trong {out_dir} len https://github.com/{REPO}/releases/new (Tag: {tag})")


if __name__ == "__main__":
    main()
