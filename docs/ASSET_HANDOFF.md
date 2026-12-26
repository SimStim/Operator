# Operator — Graphics asset handoff (M5 final graphics: PARTIALLY INTEGRATED)

**Status (M5):** three final graphics supplied in `art-src/` are integrated from derived copies under `assets/`: `better-call-frank.webp` (queue billboard), `frank-portrait.webp` (app mascot: splash, generated app icon, About page), `vault-door.webp` (interactive Level-page vault door + vaulting confirm/suction target). **Remaining graphics assets are unfinished / pending offline art** — everything currently rendered by code for vehicles, tourists, CRT/terminal/chrome/icons is still temporary programmatic placeholder art. `art-src/` is the handoff source folder (excluded from exports); do not edit source files directly. Gameplay/logic does not depend on the placeholder style.

## Godot `.import` sidecar files

Godot automatically creates `<asset>.import` next to every imported asset (e.g. `assets/better-call-frank.webp.import`, and the existing ones in `art-src/`). They are generated import metadata, not source art: `source_file`/`dest_files` remap the asset to the compiled `.ctex` cache in `.godot/imported/<name>-<hash>.ctex`, `uid` identifies it as a resource, and `[params]` stores import settings (lossless texture compression, no mipmaps, straight alpha, etc.). `.godot/` is gitignored cache; the `.import` sidecars belong next to their assets so Godot can reimport consistently. The cache `.md5` files record source and destination hashes; if the source changes Godot reimports automatically on next scan. Verified current: all three `art-src/*.webp.import` files are newer than their sources and their `.godot/imported/*.md5` `source_md5` matches the current source files.

## Imported final graphics (`assets/`, derived from `art-src/`)

| Asset | Derived file | Size | Use |
| --- | --- | --- | --- |
| Billboard | `assets/better-call-frank.webp` | 1152×384 (3:1, lossless WebP) | Level-page queue billboard image (tap still calls Frank / hint); replaced code-drawn billboard art |
| Mascot portrait | `assets/frank-portrait.webp` | 648×864 (3:4, lossless WebP) | About page (Settings → About); used to compose splash and app icon |
| App splash | `assets/splash.png` | 720×1280 PNG | Godot boot splash (`project.godot` `boot_splash/image`), mascot on background |
| App icon | `assets/app-icon.png` | 512×512 PNG | Project/app icon (`application/config/icon`), mascot on background |
| Vault door | `assets/vault-door.webp` | 512×512 (lossless WebP) | Interactive vault-door button in the Level-page queue area; triggers vaulting; confirm-dialog icon; suction target |

## Recommended Godot file formats

| Use | Best format | Notes |
| --- | --- | --- |
| UI icons, buttons, bunny/quip face, tokens, sprites needing transparency/crisp edges | **PNG** (lossless, sRGB, straight alpha) | Godot imports natively; keep lossless/import default for small UI; 2×–3× target display resolution. |
| Large opaque or semi-transparent art (billboard, backgrounds, panels, tourist/vehicle sprites) | **WebP** (lossless for crisp art/text, lossy high quality for photos/backgrounds) | Smaller than PNG; native Godot 4 import, supports alpha. Good default for larger images. |
| Opaque full-bleed photos/illustrations with no transparency | **JPEG** (quality ≥ 90) | Fine for opaque billboard/background art; avoid JPEG for icons/text/UI because of edge ringing and no alpha. |
| Simple vector icons/logo | **SVG** | Godot imports/rasterizes; verify at target size. Not ideal for complex painted art. |
| Reference file `.avif` | **Convert to PNG/WebP** | AVIF is not a native Godot import format for this project; the supplied reference billboard is `.avif` and must be converted. |

General: provide 2×–3× the logical placement size (logical viewport is 720 wide; target phones ~1080×2400), do not premultiply alpha, and keep text as a separate localization overlay when possible (or provide generous clear space for localized text). If an asset is intended to be recolored by logical colour, prefer neutral art + separate ink-mask layer over baking per-colour whole sprites.

## Current code-drawn placeholders and placement contract

- **“Better Call Frank” billboard** — integrated final art `AssetArt.FRANK_BILLBOARD` (`assets/better-call-frank.webp`, 3:1) drawn by `FrankArt.draw_billboard`; placed by `BoardLayout.queue_billboard_rect(queue_rect)` in the upper queue panel beside the vault door, with queues/tourists below in `BoardLayout.queue_tokens_rect`. Pointer hit rect stays `BoardView.frank_billboard_rect()`; `billboard_text` remains populated for compatibility/tests, while the artwork carries the baked headline.
- **Vault door** — integrated final art `AssetArt.VAULT_DOOR` (`assets/vault-door.webp`); drawn by `BoardView._draw_vault_door` in `BoardLayout.queue_vault_door_rect(queue_rect)` beside the billboard. Tapping it runs the vaulting confirmation and, on confirm, sucks queue/waiting tourists into this on-page vault-door rect (no overlay vault icon) before opening the Vault screen. Also used in the vault confirmation dialog.
- **Frank mascot portrait** — integrated final art `AssetArt.FRANK_PORTRAIT` (`assets/frank-portrait.webp`); shown on the About page (Settings → About). Derived `assets/splash.png` is the boot splash and `assets/app-icon.png` is the project/app icon.
- **Frank/bunny quip face, assisted badge, hint-penalty row icon** — still `FrankArt.draw_bunny_face` placeholder (original human-sized anthropomorphic bunny-in-a-suit concept, not a copy of Donnie Darko's Frank). Used in `OverlayView` quip bubble, win panel assisted badge and hint-penalty row.
- **Vehicles (all 5 types, all colours, arbitrary rotation)** — `VehicleView` top-down placeholder; core footprint proportions: car 170×75, minibus 210×85, coaster 250×95, long_bus 290×100, double_decker 330×110. Two independent display scales: garage CRT camera view (clipped) and 45° terminal platform (at 225° heading). Final top-down sprites need unambiguous front/rear cues (front windshield/mirrors/headlights vs rear engine deck louvres/exhaust/tail lights).
- **Tourists** — `TokenArt.draw_tourist` / `draw_ink_shape`: neutral head/body/hair plus logical-colour ink shape; table of colour shapes/inks in `src/themes/default_palette.gd`. Final art should keep skin/hair neutral (tint ink masks only).
- **Board/terminal/CRT/UI chrome** — `BoardView` (panels, 45° terminal platforms, lane, CRT bezel), `GarageFxView` (scanlines/vignette/reflection), `OverlayView` (HUD icons, win/fail/settings/confirm/vault icons, result panel), `level_select_view.gd` (cards, locks, vault door, demo/vault header), `VehicleView` hint ring. All currently code-drawn placeholders.
- **Import location:** derived/final imported graphics live under `assets/` with their Godot `.import` sidecars; untouched originals remain in `art-src/` (excluded from exports).
