#!/usr/bin/env python3
"""Verify Koe-Kaku fork invariants so upstream merges from main never regress customizations.

Checks:
- App branding & bundle identity (Koe-Kaku app name, display name, bundle ID, test host)
- Brand assets integrity against assets/koe-kaku-assets.sha256.json
- Sparkle auto-update & telemetry neutralization (no upstream appcast/key/profile pings)
- Upstream commercial/account/Discord service blocking via KoeKakuForkPolicy
- Registration of Koe-Kaku custom Swift sources, tests, and plugins
"""

from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
import sys
from pathlib import Path
from typing import Iterable


REPO_ROOT = Path(__file__).resolve().parent.parent
UPSTREAM_SPARKLE_KEY = "OdAMiN136Ckglxnq4FeLagPjcrZiASYGaeUWBkK6tuc="
UPSTREAM_FORBIDDEN_HOSTS = (
    "typewhisper.github.io/typewhisper-mac/appcast",
    "community.typewhisper.com",
    "app.typewhisper.com",
)
ASSET_MANIFEST_REL = Path("assets/koe-kaku-assets.sha256.json")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_xcconfig(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw_line in text.splitlines():
        line = raw_line.split("//", 1)[0].strip()
        if not line or line.startswith("#include"):
            continue
        if "=" in line:
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip()
    return values


def check_code_signing_xcconfig(repo_root: Path) -> list[str]:
    errors: list[str] = []
    path = repo_root / "CodeSigning.xcconfig"
    if not path.is_file():
        return ["CodeSigning.xcconfig is missing"]

    values = parse_xcconfig(path.read_text(encoding="utf-8"))
    bundle_id = values.get("PRODUCT_BUNDLE_IDENTIFIER", "")
    if not bundle_id or "typewhisper" in bundle_id.lower():
        errors.append(
            f"CodeSigning.xcconfig: PRODUCT_BUNDLE_IDENTIFIER must be Koe-Kaku-owned, got {bundle_id!r}"
        )

    upstream_services = values.get("KOE_KAKU_ENABLE_UPSTREAM_SERVICES", "")
    if upstream_services.upper() != "NO":
        errors.append(
            f"CodeSigning.xcconfig: KOE_KAKU_ENABLE_UPSTREAM_SERVICES must be NO, got {upstream_services!r}"
        )

    feed_url = values.get("KOE_KAKU_SPARKLE_FEED_URL", "")
    if "typewhisper.github.io" in feed_url.lower() or "typewhisper.com" in feed_url.lower():
        errors.append(
            f"CodeSigning.xcconfig: KOE_KAKU_SPARKLE_FEED_URL must not point upstream ({feed_url!r})"
        )

    ed_key = values.get("KOE_KAKU_SPARKLE_PUBLIC_ED_KEY", "")
    if ed_key == UPSTREAM_SPARKLE_KEY:
        errors.append(
            "CodeSigning.xcconfig: KOE_KAKU_SPARKLE_PUBLIC_ED_KEY must not use upstream TypeWhisper key"
        )

    return errors


def check_info_plist(repo_root: Path) -> list[str]:
    errors: list[str] = []
    path = repo_root / "TypeWhisper/Resources/Info.plist"
    if not path.is_file():
        return ["TypeWhisper/Resources/Info.plist is missing"]

    with path.open("rb") as handle:
        plist = plistlib.load(handle)

    if plist.get("CFBundleName") != "Koe-Kaku":
        errors.append(f"Info.plist: CFBundleName must be 'Koe-Kaku', got {plist.get('CFBundleName')!r}")

    feed_url = str(plist.get("SUFeedURL", ""))
    if "typewhisper.github.io" in feed_url.lower() or "typewhisper.com" in feed_url.lower():
        errors.append(f"Info.plist: SUFeedURL must not point to upstream TypeWhisper ({feed_url!r})")

    ed_key = str(plist.get("SUPublicEDKey", ""))
    if ed_key == UPSTREAM_SPARKLE_KEY:
        errors.append("Info.plist: SUPublicEDKey must not be the upstream TypeWhisper EdDSA key")

    if plist.get("SUEnableAutomaticChecks") is not False:
        errors.append(
            f"Info.plist: SUEnableAutomaticChecks must be false, got {plist.get('SUEnableAutomaticChecks')!r}"
        )

    if plist.get("SUSendProfileInfo") is not False:
        errors.append(
            f"Info.plist: SUSendProfileInfo must be false, got {plist.get('SUSendProfileInfo')!r}"
        )

    if "KoeKakuEnableUpstreamServices" not in plist:
        errors.append("Info.plist: missing KoeKakuEnableUpstreamServices key")

    for key in ("TypeWhisperDiscordClaimBaseURL", "TypeWhisperAccountBaseURL"):
        val = str(plist.get(key, ""))
        if "typewhisper.com" in val.lower():
            errors.append(f"Info.plist: {key} must not point to typewhisper.com ({val!r})")

    services = plist.get("NSServices") or []
    service_text = json.dumps(services)
    if "Koe-Kaku" not in service_text:
        errors.append("Info.plist: NSServices must retain Koe-Kaku branding")

    return errors


def check_project_pbxproj(repo_root: Path) -> list[str]:
    errors: list[str] = []
    path = repo_root / "TypeWhisper.xcodeproj/project.pbxproj"
    if not path.is_file():
        return ["TypeWhisper.xcodeproj/project.pbxproj is missing"]

    text = path.read_text(encoding="utf-8")
    required_snippets = (
        'PRODUCT_NAME = "Koe-Kaku";',
        'PRODUCT_NAME = "Koe-Kaku Dev";',
        'INFOPLIST_KEY_CFBundleDisplayName = "Koe-Kaku";',
        'INFOPLIST_KEY_CFBundleDisplayName = "Koe-Kaku Dev";',
        'TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Koe-Kaku.app/Contents/MacOS/Koe-Kaku";',
        'TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Koe-Kaku Dev.app/Contents/MacOS/Koe-Kaku Dev";',
        'PRODUCT_BUNDLE_IDENTIFIER = "$(inherited).transcribe-action";',
        'PRODUCT_BUNDLE_IDENTIFIER = "$(inherited).safari-extension";',
        'PRODUCT_BUNDLE_IDENTIFIER = "$(inherited).widgets";',
        "KoeKakuForkPolicy.swift in Sources",
        "KoeKakuForkPolicyTests.swift in Sources",
        "KoeKakuWritingTemplates.swift in Sources",
        "KoeKakuWritingTemplatesTests.swift in Sources",
    )
    for snippet in required_snippets:
        if snippet not in text:
            errors.append(f"project.pbxproj: missing expected Koe-Kaku entry: {snippet}")

    forbidden_patterns = (
        r'PRODUCT_NAME = TypeWhisper;',
        r'PRODUCT_NAME = "TypeWhisper Dev";',
        r'INFOPLIST_KEY_CFBundleDisplayName = "TypeWhisper Dev";',
        r'TEST_HOST = "\$\(BUILT_PRODUCTS_DIR\)/TypeWhisper\.app/',
        r'TEST_HOST = "\$\(BUILT_PRODUCTS_DIR\)/TypeWhisper Dev\.app/',
    )
    for pattern in forbidden_patterns:
        if re.search(pattern, text):
            errors.append(f"project.pbxproj: regressed to upstream pattern {pattern}")

    return errors


def check_fork_policy_wiring(repo_root: Path) -> list[str]:
    errors: list[str] = []
    required_by_file = {
        "TypeWhisper/App/KoeKakuForkPolicy.swift": (
            "enum KoeKakuForkPolicy",
            "isSparkleUpdaterEnabled",
            "isUpstreamServicesEnabled",
        ),
        "TypeWhisper/App/TypeWhisperApp.swift": (
            "KoeKakuForkPolicy.isSparkleUpdaterEnabled()",
            "KoeKakuForkPolicy.disabledUpdateChecker",
            "Koe-Kaku",
        ),
        "TypeWhisper/App/ServiceContainer.swift": (
            "KoeKakuForkPolicy.isUpstreamServicesEnabled()",
        ),
        "TypeWhisper/App/AppConstants.swift": (
            "KoeKakuForkPolicy.githubReleaseTagsURL",
            "KoeKakuForkPolicy.isUpstreamServicesEnabled()",
            "KoeKakuForkPolicy.sanitizeExternalURL",
        ),
        "TypeWhisper/Services/LicenseService.swift": (
            "KoeKakuForkPolicy.isUpstreamServicesEnabled()",
        ),
        "TypeWhisper/Services/Sync/CloudFolderSyncSettingsView.swift": (
            "KoeKakuForkPolicy.isUpstreamServicesEnabled()",
        ),
        "TypeWhisper/Views/AboutSettingsView.swift": (
            'Text("Koe-Kaku")',
            "Fork of TypeWhisper",
        ),
        "TypeWhisper/Views/SetupWizardView.swift": (
            "Koe-Kaku Setup",
            "Welcome to Koe-Kaku",
        ),
        "TypeWhisper/Views/WhatsNewView.swift": (
            "New in Koe-Kaku",
        ),
        "TypeWhisperPluginSDK/Package.swift": (
            "FolderExportPlugin",
        ),
        "README.md": (
            "Koe-Kaku",
            "TypeWhisper",
        ),
    }

    for rel_path, snippets in required_by_file.items():
        path = repo_root / rel_path
        if not path.is_file():
            errors.append(f"Missing required fork file: {rel_path}")
            continue
        text = path.read_text(encoding="utf-8")
        for snippet in snippets:
            if snippet not in text:
                errors.append(f"{rel_path}: missing expected Koe-Kaku guard/branding {snippet!r}")

    return errors


def check_brand_assets(repo_root: Path) -> list[str]:
    errors: list[str] = []
    manifest_path = repo_root / ASSET_MANIFEST_REL
    if not manifest_path.is_file():
        return [f"Missing brand asset manifest: {ASSET_MANIFEST_REL}"]

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if not isinstance(manifest, dict) or not manifest:
        return [f"Brand asset manifest is empty or invalid: {ASSET_MANIFEST_REL}"]

    for rel_path, expected_sha in sorted(manifest.items()):
        asset_path = repo_root / rel_path
        if not asset_path.is_file():
            errors.append(f"Missing Koe-Kaku brand asset: {rel_path}")
            continue
        actual_sha = sha256_file(asset_path)
        if actual_sha != expected_sha:
            errors.append(
                f"Brand asset modified/overwritten: {rel_path} "
                f"(expected {expected_sha[:12]}, got {actual_sha[:12]}). "
                f"Restore with: git checkout custom -- {rel_path} "
                "(or refresh intentionally via python3 scripts/check_koe_kaku_fork.py --update-asset-manifest)"
            )

    return errors


def update_asset_manifest(repo_root: Path) -> Path:
    manifest_path = repo_root / ASSET_MANIFEST_REL
    existing: dict[str, str] = {}
    if manifest_path.is_file():
        existing = json.loads(manifest_path.read_text(encoding="utf-8"))

    discovered: set[str] = set(existing.keys())
    for path in (repo_root / "TypeWhisper/Resources/Assets.xcassets/AppIcon.appiconset").glob("*.png"):
        discovered.add(path.relative_to(repo_root).as_posix())
    for path in (repo_root / "TypeWhisperSafariExtension/Resources/icons").glob("icon-*.png"):
        discovered.add(path.relative_to(repo_root).as_posix())
    for fixed in ("assets/icon.png", "assets/icon-bezel.png", "assets/banner.jpg", "assets/menubar-icons.jpg"):
        if (repo_root / fixed).is_file():
            discovered.add(fixed)

    updated = {
        rel: sha256_file(repo_root / rel)
        for rel in sorted(discovered)
        if (repo_root / rel).is_file()
    }
    manifest_path.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")
    return manifest_path


def run_all_checks(repo_root: Path = REPO_ROOT) -> list[str]:
    checks: Iterable[list[str]] = (
        check_code_signing_xcconfig(repo_root),
        check_info_plist(repo_root),
        check_project_pbxproj(repo_root),
        check_fork_policy_wiring(repo_root),
        check_brand_assets(repo_root),
    )
    errors: list[str] = []
    for batch in checks:
        errors.extend(batch)
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify Koe-Kaku fork integrity.")
    parser.add_argument("--repo-root", type=Path, default=REPO_ROOT)
    parser.add_argument(
        "--update-asset-manifest",
        action="store_true",
        help="Recompute assets/koe-kaku-assets.sha256.json after intentional brand asset updates.",
    )
    args = parser.parse_args(argv)

    if args.update_asset_manifest:
        manifest_path = update_asset_manifest(args.repo_root)
        print(f"[koe-kaku-fork] Updated asset manifest: {manifest_path}")
        return 0

    errors = run_all_checks(args.repo_root)
    if errors:
        print("[koe-kaku-fork] Fork integrity check FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print("[koe-kaku-fork] All Koe-Kaku branding, asset, Sparkle, and telemetry guardrails passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
