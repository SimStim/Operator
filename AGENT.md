# AGENT.md — Operator session orientation

Read this first, then `README.md`, `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md` and `docs/IMPLEMENTATION_PLAN.md`. Milestone 5 code/behavior and the post-M5 wrap-up (2026-12-26) are implemented; final graphics integrated: Frank billboard, mascot portrait, vault-door art and official Godot press-kit icon (CC BY 4.0), while remaining code-drawn placeholders stay pending offline art (see `docs/ASSET_HANDOFF.md`). Implemented: Call Frank billboard/quips/highlight/scoring, `scoreVersion = 2` with word-labelled Target/Timer/Frank result rows, 2D directional vehicle art, CRT garage, single-row 45° terminal (widened lane 137.5, unchanged platforms, compact waiting row, full-height double-size feed queues), procedural audio, solver-driven demo (highlighted one-at-a-time moves, no score screen, auto-resolve bypassed in demo), loading transition, persistent evenly spaced top bar (Vault/Levels/Restart/About/Settings), backdrop-closable modals, About with official Godot icon + scrollable MIT/icon license, 25 verified levels `level-0001..0025` balanced 5-per-tier into Common/Uncommon/Rare/Epic/Legendary with tier-tab explorer, paging, per-tier unlock, visible non-selectable vaulted cards and persistent vault badge, two-row waiting slots above 14 (W 2–30; template specs use overlapping tier ranges spanning 10–30), PHP create/index scripts, and updated animation pacing (boarding/refill slower, buses faster, auto-resolution 3×). Physical-phone Android QA, signed release AABs, human playtests and broader 50–100+ curated level expansion / 20–30-vehicle fallback packaging are pending. Next milestone is Milestone 6 in the plan.

## What this project is

**Operator** (working title *Tour Operator*) is a portrait Android puzzle game built in **Godot 4.x / GDScript**: an exit-only Rush Hour-style garage, colour-matching vehicles and automatic boarding cascades. A PC/Steam release is a planned later target from the same source. The game is offline-first, deterministic, data-driven and solver-verified.

