#!/usr/bin/env python3
"""Unit tests for scripts/check_koe_kaku_fork.py."""

from __future__ import annotations

import json
import plistlib
import shutil
import tempfile
import unittest
from pathlib import Path

import check_koe_kaku_fork as fork_check


class KoeKakuForkCheckTests(unittest.TestCase):
    def test_current_repo_passes_all_guardrails(self) -> None:
        errors = fork_check.run_all_checks(fork_check.REPO_ROOT)
        self.assertEqual(errors, [], f"Unexpected fork check errors: {errors}")

    def test_detects_upstream_sparkle_regression_in_info_plist(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            plist_path = root / "TypeWhisper/Resources/Info.plist"
            plist_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(fork_check.REPO_ROOT / "TypeWhisper/Resources/Info.plist", plist_path)

            with plist_path.open("rb") as handle:
                data = plistlib.load(handle)
            data["SUFeedURL"] = "https://typewhisper.github.io/typewhisper-mac/appcast.xml"
            data["SUPublicEDKey"] = fork_check.UPSTREAM_SPARKLE_KEY
            data["SUSendProfileInfo"] = True
            with plist_path.open("wb") as handle:
                plistlib.dump(data, handle)

            errors = fork_check.check_info_plist(root)
            joined = "\n".join(errors)
            self.assertIn("SUFeedURL", joined)
            self.assertIn("SUPublicEDKey", joined)
            self.assertIn("SUSendProfileInfo", joined)

    def test_detects_overwritten_brand_asset(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            manifest_path = root / fork_check.ASSET_MANIFEST_REL
            manifest_path.parent.mkdir(parents=True, exist_ok=True)
            icon_path = root / "assets/icon.png"
            icon_path.write_bytes(b"upstream-typewhisper-icon")
            manifest_path.write_text(
                json.dumps({"assets/icon.png": "0" * 64}),
                encoding="utf-8",
            )

            errors = fork_check.check_brand_assets(root)
            self.assertEqual(len(errors), 1)
            self.assertIn("assets/icon.png", errors[0])

    def test_detects_reverted_product_name_in_pbxproj(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pbx = root / "TypeWhisper.xcodeproj/project.pbxproj"
            pbx.parent.mkdir(parents=True, exist_ok=True)
            pbx.write_text('PRODUCT_NAME = TypeWhisper;\n', encoding="utf-8")

            errors = fork_check.check_project_pbxproj(root)
            self.assertTrue(any("regressed to upstream pattern" in e for e in errors))


if __name__ == "__main__":
    unittest.main()
