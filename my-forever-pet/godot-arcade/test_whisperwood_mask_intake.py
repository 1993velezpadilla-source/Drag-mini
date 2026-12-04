import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image
import import_whisperwood_vfx as masks

class MaskIntakeTests(unittest.TestCase):
    def test_invalid_archive(self):
        for data in (b"", b"<html>error</html>", b"PK\x03\x04"):
            with self.assertRaises(ValueError):
                masks.validate_archive(data)

    def test_valid_zip_and_missing_license(self):
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w") as z:
            z.writestr("README.txt", "not a license")
        data = masks.validate_archive(buf.getvalue())
        with tempfile.TemporaryDirectory() as d:
            dest = Path(d)/"invalid"
            with self.assertRaises(ValueError):
                masks.prepare(data, dest)
            self.assertFalse(dest.exists())

    def test_original_masks(self):
        with tempfile.TemporaryDirectory() as d:
            a, b = Path(d)/"a", Path(d)/"b"
            masks.prepare_original(a)
            masks.prepare_original(b)
            manifest = json.loads((a/"manifest.json").read_text())
            self.assertTrue(manifest["fallback"])
            self.assertNotIn("archive_sha256", manifest)
            self.assertEqual(len(manifest["files"]), 3)
            for row in manifest["files"]:
                file = a/row["file"]
                self.assertEqual(file.read_bytes(), (b/file.name).read_bytes())
                self.assertEqual(masks.digest(file.read_bytes()), row["sha256"])
                with Image.open(file) as im:
                    self.assertEqual(im.size, (128,128))
                    lo, hi = im.getchannel("R").getextrema()
                    self.assertEqual(lo, 0)
                    self.assertGreater(hi, 100)

if __name__ == "__main__":
    unittest.main()
