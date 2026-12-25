# AGENT.md — Operator session orientation

Read this first, then `README.md`, `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md` and `docs/IMPLEMENTATION_PLAN.md`. Milestone 4 is implemented: 18 verified levels across tutorial/easy/medium/hard, offline campaign generator/pipeline + recursive level/pack validator with tier budgets, icon-only level select with local solved/best display and Next Level flow, and the full Vault feature (buttons on READY/fail overlay, suction animation, vaulted save flag, Vault screen, solve-removal). Physical-phone Android QA, signed release AABs and human playtests are still pending; user will test on a physical device after M4. The signed-AAB Play Games spike is superseded by the chosen custom paid-only backend (see `docs/M3_MEASUREMENTS.md`). For implementation work, continue at Milestone 5 in the plan.

## What this project is

**Operator** (working title *Tour Operator*) is a portrait Android puzzle game built in **Godot 4.x / GDScript**: an exit-only Rush Hour-style garage, colour-matching vehicles and automatic boarding cascades. A PC/Steam release is a planned later target from the same source. The game is offline-first, deterministic, data-driven and solver-verified.

**Current status:** Milestone 4 implemented (on top of M3/M2; rules remain `rulesVersion = 2` / `schemaVersion = 2`, frozen, no gameplay rule changes). The repository has the pure deterministic core and exact solver, schemaVersion/rulesVersion 2 oriented arbitrary-angle level format and fixed-point geometry, procedural layout generator (`tools/layout_generator.gd`), the M4 campaign pipeline (`tools/level_pipeline.gd`, `tools/generate_levels.gd`, `tools/campaign_specs.json`), **18 verified levels** (3 tutorial, 5 easy, 5 medium, 5 hard; individually placed arbitrary-angle buses, 8–18 buses and 32–72 tourists with delayed auto-finish) with proofs/witnesses/hashes/metrics, and pack manifests `data/packs/free.json` (priority 0) / `paid.json` (priority 10, paid-only fields). Presentation: `project.godot` main scene is now `src/presentation/app_root.tscn` (`app_root.gd`), which switches between icon/number-only level select (`level_select_view.gd`: level numbers, tier pips, solved/lock/best-score, Vault icon + badge, Next Level flow) and the grey-box `LevelScreen` (queues, waiting row, two-row parking P>=4, clipped rotated garage camera viewport, animations/feedback/auto-finish/fail overlays/hidden timer/Back confirm, icon-only settings, Vault button on READY/fail overlay + suction animation). App layer: `src/app/save_store.gd` (`user://save.json` solved/vaulted/clean+hinted bests/settings, atomic write/backup), `level_catalog.gd` (active manifest via priority), `progression.gd` (derived unlocking, Vault hide/skip/solve-removal, next non-vaulted level), no-op `leaderboard_port.gd`; `src/paid/**` isolated placeholders excluded from free artifacts; `src/core/content_bounds.gd` freezes W 2–7, P 4–7 and per-tier reachable-state budgets; `tools/validate_levels.gd` recursively validates levels + pack manifests; build/flavor/artifact-scan tooling from M3 remains. Core/UI tests pass (incl. progression/pipeline and level-select/Next/Vault flows); free/paid APKs previously built/scanned and verified on shared `medium_phone_36` emulator. Physical-phone QA (planned after M4), signed release AABs and human playtests remain outstanding. Next: Milestone 5 (Call Frank, final scoring, art/audio/content polish).

## Authority order

1. **The user's current request** — highest authority; it outranks this file and the docs. If it contradicts the rules or plan, update the docs before/with implementation.
2. **Code and tests** once they exist — ground truth for current behaviour. Trust them over stale prose and fix the prose.
3. **The docs** — `README.md`, `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md`, `docs/IMPLEMENTATION_PLAN.md`. They record decisions, rationale and open tuning items.

If a decision is changed after levels/code exist, bump `rulesVersion`, re-solve and re-verify all levels, and update the docs. Before code exists, the docs are the working specification.

