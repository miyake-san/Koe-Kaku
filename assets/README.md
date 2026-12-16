# Koe-Kaku Brand Assets

Per `TRADEMARK.md`, the original TypeWhisper logo and app icon must be replaced with Koe-Kaku artwork before any public redistribution.

## Asset Replacement Checklist

Place the new Koe-Kaku artwork in this directory and update the macOS app icon set:

1. `assets/koe-kaku-icon.png` — master square logo/icon source (1024x1024 PNG) to replace `assets/icon.png`.
2. `TypeWhisper/Resources/Assets.xcassets/AppIcon.appiconset/` — replace the generated macOS `.appiconset` PNG sizes (16, 32, 64, 128, 256, 512, 1024 px) from `assets/koe-kaku-icon.png`.
3. `TypeWhisper/Resources/Assets.xcassets/AccentColor.colorset/` — optional brand accent color override.

To keep rebase conflicts against `upstream/main` minimal, avoid renaming the `AppIcon` asset catalog entry name in `project.pbxproj`.
