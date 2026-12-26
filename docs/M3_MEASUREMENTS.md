# Milestone 3 — hardening, measurements and pipeline decisions

Date: 2026-12-25. Engine: Godot 4.8-stable. Rules/format: `rulesVersion = 2`, `schemaVersion = 2` (frozen; gameplay rules unchanged from the Milestone 2 oriented-garage revision). Historical note: the two M3 levels measured here (`proto-example`, `prototype-01`) were removed from shipping in M4 finalization; measurements retained as the M3 record. M5 (2026-12-25) supersedes the two-row parking layout with the single-row 45° terminal, replaces placeholder scoring with `scoreVersion = 2` (`src/app/scoring.gd`), and expands the campaign (now 25 levels after post-M5 re-index; see [M5_MEASUREMENTS.md](M5_MEASUREMENTS.md)).

## 1. Save and settings

- Shared app persistence lives in `src/app/save_store.gd`: versioned JSON at `user://save.json` (`saveVersion = 1`), atomic `.tmp` + `.bak` replacement, backup fallback on corrupt main files, and clean-save fallback if both files are unreadable.
- Stored fields per level: `solved`, `solvedClean`, `vaulted`, `bestScore`, `bestCleanScore`, `bestHintedScore`, `rulesVersion`, `scoreVersion`, `updatedAt`. Clean and hinted bests are separate; winning from Vault clears `vaulted`; solved levels cannot be vaulted; a `rulesVersion` or `scoreVersion` change resets incomparable best fields.
- No mid-level state is stored. Free/save records contain no sync-field key; paid-only queue fields live only in the isolated paid module.
- Win flow saves through `ScorePlaceholder.SCORE_VERSION = 1` (temporary M2 placeholder formula; final scoring remains Milestone 5). The level screen loads the saved record and settings on startup.
- Icon-only settings placeholder: gear button on READY and MENU opens a modal with sound/music toggle icons and a close/back icon (zero prose). Opening settings pauses the hidden timer and closing resumes it; toggles persist immediately. Automated UI tests cover open/toggle/close/back, timer pause/resume, menu access and reload.

## 2. Frozen format, capacity table and content bands

- `schemaVersion = 2` / `rulesVersion = 2` frozen; no rule changes.
- `data/vehicle_types.json` frozen at provisional-trial capacities confirmed for the content pipeline: `car 4`, `minibus 8`, `coaster 12`, `long_bus 16`, `double_decker 24`. Any later capacity change requires re-validating all affected levels and updating their `contentHash`. Double-decker remains the top candidate class; content should verify readability/fun in M4/M5 playtests before heavy use.
- Frozen content bounds (`src/core/content_bounds.gd`, enforced by the validator by default; synthetic unit fixtures may pass `enforce_content_bounds: false`):
  - `waitingSlots`: 2–7 (existing tutorial/easy prototype levels use 3–4)
  - `parkingBays`: 4–7
  - Per-tier guidance (documented, not globally hard-rejected beyond the bounds above): tutorial W 2–4 / P 4–5; easy W 3–5 / P 4–5; medium W 3–6 / P 4–6; hard W 4–6 / P 5–7; expert W 4–7 / P 5–7.
- Pack manifests scaffolded at `data/packs/free.json` and `data/packs/paid.json`; `src/app/level_pack.gd` discovers manifests dynamically without any paid path string in shared code. Paid manifest is marked `paidOnly` and lists the current free levels so the paid pack is a superset.

## 3. Layout calibration

`BoardLayout` (`src/presentation/board_layout.gd`) is pure board math shared by `BoardView`, tests and `tools/layout_calibration.gd`. Parking uses two rows for `P >= 4` (`cols = ceil(P/2)`; P=4 → 2+2, P=5/6 → 3+2/3+3, P=7 → 4+3) so vehicles stay large on portrait phones. Phone logical sizes reflect the 720-wide expand viewport.

Measured (logical px; representative footprint aspects car 170×75, minibus 210×85, coaster 250×95, long_bus 290×100, double_decker 330×110):

| Aspect (logical) | Garage height | W=7 slot width | P=4 min vehicle short side | P=5/6 min short side | P=7 min short side | Dense 30-car grid displayed L×W |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| 9:16 (720×1280) | 438.0 | 84.2 | 79.8 | 63.4 | 44.2 | 94.7×41.8 |
| 9:19.5 (720×1560) | 559.6 | 82.6 | 97.7 | 61.0 | 41.9 | 106.4×46.9 |
| 9:20 (720×1600, 1080×2400 device) | 577.8 | 82.6 | 99.1 | 60.8 | 41.6 | 106.4×46.9 |
| 9:21 (720×1680) | 614.2 | 82.6 | 98.5 | 60.2 | 41.0 | 106.4×46.9 |