## Non-negotiables

- **Single rules core:** `src/core/` is pure deterministic GDScript with no scene-tree nodes, time, floats or randomness. Game, solver, validator, tests and CI all use the same rules implementation. Presentation renders `GameState`/events and never computes legality, boarding, outcomes or solvability.
- **Rules version 2 (current frozen spec; v1 superseded):** the oriented-garage revision (arbitrary angles 0–359°, forward-only movement, fixed-point geometry, schemaVersion 2) bumped `rulesVersion` to 2 and re-solved/re-verified every level. Any further rule change bumps `rulesVersion` and requires re-solving/re-verifying every level. Shipped levels are immutable; gameplay edits create a new `contentHash`/level id. No runtime level generation; procedural generation is offline tooling only.
- **No undo, recall, boosters, cheats, special delivery vehicles or decoy vehicles.** Unlimited Restart is always allowed. No mid-level save; Back opens a confirm and forfeits; process death loses an unfinished run.
- **Counts/win:** `sum(vehicle capacities) = total tourists`; per colour, vehicle seats = tourists. Win = all vehicles departed (clean play). Initial levels must **not** already satisfy auto-finish.
- **Boarding priority:** eligible parked vehicle = free seat + matching-colour waiting tourist. Pick fewest remaining seats; tie → oldest parked. Board one tourist, refill that slot immediately from the feed, depart immediately when full, re-scan from scratch. Newly arrived vehicle gets no batch shortcut.
- **Feed:** queues + cyclic preferred `feedPattern`; if preferred queue is empty, scan queues in cyclic index order to the next non-empty one. Initial waiting row = first `W` feed tourists.
- **Exit-only oriented garage:** the garage is a separate camera-viewport location from waiting/parking, with no grid. Each vehicle has an oriented rectangular footprint (`pose {x,y,angle,length,width}`, integer angles 0–359°, 0° = screen right, clockwise positive) and moves only forward along its facing angle. Its forward corridor is the swept footprint to the garage boundary; `exitPaths` is a flat list of every remaining blocker whose footprint intersects that sweep (arbitrary blocker count). Unblocked iff corridor clear. Removing vehicles only clears corridors; validator proves the **peeling invariant** (blocker graph acyclic / every non-empty subset has an unblocked vehicle). Dispatched vehicles drive out of the clipped garage camera viewport and reappear from a fixed side (right) into parking; route between is not shown. Blocked vehicles move forward to exact contact with the nearest blocker and return while it shakes.
- **Loss/auto-finish:** after a cascade check in order: win → auto-finish trigger → immediate deadlock → exact solver early-doom. **Auto-finish** = non-empty garage, every remaining garage vehicle unblocked, free bays ≥ garage vehicle count → timer stops at trigger; auto-dispatch all remaining (overlapped) and cascade to win; animation time excluded from score. **Immediate loss** = no legal dispatch and not won. **Early doom** = legal moves remain but exact solver proves no win. Losses: let cascade finish, show compact fail overlay over the **upper** screen, keep waiting row/parking/garage visible and frozen, **never auto-reset**; Restart/Back only.
- **Timer:** hidden during play; starts on first legal dispatch; pauses in background/back-confirm; stops on win, loss or auto-finish trigger.
- **Block feedback:** blocked tap → vehicle moves forward along its facing angle to exact contact with the nearest blocker and returns; blocker shakes. Parking-full tap gets a distinct cue. Both presentation-only; no state/timer change. Every bus always shows a forward direction arrow/chevron; unblocked buses additionally get a white outer outline and brighter chevron (never hue alone).
- **Text/localization:** in-play UI is icon/number-driven (no instructions/labels). **Only exception:** Call Frank's short localized angry-face quips. Store/legal/platform text is outside gameplay.
- **Vault (skip/archive) — definitely included:** large bank-vault-door icon on level screen (READY) and fail overlay. Tap → comic animation of all tourists being sucked into the vault; run abandoned, no score/win/solved/leaderboard/earning entry. Level gets `vaulted=true`, is never offered automatically again and is skipped for progression/unlocking; lives in the **Vault** screen for later play. Winning from Vault marks it solved and removes it from Vault. No core rule/solver changes. See plan §4.9, §6.5.
- **Call Frank (hint) — included, score-penalised:** button while READY; solver's `next_winning_action(state)` returns one legal winning dispatch from the current state. Angry Frank face pops up with a rotating short localized quip (e.g. “I'm busy”, “You again”, “Did your operator license expire?”) and the exact garage bus is highlighted (glow/outline/vibration). Player still taps it; no auto-play. If no winning move exists, no highlight and **no charge** (early-doom overlay applies). Every successful call marks the run hinted and applies a linear score penalty of 10% of the calculated clean level score (floored, e.g. 7356 → 735 per hint; cumulative floor 0); clean scores always rank above hinted; clean/hinted bests stored separately. Available in both editions. See plan §4.10.1, §6.6, §9.2.
- **Clearing / wildcard courier — deferred, not v1:** removing waiting tourists breaks seat counts under the current win condition. If ever adopted it requires a new `rulesVersion` changing the win condition to “all tourists are in buses”, solver/witness/solution-count/auto-finish updates, and an explicit courier removal/refill rule; it still needs exact doom checks because buses only depart when full. See plan §4.10.2 / D-027.
- **Themes/ink:** logical colour IDs are theme-independent. Neutral tourist/vehicle art + ink masks (tint only ink layers via modulate/shader/palette tokens; never tint skin/hair). Full themes are post-v1: colour-blind/symbol-only accessibility first, then C64-style 16-colour pixel, ZX Spectrum-style 8-colour + bright, ASCII/Hack-style; tourist expressions also post-v1.
- **Editions:** Free = fully playable complete base game; Paid = one-time purchase, many more levels + later paid-only leaderboards. Both build from one source with **compile-time isolation**: free export physically omits `src/paid/**`, paid packs (`data/packs/paid.json`, future `data/levels/paid/**`), Play Games/Steam plugins, IDs, URLs and sync fields; `tools/scan_artifact.py`/`tools/ci_checks.sh` scan free artifacts. Free package `eu.logophilia.operator`, paid `eu.logophilia.operator.paid`; no leaderboard plugin added in M3; chosen leaderboard route is a custom server-validated paid-only backend (D-016), not Play Games. No ads, consumables, boosters or subscriptions. Real leaderboard integrity/entitlement checks are server-side later.
- **Vehicles:** frozen M3 trial table car 4, minibus 8, coaster 12, long bus 16, double-decker 24 seats (`data/vehicle_types.json`; any change re-validates levels/contentHash, double-decker readability to be confirmed in M4/M5 playtests); frozen content bands W 2–7, P 4–7; no school buses. Vehicle counts start small and may reach 20–30 on later hard levels, gated by solver latency/state counts, screen density and fun measurements.
- **Platform:** Android phones portrait first; PC/Steam later via Godot desktop exports + GodotSteam (Windows/Linux first, Steam Deck-friendly); keep platform SDKs behind service ports and out of core.
- **Hint/demo solver limits:** exact solver is required for early doom and Frank hints. `next_winning_action` must return a proven winning move or null. Large levels using precomputed losing-state-only lookup need extra policy/precompute for hints or must handle hint unavailability; never show an unproven hint.