**Current status:** Milestone 5 code/behavior + post-M5 wrap-up (2026-12-26) implemented (`rulesVersion = 2` / `schemaVersion = 2`; final scoring `scoreVersion = 2`). Core: pure deterministic rules/solver/validator/geometry/feed; oriented arbitrary-angle v2 format; boarding sweep cycles and parallel presentation workflow; exact solver proofs/witnesses/metrics for **25 verified levels** named `level-0001.json`…`level-0025.json` (5 each: Common/Uncommon/Rare/Epic/Legendary) with pack manifests `data/packs/free.json` / `paid.json`, pipeline `tools/generate_levels.gd`/`level_pipeline.gd`, PHP `tools/create_levels.php` (solver-checked unique level creation) and `tools/index_levels.php` (baseScore quantile re-index/redistribution + manifests/specs update). Content bounds: W 2–30, P 4–7, capacities 4/8/12/16/24; template specs use overlapping per-tier waiting-slot ranges across 10–30 (`common` 10–14, `uncommon` 12–18, `rare` 16–22, `epic` 20–26, `legendary` 24–30) sampled deterministically per seed. Presentation: `app_root.gd` switching loading transition (`loading_view.gd`, Frank “Let's get you set up!”) → level screen/explorer/Vault; tiered paged level explorer (`level_select_view.gd`) with ARPG-coloured cards (tourist/bus counts, solved+score, lock/vault emblems), vaulted levels visible but non-selectable, per-tier unlock (first level each tier always playable), no on-screen Back, evenly spaced top bar Vault / Levels / Restart(level only) / About / Settings with persistent vault count badge whenever >0; board has full-height feed queues behind billboard with 44px tourist tokens, compact 5.5%-height waiting row (two-row layout for W>14 inside same height), single-row 45° terminal with lane height 110×1.25=137.5 logical px and unchanged platform zone; board vault-door triggers suction → vaulted → auto-loads next level, hidden on solved; backdrop tap closes all modals; About shows “Made with Godot” + official Godot icon + scrollable MIT/CC BY license; score card rows Target/Timer/Frank, real Frank portrait in quip/assisted badge/loading, Next Level labelled; demo auto-play highlights each witness bus and leaves one at a time, no score screen, restarts on idle; animation pacing boarding 0.72s, refill 0.48s, bus timings halved, auto-resolution 3×. All tests pass: core 6,281 checks; UI 7,152 checks; validator 25/25 + packs; PHP scripts lint clean. Physical-phone QA, signed release AABs, human playtests and broader 50–100+ content remain outstanding; next Milestone 6.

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
- **Timer:** hidden during play; starts on first legal dispatch; pauses in background/back-confirm/settings; stops on win, loss or auto-finish trigger. Leave/Vault confirmations are only shown while a run is active (timer running / unresolved cascade); before first dispatch and after a resolved run, Vault/Levels/Back exit directly.
- **Block feedback & direction:** blocked tap → vehicle moves forward along its facing angle to exact contact with the nearest blocker and returns; blocker shakes. Parking-full tap gets a distinct cue. Both presentation-only; no state/timer change. **No chevrons and no persistent blocked/unblocked markers** (M5 decision): players discover blocks by bumper-car experimentation; forward direction is read from top-down vehicle design cues (big dark front windshield/glass, mirrors, headlights, destination board; rear engine deck louvres, exhaust stub, tail lights) for all five vehicle types. Call Frank's pulsing hint ring is temporary and only after a successful hint call, not a state marker. (Unblocked markers/chevrons were presentation-only; rules/solver/levels unchanged.)
- **Text/localization:** icon/number-driven layout remains the default, but short English text is allowed for clarity (e.g. Vault forfeit warning, confirm/close/settings labels); UI text is English-only for the first release, with broader internationalization deferred. Frank's billboard/quips still load from the localized `data/i18n/frank_quips.json` table. Store/legal/platform text is outside gameplay.
- **Vault (skip/archive) — definitely included:** large bank-vault-door icon on level screen (READY) and fail overlay. Tap → comic animation of all tourists being sucked into the vault; run abandoned, no score/win/solved/leaderboard/earning entry. Level gets `vaulted=true`, is never offered automatically again and is skipped for progression/unlocking; lives in the **Vault** screen for later play. Winning from Vault marks it solved and removes it from Vault. No core rule/solver changes. See plan §4.9, §6.5.
- **Call Frank (hint) — included, score-penalised:** billed via an interactive **“Better Call Frank” roadside billboard** in the upper queue area (original human-sized anthropomorphic bunny-in-a-suit ad, not a copy of any character; star + “-10%” cost cue; no top HUD button). Tap while READY → solver's `next_winning_action(state)` returns one legal winning dispatch from the current state. Angry bunny Frank face pops up with a rotating short localized quip (e.g. “I'm busy”, “You again”, “Did your operator license expire?”) and the exact garage bus is highlighted (pulsing ring/vibration). Player still taps it; no auto-play. If no winning move exists, no highlight and **no charge** (early-doom overlay applies). Every successful call marks the run hinted and applies a linear score penalty of 10% of the calculated clean level score (floored, e.g. 7356 → 735 per hint; cumulative floor 0); clean scores always rank above hinted; clean/hinted bests stored separately. Available in both editions. See plan §4.10.1, §6.6, §9.2.
- **Clearing / wildcard courier — deferred, not v1:** removing waiting tourists breaks seat counts under the current win condition. If ever adopted it requires a new `rulesVersion` changing the win condition to “all tourists are in buses”, solver/witness/solution-count/auto-finish updates, and an explicit courier removal/refill rule; it still needs exact doom checks because buses only depart when full. See plan §4.10.2 / D-027.
- **Themes/ink:** logical colour IDs are theme-independent. Neutral tourist/vehicle art + ink masks (tint only ink layers via modulate/shader/palette tokens; never tint skin/hair). Full themes are post-v1: colour-blind/symbol-only accessibility first, then C64-style 16-colour pixel, ZX Spectrum-style 8-colour + bright, ASCII/Hack-style; tourist expressions also post-v1.
- **Editions:** Free = fully playable complete base game; Paid = one-time purchase, many more levels + later paid-only leaderboards. Both build from one source with **compile-time isolation**: free export physically omits `src/paid/**`, paid packs (`data/packs/paid.json`, future `data/levels/paid/**`), Play Games/Steam plugins, IDs, URLs and sync fields; `tools/scan_artifact.py`/`tools/ci_checks.sh` scan free artifacts. Free package `eu.logophilia.operator`, paid `eu.logophilia.operator.paid`; no leaderboard plugin added in M3; chosen leaderboard route is a custom server-validated paid-only backend (D-016), not Play Games. No ads, consumables, boosters or subscriptions. Real leaderboard integrity/entitlement checks are server-side later.
- **Vehicles:** frozen M3 trial table car 4, minibus 8, coaster 12, long bus 16, double-decker 24 seats (`data/vehicle_types.json`; any change re-validates levels/contentHash, double-decker readability to be confirmed in M4/M5 playtests); content bands W 2–30 (two-row visual layout >14; new template specs use overlapping tier ranges across 10–30), P 4–7; no school buses. Vehicle counts start small and may reach 20–30 on later hard levels, gated by solver latency/state counts, screen density and fun measurements.
- **Platform:** Android phones portrait first; PC/Steam later via Godot desktop exports + GodotSteam (Windows/Linux first, Steam Deck-friendly); keep platform SDKs behind service ports and out of core.
- **Hint/demo solver limits:** exact solver is required for early doom and Frank hints. `next_winning_action` must return a proven winning move or null. Large levels using precomputed losing-state-only lookup need extra policy/precompute for hints or must handle hint unavailability; never show an unproven hint.