- Two-row parking keeps the worst-case P=7 double-decker aligned footprint above ~41 logical px on every tested aspect; car/other types are larger. All parking bays/slots/columns stay inside their panels without overlap; tests assert this for every phone aspect.
- Dense garage: an explicit 30-vehicle 1000×700 grid keeps >=41.8 logical px short side at 9:16 and >=46.9 on taller phones. Procedural placement probe (`tools/layout_calibration.gd`) placed 20 cars in 31 attempts (~764 ms) but exhausted 120 attempts (~4.75 s) for 30 cars at 170×75 in 1000×700. Dense 20–30-vehicle levels therefore need template/hand packing or generator parameter work in M4; the visual layer supports the density budget, and no hard vehicle ceiling beyond the 62-bit state mask was added.

## 4. Device performance and size

Device: shared `medium_phone_36` emulator, Android 16, `sdk_gphone64_x86_64`, 1080×2400 at 420 dpi, 2 GB configured RAM, OpenGL ES 3.1 Compatibility. This is an emulator on the host CPU, not a low/mid-range physical phone, so numbers are representative only; physical-phone QA remains outstanding.

Desktop headless solver benchmark (`tools/benchmark_solver.gd`):

| Level | Vehicles | Reachable states | Cold exact solve | Warm solve | Cold `is_winnable` | First legal action early-doom (cold cache) | Next winning action cold/warm |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `proto-example` | 4 | 5 | 0.680 ms | 0.308 ms | 0.080 ms | 0.100 ms | 0.097 / 0.007 ms |
| `prototype-01` | 6 | 85 | 13.306 ms | 6.177 ms | 0.197 ms | ~0.200 ms | 0.309 / 0.010 ms |

Emulator APK measurements (debug):

- Free debug APK: 27,596,111 bytes (~26.3 MiB); paid debug APK: 27,600,650 bytes (~26.3 MiB). With a disposable local test keystore (deleted after the run, never in the repo), free release APK: 26,014,576 bytes (~24.8 MiB) and paid release APK: 26,019,115 bytes (~24.8 MiB), both scanned clean/expected. These are prebuilt-template APKs. Post-M5 (2026-12-26) first Gradle AABs signed with the real Nextcloud release key at version `0.0.1` (version code `2` after the initial code-1 upload): with R8 minification (`gradle_build/minification=true`, D-055), free 31,795,695 bytes / paid 31,799,055 bytes (~30.3 MiB each), down from 33,066,879 / 33,070,175 bytes unminified; compressed DEX dropped from ~1.79 MB to ~250 KB, scans clean/expected, and the R8 mapping is embedded in each AAB and copied alongside.
- Cold start (force-stop then `am start -W`): free `TotalTime 737 ms`, Android fully drawn +2.871 s, Godot first scene `ready_ms=2511`; paid `TotalTime 952 ms`, fully drawn +3.315 s. Viewport reported 720×1600 (9:20).
- Frame timing with `--operator-perf-probe`: first 120-frame window 53.7 fps avg 18.61 ms, max 149.89 ms (startup/shader compile); all subsequent idle windows 60.0 fps avg/max 16.67 ms; during exited animations 56.2 fps avg 17.8 ms, max 61.24 ms. No script errors in logcat.
- Solver latency on emulator (same log marker): first legal dispatch `v0` 2,683 µs (2.68 ms, includes first early-doom cache fill), subsequent `v1` 366 µs. Auto-finish/early-doom remain comfortably under the 50 ms input-delay target for current levels.
- Animation timings unchanged from M2: dispatch exit ~180 ms + 40 ms gap + parking slide ~160 ms; departures ~130 ms; boarding ~60 ms; refill wait ~40 ms; long cascades speed up ×1.5 after 8 events and ×2 after 16 events; auto-finish overlapped exit 380 ms; blocked bump 80–350 ms + 140 ms return/shake; parking-full ~200 ms. These are intentionally short grey-box timings; final feel/audio tuning is M5.

## 5. Free/paid flavor first cut and artifact scan