## Repo map and current gaps

```text
README.md                     project summary + key decisions
AGENT.md / AGENTS.md          this orientation (AGENTS.md is a pointer for tool discovery)
project.godot                 Godot 4.8 project skeleton, main scene, portrait/stretch settings
docs/GAME_RULES.md            rules v2 + meta features (Vault, Frank, deferred courier)
docs/LEVEL_FORMAT.md          v2 schema/example/validation (oriented poses, forward corridors, peeling, contentHash, packs)
docs/IMPLEMENTATION_PLAN.md   plan v1.2 + M3/M4 decisions/record: architecture, UX, editions, themes, Steam, milestones, risks
docs/M4_MEASUREMENTS.md       M4 pipeline/Vault/scale-probe measurements, budgets/ceilings and hint-policy feasibility
docs/M4_DIFFICULTY_REPORT.md  M4 level difficulty table/summary and curation review
docs/M3_MEASUREMENTS.md       M3 save/layout/device/build-isolation measurements + leaderboard spike/decision
data/vehicle_types.json       frozen vehicle type capacity table (car 4, minibus 8, coaster 12, long_bus 16, double_decker 24)
data/levels/                  18 verified campaign levels: tutorial-01..03, easy-01..05, medium-01..05, hard-01..05
data/packs/                   free.json (priority 0) / paid.json (priority 10; excluded from free artifacts)
src/core/                     pure deterministic rules/solver/validator/oriented fixed-point geometry/trig table/feed/content_bounds (no nodes, time, floats or randomness)
src/app/                      SaveStore, level_catalog/level_pack, progression, timer, placeholder score, no-op leaderboard port
src/paid/                     paid-only placeholders (edition metadata + online port sentinel); physically excluded from free exports
src/presentation/             app_root main scene, level_select_view (level select + Vault), level_screen, board_layout math, board/vehicle/overlay/token drawing, UI state
src/themes/                   default grey-box palette/ink colour+shape tokens
tests/                        core runner + UI flow runner (`run_ui_tests.gd`) + unit/scenario/oracle/property/timer/save/calibration/progression/pipeline tests
tools/                        validator (recursive levels+packs), solver/benchmark, campaign pipeline/generate_levels, difficulty/scale reports, layout generator/calibration, witness replay, proof updater, preset generator, build_release.sh, scan_artifact.py, ci_checks.sh
```