## Repo map and current gaps

```text
README.md                     project summary + key decisions
AGENT.md / AGENTS.md          this orientation (AGENTS.md is a pointer for tool discovery)
project.godot                 Godot 4.8 project skeleton, main scene, portrait/stretch settings
docs/GAME_RULES.md            rules v2 + meta features (Vault, Frank, deferred courier)
docs/LEVEL_FORMAT.md          v2 schema/example/validation (oriented poses, forward corridors, peeling, contentHash, packs)
docs/IMPLEMENTATION_PLAN.md   plan v1.2 + M3/M4/M5 decisions/record: architecture, UX, editions, themes, Steam, milestones, risks
docs/ASSET_HANDOFF.md         M5 graphics status (UNFINISHED placeholders), recommended formats and placement contract
docs/M5_MEASUREMENTS.md       M5 presentation/scoring/Frank/audio/demo/content measurements and outstanding items
docs/M5_DIFFICULTY_REPORT.md  M5 23-level difficulty table/summary and curation review
docs/M4_MEASUREMENTS.md       M4 pipeline/Vault/scale-probe measurements, budgets/ceilings and hint-policy feasibility
docs/M4_DIFFICULTY_REPORT.md  M4 level difficulty table/summary and curation review
docs/M3_MEASUREMENTS.md       M3 save/layout/device/build-isolation measurements + leaderboard spike/decision
data/vehicle_types.json       frozen vehicle type capacity table (car 4, minibus 8, coaster 12, long_bus 16, double_decker 24)
data/levels/                  25 verified levels: level-0001..level-0025, 5 per ARPG tier (Common/Uncommon/Rare/Epic/Legendary)
data/packs/                   free.json (priority 0) / paid.json (priority 10; excluded from free artifacts)
data/i18n/                    frank_quips.json ("Better Call Frank" billboard + rotating localized Frank quips)
src/core/                     pure deterministic rules/solver/validator/oriented fixed-point geometry/trig table/feed/content_bounds (no nodes, time, floats or randomness)
src/app/                      SaveStore, scoring (scoreVersion 2), frank_quips, audio_service, level_catalog/level_pack, progression, timer, no-op leaderboard port
src/paid/                     paid-only placeholders (edition metadata + online port sentinel); physically excluded from free exports
src/presentation/             app_root main scene, loading_view transition, tiered/paged level_select_view (explorer + Vault + demo + settings), level_screen, board_layout math, board/vehicle/overlay/token/garage_fx drawing, UI state
src/themes/                   default palette/ink colour+shape tokens (neutral art + ink masks)
tests/                        core runner + UI flow runner (`run_ui_tests.gd`) + unit/scenario/oracle/property/timer/save/calibration/progression/pipeline tests
tools/                        validator (recursive levels+packs), solver/benchmark, campaign pipeline/generate_levels, PHP create_levels.php/index_levels.php, difficulty/scale reports, layout generator/calibration, witness replay, proof updater, preset generator, build_release.sh, scan_artifact.py, ci_checks.sh
```

