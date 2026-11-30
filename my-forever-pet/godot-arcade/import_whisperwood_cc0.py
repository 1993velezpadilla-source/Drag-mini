"""A35 asset intake: verify author-published Quaternius Standard ZIP and extract only glTF data.
Run outside Blender: python import_whisperwood_cc0.py --output /tmp/woods-source [--archive FILE].
No downloaded code is executed. The hash is a published third-party observation, checked fail-closed.
"""
import argparse
import hashlib
import json
import pathlib
import re
import shutil
import urllib.request
import zipfile
from urllib.parse import unquote, urlparse

SOURCE_PAGE = "https://opengameart.org/content/stylized-nature-megakit"
SOURCE_URL = "https://opengameart.org/sites/default/files/stylized_nature_megakitstandard.zip"
EXPECTED_SHA256 = "298f6732b872e4cf7b30e6e7abf9641c7f6dc6b326df37ac089533ed7e3d58c9"
MAX_ARCHIVE = 130 * 1024 * 1024
MAX_EXTRACTED = 250 * 1024 * 1024
ALLOWED = {".gltf", ".bin", ".png", ".jpg", ".jpeg", ".webp"}
LICENSE_PAGE = "https://quaternius.com/packs/stylizednaturemegakit.html"

def sha256(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def normalized(value):
    return re.sub(r"[^a-z0-9]", "", value.lower())

def validate_uri(uri, root, model):
    if uri.startswith("data:"):
        return
    p = urlparse(uri)
    if p.scheme or p.netloc or p.query or p.fragment:
        raise ValueError("External glTF URI: " + uri)
    relative = pathlib.PurePosixPath(unquote(p.path))
    if relative.is_absolute() or "\\" in str(relative):
        raise ValueError("Unsafe glTF URI: " + uri)
    target = (model.parent / pathlib.Path(*relative.parts)).resolve()
    if not target.is_relative_to(root.resolve()) or not target.is_file():
        raise ValueError("Missing/unsafe glTF dependency: " + uri)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--output", type=pathlib.Path, required=True)
    ap.add_argument("--archive", type=pathlib.Path)
    args = ap.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    archive = args.archive or out / "standard.zip"
    if args.archive is None:
        request = urllib.request.Request(SOURCE_URL, headers={"User-Agent":"Kindria-asset-intake/1.0"})
        with urllib.request.urlopen(request, timeout=90) as response, archive.open("wb") as dest:
            if urlparse(response.geturl()).scheme != "https":
                raise ValueError("Non-HTTPS source redirect")
            total = 0
            while chunk := response.read(1024 * 1024):
                total += len(chunk)
                if total > MAX_ARCHIVE:
                    raise ValueError("Archive exceeds budget")
                dest.write(chunk)
    if archive.stat().st_size > MAX_ARCHIVE or sha256(archive) != EXPECTED_SHA256:
        raise ValueError("Archive checksum mismatch; do not ingest")
    root = out / "data"
    if root.exists():
        raise ValueError("Use an empty intake directory")
    root.mkdir()
    total = 0
    seen = set()
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            p = pathlib.PurePosixPath(entry.filename)
            if p.is_absolute() or ".." in p.parts or "\\" in entry.filename or any(":" in x for x in p.parts):
                raise ValueError("Unsafe archive path")
            if entry.is_dir():
                continue
            is_license = p.name.lower() == "license_standard.txt"
            if not is_license and (p.suffix.lower() not in ALLOWED or not any(x.lower()=="gltf" for x in p.parts[:-1])):
                continue
            if (entry.external_attr >> 16) & 0o170000 == 0o120000:
                raise ValueError("Symlink in archive")
            total += entry.file_size
            if total > MAX_EXTRACTED or entry.filename.casefold() in seen:
                raise ValueError("Extraction budget or duplicate path")
            seen.add(entry.filename.casefold())
            dst = root.joinpath(*p.parts)
            dst.parent.mkdir(parents=True, exist_ok=True)
            with z.open(entry) as src, dst.open("wb") as dest:
                shutil.copyfileobj(src, dest)
    licenses = list(root.rglob("License_Standard.txt"))
    if len(licenses) != 1:
        licenses = [p for p in root.rglob("*") if p.is_file() and p.name.lower()=="license_standard.txt"]
    if len(licenses) != 1 or not re.search(r"CC\s*0|Creative Commons Zero|public domain", licenses[0].read_text(errors="replace"), re.I):
        raise ValueError("Expected CC0 license text missing")
    models = sorted(root.rglob("*.gltf"))
    for model in models:
        doc = json.loads(model.read_text())
        for item in doc.get("buffers", []) + doc.get("images", []):
            if "uri" in item:
                validate_uri(item["uri"], root, model)
    if not models:
        raise ValueError("No glTF source models")
    selected = {}
    for p in models:
        name = normalized(p.stem)
        if re.fullmatch(r"(commontree|pine|deadtree)[1-5]", name):
            if name in selected:
                raise ValueError("Ambiguous candidate: " + name)
            selected[name] = str(p.relative_to(root))
    if not all("commontree"+str(i) in selected for i in range(1,6)):
        raise ValueError("Expected five CommonTree candidates not found: "+str(selected))
    manifest = {"author":"Quaternius","license":"CC0-1.0","source_page":SOURCE_PAGE,"license_page":LICENSE_PAGE,"archive_sha256":sha256(archive),"license_file":str(licenses[0].relative_to(root)),"license_sha256":sha256(licenses[0]),"model_count":len(models),"tree_candidates":selected}
    (out/"provenance.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("KINDRIA_CC0_INTAKE_PASS models=",len(models)," trees=",len(selected))

if __name__ == "__main__":
    main()