- Not yet implemented: Call Frank hint UI/quips + final scoring (M5), final art/audio/themes, larger 20–30 vehicle content + fallback packaging, paid online backend, signed release AABs. M4 level select/progression/Vault and 20-level campaign are in place.
- Remote: <https://github.com/SimStim/Operator> (`main`).
- Open tuning/open decisions: scoring formula finalized in D-015 (base 1000 + round(1000*losing/winning), 10%-capped timer deduction, linear 10% hint penalty per call); leaderboard backend resolved in D-016 (custom backend preferred, Play Games plugin not added), signed-AAB Play Games spike blocked/outstanding; physical-phone QA outstanding.
- Do not resurrect abandoned ideas without a decision: Joker tourist, in-garage wildcard bus, call-in clearing courier (deferred, D-027).
- Milestone 1 format clarifications (now superseded by schemaVersion 2 oriented format except `garage` dimensions, `contentHash` principle and `vehicle_types.json`): levels require top-level `garage: {width, height}` for bounds; schema v2 uses per-vehicle `pose {x,y,angle,length,width}` and flat `exitPaths` rather than v1 `layout`/`exitDirections`/nested blocker arrays. Vehicle IDs are unique non-empty strings; level IDs are lowercase kebab-case.
- Milestone 2 notes: `Core.clear_corridor`, `Core.rejection_reason`, `Core.is_parking_full`, `Core.blocked_feedback` are read-only presentation/debug queries; `src/app/score_placeholder.gd` is a temporary win-panel placeholder (final scoring is Milestone 5; `SCORE_VERSION = 1`); UI state machine lives in `src/presentation/ui_state.gd`; presentation tests run headless via `tests/run_ui_tests.gd`.
- Milestone 3 notes: `SaveStore.load_save()`/`save()`/`record_win()`/`set_vaulted()`/`set_setting()`; level screen loads/saves via injectable `save_path`/`save_store_override` (tests use temp paths); settings mode pauses/resumes hidden timer. `ContentBounds` enforces W 2–7 / P 4–7 by default in `LevelValidator` (synthetic tests pass `"enforce_content_bounds": false`). `BoardLayout` is pure math; parking uses 2 rows for P>=4. `export_presets.cfg` is generated/ignored from `tools/export_presets.template.cfg`; never commit secrets. `src/paid/**` and `data/packs/paid.json` must stay out of free artifacts; run `tools/ci_checks.sh` before release/build changes. Paid artifact sentinels/endpoint/ID placeholders live in the paid manifest/isolated code for scanning only; no network/plugin code is wired in.
- Milestone 4 notes: `AppRoot` (`src/presentation/app_root.tscn`, main scene) owns shared `SaveStore` + `LevelCatalog` + `Progression` and switches level select ↔ level screen ↔ Vault screen. `LevelCatalog` picks the highest-priority pack manifest present (free artifacts only ship `free.json`; paid adds `paid.json`). Progression derives unlock from prior `solved OR vaulted`; main list hides vaulted levels; `next_after` skips vaulted; winning from Vault clears `vaulted` and marks solved; solved levels cannot be vaulted. `LevelScreen` emits `run_finished`, `next_level_requested`, `level_vaulted`, `level_select_requested`; app root wires Next Level after wins. Vault mode `UI.VAULTING` is input-locked; Vault ignored during RESOLVING/AUTO_FINISHING and on solved levels. Campaign levels are generated/verified via `tools/generate_levels.gd` from `tools/campaign_specs.json` (per-bus random placement via `LayoutGenerator` + quality gates in `level_pipeline.gd`; no lanes/chain grouping); existing shipped levels are immutable—add new IDs for content changes. `tools/validate_levels.gd` recursively validates `data/levels/**` + pack manifests; budgets in `ContentBounds.TIER_MAX_REACHABLE_STATES` (500/3000/12000/40000/60000). Scale ceilings/hint feasibility in `docs/M4_MEASUREMENTS.md`; 20–30 vehicles need fallback packaging before shipping.
- Oriented-garage revision (rulesVersion 2 / schemaVersion 2, 2026-12-25): `docs/LEVEL_FORMAT.md` and `docs/GAME_RULES.md` define pose `{x,y,angle,length,width}`, flat per-vehicle `exitPaths`, forward swept-corridor blockers, exact fixed-point integer geometry/trig table, and `tools/layout_generator.gd` procedural placement. The original two laned prototype levels were removed in M4 finalization; test-only fixtures live under `tests/fixtures/`. `VehicleView`/`BoardView` use a clipped `_garage_layer` camera viewport; parking vehicles live in `_parking_layer` and reappear from screen right.

