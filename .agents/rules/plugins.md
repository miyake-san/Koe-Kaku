---
description: Rules for plugins, TypeWhisperPluginSDK host compatibility, dependency pins, and registry metadata.
paths:
  - "Plugins/**/*"
  - "TypeWhisperPluginSDK/**/*"
  - "PluginRegistry/**/*"
---

# Plugins, SDK & Registry Rules

- Verify declared minimum host and SDK compatibility against the symbols actually used; compiling against the newest SDK does not prove compatibility with the oldest supported host.
- Compare versions across the Xcode project, package lockfiles, the SDK package manifest, and any related release-tool lock; resolve conflicts with exact transitive dependency requirements.
- Do not exclude lockfiles merely because they are generated; ensure strict resolution uses the committed pins and tests exercise the shipped dependency version.
- Check release asset checksums, signing/notarization requirements, and registry metadata when corresponding release behavior changes.
- Run verification before shipping:
  - `swift test --package-path TypeWhisperPluginSDK`
  - `python3 scripts/validate_plugin_release_manifest.py TypeWhisperPluginSDK/Plugins/*/manifest.json`
  - `python3 scripts/check_plugin_sdk_symbol_compatibility.py` (when plugin SDK symbols or host compatibility change)
  - `python3 scripts/assemble_community_plugin_registry.py` (when registry metadata changes)
