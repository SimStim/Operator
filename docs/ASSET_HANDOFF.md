# Operator — Graphics asset handoff (M5 + post-M5 polish)

**Status (post-M5 polish 2026-12-26):** supplied graphics in `art-src/` are integrated under `assets/`: Frank billboard (`better-call-frank.webp`), Frank portrait (`frank-portrait.webp` for splash/About/app icon/loading/quips/assisted badge), vault door (`vault-door.webp`), official Godot Engine icon (`godot-icon.png`, CC BY 4.0), CRT monitor overlay (`crt-monitor.webp`), bus-platforms terminal background (`bus-platforms.webp`) and terminal-indoors upper background (`terminal-indoors.webp`). **Remaining graphics assets are unfinished / pending offline art** — vehicles, tourists/tokens, HUD/UI icons and some chrome are still rendered by code as temporary placeholders. `art-src/` is the handoff source folder (excluded from exports); do not edit source files directly. Gameplay/logic does not depend on the placeholder style.

Brand fonts shared with sibling Embers are integrated too: Comfortaa (headings/navigation/labels), EB Garamond regular + italic (body/quips/score/license); OFL license texts are bundled beside the font files under `assets/fonts/`.

## Godot `.import` sidecar files

Godot creates `<asset>.import` next to every imported asset (e.g. `assets/better-call-frank.webp.import`, `assets/fonts/*.ttf.import`). They are generated import metadata, not source art: `source_file`/`dest_files` remap the asset to compiled files under `.godot/imported/`, `uid` identifies it as a resource, and `[params]` stores import settings. `.godot/` is gitignored cache; the `.import` sidecars belong next to their assets so Godot reimports consistently. `art-src/` has its own untouched sources and sidecars.

## Imported final graphics (`assets/`, derived from `art-src/`)

| Asset | Derived file | Size | Use |
| --- | --- | --- | --- |
| Billboard | `assets/better-call-frank.webp` | 1152×384 (3:1, lossless WebP) | Level-page queue billboard image (tap still calls Frank / hint) |
| Mascot portrait | `assets/frank-portrait.webp` | 648×864 (3:4, lossless WebP) | About page, loading transition, Frank quip bubble, win-card assisted badge; used to compose splash and app icon |
| App splash | `assets/splash.png` | 720×1280 PNG | Godot boot splash (`project.godot` `boot_splash/image`) |
| App icon | `assets/app-icon.png` | 512×512 PNG | Project/app icon (`application/config/icon`) |
| Vault door | `assets/vault-door.webp` | 512×512 (lossless WebP) | Interactive vault-door button in the Level-page queue area; triggers vaulting; confirm-dialog icon; suction target. Hidden on solved levels |
| Godot icon | `assets/godot-icon.png` | 1024×1024 PNG (official press-kit `icon_color.png`) | About page “Made with Godot” logo; CC BY 4.0 attribution in Licenses popover |
| CRT monitor | `assets/crt-monitor.webp` | 780×670 WebP (derived crop of `art-src/crt-monitor.webp`) | Overlay over garage section: opaque bezel/controls/LED + translucent screen glass through which vehicles and CRT scanlines show. BoardLayout maps screen aperture to the clipped vehicle viewport; old code-drawn frame removed |
| Bus platforms | `assets/bus-platforms.webp` | 1262×768 WebP (copied from `art-src/`) | Cover-filled center-section background (concrete upper parking area + lower bus lane). No painted parking boxes or rounded border; buses park on abstract bays over the concrete upper part |
| Terminal indoors | `assets/terminal-indoors.webp` | 1239×832 WebP (copied from `art-src/`) | Continuous cover-filled background behind both feed queues and waiting row (upper section), separated by a small gap from the center bus-platform piece. No rounded panel borders; waiting slots are borderless with no drawn background/border boxes |

## Brand fonts (`assets/fonts/`)

| Font | Files | Use |
| --- | --- | --- |
| Comfortaa | `comfortaa.ttf` (+ `OFL-Comfortaa.txt`) | Headings, navigation/buttons/toggles, tier tabs, pager, card counts/numbers, badges, settings/theme labels |
| EB Garamond | `ebgaramond.ttf`, `ebgaramond_italic.ttf` (+ `OFL-EB-Garamond.txt`) | Body copy, wait/result/score values, license text; italic for Frank quip bubble and loading message |

Fonts and license sources were copied from sibling `../embers/app/src/main/`; About → Licenses lists the EB Garamond/Comfortaa attributions and Open Font License notice (full OFL texts are bundled). `src/themes/fonts.gd` centralizes font loading/access.

## Recommended Godot file formats