## Working agreements

- Prefer small, typed, testable GDScript. Run headless Godot tests/validator/solver; keep CLI/test commands documented here when created.
- Update docs when behaviour/decisions change; keep `GAME_RULES.md`, `LEVEL_FORMAT.md` and `IMPLEMENTATION_PLAN.md` consistent. If the user changes a rule, bump `rulesVersion` and update validation/tests.
- Never commit `.idea/`, `build/`, keystores, API keys, tokens or signing secrets. Never commit `export_presets.cfg` if it contains keystore passwords; inject secrets at build time.
- Before release/build changes, verify the free-artifact scan and level verification in CI (see plan §4.7, §12).
- Keep the Icon/number-only UI rule: no prose except Frank's localized quips; add new UI strings only when explicitly agreed.

## Headless commands (Godot 4.8)

Set `GODOT` to a Godot 4.8-stable binary (Godot is pinned via `project.godot` `config/features`). Run from the repository root:

```sh
# Core test suite (feed, corridors/peeling, rules, solver oracle, validator, property/fuzz, timer)
"$GODOT" --headless --path . --script res://tests/run_tests.gd

# Presentation/UI flow tests (state machine, input lock, feedback, auto-finish, fail overlays, timer, Back confirm, 100 random taps)
"$GODOT" --headless --path . --script res://tests/run_ui_tests.gd

# Run the desktop level screen windowed
"$GODOT" --path .

# Validate every data/levels/**/*.json recursively + pack manifests (structural + geometry + peeling + hash + proof replay + exact solver + tier budgets)
"$GODOT" --headless --path . --script res://tools/validate_levels.gd
"$GODOT" --headless --path . --script res://tools/validate_levels.gd -- data/levels/tutorial-01.json

# Solve a level / print contentHash + solver proof + metrics + next winning action + timing
"$GODOT" --headless --path . --script res://tools/solve_level.gd -- data/levels/easy-01.json

# Replay a stored witness through runtime Core.apply_action (auto-finish/early-doom shortcuts disabled)
"$GODOT" --headless --path . --script res://tools/replay_witness.gd -- data/levels/easy-01.json

# Recompute contentHash + solver block and write them back (does not edit gameplay fields)
"$GODOT" --headless --path . --script res://tools/update_level_proof.gd -- data/levels/tutorial-01.json

# Procedural oriented layout (template level JSON with pose.length/width -> generated poses/exitPaths)
"$GODOT" --headless --path . --script res://tools/generate_level_layout.gd -- input.json output.json 1 300
# Static helper API: res://tools/layout_generator.gd -> generate_poses() / generate_for_level_data()

# Milestone 3 measurement/calibration tools
"$GODOT" --headless --path . --script res://tools/benchmark_solver.gd
"$GODOT" --headless --path . --script res://tools/layout_calibration.gd

# Generate ignored export_presets.cfg from tools/export_presets.template.cfg
# (version/keystore/perf args are injected from env at build time)
python3 tools/generate_export_presets.py

# Build a flavor and run the isolation scan (Android templates required for APKs)
# Flavor: android-free | android-paid; kind: debug | release; output optional
GODOT="$GODOT" tools/build_release.sh android-free debug build/operator-free-debug.apk
GODOT="$GODOT" tools/build_release.sh android-paid debug build/operator-paid-debug.apk

# Scan any exported APK/AAB/PCK/directory (free rejects paid tokens; paid requires them)
python3 tools/scan_artifact.py build/operator-free-debug.apk --edition free
python3 tools/scan_artifact.py build/operator-paid-debug.apk --edition paid

# Full local/CI gate (tests + validator + free/paid PCK dry-run exports + scans; no Android templates needed)
GODOT="$GODOT" tools/ci_checks.sh

# Legacy free Android debug preset (equal to Android Free Debug, same output path)
"$GODOT" --headless --path . --export-debug "Android Debug" build/operator-debug.apk
```

