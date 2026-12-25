# Operator — Graphics asset handoff (M5 final graphics: UNFINISHED)

**Status (M5):** all final graphics assets are **unfinished / pending offline art**. Everything currently rendered by code (`VehicleView`, `FrankArt`, `TokenArt`, `BoardView`, `GarageFxView`, `OverlayView`, `level_select_view`) is temporary programmatic placeholder art, not final art. Gameplay/logic does not depend on the placeholder style. The user will produce final assets offline and provide files plus placement notes.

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

- **“Better Call Frank” billboard** — `src/presentation/frank_art.gd` (`draw_billboard`, `draw_bunny_billboard`), placed by `BoardLayout.queue_billboard_rect(queue_rect)` in the upper queue panel, with queues/tourists starting below in `BoardLayout.queue_tokens_rect`. Billboard logical size is ~76% of queue width by ~54–86 px tall (roughly 6–7.8:1 aspect depending on phone height). Suggested final asset: text-free or with text space at left ~65% and bunny art at right ~30%, plus optional posts/frame; pointer hit rect stays `BoardView.frank_billboard_rect()`. Localized headline currently comes from `data/i18n/frank_quips.json` (`billboard`).
- **Frank/bunny quip face, assisted badge, hint-penalty row icon** — `FrankArt.draw_bunny_face` (original human-sized anthropomorphic bunny-in-a-suit concept, not a copy of Donnie Darko's Frank). Used in `OverlayView` quip bubble, win panel assisted badge and hint-penalty row.
- **Vehicles (all 5 types, all colours, arbitrary rotation)** — `VehicleView` top-down placeholder; core footprint proportions: car 170×75, minibus 210×85, coaster 250×95, long_bus 290×100, double_decker 330×110. Two independent display scales: garage CRT camera view (clipped) and 45° terminal platform (at 225° heading). Final top-down sprites need unambiguous front/rear cues (front windshield/mirrors/headlights vs rear engine deck louvres/exhaust/tail lights).
- **Tourists** — `TokenArt.draw_tourist` / `draw_ink_shape`: neutral head/body/hair plus logical-colour ink shape; table of colour shapes/inks in `src/themes/default_palette.gd`. Final art should keep skin/hair neutral (tint ink masks only).
- **Board/terminal/CRT/UI chrome** — `BoardView` (panels, 45° terminal platforms, lane, CRT bezel), `GarageFxView` (scanlines/vignette/reflection), `OverlayView` (HUD icons, win/fail/settings/confirm/vault icons, result panel), `level_select_view.gd` (cards, locks, vault door, demo/vault header), `VehicleView` hint ring. All currently code-drawn placeholders.
- **Suggested import location:** once assets are supplied, e.g. `data/assets/` or `assets/` (to be finalized on handoff); no binary graphics assets exist yet in M5.