| Use | Best format | Notes |
| --- | --- | --- |
| UI icons, buttons, bunny/quip face, tokens, sprites needing transparency/crisp edges | **PNG** (lossless, sRGB, straight alpha) | Godot imports natively; keep lossless/import default for small UI; 2×–3× target display resolution. |
| Large opaque or semi-transparent art (billboards, backgrounds, panels, tourist/vehicle sprites) | **WebP** (lossless for crisp art/text, lossy high quality for photos/backgrounds) | Smaller than PNG; native Godot 4 import, supports alpha. Good default for larger images. |
| Opaque full-bleed photos/illustrations with no transparency | **JPEG** (quality ≥ 90) | Fine for opaque billboard/background art; avoid JPEG for icons/text/UI because of edge ringing and no alpha. |
| Simple vector icons/logo | **SVG** | Godot imports/rasterizes; verify at target size. Not ideal for complex painted art. |
| Fonts | **TTF/OTF** with OFL/license text beside them | Import as FontFile resources; bundle license files and expose attribution/license text in About. |

General: provide 2×–3× the logical placement size (logical viewport is 720 wide; target phones ~1080×2400), do not premultiply alpha, and keep text as a separate localization overlay when possible (or provide generous clear space for localized text). If an asset is intended to be recolored by logical colour, prefer neutral art + separate ink-mask layer over baking per-colour whole sprites.

## Current code-drawn placeholders and placement contract

- **“Better Call Frank” billboard** — final art `AssetArt.FRANK_BILLBOARD` drawn by `FrankArt.draw_billboard` in `BoardLayout.queue_billboard_rect(queue_rect)` beside the vault door; queue columns/tokens fill the whole queue panel behind it. Pointer hit rect stays `BoardView.frank_billboard_rect()`.
- **Vault door** — final art `AssetArt.VAULT_DOOR` drawn by `BoardView._draw_vault_door` in `BoardLayout.queue_vault_door_rect(queue_rect)` (hidden when solved), also used in the vault confirmation dialog.
- **Frank mascot portrait** — final art `AssetArt.FRANK_PORTRAIT`; shown on About, loading transition, Frank quip bubble, and win-card assisted badge; derived `assets/splash.png` / `assets/app-icon.png` are boot splash/app icon.
- **Godot icon** — `assets/godot-icon.png` shown on About; MIT + CC BY 4.0 attribution in Licenses.
- **CRT monitor** — final art `AssetArt.CRT_MONITOR` drawn by `CrtMonitorView` above the garage vehicle layer and `GarageFxView`; `BoardLayout.garage_monitor_source_rect`/`garage_screen_rect` cover-fit the cropped 780×670 art into `garage_rect` and map its translucent screen aperture into board space for vehicle clipping/scaling. Old code-drawn bezel/screen/LED/vent frame removed; `GarageFxView` still draws code-drawn scanlines/vignette/glass sheen (placeholder).
- **Board upper & center backgrounds** — final art `AssetArt.TERMINAL_INDOORS` covers the combined feed/waiting upper region (`_draw_upper_background`), and `AssetArt.BUS_PLATFORMS` covers the center `parking_rect` (`_draw_terminal_panel`) with a small separation gap. No rounded panel borders, no parking-box polygons/lane markings, no per-column queue guide boxes, no waiting-slot boxes; buses/tourists stand directly on the art.
- **Vehicles (all 5 types, all colours, arbitrary rotation)** — `VehicleView` top-down placeholder; core footprint proportions: car 170×75, minibus 210×85, coaster 250×95, long_bus 290×100, double_decker 330×110. Garage and terminal display scales are independent; terminal approach lane height targets widest bus width 110 +25% =137.5 logical px with platform zone unchanged. Final sprites need unambiguous front/rear cues.
- **Tourists** — `TokenArt.draw_tourist` / `draw_ink_shape`: neutral head/body/hair plus logical-colour ink shape; theme-aware ink colours/shapes in `src/themes/default_palette.gd`. Queue token diameter is 44 logical px; waiting-row tokens scale to slot height/width. Refill animation: queue front token flies into waiting slot, then source queue slides down one step; refills serialized per phase/cycle.
- **UI chrome/icons** — `OverlayView` (HUD icons, win/fail/settings/about/confirm/vault icons, result panel, star/restart icons), `level_select_view.gd` (star-only tier tabs, paging/cards/locks/vault emblem), `GarageFxView` (scanlines/vignette/reflection), `VehicleView` hint ring, `CrtMonitorView` wrapper remain code-drawn placeholders except integrated art above.
- **Themes** — Light (Pearled Ivory) and Dark (Bright Cobalt) palettes are implemented in `src/themes/default_palette.gd` with System/Light/Dark selection; they change colours/text, not gameplay or level data.
- **Import location:** derived/final imported graphics live under `assets/` with Godot `.import` sidecars; untouched originals remain in `art-src/` (excluded from exports).