Release builds require injecting `OPERATOR_KEYSTORE_RELEASE`, `OPERATOR_KEYSTORE_RELEASE_USER`, `OPERATOR_KEYSTORE_RELEASE_PASSWORD` (and optional `OPERATOR_VERSION_CODE`/`OPERATOR_VERSION_NAME`, `OPERATOR_PERF_EXTRA_ARGS`) into the environment; secrets never enter the repo. Debug exports use Godot's debug signing. Add `OPERATOR_PERF_EXTRA_ARGS="--operator-perf-probe"` when generating presets for a diagnostic debug build to log `OPERATOR_PERF ready_ms/frames/action` markers to logcat (no gameplay effect).

Core API: `src/core/core.gd` is the runtime facade (`apply_action`, `auto_finish`, `blocked_feedback`, `clear_corridor`, `rejection_reason`, `evaluate_outcome`, `can_auto_finish`, `legal_actions`); `src/core/rules.gd` holds the pure transitions and canonical key; `src/core/solver.gd` exposes exact `is_winnable`, `solve`, `witness`, `next_winning_action`, `count_solutions` and `collect_metrics` (static, optional shared cache via `Solver.new_cache()`; pass `{"solver_cache": cache}` to `Core.apply_action` for runtime early-doom/Frank reuse). `Core.apply_action` options `{auto_finish:false, early_doom:false}` are used for witness replay. Presentation binds to `Core` only (plus data classes); it never imports rules logic.

## Android emulator and SDK (shared with the user)