- `tools/export_presets.template.cfg` + `tools/generate_export_presets.py` generate the ignored `export_presets.cfg` at build time (version name/code, optional perf probe args, release keystore credentials from git-ignored `keystore.properties` or environment overrides). No secrets are committed.
- Presets: `Android Debug` (legacy free alias), `Android Free Debug`, `Android Paid Debug`, `Android Free Release`, `Android Paid Release`, `Android Free AAB`, `Android Paid AAB`. Free package `eu.logophilia.operator`; paid package `eu.logophilia.operator.paid`.
- Free exclude list physically removes `src/paid/**`, `data/packs/paid.json`, `data/levels/paid/**`; both flavors exclude tests/tools/docs/IDE/build files.
- `tools/build_release.sh <android-free|android-paid> [debug|release|aab] [output]` exports and runs `tools/scan_artifact.py`; AAB builds use Gradle with R8 minification and copy `build/operator-<flavor>-release-mapping.txt` beside the artifact. `tools/ci_checks.sh` runs core/UI tests, level validation, free+paid PCK dry-run exports and both scans without Android templates; `.github/workflows/ci.yml` runs the same gate on pushes/PRs with Godot 4.8.
- Verified locally:
  - Free debug APK: 167 archive entries scanned, zero paid tokens; confirmed no `src/paid`, `tests/`, `tools/`, `docs/`, or `data/packs/paid.json`; only `data/packs/free.json` present.
  - Paid debug APK: paid paths/sentinels present and scan passed; both packages install side by side and launch (`package:eu.logophilia.operator`, `package:eu.logophilia.operator.paid`).
  - Free/paid dry-run PCK scans pass in `tools/ci_checks.sh`.
  - Signed release APKs (free and paid) also built with a temporary local test keystore via the same script and passed artifact scans; no keystore or password was committed. Post-M5 (2026-12-26): real upload key configured outside the repo (Nextcloud `Documents/keystores/operator-release.keystore` + password file via git-ignored `keystore.properties`) and signed free/paid AABs built/scanned via the new `aab` build kind (D-054).
- The paid-only module `src/paid/edition/paid_edition.gd` and port stub `src/paid/online/leaderboard_port_paid.gd` are placeholders with isolation sentinels/endpoint/ID placeholders; no leaderboard plugin or network code is wired into gameplay. Shared `src/app/leaderboard_port.gd` is a no-op stub with no endpoint/ID/command.

## 6. Leaderboard route spike (Play Games Services vs custom backend)

Desk/feasibility spike result (2026-12-25):

- Community plugin `godot-sdk-integrations/godot-play-game-services` latest release examined is v3.4.0 (Play Games Services SDK v2 21.0.0, Android API level 35 badge), documented/tested against Godot 4.5.x; the repository advertises Godot 4.3+ and requires a custom Gradle Android build, an `addons/GodotPlayGameServices` plugin, an Android export Game ID, a Play Console game project, and OAuth Android clients tied to the package name + SHA-1 of both debug and release signing keys. Godot 4.8 compatibility is not established, and Godot Foundation's April 2026 mobile update says core Google Play Games Services/Billing plugins are only beginning to be maintained by the Foundation.
- Environment block: no Play Console game/OAuth credentials, game ID, or release signing keystore are available here; the installed Godot export templates are prebuilt APK templates without the Android Gradle build template. A genuine signed-AAB Play Games compatibility run could therefore not be executed in this milestone; this is recorded as an external blocker rather than fabricated.
- **Decision (D-016 revised):** choose a **custom paid-only backend** for leaderboard score validation/entitlement later (Milestone 7/M6+), not Play Games Services as the primary route. Paid-only online transport stays behind the isolated `src/paid/online/` port; free builds ship only the no-op port stub and no endpoint/ID/sync fields. Do not add the Play Games plugin in M3/M4. If a signed-AAB Play Games spike is still desired later, it must be run with real Play Console credentials and a release keystore; current evidence favors the custom backend on compatibility and server-side validation grounds.

## 7. Early-doom / auto-finish strategy decision

- Keep the exact memoised solver on device (`Solver.is_winnable` with a shared per-level cache passed through `Core.apply_action`) for current and M4-sized levels, gated by measured solver latency/state counts; auto-finish is evaluated structurally before any solver call. No heuristics.
- Measured current worst cases are well under budget (0.2 ms per action warm/cold on desktop, 2.68 ms first action on emulator; 13.3 ms full cold offline solve for 85 states). M4 content generation will reject candidates whose cold solve exceeds the input-latency budget or whose search state space is too large; for larger 20–30-vehicle candidates, use the documented fallback path (worker thread during animation and/or offline precomputed losing-state/policy lookup) rather than shipping a heuristic. `next_winning_action` reuses the same cache and remains proven-winning.

## 8. Outstanding M3 / carry-forward items

- Physical-phone debug install/manual QA remains outstanding (only emulator `medium_phone_36` was exercised). The emulator is not a low/mid-range device benchmark.
- **Resolved 2026-12-26 (D-054):** release signing is configured outside the repo (Nextcloud `Documents/keystores/operator-release.keystore` + password file via git-ignored `keystore.properties`), Gradle AAB presets and `tools/build_release.sh <flavor> aab` are wired, and signed free/paid AABs are built and scanned. Remaining: Play Console upload/internal testing on a physical device. A signed-AAB Play Games compatibility test is no longer on the chosen custom-backend path (D-016).
- Dense 30-vehicle procedural layout generation needs template/tuned generator work in M4; visual density calibration is ready.
- Final scoring formula (`scoreVersion = 2`; the M3 placeholder used `scoreVersion = 1`) remains Milestone 5 implementation; local saves already store `scoreVersion` and clean/hinted bests separately.