- Not yet implemented: **final graphics assets (M5: UNFINISHED/pending offline art; see `docs/ASSET_HANDOFF.md`)**, full alternate themes (post-v1), broader 50–100+ curated level expansion, 20–30-vehicle fallback packaging, paid online backend/leaderboards, signed release AABs, physical-phone QA/human playtests. 23-level campaign, Call Frank billboard/behavior, final scoring, demo, audio, Vault and level select/progression are in place (using placeholder code-drawn graphics).
- Remote: <https://github.com/SimStim/Operator> (`main`).
- Open tuning/open decisions: scoring formula finalized in D-015 (base 1000 + round(1000*losing/winning), 10%-capped timer deduction, linear 10% hint penalty per call); leaderboard backend resolved in D-016 (custom backend preferred, Play Games plugin not added), signed-AAB Play Games spike blocked/outstanding; physical-phone QA outstanding.
- Do not resurrect abandoned ideas without a decision: Joker tourist, in-garage wildcard bus, call-in clearing courier (deferred, D-027).
- Milestone 1 format clarifications (now superseded by schemaVersion 2 oriented format except `garage` dimensions, `contentHash` principle and `vehicle_types.json`): levels require top-level `garage: {width, height}` for bounds; schema v2 uses per-vehicle `pose {x,y,angle,length,width}` and flat `exitPaths` rather than v1 `layout`/`exitDirections`/nested blocker arrays. Vehicle IDs are unique non-empty strings; level IDs are lowercase kebab-case.
- Milestone 2 notes: `Core.clear_corridor`, `Core.rejection_reason`, `Core.is_parking_full`, `Core.blocked_feedback` are read-only presentation/debug queries; the old `score_placeholder.gd` (`SCORE_VERSION = 1`) was replaced by `src/app/scoring.gd` (`scoreVersion = 2`) in M5; UI state machine lives in `src/presentation/ui_state.gd`; presentation tests run headless via `tests/run_ui_tests.gd`.
- Milestone 3 notes: `SaveStore.load_save()`/`save()`/`record_win()`/`set_vaulted()`/`set_setting()`; level screen loads/saves via injectable `save_path`/`save_store_override` (tests use temp paths); settings mode pauses/resumes hidden timer. `ContentBounds` enforces W 2–30 / P 4–7 by default in `LevelValidator` (synthetic tests pass `"enforce_content_bounds": false`). `BoardLayout` is pure math; M3 used two parking rows for P>=4, replaced by the M5 single-row 45° terminal. `export_presets.cfg` is generated/ignored from `tools/export_presets.template.cfg`; never commit secrets. `src/paid/**` and `data/packs/paid.json` must stay out of free artifacts; run `tools/ci_checks.sh` before release/build changes. Paid artifact sentinels/endpoint/ID placeholders live in the paid manifest/isolated code for scanning only; no network/plugin code is wired in.
- Milestone 4 notes (updated post-M5 wrap-up): `AppRoot` (`src/presentation/app_root.tscn`, main scene) owns shared `SaveStore` + `LevelCatalog` + `Progression` and switches level explorer ↔ loading transition → level screen ↔ Vault screen. `LevelCatalog` picks the highest-priority pack manifest present (free artifacts only ship `free.json`; paid adds `paid.json`). Progression unlock is per difficulty tier: the first level of each tier is always playable and later levels unlock sequentially within the same tier; the explorer lists all catalog levels including vaulted ones (vaulted cards are dimmed, non-selectable and show the vault emblem bottom-right); `next_after` skips vaulted levels; winning from Vault clears `vaulted` and marks solved; solved levels cannot be vaulted. `LevelScreen` emits `run_finished`, `next_level_requested`, `level_vaulted`, `level_select_requested`; app root wires Next Level after wins and, on `level_vaulted`, opens the next non-vaulted level (or level select if none). Vault mode `UI.VAULTING` is input-locked; solved levels cannot be vaulted (Vault remains tappable during RESOLVING/AUTO_FINISHING and aborts the in-progress action/animations before suction). Campaign levels are managed via `tools/generate_levels.gd` from `tools/campaign_specs.json` plus `tools/create_levels.php`/`tools/index_levels.php`; `tools/validate_levels.gd` recursively validates `data/levels/**` + pack manifests; budgets in `ContentBounds.TIER_MAX_REACHABLE_STATES` (500/3000/12000/40000/60000). Scale ceilings/hint feasibility in `docs/M4_MEASUREMENTS.md`; 20–30 vehicles need fallback packaging before shipping.
- Milestone 5 notes: `src/app/scoring.gd` (`SCORE_VERSION = 2`) is the only scoring formula; `scoring.compute(level, elapsed_ms, hint_calls)` returns `{baseScore, timeLoss, cleanScore, hintPenalty, hintTotalPenalty, finalScore, assisted, scoreVersion}`. `LevelScreen.request_hint()` / `last_frank_call` implement Call Frank (`Solver.next_winning_action`; `hint_calls`, `current_run_assisted`, pulsing ring on `VehicleView.hint_active`, rotating quips from `data/i18n/frank_quips.json`; no charge/no highlight when not winnable; never pauses timer or mutates state). `SaveStore.record_win` stores clean/hinted bests separately and makes `bestScore` prefer clean; test scoring in `tests/test_scoring.gd` and UI flows in `tests/run_ui_tests.gd`. Presentation: `VehicleView` draws top-down directional art for all five types (no chevrons/unblocked outline/property); `BoardLayout` terminal is one row of P 45° platforms above a lane (`TERMINAL_HEADING_DEG = 225`, `parking_vehicle_visual`, `parking_lane_rect`); arrivals from right lane, full buses reverse out and exit left; `GarageFxView` CRT scanlines/vignette; `BoardView` draws the interactive "Better Call Frank" billboard in the upper queue area (`FrankArt`/`BoardLayout.queue_billboard_rect`/`queue_tokens_rect`; pointer hit handled by `LevelScreen._frank_billboard_at`, no top HUD Frank button); `OverlayView` persistent top bar (Vault top-left / Levels next / Restart top-centre / Settings top-right) active across play, result and fail states with no on-screen back button (Android Back/Escape or Levels opens the forfeit confirm), Vault warning confirm (`UI.CONFIRM_VAULT`: “Entering the Vault will forfeit the current level.”) then vaulting opens the Vault screen, Levels exits demo/auto-play, any tap stops auto-play (icon tap action still executes; board tap only stops it), auto-play loop survives Settings and resumes on idle after settings close, short English labels in confirm/settings dialogs, bunny Frank quip bubble, score breakdown win panel with assisted badge, full top bar in demo mode (Vault opens Vault screen, Restart replays, Settings opens); `LevelSelectView` shares the same Vault-left / Levels / Settings-right bar, has no demo icon, hosts the settings modal (Sound/Music/Auto Play on Idle toggles, handled in demo and level screens too), and emits `idle_timeout` after 5s without input on the main list; demo `LevelScreen` also has a 5s idle auto-play timer (`_process_demo_idle`/`_start_auto_play`/`_stop_auto_play`, serial-guarded playback loop); `AudioService` synthesizes all cues + soft music in memory and obeys sound/music settings; music WAV is intentionally non-looping and restarted on `finished` (Godot 4.8 Android AudioTrack crashes with loop_mode on runtime WAV); `AppRoot._show_demo()` opens `tutorial-01` with `demo_mode=true` (no save/timer, exit via Android Back, loops after win when animated) and is triggered by `LevelSelectView.idle_timeout` when `autoPlay` setting is on (default on). Level select scrolls with drag/wheel when >7 rows (23 cards). **Post-M5 parallel workflow:** `Rules._dispatch_core` resolves boarding as parallel-friendly sweep cycles (sweep waiting slots left-to-right; each slot boards one tourist into deterministic same-colour bus min-remaining-seats/oldest-parked tie and refills immediately from feed; after sweep remove full buses oldest-first; events carry `cycle`; repeat while any boarding). `LevelScreen.request_dispatch` applies legal taps immediately against latest logical `GameState` whenever mode is READY/RESOLVING (no FIFO queue/preview/pre-exit); `_play_events_parallel` splits events into dispatch groups: `_trigger_vehicle_dispatched` chooses a visually vacant bay if possible (`_choose_visual_bay`/`_visual_bay_vacant`, synced to state parked metadata via `_reassign_state_parked_bay`); if no bay is vacant it joins `_approach_wait_queue` unassigned (`_preferred_bays` keeps core preference) and waits via `_wait_for_bay_assignment`; when any platform becomes vacant `_assign_waiting_approaches` re-evaluates the FIFO line and assigns the first waiting bus that slot (syncing parked metadata). Garage exit → lane approach → park runs via `_queue_vehicle_job`, and only after parking calls `_mark_followup_ready`/`_drain_ready_followups` to fire that action's boarding/refill/departure followup triggers in dispatch order (`_trigger_followup_events`); **boarding evaluation is arrival-triggered, not tap-triggered**. `_spawn_visual_job` runs token flights concurrently; per-vehicle motion chains only per bus; **shared drive lane is single-occupancy** via `_lane_owner_vid`/`_lane_arrival_queue`/`_lane_departure_queue` (approaching buses queue FIFO with priority; departures wait until no departure or assigned approach active/waiting via `_has_ready_approach_waiting`, `_wait_for_lane_arrival`/`_wait_for_lane_departure`/`_release_lane`); dynamic bay handoff on departure uses `_assign_waiting_approaches`; departure job waits `BOARDING_FLIGHT_SECONDS` after boarding token flight so full buses do not park/leave before boarding; `_visual_vehicle_state` is `transit` until arrival and `parking` until departure starts. `request_dispatch` calls `Core.apply_action` with `auto_finish:false` so auto-finish-candidate states stay ONGOING and manual taps continue during animations; `_maybe_start_auto_resolution`/`_is_steady_idle` trigger `_start_auto_resolution` (stops timer, sets AUTO_FINISHING, runs `Core.auto_finish`, increments `auto_resolution_count`) only in mode READY with `_visual_jobs==0`, no feedback/lane/approach queues; faster manual play can prevent auto-resolution entirely. `_visual_jobs`/`_pending_terminal_outcome` settle overlays after triggers, `_animation_generation` aborts all jobs cleanly; blocked/parking-full feedback is non-blocking (concurrent legal taps allowed) and still drives `last_feedback_kind`; `_dispatch_queue`/`_dispatch_processing` remain empty/false compatibility fields. `_apply_state_to_view` is used for restart/initial/vault snapshots; queue tourists use fixed `BoardLayout.QUEUE_TOKEN_DIAMETER = 22.0`. Persistent top-bar controls (Vault left/Levels next/Restart centre/Settings right, no on-screen Back) stay active/full-opacity during RESOLVING/AUTO_FINISHING/result/fail, with `_abort_runtime_animations`+`_animation_generation` for immediate Restart/Vault/forfeit, and tracked-tween `_pause_animations`/`_resume_animations` for Settings/leave-confirm/Vault-warning pause/resume (timer also paused); blocked bump moves tapped bus to contact first, then shakes blocker while bus backs off. All 23 level solver proofs/metrics/witnesses were regenerated via `tools/update_level_proof.gd`; `tests/test_rules.gd` covers cycle events, `tests/run_ui_tests.gd` covers arrival-triggered boarding, parallel tokens/arrivals/departures and immediate concurrent taps; layout calibration/tests unchanged for single-row terminal; docs in `docs/M5_MEASUREMENTS.md`, `docs/M5_DIFFICULTY_REPORT.md`, `docs/GAME_RULES.md`, `docs/IMPLEMENTATION_PLAN.md` (D-045).
- Post-M5 wrap-up (2026-12-26) notes: current authoritative UI/content state is the status summary above plus `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md`, `docs/IMPLEMENTATION_PLAN.md` (D-051 wrap-up record), `docs/ASSET_HANDOFF.md` and `docs/M5_MEASUREMENTS.md`. Where earlier notes below/above disagree (level count/IDs, tier names, scrollable vs paged explorer, Vault routing, confirmation rules, waiting-slot bounds W 2–30, lane/waiting layout, queue token diameter 44, About/Godot icon/license, animation timings, PHP tools), the wrap-up state supersedes them.
- Oriented-garage revision (rulesVersion 2 / schemaVersion 2, 2026-12-25): `docs/LEVEL_FORMAT.md` and `docs/GAME_RULES.md` define pose `{x,y,angle,length,width}`, flat per-vehicle `exitPaths`, forward swept-corridor blockers, exact fixed-point integer geometry/trig table, and `tools/layout_generator.gd` procedural placement. The original two laned prototype levels were removed in M4 finalization; test-only fixtures live under `tests/fixtures/`. `VehicleView`/`BoardView` use a clipped `_garage_layer` CRT camera viewport with `GarageFxView` overlay; terminal parked vehicles live in `_parking_layer` on 45° single-row platforms, arrive via the drive lane from screen right and depart backing out to the left.

