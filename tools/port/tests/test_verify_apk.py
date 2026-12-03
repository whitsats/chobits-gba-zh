"""安装包必须携带与工程一致的结局条件。"""
from __future__ import annotations

import contextlib
import io
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import verify_apk


class EndingDataPackageTest(unittest.TestCase):
    def test_ending_data_must_be_present_and_current(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            event_vm = "data/event_vm.json"
            for name in set(verify_apk.REQUIRED_DATA) | {event_vm}:
                path = base / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"{}")

            for contents, expected in ((None, 1), (b"[]", 1), (b"{}", 0)):
                with self.subTest(contents=contents):
                    package = base / "test.apk"
                    with zipfile.ZipFile(package, "w") as archive:
                        for name in verify_apk.REQUIRED_DATA:
                            if name != event_vm:
                                archive.write(base / name, "assets/" + name)
                        if contents is not None:
                            archive.writestr("assets/" + event_vm, contents)
                    with patch.object(verify_apk, "PORT", base), contextlib.redirect_stdout(io.StringIO()):
                        result = verify_apk.main(["verify_apk", str(package)])
                    self.assertEqual(result, expected)
