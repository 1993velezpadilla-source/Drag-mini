#!/usr/bin/env python3
"""A44.44: configure only external recovered forest texture import sidecars.

Run after the first Godot editor import, with the editor closed. Dry-run is
default. Source PNG/JPEG/WebP files and project renderer are never modified.
"""
import argparse
import json
import re
from pathlib import Path
import tempfile
import unittest
import hashlib
import os

KEYS = ("compress/mode", "compress/high_quality", "mipmaps/generate",
        "mipmaps/limit", "process/size_limit", "detect_3d/compress_to")
EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}


def transform(text, profile):
    sections = list(re.finditer(r"(?m)^\[([^\]\r\n]+)\]\s*$", text))
    remap = next((m for m in sections if m.group(1) == "remap"), None)
    params = next((m for m in sections if m.group(1) == "params"), None)
    if not remap or not params:
        raise ValueError("missing remap/params section")
    remap_end = next((m.start() for m in sections if m.start() > remap.start()), len(text))
    if not re.search(r'(?m)^importer="texture"\s*$', text[remap.end():remap_end]):
        raise ValueError("not a standard texture importer")
    end = next((m.start() for m in sections if m.start() > params.start()), len(text))
    body = text[params.end():end]
    values = dict(zip(KEYS, ("2", "true" if profile == "astc" else "false",
                             "true", "-1", "0", "0")))
    for key, value in values.items():
        pattern = r"(?m)^" + re.escape(key) + r"=[^\r\n]*"
        matches = list(re.finditer(pattern, body))
        if len(matches) > 1:
            raise ValueError("duplicate import setting: " + key)
        if matches:
            body = re.sub(pattern, lambda _: key + "=" + value, body)
        else:
            body = body.rstrip("\r\n") + "\n" + key + "=" + value + "\n"
    return text[:params.end()] + body + text[end:]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def atomic_write(path, text):
    fd, name = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as out:
            out.write(text)
        os.replace(name, path)
    finally:
        if os.path.exists(name):
            os.unlink(name)


def run(project, profile, apply):
    project = project.resolve()
    config = (project / "project.godot").read_text(encoding="utf-8")
    if 'textures/vram_compression/import_etc2_astc=true' not in config:
        raise ValueError("enable ETC2/ASTC import in Project Settings first")
    if profile == "astc":
        match = re.search(r'(?m)^renderer/rendering_method="([^"]+)"', config)
        mobile = re.search(r'(?m)^renderer/rendering_method.mobile="([^"]+)"', config)
        if not match or match.group(1) not in ("mobile", "forward_plus") or (mobile and mobile.group(1) not in ("mobile", "forward_plus")):
            raise ValueError("ASTC requires an isolated Mobile/Forward+ project; Compatibility stays unchanged")
    root = project / "assets" / "whisperwood_recovered" / "textures"
    if not root.is_dir() or root.resolve() != root:
        raise ValueError("private texture directory missing or symlinked")
    sources = sorted(p for p in root.rglob("*") if p.suffix.lower() in EXTENSIONS and p.is_file())
    if not sources:
        raise ValueError("no external textures; embedded glTF images require separate review")
    plan = []
    for source in sources:
        sidecar = Path(str(source) + ".import")
        if source.is_symlink() or source.resolve() != source or sidecar.is_symlink():
            raise ValueError("symlinked asset or sidecar")
        if not sidecar.is_file():
            raise ValueError("run initial Godot import first: " + str(source.relative_to(root)))
        old = sidecar.read_text(encoding="utf-8")
        new = transform(old, profile)
        plan.append((source, sidecar, old, new, digest(source)))
    # Validate every sidecar before any writes; preserve other import options.
    changed = [(p, old, new) for _, p, old, new, _ in plan if old != new]
    if apply:
        written = []
        try:
            for p, old, new in changed:
                atomic_write(p, new)
                written.append((p, old))
            if any(digest(p) != before for p, _, _, _, before in plan):
                raise RuntimeError("source image changed during run")
        except Exception:
            for p, old in reversed(written):
                atomic_write(p, old)
            raise
    return {"profile": profile, "apply": apply, "external_textures": len(plan),
            "changed_sidecars": len(changed), "source_images_written": 0,
            "reimport_required": bool(changed), "engine_validation": False}


class PolicyTests(unittest.TestCase):
    fixture = '[remap]\nimporter="texture"\n\n[deps]\nsource_file="res://a.png"\n\n[params]\ncompress/mode=0\ncompress/normal_map=2\nprocess/normal_map_invert_y=true\n'
    def test_profiles(self):
        for profile in ("etc2", "astc"):
            out = transform(self.fixture, profile)
            self.assertIn("compress/mode=2", out)
            self.assertIn("compress/high_quality=" + ("true" if profile == "astc" else "false"), out)
            self.assertIn("mipmaps/generate=true", out)
            self.assertIn("process/size_limit=0", out)
            self.assertIn("compress/normal_map=2", out)
            self.assertIn("process/normal_map_invert_y=true", out)
            self.assertEqual(out, transform(out, profile))
    def test_reject(self):
        for bad in ("", self.fixture.replace('importer="texture"', 'importer="image"'),
                    self.fixture + "compress/mode=1\n"):
            with self.assertRaises(ValueError):
                transform(bad, "etc2")
    def test_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp).resolve()
            (project / "project.godot").write_text('[rendering]\ntextures/vram_compression/import_etc2_astc=true\nrenderer/rendering_method="gl_compatibility"\n')
            root = project / "assets/whisperwood_recovered/textures"
            root.mkdir(parents=True)
            source = root / "test.png"
            source.write_bytes(b"fixture")
            sidecar = Path(str(source) + ".import")
            sidecar.write_text(self.fixture)
            before = digest(source)
            self.assertEqual(run(project, "etc2", False)["changed_sidecars"], 1)
            self.assertEqual(sidecar.read_text(), self.fixture)
            with self.assertRaises(ValueError):
                run(project, "astc", True)
            run(project, "etc2", True)
            self.assertEqual(run(project, "etc2", False)["changed_sidecars"], 0)
            self.assertEqual(digest(source), before)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--profile", choices=("etc2", "astc"), default="etc2")
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        unittest.main(argv=[__file__])
    else:
        print(json.dumps(run(args.project, args.profile, args.apply), indent=2))