## Working agreements

- Prefer small, typed, testable GDScript. Run headless Godot tests/validator/solver; keep CLI/test commands documented here when created.
- Update docs when behaviour/decisions change; keep `GAME_RULES.md`, `LEVEL_FORMAT.md` and `IMPLEMENTATION_PLAN.md` consistent. If the user changes a rule, bump `rulesVersion` and update validation/tests.
- Never commit `.idea/`, `build/`, keystores, API keys, tokens or signing secrets. Never commit `export_presets.cfg` if it contains keystore passwords; inject secrets at build time.
- Before release/build changes, verify the free-artifact scan and level verification in CI (see plan §4.7, §12).
- UI text policy: icon/number layout plus short English strings where they clarify actions/warnings (English-only for first release; broader i18n deferred). Keep strings short; Frank's billboard/quips remain in `data/i18n/frank_quips.json`.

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
"$GODOT" --headless --path . --script res://tools/validate_levels.gd -- data/levels/level-0001.json

# Solve a level / print contentHash + solver proof + metrics + next winning action + timing
"$GODOT" --headless --path . --script res://tools/solve_level.gd -- data/levels/level-0006.json

# Replay a stored witness through runtime Core.apply_action (auto-finish/early-doom shortcuts disabled)
"$GODOT" --headless --path . --script res://tools/replay_witness.gd -- data/levels/level-0006.json

# Recompute contentHash + solver block and write them back (does not edit gameplay fields)
"$GODOT" --headless --path . --script res://tools/update_level_proof.gd -- data/levels/level-0001.json

# Create unique solver-verified levels and re-index/redistribute tiers (PHP)
php tools/create_levels.php --count=5 --tier=uncommon
php tools/index_levels.php --dry-run
php tools/index_levels.php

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