The emulator is **shared with the user** and may contain other apps' data. Do not wipe data, do not uninstall other apps, do not run tests that clear shared AVD state. Check first; if an emulator is already running, use it and do not start another.

Paths (not all on default `PATH`):

- adb: `~/Android/Sdk/platform-tools/adb`
- emulator: `~/Android/Sdk/emulator/emulator`
- Android SDK root: `~/Android/Sdk`
- JDK bundled with Android Studio: `~/Android/studio/jbr` (system `java` exists, but no system compiler assumptions; verify per Godot export setup)
- Working AVD for Operator: **`medium_phone_36`** (API 36). `medium_phone_29` is seeded with Embers app data and is for Embers/compat checks; `medium_phone` is older; **Android 37 images crash on this machine** — do not use them.
- AVD files: `~/.android/avd/`.
- Local Android export setup added during Milestone 2: Godot 4.8 export templates are installed under `~/.local/share/godot/export_templates/4.8.stable/` (android debug/release APKs + version.txt); SDK has `platforms/android-36` and `build-tools/36.1.0`; `export_presets.cfg` is local/ignored and is now generated from `tools/export_presets.template.cfg` by `tools/generate_export_presets.py` (free package `eu.logophilia.operator`, paid `eu.logophilia.operator.paid`; presets Android Debug/Free Debug/Paid Debug/Free Release/Paid Release). M3 free/paid debug APKs are `build/operator-free-debug.apk` and `build/operator-paid-debug.apk`; both packages are currently installed side by side on `medium_phone_36` (emulator left running). Device measured as Android 16 / `sdk_gphone64_x86_64` / 1080×2400 420 dpi (Godot logical viewport 720×1600).

Check whether it is already running (expected device: `emulator-5554`):

```sh
export PATH="$HOME/Android/Sdk/platform-tools:$HOME/Android/Sdk/emulator:$PATH"
adb devices
pgrep -af qemu-system-x86_64 || true
```

If **no emulator is running**, start `medium_phone_36` in **GUI mode, detached** (do not add `-no-window`; do not use `-wipe-data`), then wait for boot:

```sh
mkdir -p /tmp/opencode
DISPLAY=:0 WAYLAND_DISPLAY=wayland-1 nohup setsid \
  "$HOME/Android/Sdk/emulator/emulator" -avd medium_phone_36 -gpu auto \
  >/tmp/opencode/emulator-gui.log 2>&1 < /dev/null &

adb wait-for-device
adb shell getprop sys.boot_completed    # wait until it prints 1
```

- A plain foreground/background start owned by a timed-out tool command gets killed when that timeout expires; `nohup setsid ... &` keeps the GUI emulator alive until manual shutdown.
- Use `adb -s emulator-5554 ...` whenever multiple devices are attached.
- Install Operator debug APKs with `adb -s emulator-5554 install -r <path-to-apk>` once a build exists; free (`eu.logophilia.operator`) and paid (`eu.logophilia.operator.paid`) coexist with each other and other apps. If installing fails with a signature mismatch for the same package, resolve explicitly with the user rather than uninstalling data silently.
- Launch/cold-start/perf workflow:
  ```sh
  adb -s emulator-5554 shell am force-stop eu.logophilia.operator
  adb -s emulator-5554 logcat -c
  adb -s emulator-5554 shell am start -W -n eu.logophilia.operator/com.godot.game.GodotAppLauncher
  sleep 5
  adb -s emulator-5554 logcat -d | grep OPERATOR_PERF
  ```
  (Use `eu.logophilia.operator.paid` for the paid package; build the free diagnostic APK with `OPERATOR_PERF_EXTRA_ARGS="--operator-perf-probe"` before exporting to enable the markers.)
- Leave the emulator running when done. Shut it down only if necessary by closing its window or `adb -s emulator-5554 emu kill`.
- If boot does not complete, check `/tmp/opencode/emulator-gui.log` and `pgrep -af qemu-system-x86_64`; do not relaunch a live instance.
