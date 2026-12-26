# Operator — Implementation Plan

**Plan version:** 1.2 (2026-12-24) — adds Vault, Call Frank and deferred courier decisions
**Rules version:** 2 (see [GAME_RULES.md](GAME_RULES.md))
**Status:** Milestone 5 complete (2026-12-26, including the post-M5 wrap-up and polish session) on top of M4/M3/M2; supplied graphics are integrated under `assets/` (Frank billboard, mascot splash/About/app icon, vault-door image, official Godot press-kit icon CC BY 4.0, CRT monitor overlay, bus-platforms terminal background, terminal-indoors upper background) and Comfortaa/EB Garamond brand fonts with OFL licenses are bundled; vehicles, tourists/tokens and UI icons remain code-drawn placeholders pending offline art — see [ASSET_HANDOFF.md](ASSET_HANDOFF.md). (`rulesVersion = 2` / `schemaVersion = 2` unchanged; final scoring `scoreVersion = 2`): Call Frank hint UI/quips/highlight/scoring, finalized result card with Target/Timer/Frank word rows and clean-over-hinted best ranking, fully 2D top-down directional vehicle art without chevrons/markers, frameless CRT monitor overlay over garage, single-row 45° terminal on asphalt bus-platform art with no painted parking boxes (lane 137.5 logical px), upper terminal-indoors background covering feed + borderless waiting row, full-height queue columns behind billboard with 44px tokens and animated queue slides on refill, two-row waiting slots above 14 (W 2–30; campaign template specs sample overlapping per-tier ranges across 10–30), procedural audio cues/music + settings, solver-driven auto-play (15s idle on any view unless run timer active; board/restart tap converts demo to playable level; highlighted one-at-a-time moves, no score screen), Light/Dark/System themes (Logophilia palette; System default), brand typography, loading transition, **25 verified levels** `level-0001.json`…`level-0025.json` balanced 5-per-ARPG-tier (Common/Uncommon/Rare/Epic/Legendary) via `tools/index_levels.php`, star-only tier tabs + paged explorer with Comfortaa cards, visible non-selectable vaulted cards, persistent vault badge, per-tier first-level unlock, evenly spaced persistent top bar (Vault/Levels/Restart/About/Settings), backdrop-closable modals, About with Godot icon + scrollable MIT/CC BY/OFL licenses, loss modal “Out of valid moves” + in-modal Restart, PHP creation/indexing tooling including `--min-waiting-slots`, full Vault auto-next flow and progression, and updated animation pacing (boarding 0.72s, refill 0.32s, queue shift 0.133s, buses 2× speed, auto-resolution 3×). Release signing is configured using keys outside the repo in Nextcloud `Documents/keystores/` (git-ignored `keystore.properties`, D-054), and R8-minified signed free/paid AABs build and scan via `tools/build_release.sh <flavor> aab` (D-055). Remaining work is fine-tuning and level generation/content expansion, alongside physical-device QA/Play Console testing, human playtests, remaining placeholder art and 20–30-vehicle fallback packaging. Details are in [M5_MEASUREMENTS.md](M5_MEASUREMENTS.md), [M5_DIFFICULTY_REPORT.md](M5_DIFFICULTY_REPORT.md), [M3_MEASUREMENTS.md](M3_MEASUREMENTS.md) and [M4_MEASUREMENTS.md](M4_MEASUREMENTS.md). This document remains the working plan for the first prototype and the route to release.

---

## 1. Product summary

### 1.1 One-sentence pitch

A commute-friendly, icon-driven Android puzzle game (with a planned PC/Steam port): unblock the right vehicles from a cramped exit-only garage, park them next to waiting tourists, and trigger satisfying colour-matching cascades before the parking area jams.

### 1.2 Core loop

1. Tourists are visible in vertical queues at the top and in the horizontal waiting row.
2. The garage at the bottom holds vehicles of different types, colours and seat capacities. Most are blocked; at least one is always unblocked.
3. The player taps an unblocked vehicle to dispatch it to a free parking bay. Blocked vehicles bump the nearest blocker and return; the blocker shakes.
4. Automatic boarding begins:
   - parked vehicles of the matching colour take tourists;
   - a freed waiting slot is refilled immediately from the top queues;
   - vehicles that fill depart and free their bay;
   - the cascade continues until no parked vehicle can board.
5. The player wins when all vehicles have departed. The level is lost if parking jams with no useful dispatch, or earlier if the exact solver proves no winning continuation remains. A loss plays out the cascade, shows a fail notice over the upper screen and leaves the board visible to study; only Restart resets.
6. If every remaining garage vehicle is unblocked and free parking bays can hold them all, the game auto-finishes the remaining dispatches itself; the timer stops at that trigger.
7. A finished level yields a score based on pre-calculated difficulty (`losingStates:winningStates` ratio) minus a bounded completion-time deduction and linear per-hint penalties. Best scores and solved levels are saved locally.
8. Stuck players can **Vault** the level (skip/archive for later, no penalty) or **Call Frank** for one solver-chosen next move at a score penalty; hinted runs rank below clean runs.

### 1.3 Design pillars

- **Fairness:** every level is proven solvable offline; a losing state is detected exactly, never guessed; lost boards stay visible for learning.
- **Clarity:** the player always knows why something happened. Animations are short, sequential and readable; block feedback is visual, not textual.
- **Generosity:** the free edition is fully playable; the paid edition adds lots more levels and, later, paid-only leaderboards. No ads, consumables, boosters, energy, cheats or pay-to-win. Restart is unlimited and free. The Vault lets anyone skip without penalty.
- **Agency:** Call Frank highlights the bus; the player still taps it. Only the optional demo mode or the forced-win auto-finish plays moves automatically.
- **Focus:** one input (dispatch a vehicle), one screen, icon/number-driven in-play UI with short English text where it clarifies actions/warnings (first release English-only; broader i18n later), portrait phones first, offline play.
- **Craft over fluff:** gameplay must read instantly; themes, animation polish and cosmetic expressions are optional layers on top.
- **Testability:** rules are pure, deterministic and shared with the solver, generator, tests and CI.

### 1.4 Why this is tractable

- The garage is **exit-only**, so every player action permanently removes one garage vehicle. The game graph is acyclic and has depth = number of vehicles.
- Blocking is static and monotonic: each vehicle has an oriented bounding footprint at an arbitrary angle 0–359° and one forward exit corridor (the sweep of that footprint along its facing angle to the garage boundary). It is unblocked iff that corridor is clear in the remaining garage mask. Arbitrarily many blockers are allowed; the "always at least one unblocked vehicle" invariant is validated by peeling the directed blocker graph.
- With immediate refills, the waiting row is uniquely determined by which tourists have boarded. The solver does not need to search over queue animations or timing.
- The board starts small: a handful of parking bays, a handful to a dozen vehicles, a short waiting row. **Later/harder levels may use 20–30 vehicles**; solver runtime, state counts, UI density and fun are measured to find the real ceiling rather than freezing a dozen as a design limit.
- All animation and timing live outside the rules engine. There are no physics, no real-time input and no randomness at runtime.

The hard parts are therefore **clarity of rules, feel of the cascade, level curation, scaling the solver to larger levels, and Android/UI polish**, not feasibility.

---

## 2. Scope

### 2.1 In scope for the first release

- Android phones, portrait only (PC/Steam port later from the same source).
- One deterministic rule set: v1.
- All core mechanics: queues + feed pattern, waiting row, parking, dispatch, priority cascade, departures, immediate deadlock, exact early doom, win, auto-finish.
- Exit-corridor garage geometry, blocked-tap bump feedback, upper-screen fail overlay that preserves the final board, and no automatic reset after a loss.
- A single-level prototype with grey-box visuals, then real art and audio.
- Pre-built, offline-verified levels with stored witnesses and solution counts; vehicle counts start small and may grow to 20–30 on later hard levels as solver and fun budgets allow.
- Unlimited restart, back-button forfeit confirmation, no mid-level save.
- Hidden timer with bounded score multiplier; local best score per level; local solved progress.
- Icon/number-driven in-play interface with short English text allowed for clarity/warnings (first release English-only; i18n later), plus the localized “Better Call Frank” billboard and Frank's short localized bunny-Frank quips. Tutorial-through-play levels; optional solver-driven demo/attract mode using stored witnesses or live solving.
- **Vault (skip/archive):** bank-vault-door icon + comic tourist-suction animation; vaulted levels are skipped in normal progression, never marked solved, and listed in a Vault screen for later play. No score/leaderboard effect.
- **Call Frank (hint):** interactive “Better Call Frank” queue billboard with an original human-sized bunny-in-a-suit advert; one solver-chosen winning next move from the current state; angry bunny Frank face with a short localized quip; highlights the garage bus to tap; player keeps agency. Each successful call costs score, flags the run as hinted, never goes below zero; clean scores rank above hinted scores; no charge when no winning move exists.
- Level select, Vault screen, settings (Sound / Music / Auto Play on Idle toggles, English labels), no written instructions beyond short English labels/warnings and Frank's quips.
- Two launch editions from one source: **Free** (fully playable base game) and **Paid** (one-time purchase, many more levels). Leaderboards ship later as a paid-only feature.
- Offline-first; no ads, consumables, analytics SDKs or gameplay boosters. Free build physically excludes paid-only code and plugins.

### 2.2 Deliberately later

- Paid-only per-level online leaderboards and score sync, with server-side score validation/entitlement checks.
- Full themes/skins: high-contrast colour-blind/symbol-only accessibility theme first, then Commodore 64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set, and other palettes/renderers. The neutral-art + ink-mask pipeline is set up in the base release so themes are mostly data/art.
- **Clearing courier / wildcard bus (deferred, not scheduled):** calling a courier to remove waiting tourists is not in v1. If revisited, it requires changing the win condition to “all tourists are in buses” (a new `rulesVersion`) plus solver/witness/auto-finish updates; it is not a no-rule-change feature. See section 4.10.
- Cosmetic tourist expressions and annoyance reactions.
- PC/Steam port (Windows/Linux first; Steam Deck-friendly), with Steam achievements/cloud/leaderboards as appropriate.
- Cloud save / accounts.
- Store-listing, legal and platform text localisation. In-game prose is limited to the localized “Better Call Frank” billboard and Frank's localized quips.

### 2.3 Explicit non-goals

- Undo, recall, cheats, auto-playing hints, solutions for sale, boosters, extra delivery buses, cheat moves. (Frank highlights only; the player still taps.)
- Mid-level persistence.
- Real-time timers, failing on elapsed time, energy systems.
- Decoy vehicles; levels always use every vehicle and every seat.
- Ads, consumable purchases, subscriptions, loot boxes or free-player score pollution via hidden leaderboard access.

---

## 3. Technology choices

| Area | Choice | Notes |
| --- | --- | --- |
| Engine | **Godot 4.x**, 2D, GDScript | Current stable at start is Godot 4.8 (Dec 2026). Pin the exact engine version in the repo and CI. Same project exports Android first, then Windows/Linux/macOS desktop. |
| Renderer | Compatibility (OpenGL ES 3 / ANGLE) | Best battery/lifecycle posture and broad device reach for a 2D puzzle; no 3D or Vulkan needed. Desktop uses the same 2D Compatibility renderer. |
| Platforms | Android phones, portrait (v1); PC/Steam later | No landscape/tablet layouts in v1; test 9:16 through 9:21+ tall phones, notches and punch-holes. Desktop layout uses scalable/windowed UI and mouse input. |
| Rules location | `src/core/` pure GDScript classes, no scene tree nodes | One implementation shared by runtime, solver, validator, tests and CI; platform-independent for the eventual Steam port. |
| Presentation | `src/presentation/` scenes and scripts | Animations consume **events** produced by the core. They never mutate rules state. Theme/ink tokens live under `src/themes/` and theme data. |
| Persistence | Versioned JSON in `user://`, atomic writes | No mid-level state; save settings, solved levels and local best scores. Leaderboard sync queue exists only in the paid build. |
| Solver/tools | Headless Godot scripts, GDScript first | Benchmark early-doom search and larger levels (20–30 vehicles). Fallback options: precomputed losing-state sets for device lookup, or a faster offline solver that still replays witnesses through the GDScript engine. |
| CI | GitHub Actions (planned) | Headless core tests + level verification + build-flavor artifact scans on every push; signed Android builds on demand/tags. |
| Themes | Theme-token architecture from day 1; full themes post-v1 | Logical colour IDs never depend on art. Neutral tourist art + ink masks make recolouring and C64/ZX/ASCII/symbol themes cheap to add later. |
| Online (later) | Paid-only; custom backend preferred over pure Play Games client scores | Not needed for v1. Keep score records versioned, server-validate paid entitlement and score submissions for bragging-rights integrity. |
| Monetisation | Free + paid editions | Both fully offline; no ads, subscriptions, consumables or boosters. Free edition is a complete playable game; paid one-time edition adds many more levels and (later) leaderboards. Two build flavors from one source with compile-time code/plugin isolation. |
| Text / localization | Icon/number layout + short English text | Short English strings allowed for clarity/warnings (e.g. Vault forfeit warning, confirm/settings labels); UI text is English-only for first release, broader i18n deferred. Frank billboard/quips remain in the localized JSON table. Store/legal/platform text is separate. |

### 3.1 Godot version and Play Games compatibility

- The actively maintained community plugin `godot-sdk-integrations/godot-play-game-services` supports Play Games Services SDK v2 (current plugin v3.4.x, Godot 4.3+, tested around 4.5.x at time of writing).
- Do not add the plugin in Milestone 1. Before committing to leaderboards, run a short compatibility spike on a **signed release AAB**: sign-in, submit a dummy score, show a leaderboard. If the plugin does not yet support the chosen Godot version, either pin an engine/plugin pair that works or plan a small custom backend. This does not affect offline play.
- The same Google Play Console configuration burden (game registration, OAuth clients, SHA-1 for debug/release/upload keys, test accounts) applies regardless of engine.

### 3.2 App-size expectation

Ballpark release figures, excluding large audio assets: Kotlin/Compose ~5–10 MB per-device download; Godot 4 2D ~20–35 MB per-device download from an AAB. Universal APKs are larger. Target Godot AAB download under 50 MB, ideally under 35 MB; Milestone 3 measured ~26.3 MiB debug APKs / ~24.8 MiB signed release APKs (prebuilt-template); the first signed Gradle AABs (2026-12-26) are 33,066,875 bytes free / 33,070,168 bytes paid (~31.5 MiB each). This is acceptable for the target device class and not a reason to change engine.

Tourist artwork uses one neutral base plus ink masks/layers per colour rather than a separate full sprite set per colour/theme. That keeps base art and package growth modest; optional theme packs are additive and can be shipped separately later.

### 3.3 PC / Steam path

Godot is cross-platform, so publishing this game on Steam for PC is a relatively simple later step, not a rewrite:

- **Technical path:** add desktop export presets (Windows and Linux first; macOS requires Mac hardware/signing/notarisation), desktop layout/window scaling, mouse click input and optional keyboard/controller shortcuts. The pure rules core, solver, levels and most presentation code carry over unchanged. The Compatibility renderer works on desktop too.
- **Steamworks integration:** use [GodotSteam](https://godotsteam.com/) (GDExtension) to talk to the Steamworks SDK. Builds must ship the matching Steam API library alongside the export; Steam integration is behind the same platform/service abstraction as Play Games so the core never imports it.
- **Steam features:** achievements, Steam Cloud saves, Steam leaderboards (paid build) and Steam Deck-friendly fullscreen/controller handling. Steam leaderboards can replace or sit beside the custom paid-only backend; decide when the port starts. Steam Direct costs $100 per app and needs a Steamworks partner account.
- **Steam Deck:** Linux export + Proton/SteamOS compatibility; mouse/touch/controller input and readable UI at 1280×800. Test early when the desktop layout is built.
- **Timing:** Android v1 first (Milestone 6). PC/Steam paid edition is a post-launch milestone (Milestone 7), with layout-port work starting only after the Android UI is stable. The free PC variant, if desired, can ship as a Steam demo.

---

## 4. Architecture

### 4.1 Layers

```text
┌──────────────────────────────────────────────────────────────┐
│ Presentation (Godot scenes, input, tweens, audio, modals)   │
│  BoardView, QueueView, ParkingView, GarageView, AnimationDir │
└─────────────────────────────▲────────────────────────────────┘
                              │ events / outcomes (immutable)
┌─────────────────────────────┴────────────────────────────────┐
│ Core rules (pure, deterministic, integer-only)              │
│  LevelDef, GameState, legal_actions, can_auto_finish,        │
│  auto_finish, apply_action, resolver, Outcome, Event         │
└───────────────▲──────────────────────────────▲───────────────┘
                │                              │
┌───────────────┴──────────────┐  ┌────────────┴───────────────┐
│ App/persistence/lifecycle    │  │ Solver/validator/tools      │
│  SaveStore, timer, back      │  │  exact Win(state), count,   │
│  handling, settings, sync    │  │  witness replay, CI checks  │
└──────────────────────────────┘  └─────────────────────────────┘
```

**Hard rule:** presentation never computes wins, losses, boarding, match legality or "solvable" checks. It only renders a `GameState` and plays the `Event` list from the latest `ActionResult`.

### 4.2 Core data types

| Type | Responsibility |
| --- | --- |
| `LevelDef` | Immutable parsed level: queues, pattern, derived `feedStream`, waiting slots `W`, parking bays `P`, vehicle list, logical colour IDs, per-vehicle flat `exitPaths`, oriented pose metadata, `rulesVersion`, solver metadata. |
| `VehicleDef` | `id`, `type`, `colour`, `capacity`, oriented `pose` (center, angle, length, width), derived blocker indices/mask. |
| `GameState` | Immutable snapshot: waiting slots (`colour` or empty), feed cursor, garage vehicle set, parked vehicles in dispatch order with `onboard` counts, departed set, outcome enum, action count. |
| `Action` | Dispatch `vehicleId`. |
| `Event` | Presentation-neutral fact: `vehicle_dispatched`, `tourist_boarded`, `slot_refilled`, `vehicle_departed`, `outcome_changed`. Auto-finish events may be emitted by the `auto_finish` helper using the same event types. |
| `ActionResult` | `ok`, `stateAfter`, `events`, `outcome`. |
| `SolveResult` | `winnable`, `witness`, optional next winning action (for Call Frank), optional exact/capped `solutionCount`, metrics. |
| `LevelValidator` | Structural + corridor geometry + peeling validation + solver checks. |

Vault state (`vaulted` flags, ordering, unlocks) and Frank hint bookkeeping (call count, score penalty, flagged runs, localized quips) live in the app/persistence layer, not in the core rules state. Frank's next-move query asks the solver for one winning legal dispatch from the current state; it never dispatches or alters `GameState`.

### 4.3 Game state and determinism

- All gameplay uses integers, enums and arrays of small value types. No floats, no engine `Time`, no RNG, no dictionary iteration order inside rules logic.
- `GameState` snapshots are treated as immutable. `apply_action` returns a new state. Presentation reads snapshots read-only.
- The canonical runtime state stores explicit waiting slots and feed cursor so debugging and presentation stay simple.
- The solver's cache key is a canonical, compact encoding of the same state (vehicle statuses, parked order, waiting row, feed cursor). The solver never uses wall-clock time to decide anything.
- All orderings with potential ambiguity are specified: feed pattern cursor, leftmost matching slot for visual choice, fewest-remaining-seats priority, oldest-parked tie-break, leftmost free bay visual.

### 4.4 Core API sketch

```text
LevelDef.from_json(data) -> Result
GameState.initial(level: LevelDef) -> GameState
Core.legal_actions(level, state) -> Array[String]       # vehicle IDs
Core.is_unblocked(level, state, vehicle_id) -> bool     # forward corridor clear
Core.blocked_feedback(level, state, vehicle_id) -> {angle, blocker_id, distance_fixed, ...}  # read-only bump hint
Core.can_auto_finish(level, state) -> bool              # all remaining garage vehicles unblocked + free bays >= garage count
Core.auto_finish(level, state) -> ActionResult          # all remaining dispatches + final cascade; outcome WIN
Core.apply_action(level, state, vehicle_id) -> ActionResult
Core.resolve_dispatch(level, state, vehicle_id) -> ActionResult
Solver.solve(level, state) -> SolveResult               # exact, memoised per level
Solver.next_winning_action(level, state) -> {ok, vehicle_id, ...} | {ok: false}  # Call Frank; read-only
Solver.count_solutions(level) -> SolutionCountResult    # offline / tests
```

`blocked_feedback` is a pure query used only to choose the bump animation target; it never mutates state. `auto_finish` is allowed only when `can_auto_finish` is true and is equivalent to dispatching every remaining garage vehicle; it is not exposed as a player action. Witness replay in CI uses normal `apply_action` calls (auto-finish disabled) so the solver witness remains a full dispatch order.

### 4.5 Dispatch and cascade implementation

The core implementation must mirror [GAME_RULES.md](GAME_RULES.md):

1. Reject if the vehicle is not in the garage, blocked, or parking is full.
2. Remove vehicle from garage, add to parking as newest (`onboard = 0`), emit `vehicle_dispatched`.
3. Fixed-point sweep cycles (parallel-friendly, post-M5 workflow):
   - sweep waiting slots left-to-right; for each slot whose colour matches a parked vehicle with a free seat, choose min by `(capacity - onboard, arrival_index)`, remove that tourist, emit `tourist_boarded` (with `cycle`), and refill that slot from feed if available, emitting `slot_refilled` (with `cycle`); a slot boards at most once per cycle;
   - after the sweep, remove all full parked vehicles in oldest-first order, emitting `vehicle_departed` (with `cycle`);
   - repeat while the sweep boarded at least one tourist; otherwise stop.
4. Determine next state:
   - all departed → `WIN`;
   - otherwise, if `can_auto_finish(level, state)` → mark auto-finish; the timer stops immediately, then `auto_finish` sends every remaining garage vehicle to parking (overlapped presentation) and resolves the final cascade to `WIN`;
   - otherwise, if no legal dispatch remains → `DEADLOCK_LOSS`;
   - otherwise call the exact solver on the new state; if not winnable → `DOOMED_LOSS`;
   - else `ONGOING`.
5. Return events in causal order.

`can_auto_finish` is true at rest iff the garage is non-empty, every remaining garage vehicle is unblocked, and `free_bays >= garage_count`. This condition is sufficient for a forced win (after all remaining dispatches all not-yet-departed vehicles are parked; per-colour free seats among parked vehicles still equal remaining tourists per colour, so cascades cannot stall before the win). The initial state of a level must never satisfy it.

Input is accepted only when the state is `ONGOING`, the UI lock is free, and no loss overlay is showing. During witness replay and solver validation use normal single dispatches; auto-finish is a UI shortcut, not part of the witness.

### 4.6 Exact-solver integration

- Early doom is checked after each cascade, after the win/auto-finish/deadlock checks. For the prototype, run `Solver.solve(level, state)` synchronously before re-enabling input and measure latency.
- When early doom or deadlock occurs, stop the timer at the logical outcome, let the cascade animation finish, then show the compact upper-screen fail overlay; leave the final board visible and frozen until explicit Restart/Back.
- Target: negligible input delay on a mid-range Android phone (aim for well under 50 ms per action; benchmark on device). If a level exceeds budget, the production strategy is:
  1. run the search on a worker thread while the cascade animation plays; or
  2. precompute the complete losing-state set offline and ship a compact lookup table for that level.
- The fallback must never become a heuristic. If a lookup is missing or invalid, the level fails validation at build time, not at runtime.
- The solver cache is scoped to the immutable `LevelDef` and can persist across restarts of the same level.
- The solver proves **existence of any winning continuation**, not player knowledge of it. Early doom may trigger because of tourists not yet visible; this is intended and correct under the rules.

### 4.7 Editions, build flavors and free/paid isolation

The release plan is two editions built from the same repository:

| Edition | Content | Online / leaderboards | Build ID (TBD) |
| --- | --- | --- | --- |
| **Free** | Fully playable complete game: tutorial + base level pack, all mechanics, themes when available | None. No leaderboard UI, code, SDK, game IDs or sync queue in the artifact | e.g. `eu.logophilia.operator` |
| **Paid** | One-time purchase; free pack plus many additional level packs | Paid-only per-level leaderboards added later; server-validated | e.g. `eu.logophilia.operator.paid` |

Both editions use the same rules, core, solver, level format and UI code. Free players get a complete, satisfying game with no ads, timers or upsell nags.

**Compile-time isolation, not a runtime flag**

- Shared source lives in `src/core/`, `src/presentation/`, `src/themes/`, `src/app/` (interface/port definitions only for optional online features). Paid-only code lives in isolated directories (e.g. `src/paid/online/`, paid level packs, Play Games plugin/AAR consents) and is never referenced directly by shared code except through a no-op/default port in the base build.
- Export presets/build script (`tools/build_release.sh`, invoked locally/CI) build flavors: e.g. `android-free`, `android-paid`, `windows-paid`, `linux-paid`, optionally a Steam demo from the free build. A flavor selects package ID, version code, level pack manifests, export feature tags and an explicit **exclude list** of paid-only files/plugins.
- Free export must physically remove `src/paid/**`, paid pack files, leaderboard scenes/scripts, Play Games/Steam plugin libraries and online credentials/game IDs. A GDScript `if OS.has_feature("paid")` branch alone is **not** sufficient: it would leave the code in the PCK/APK for inspection.
- The free build contains no boolean to flip, no dormant leaderboard commands and no server URL/game ID for leaderboards. `LeaderboardPort` in the free build is a tiny no-op stub that is never wired to a backend; no paid module ships.
- The build pipeline validates artifacts before release: scan the exported PCK/APK/AAB for paid-only resource paths, class names, plugin libraries, endpoint strings/IDs and sentinel tokens; fail the build if found. CI runs the same check on exported free artifacts (release builds run in CI; local dry-run scans PCK content).
- Keep level packs separate: `data/packs/free.json` and `data/packs/paid.json`; the free artifact does not bundle paid level JSON at all. Shared code/levels still share one source and verification pipeline.
- Secrets (upload keys, server tokens, Play Games IDs) are injected from CI secrets/env at build time and never committed. Free builds never receive online secrets.

**Honest limits of "unhackable"**

- Removing code/IDs means a free user cannot simply flip a flag or edit a config file to re-enable our leaderboard. That is the goal and is enforceable at build time.
- Client software can still be modified and re-signed, and paid APKs can be copied; no client-side scheme is absolutely crack-proof. Bragging-rights leaderboards therefore need **server-side** validation later: verify paid entitlement (Play licensing/receipt or Steam ownership token) and validate submitted scores (replay/action log or attestation/rate limits) before accepting them. Pure client-submitted Play Games leaderboards are weak for paid-only enforcement; a small custom backend is the preferred route. This is a Milestone 7 decision; no backend is built for v1.

### 4.8 Themes, palettes and ink-mask tourist artwork

- **Logical colours are theme-independent.** Core rules, levels, solvers and saves only know IDs such as `red`, `blue`, `green`. A theme maps each ID to a display ink colour, optional shaded variants and a symbol/icon shape. Switching themes never changes rules, solutions or scores.
- **Ink-mask tourist pipeline:** draw one neutral tourist base (skin/hair/neutral clothing/body shape) plus one or more mask layers for colour-bearing parts (shirt, hat, balloon, pennant, luggage tag). At runtime, resolve each tourist's logical colour through the active theme and apply it to the mask(s) only:
  - flat/default theme: `CanvasItem.modulate`/`self_modulate` on a white or light-grey ink mask is enough (multiply tint); keep the neutral base as a separate layer or shader-input so skin/hair are not tinted.
  - exact palette themes (C64/ZX/Spectrum limits): a tiny canvas shader or palette-LUT maps ink-mask values to exact theme colours and shade steps; no per-colour texture copies are needed.
  - ASCII/symbol-only themes can bypass bitmap tourists entirely and draw symbol glyphs at the same anchors; the logical colour is still available for shape/ink selection.
- **Why:** one neutral base + masks instead of N full sprite sets reduces art production, texture memory and package size; new themes become palette/token/art swaps, not gameplay forks. Keep vehicle bodies on the same logical-colour token system (e.g. white/grey vehicle sprite tinted by theme ink, with theme-specific icons).
- **Design guardrails:** the ink layer must preserve quick colour recognition (hue + luminance contrast); colour-blind/symbol themes use distinct icon shapes as the primary channel. Theme-specific renderers must still communicate vehicle type/capacity by consistent size cues. No raw emoji as gameplay-critical colour coding.
- **Planned theme examples (post-v1):** high-contrast/symbol-only accessibility theme (first priority), Commodore 64-style 16-colour pastel pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set, monochrome/e-ink style, and any user-friendly custom palette. The default theme stays clean and readable.
- Base release ships the theme-token architecture, neutral tourist base + ink masks and the default theme. Additional full themes are content/art packs later; theme selection is icon-based (no text) and saved in settings.

### 4.9 Vault (skip/archive) — included

The Vault is the primary “skip this level for now” feature. It is an app-layer feature, not a game rule; the Vaulted level is abandoned, not won.

- **Icon:** a large **bank-vault-door** icon/button, visible on the level screen (when READY) and on the fail overlay. It is iconic and needs no text.
- **Action:** tapping the Vault button while READY (or from the fail overlay) plays a short comic animation of **all tourists being comically sucked into the vault** (vault door opens, vacuum/suction effect removes queue and waiting-row tourists), then leaves the level. No score, no win, no solved mark, no leaderboard entry, no hint/courier flags carried from the abandoned run.
- **State:** set `vaulted = true` for the level. Vaulting is only for unsolved levels; it is not a loss and not a completion. The associated run is discarded (no mid-level state saved).
- **Main progression:** vaulted levels are never offered automatically again: level select/auto-advance skips them. Vaulting the current level must make the next non-vaulted level available even if the level order normally unlocks sequentially; keep `unlocked`, `solved` and `vaulted` as separate concepts. If every remaining level is vaulted, the main path simply has no next level; the Vault remains accessible.
- **Vault screen:** reached from a vault/archive icon (with a badge/count) on the main/level-select screen. It lists only vaulted levels. Tapping one plays it normally (no special penalty). Winning marks it solved and removes it from the Vault; quitting/leaving without a win leaves it vaulted. Solved levels never live in the Vault.
- **No text:** vault icon + suction animation + Vault screen should be self-explanatory; a first-time bounce/suck animation can demonstrate the button when available.
- **Persistence:** store vaulted level IDs in the local save (see section 7.1); migrated with save schema versions. Available in both free and paid editions; free/paid level pack separation is unaffected.
- **No interaction with rules/solver/scoring:** no core events, no witness changes, no score, no earning-credit increments, no global rank. Top-bar Vault remains active during RESOLVING/AUTO_FINISHING/result/fail: it opens the forfeit warning, then on confirm aborts the in-progress action/animations, stops the timer, syncs to last applied state, then runs the suction flow; solved levels still cannot be vaulted.

### 4.10 Call Frank (next-move hint) and deferred courier

#### 4.10.1 Call Frank — included, score-penalised

- **Availability/UI:** an interactive roadside billboard in the upper queue area (localized headline “Better Call Frank”, original human-sized anthropomorphic bunny-in-a-suit advert, star “-10%” cost cue) while READY; no top HUD button. Tap calls Frank (never mid-cascade).
- **What he does:** ask `Solver.next_winning_action(level, state)` for **one legal winning next move from the current state**. Frank never auto-plays, never chooses a move for the future, and never shows a stored ideal path from the start. If the state is winnable, the solver returns a winning vehicle ID; Frank pops up an **angry Frank face** with a short localized quip (rotating list, see below) and highlights **that garage vehicle** with a glow/unique highlight/vibration (theme-safe, not colour-only). The player still taps the bus. The highlight disappears after the move, input, or a short timeout if desired; only the tap dispatches.
- **If no winning move exists:** state is already doomed; Frank has nothing to offer (no highlight, no successful-call charge; the early-doom overlay handles the loss). Do not suggest a losing move.
- **Quips/billboard:** short localized text phrases, e.g. “I'm busy”, “You again”, “Did your operator license expire?”, plus the billboard headline “Better Call Frank”, in `data/i18n/frank_quips.json` with English originals and optional locale fields. Other UI strings are short English text for the first release (D-046). Frank is an original anthropomorphic human-sized bunny in a suit (inspired by the eerie-bunny archetype, not an exact copy); his angry bunny face is the visual anchor and the quip is flavour.
- **Scoring/leaderboard:** every successful call increments the run's hint count and marks the run `assisted = true`; final score is reduced (see section 9.2), never below zero. Hinted scores rank strictly below clean scores on leaderboards; keep clean and hinted bests separate locally. No winning move = no hint count, no penalty.
- **Timer/agency:** the hidden timer is not paused by Frank; the quip/highlight is informational. The player may call Frank again on a later READY state; each successful call costs another penalty. Frank is available in both editions (leaderboard separation matters in paid); free edition applies the same local score penalty.
- **Solver work:** `next_winning_action` needs an actual winning action, not just a boolean. The exact solver already searched for winnability/early doom; reuse its cache/memo to extract a winning move. If large levels use a precomputed losing-state-only lookup for early doom, hints need either an on-device solver, a precomputed winning policy/action table, or must be disabled/handled for those levels — decide during Milestone 3/4 packaging with measurements; do not ship a fake or losing hint.

#### 4.10.2 Clearing courier — deferred, not scheduled for v1

- The earlier wildcard/Joker/courier ideas are intentionally **not** part of v1. A call-in courier that simply removes waiting tourists makes unfilled bus seats impossible to fill under the current rule “all vehicles must depart full” (total seats exceed remaining tourists), so it breaks solvability rather than helping it.
- If revisited later, it needs a new `rulesVersion`:
  - change the win condition to **“all tourists are in buses”** (courier-served tourists count as in a bus), so leftover empty seats/unused garage buses do not block a win; without a courier, clean play stays equivalent because total seats = total tourists;
  - specify exactly what the courier removes (whole waiting row vs capacity), when slots refill, whether a cascade follows, and when it can be called;
  - update solver terminal states, witness length, solution count/metrics and auto-finish semantics;
  - still account for the fact that buses only depart when full: removing tourists can cause a blocking bus to stay unfilled and jam parking, so a courier call is not automatically a guaranteed rescue (exact solver/early doom still required).
- This is intentionally deferred. The Vault covers skipping; Frank covers next-move help; no courier work belongs in Milestones 1–6 (or 7 unless prioritised later).

---

## 5. Rules implementation checklist

Detailed unit tests must cover at least:

**Feed and setup**
- Pattern `[0,1]` alternation; one queue empty halfway; both equal; 3+ queues; pattern blocks; `[0]` drains queues in index order; fallback scan to next non-empty queue; initial fill consumes exactly `W`; feed exhausted leaves slot empty.
- `feedStream.length == sum(capacities)`; per-colour counts match; invalid colour counts rejected at validation.

**Boarding priority and cascade**
- Single bus takes multiple matching tourists including newly refilled ones; bus that fills departs immediately.
- Refilled tourist triggers an older parked bus; chain across multiple vehicles and departures.
- Fewest remaining seats wins over older bus with more remaining seats.
- Equal remaining seats → oldest parked wins.
- Newly arriving vehicle is newest and has no batch shortcut.
- Multiple parked vehicles of the same colour (legal, suboptimal) follow the deterministic priority.
- Parked vehicle with no matching tourists stays parked across multiple dispatches.
- Departure frees a bay; parking never exceeds `P`.
- Empty feed does not error; empty slots render correctly.
- No-op/rejected dispatch does not emit events, change state or start the timer. Blocked-tap feedback returns nearest blocker/corridor hints without mutating state.

**Exit corridors and peeling**
- Oriented footprint/pose geometry at arbitrary angles 0–359°; one forward corridor per vehicle, swept footprint to the garage boundary. Arbitrarily many blockers per corridor.
- Corridor blockers are derived from oriented pose geometry (fixed-point integer geometry, SAT) and must match flat `exitPaths`; invalid geometry rejected.
- Peeling removes all vehicles, and every non-empty subset produced by random removal keeps an unblocked vehicle.
- Validator rejects levels with a deadlocked remaining subset (blocker cycle), invalid angles/sizes, overlapping/touching or out-of-bounds rotated footprints, or mismatched exitPaths.
- Blocked-tap feedback for a blocked vehicle identifies nearest blocker deterministically; parking-full feedback is a different presentation path.

**Outcomes and invariants**
- Full parking at rest and not won → immediate deadlock loss.
- Garage empty with unfinished parked vehicles → immediate deadlock loss.
- State with legal dispatches but no winning continuation → exact solver marks `DOOMED_LOSS`.
- State with legal continuing dispatch → no premature loss.
- Win only when all vehicles departed; board empty guaranteed by validation counts.
- Auto-finish `can_auto_finish` requires non-empty garage, all remaining garage vehicles unblocked, and `free_bays >= garage_count`; it is false on wins, deadlocks, garage-empty states and states with any blocked garage vehicle.
- Any state satisfying `can_auto_finish` is winnable and `auto_finish` ends in `WIN`; brute-force oracle verifies equivalence on tiny levels.
- Auto-finish never triggers on the initial state of a validated level; validator rejects trivially auto-finishing levels.
- All reachable states preserve per-colour conservation and bay count.

**Determinism**
- Replaying the same dispatch sequence yields identical state + event sequence.
- Witness replay through runtime `apply_action` (auto-finish disabled) wins.
- Solver `Win(state)` agrees with brute-force enumeration on tiny levels; solution count agrees with brute-force count on tiny levels.
- `auto_finish` event stream is deterministic and consistent with the full-dispatch witness result.

**Lifecycle and UX (UI-level tests/manual)**
- Timer starts only on first legal dispatch; paused in modal/background; stops on outcome or auto-finish trigger (not after auto-finish animation).
- Rapid tapping during cascade queues taps FIFO; each queued vehicle dispatches one-by-one only after the preceding action resolves; duplicate same-vehicle taps are ignored; terminal outcomes clear the queue.
- Restart from any state returns to exact initial state; repeated restarts do not leak state.
- Back during READY opens confirm; Cancel resumes; Forfeit returns with no score.
- App background/kill produces no mid-level resume.
- A loss (immediate deadlock or early doom) lets the current cascade finish, shows the fail overlay only over the upper screen, leaves the waiting row/parking/garage visible and frozen, and does not auto-reset; only Restart resets.
- Auto-finish overlaps remaining dispatches, plays the final cascade, stops accepting input and shows the win result; timer value is the trigger time.

**Build flavors, themes and text/icon checks**
- Free export contains no `src/paid/**`, paid pack IDs, leaderboard/Play Games resources, SDK libraries, endpoints or online secrets; scanning the artifact fails CI if any sentinel is found. Paid export contains them.
- Free build has no config/flag that enables leaderboards; the no-op port is unused.
- Theme/palette swap tests: same level, same actions and outcomes under default and test palettes; ink mask recolours only mask regions, not skin/base; logical colour IDs unchanged.
- In-play UI uses icon/number layout with short English text where it clarifies actions/warnings (first release English-only; i18n later; Frank billboard/quips in JSON). Tutorial and demo paths teach by play, and text strings stay out of core/level data.
- Auto-play/demo mode triggers from 15 seconds of idleness on any view (no icon anywhere; gated by the on-by-default `autoPlay` setting; blocked while a run timer is active) and plays `level-0001` from its initial state to completion without changing save progress/scores while demo stays active; real input resets it, Settings/About/Vault/Levels icon actions remain available, and a board/Restart tap converts demo into a normal playable level reset to initial state.

**Vault and Frank meta-feature tests**
- Vaulting a level marks `vaulted=true`, not `solved`, abandons the run with no score/leaderboard/earning entry, and never auto-offers that level again.
- Vaulting the current level makes the next non-vaulted level available regardless of sequential unlocking; vaulting every level leaves Vault accessible with no crash.
- A vaulted level appears only in the Vault screen; winning it there marks it solved and removes it from the Vault; quitting keeps it vaulted.
- Vaulting remains available during RESOLVING/AUTO_FINISHING (aborts action/animations, timer stops, no score); solved levels cannot be vaulted; app background/back/restart after vaulting behaves correctly; vault state persists across app restarts and save migrations.
- `next_winning_action(state)` returns a legal dispatch that leads to a winnable state whenever `Solver.solve(state).winnable` is true, and returns no move when it is false; brute-force oracle agrees on tiny levels.
- Frank call on a winnable state increments hint count, marks run hinted, applies score penalty, and highlights the returned garage bus only (no auto-dispatch, no state change, timer unaffected).
- Frank call on a doomed state returns no highlight and charges no hint/score (early-doom overlay still functions).
- Hinted scores are strictly below any clean score for the same level, never negative; clean and hinted bests are kept separately; leaderboards rank clean above hinted.
- Frank quips rotate from the localized table, no duplicate/quip if not desired; angry face + highlight animation works on every theme without relying on colour alone.

---

## 6. Presentation and UX

### 6.1 Screen structure (portrait)

From top to bottom:

1. **Queue area:** vertical columns of tourists, clipped viewport; front tourist nearest waiting row; scrolling reveal as feed advances. Backgrounds neutral and low-contrast so colours read clearly.
2. **Waiting row:** `W` single-tourist slots, horizontal; empty slots visibly vacant. This area visually connects queues to parking.
3. **Bus terminal (parking area):** `P` platforms (4–7) in **one horizontal row**, each angled at 45° (nose upper-left) above a horizontal drive lane. Arrivals enter from the right along the lane and turn nose-in; full buses reverse tail-first out of the slot into the lane and drive off to the left (no upward fade). Terminal vehicle display scale is independent of the garage camera feed scale. Loading/boarding animation occurs in the angled bay; empty platforms are visibly vacant; parking-full cue shakes the terminal/platforms.
4. **Garage:** a chaotic separate location, viewed as a **CRT camera feed** (bezel + subtle scanline/vignette overlay), not a grid. Buses are fully 2D top-down art rotated to arbitrary core angles 0–359° with oriented footprints. There is no fixed exit lane or target spot; an unblocked vehicle drives straight forward at its facing angle out of the camera viewport, disappears, then reappears from the right into the terminal lane. Blocked vehicles move forward until touching the nearest blocker; the blocker starts shaking only at contact while the bumped vehicle backs off. **No chevrons and no persistent blocked/unblocked markers:** direction is read from bus design cues (dark front windshield/mirrors/headlights/destination board vs louvred rear engine deck/exhaust/tail lights); players discover blocks via bumper-car taps. No counts.
5. **Persistent top bar:** evenly spaced across views — Vault left, Levels centered between Vault and Restart, Restart center on the level page, About centered between center and Settings, Settings right; no on-screen Back button (Android Back/Escape). Persistent vault count badge whenever >0. No running timer or counts. **Call Frank** is an interactive “Better Call Frank” roadside billboard in the upper queue area rather than a HUD button. Short English text is allowed in dialogs/settings labels; Frank's billboard headline and rotating quips remain in the localized table. Modals close on backdrop tap.

When the level is small, empty vertical space is fine; do not stretch vehicles into unreadable shapes. Layout uses anchors/safe-area insets so tall phones and notches work. Later hard levels may have 20–30 vehicles; garage density and touch-target size then become the limiting layout factors and must be tested before accepting such levels.

### 6.2 Visual language

- Vehicle types are distinct silhouettes and lengths, tied to capacity classes. Tourist-operation naming: no school buses. Trial table frozen in Milestone 3 (double-decker readability still to confirm in M4/M5 playtests):

  | Type | Provisional seats | Notes |
  | --- | ---: | --- |
  | Car | 4 | Shortest; baseline unit |
  | Minibus | 8 | |
  | Coaster | 12 | |
  | Long bus | 16 | Replaces the former "school bus" label |
  | Double-decker | 24 | Candidate only; tall and long; check phone readability, parking-bay fit and solver cost before committing |

  These numbers were frozen as the Milestone 3 trial table (`data/vehicle_types.json`: car 4, minibus 8, coaster 12, long bus 16, double-decker 24). Changing a capacity requires re-validating every level using that type and updating its contentHash. Double-decker remains the candidate top class to validate in M4/M5 readability/fun playtests before heavy use.
- No numeric labels, seat pips or counts on vehicles. Length/height and type must carry capacity intuitively. If players cannot predict when a vehicle fills, adjust silhouette/scale or reduce capacity classes rather than adding numbers.
- Terminal platforms must fit the longest/tallest vehicle while keeping smaller vehicles readable; M5 uses independent terminal vs garage scales fitted per platform pitch/zone so a 16-seat long bus or 24-seat double-decker fits the 45° slot without forcing a second row (calibration: P=7 worst-case short side 44.1–44.6 logical px across 9:16–9:21).
- **Themes and colour:** logical palette IDs (`red`, `blue`, `green`, `yellow`, `purple`, `orange`) live in data and map through the active theme (section 4.8). Default theme chooses distinct hues and luminance. All themes — including colour-blind/symbol-only, C64-style 16-colour pixel, ZX Spectrum-style 8-colour + bright and ASCII/Hack-style — are defined by theme token tables and optional renderers, never by rules changes.
- **Ink-mask art:** tourists share one neutral base + colourable ink masks; only masks are tinted by the tourist's logical colour. Vehicles likewise use neutral body art tinted by ink plus theme icon overlays. This reduces artwork and package size and makes themes cheap.
- No raw emoji for gameplay-critical colour coding; custom art later. Emoji-style faces may inspire tourist characters.
- No annoyed expressions in v1; tourist idle animation can be subtle (blink, sway) and purely cosmetic.
- **Icon-driven with short text:** the UI uses symbols/numbers plus short English text where it clarifies controls/warnings (first release English-only; i18n later). Frank is an original anthro bunny in a suit; his billboard headline/quips remain localized via the text table.

### 6.3 Animation and input lock

- The UI state machine: `BOOT → READY → RESOLVING → READY | AUTO_FINISHING | WON | DEADLOCK_LOSS | DOOMED_LOSS`; overlays/dialogs add `CONFIRM_FORFEIT`, `CONFIRM_VAULT`, `FAIL_OVERLAY` and `RESULT_PANEL`.
- In `READY` (and during `RESOLVING`/feedback animations), taps on vehicles are accepted immediately against the latest logical `GameState` (no FIFO wait/preview queue). Each legal dispatch calls core once synchronously; presentation launches the garage exit → lane approach → park job first and holds that action's boarding/refill/departure followup triggers until the bus actually parks at its platform. A bus with no vacant platform waits unassigned before entering the lane; whenever any platform becomes vacant the waiting approach line is re-evaluated FIFO and the first bus receives that slot. Followup triggers run in dispatch/logical order. Different buses/slots run fully concurrently; only same-bus motion chains sequentially; the shared drive lane is single-occupancy with approaching buses prioritized over waiting departures (a departure checks the lane is free of other departures and approaching buses). Persistent top-bar controls (Vault top-left, Levels next, Restart top-centre, Settings top-right) stay active during all active states/cascades and result/fail states: Android Back/Escape, Levels or Settings pauses tracked animations + timer and opens the confirm/settings modal and resumes on cancel/close; Restart aborts animations/jobs and immediately rebuilds the initial state; Vault opens the forfeit warning and, on confirm, aborts animations/action, stops timer, vaults the current level and opens the Vault screen. End-state/overlay/menu input is handled by overlays; terminal outcomes wait only for active triggers to settle before showing the result/fail overlay (timer/logical outcome already stopped at trigger).
- On valid dispatch: call core once with `auto_finish:false` (keeping state ONGOING even if auto-finish condition becomes true) and update logical state; trigger the dispatch arrival job non-blocking, then when the bus parks fire its followup boarding/refill/departure events non-blocking in parallel (cycle index staggers waves); return to `READY` when triggers settle or show terminal overlay. **Steady-state auto-resolution:** only when all visual jobs/queues settle into an idle state and `can_auto_finish` holds does `_maybe_start_auto_resolution` start auto-resolution (stop timer, lock input as AUTO_FINISHING, dispatch remaining buses, win). While animations play the player can still tap remaining garage buses manually; auto-resolution may never trigger if the player finishes first.
- **Blocked tap:** tapped vehicle moves forward along its facing angle to exact contact with the nearest blocking vehicle; the blocker stays still during the approach, then starts shaking at contact while the tapped vehicle backs off to its original spot. Feedback is non-blocking and other legal taps can apply concurrently. Contact distance comes from core fixed-point geometry; animation is presentation-only. State, timer and save are untouched.
- **Parking-full tap:** distinct quick cue (vehicle nudges toward parking while the parking indicator/bays shake), no state change, timer not started. Must not look identical to a blocked-vehicle bump.
- **Garage exit/terminal arrival/departure animation:** an unblocked vehicle drives straight forward at its facing angle until clipped by the CRT garage viewport; no route between garage and terminal is shown. It reappears from the fixed right side in the drive lane (heading west), waits off-screen for the lane/platform if necessary, slides to the target platform approach once it has the lane, and turns 45° nose-in; only on arrival does boarding evaluation begin. A full bus backs out tail-first along the slot axis into the lane after its boarding token flight, turns west and drives off the left edge (no upward fade). Multiple buses can exit the garage concurrently, but the drive lane is one-bus-at-a-time: approaching buses queue first, departures wait until lane is clear of departures and approaches, and the same bus's motion chains sequentially. Starting durations (tune by feel):
  - vehicle leaves garage / lane approach / turns into bay: ~180–300 ms;
  - each boarding step + refill: ~70–120 ms;
  - departure reverse-out + drive left: ~350–450 ms;
  - outcome/overlay appears after a short pause (~150 ms).
- **Auto-finish animation:** document originally said after detection; post-M5 workflow detects/triggers auto-resolution only in a steady idle state after all arrivals/boarding/departures settle. Reaching the candidate condition does NOT lock input; player can continue manually. When auto-resolution starts, stop the timer and lock gameplay input; send all remaining garage vehicles off-screen/into parking with overlapped or simultaneous animations, then play the final boarding cascade to the win result. Presentation may simplify/overlap dispatch travel as long as the result is understandable.
- **Loss preservation:** when deadlock/early doom is determined, finish any in-progress cascade animation first, then show the compact fail overlay over the upper screen. Do not dim or replace the main board with a full-screen modal; leave waiting row, parking and garage visible. Do not auto-reset; Restart is the only reset action.
- Long cascades must not become tedious. Since all events are already computed, presentation can accelerate after a threshold (e.g. speed ×1.5 after 8 events, ×2 after 16) or shorten refill flights while keeping boarding readable. Target maximum perceived wait per action around 2 seconds even on large cascades. Test on device.
- Never let tweens or animation callbacks change state. Restart while resolving should either be disabled or safely kill the animation queue before rebuilding the board.
- Taps during cascades/feedback apply immediately against the latest logical state and trigger their animations non-blockingly in parallel (no FIFO wait; duplicate taps for an already-dispatched bus are rejected by core; active jobs/visuals cancel cleanly on restart/vault/forfeit/leave).

### 6.4 Outcome presentation and icon-driven onboarding

- **In-play copy:** icon/number layout with short English text where useful (Vault forfeit warning, confirm/settings labels/labels); English-only for first release, broader i18n later. The queue billboard headline and Frank's quips remain localized via JSON; store/legal/platform-owned text lives outside the game.
- **Win:** all vehicles gone; result panel shows final total in the star header plus word/number rows **Target** (base score), **Timer** (time loss) and, when hinted, **Frank** (hint penalty); clean-score row omitted, elapsed seconds not shown. Persistent evenly spaced top bar Restart/About/Settings remain available, Android Back leaves (directly once run is resolved); a labelled **“Next level”** button with glyph is shown when available, and finishing the last level in a tier loads the first level of the next-higher tier. First clean win unlocks the next level as usual. A hinted win shows a real-Frank portrait assisted badge (`×calls`) and records hinted best separately; clean bests rank above hinted.
- **Fail overlay (immediate deadlock and early doom):** compact fail modal over the upper part of the screen while the final board stays visible and frozen; displays “Out of valid moves” text with a large in-modal Restart icon, and top-bar Restart, Vault, About and Settings and Android Back remain available. No score. Never auto-reset; the player studies the board as long as desired, then restarts or vaults when ready.
- **Auto-finish:** no extra prompt; overlapped dispatch animation, final cascade and then the normal win panel.
- **Back confirm:** short text dialog (“Leave level?”, Cancel / Forfeit) warning that the current run is lost. Triggered by Android Back/Escape (no on-screen Back button). Timer/animations pause while open; cancelling resumes.
- **Tutorial through play + auto-play mode:** tutorial levels introduce one mechanic at a time without wordy tutorials. Auto-play/attract mode has **no icon**: a shared 15-second idle timer (reset by taps/drags/keys/wheel, ignoring hover mouse motion) triggers demo from any view only when no run timer/active cascade is in progress, gated by the on-by-default `autoPlay` setting; `AppRoot._show_demo()` auto-plays `level-0001` from its initial state using the exact solver witness. For tutorial clarity it highlights each garage bus before dispatching it, plays the witness one bus at a time (auto-resolution bypassed in demo), and shows no score screen at the end (loops instead). It keeps the full top bar (Vault opens Vault screen, Levels exits to level select, About/Settings open with all toggles working in demo too), and never writes progress, scores or timer state while demo remains active. Settings/About/Vault/Levels icon taps execute their icon action while demo stays demo; tapping the board or Restart converts the screen into a normal playable level reset to its initial state with normal timer/save/score/Next level wiring. The playback loop waits through Settings/confirm modals instead of ending, and toggling Auto Play off/on then closing resumes on idle. (Implemented in `AppRoot._show_demo` / `LevelScreen.demo_mode`.)

### 6.5 Vault UX (skip/archive)

- **Button:** a large bank-vault-door icon always in the top-left corner in every view (level select, Vault screen, level play, result/fail), always opening/showing the vaulted-levels screen. Its badge count is drawn in all views whenever the vault is non-empty (>0). A separate **Levels** icon centered between Vault and Restart returns to level selection (direct from Vault/auto-play/resolved/idle, leave-confirm only during an active run).
- **In-level warning:** tapping top-left Vault opens the short warning “Entering the Vault will forfeit the current level.” (Cancel / Enter Vault) only while a run is active (timer running or unresolved cascade/auto-finish); confirming abandons the run (no vault flag) and opens the Vault screen. Before first dispatch and after a resolved run it opens the Vault screen directly. Timer/animations pause while open; Cancel resumes.
- **Vault-door action on Level page:** the final vault-door image sits beside the Frank billboard in the queue header and triggers vaulting (confirmation only during an active run; hidden on solved levels). It plays the comic vacuum/suction pulling all tourists (queue columns and waiting row) into that on-page vault-door image (no overlay vault icon), marks the level **vaulted**, and then automatically loads the next non-vaulted level in the board view (level select if none).
- **Aftermath:** toast-free; the vault badge increments/persists. The vaulted level is skipped by auto-advance/next-level progression and never offered automatically again, but remains **visible** in the level explorer category (dimmed, non-selectable, vault emblem bottom-right). No score, stars, solved mark, leaderboard entry, hint count or earning credit. The run is discarded.
- **Vault screen:** bank-vault interior/grid of vaulted level cards with the same top bar (Vault top-left active, Levels next returns to level select, About/Settings right); tap a card to play it normally. Solving removes it from the Vault and marks it solved; leaving without solving keeps it there. No special penalty in the Vault.
- **Progression:** each ARPG tier unlocks from its first level (first level of every tier always playable; subsequent levels sequential inside that tier). Vaulting skips the level for next-level progression and makes the next non-vaulted level reachable; if all remaining are vaulted the explorer still lists all cards and Vault remains accessible.
- **Animation/interaction:** top-bar Vault stays active during RESOLVING/AUTO_FINISHING and from fail overlay; after confirmation it aborts in-flight action/animations, stops the timer, syncs presentation to last applied state and runs the suction flow. Solved levels cannot be vaulted/hide the board door. UI.VAULTING input-locked during the short suction animation.

### 6.6 Call Frank UX (next-move hint)

- **Billboard:** interactive “Better Call Frank” roadside billboard in the upper queue area (tutorial/easy/medium/hard, READY only; never during cascades). Shows an original human-sized anthropomorphic bunny-in-a-suit advert, localized headline, and a star “-10%” cost cue; no top HUD button.
- **On tap:** call `Solver.next_winning_action`.
  - If a winning move exists: increment hint count for the run, mark it hinted/applies penalty, show the **angry bunny Frank face** with a rotating short localized quip (examples: “I'm busy”, “You again”, “Did your operator license expire?”), and highlight the garage bus to tap with a pulse/glow/unique highlight + optional vibration. The player must still tap; after a short timeout/next input the highlight may fade. No auto-dispatch, no sequence preview, no state change.
  - If no winning move exists: no highlight and no hint charge; Frank may show an angry/neutral quip or simply no result, and early-doom remains authoritative.
- **Timer/agency:** hidden timer keeps running; only the player's tap dispatches. Frank can be called again later; each successful call adds penalty.
- **Scoring:** hinted runs have a small Frank/assisted badge on result and leaderboards; see section 9.2. Clean scores always rank above hinted scores; hinted score floors at zero.
- **Quips/localization:** stored in `data/i18n/frank_quips.json` (billboard + JSON rows with `key`, `en` and optional locale fields; English fallback). Other UI strings are short English text for the first release (i18n deferred). Rotating list of 8 short playful quips; angry bunny Frank face is the visual anchor; no instructions or tutorial text from Frank.
- **Themes:** highlight must work on every theme and not rely on hue alone (outline pulse + vibration/icon marker); Frank icon/face can be restyled per theme later, but default Frank art ships in v1.

### 6.7 Audio (polish phase)

- Short, non-fatiguing cues: dispatch putter, boarding blip (pitch rises with cascade length), departure chime, invalid tap thud, win jingle, deadlock tone, vault suction/whoosh and Frank phone/grunt. No continuous engine noise.
- Master / SFX / music toggles in settings; settings saved locally. Audio must never gate input; animations resolve on logic events regardless of sound.
- Haptics optional later.

---

## 7. Persistence and lifecycle

### 7.1 Local save

`user://save.json`, versioned:

```json
{
  "saveVersion": 1,
  "settings": { "sound": true, "music": true },
  "levels": {
    "tutorial-01": {
      "solved": true,
      "solvedClean": true,
      "vaulted": false,
      "bestScore": 1234,
      "bestCleanScore": 1234,
      "bestHintedScore": null,
      "rulesVersion": 1,
      "scoreVersion": 2,
      "updatedAt": "2026-12-24T12:00:00Z"
    },
    "easy-004": {
      "solved": false,
      "solvedClean": false,
      "vaulted": true,
      "bestScore": null,
      "bestCleanScore": null,
      "bestHintedScore": null,
      "updatedAt": "2026-12-24T12:05:00Z"
    }
  },
  "pendingLeaderboardScores": []
}
```

- Write atomically: write `save.json.tmp`, fsync/close, replace `save.json`, keep a backup. On load failure, fall back to backup or start clean without crashing.
- Never store mid-level state. Restart/forfeit leaves saved results untouched.
- A **win** (clean or hinted) sets `solved = true` and updates `bestScore`; keep `bestCleanScore` and `bestHintedScore` separate so hinted runs never overwrite clean bests. Frank hint calls are not persisted individually beyond the resulting flagged score; the run's hint count/penalty is computed on the result screen. `solvedClean` is true only for unassisted wins.
- **Vaulting:** sets `vaulted = true` without setting `solved`; discards any best/score for that abandoned run. Vaulting an unsolved level leaves `bestScore` empty unless it was solved before (solved levels are not vaulted). On winning a vaulted level, set `solved = true` and `vaulted = false`. Auto-advance/unlocking skips `vaulted` levels and treats vaulting as progression past that level; persisted `unlocked` state may be derived from `solved OR vaulted` for prior levels.
- `pendingLeaderboardScores` and any sync fields belong to the **paid** build only; the free build omits the queue, URLs, IDs and related code. Local solved/vaulted/best-score records exist in both editions.
- Save version migrations should be small pure functions with tests (including `vaulted`, `solvedClean`, clean/hinted bests).

### 7.2 Input and Android lifecycle

- Force portrait orientation at project/Android manifest level; handle display cutouts with safe-area margins.
- Intercept Android back:
  - in `READY`/`RESOLVING`/`AUTO_FINISHING`: Android Back/Escape opens the short-text forfeit-confirmation dialog (“Leave level?”, Cancel / Forfeit), pauses timer and tracked animations; cancel resumes both;
  - in `RESOLVING` or `AUTO_FINISHING`: ignore or defer until animation finishes, then behave as READY/WON (do not interrupt state machine mid-event);
  - during `FAIL_OVERLAY`: allow Restart or Back; do not lose the frozen board just because the overlay is dismissed;
  - in a dialog: Cancel closes it; otherwise navigate only via dialog buttons.
- App pause/background: pause timer; if process survives, continue in-memory on resume with timer paused. If OS kills process, unfinished run is lost; next launch returns to menu/level select.
- No save-writing during active level (except settings). No mid-level crash recovery.
- Losses never auto-reset; the fail overlay stays until Restart/Back, even after pause/resume.
- Screen sleep: allow normal device behavior or keep screen on during active level; decide in polish. Not a rules concern.

---

## 8. Level solver and early-doom design

### 8.1 Exact solvability

A state is **winnable** if:
- all vehicles have departed (win), or
- there exists at least one legal dispatch leading to a winnable state.

Otherwise it is losing. This is an OR-search over legal dispatches; the game is single-player and deterministic, so there is no adversarial AND layer.

Properties:
- Each dispatch removes one vehicle from the garage, so recursion depth ≤ number of vehicles and cycles are impossible.
- Legality of a dispatch requires at least one clear exit corridor (computed from `exitPaths`/remaining garage set) and a free bay. The geometry lookup is cheap and depends only on the remaining-garage bitmask.
- Search memoises `winnable(state)` by canonical state key. For exact counts, memoise both boolean and count.
- The same function powers early doom, witness extraction, solution counting and CI validation. Do not maintain a separate "runtime heuristic".
- Auto-finish (`can_auto_finish`) is checked before the solver call in runtime to skip unnecessary proofs on forced wins; the solver itself still searches normal single-dispatch play, and witness replay never uses auto-finish.

### 8.2 Solution counting

- A **solution** is a complete sequence of vehicle IDs dispatched from the initial state that ends in a win. All vehicles appear exactly once in a winning sequence.
- Automatic boarding order is fixed by rules and is not a choice.
- Count via DP: `count(win_state)=1`; for non-terminal state, `count(s)=sum(count(next(s,a)))` over legal actions `a`; losing states contribute 0.
- Use arbitrary-precision counting offline (decimal strings in JSON). For giant counts, cap at a threshold (e.g. 1,000,000) and set `solutionCountCapped = true`.
- Buses with identical appearance in different garage positions are still separate IDs and count as distinct first actions. Raw counts can inflate on symmetric layouts; use them as one metric, not the sole difficulty measure.

### 8.3 Early-doom UX and solver performance

- After every cascade, evaluate in order: win, auto-finish trigger, immediate deadlock, then ask the exact solver whether the new state is winnable.
- If not winnable, set `DOOMED_LOSS`, stop the timer, let current animations finish, then show the compact fail overlay over the upper screen. Preserve the final board and wait for explicit Restart/Back (section 6.4).
- This can end a run while legal dispatches remain. That is the desired "automatic judgment" and must be exact.
- Performance strategy:
  1. Benchmark `Solver.solve` per action on a low/mid-range Android device for the prototype level and for denser generated levels, including 20–30-vehicle candidates.
  2. Keep per-action solver time below the animation time where possible by running it during the cascade animation on a worker thread (returning to main thread via `call_deferred`).
  3. If state spaces grow too large for a quick exact on-device proof, precompute the reachable state graph offline. Ship either a compact set of losing-state hashes (with collision-free checking at build time) or a small decision table. Validation rejects levels whose proof cannot be packaged reliably.
- The user never sees a progress spinner for doom detection; if it cannot be made instant, the level is not eligible for that packaging format.

### 8.4 Offline level pipeline (Milestone 4+)

1. **Define candidate:** choose tier, `W`, `P`, colours, vehicle capacities, queue colours, feed pattern and oriented garage poses/angles. Use `tools/layout_generator.gd` to place non-overlapping arbitrary-angle footprints, derive forward blockers and filter peeling-valid layouts; ensure colour capacity/tourist equality by construction.
2. **Solve and count:** exact solver proves winnability, extracts one full-dispatch witness and counts/caps solutions; collect metrics.
3. **Filter:** reject unsolvable, over-budget search, trivial, degenerate, or initial-auto-finish candidates. Reject candidates with 20–30 vehicles if solver latency or display density exceeds budget.
4. **Validate:** structural + corridor geometry + peeling + solver + layout checks; confirm initial state is not auto-finish.
5. **Curate:** human reviews readability, fun, cascade feel and fairness; adjust templates/parameters.
6. **Freeze:** write canonical JSON + solver metadata + content hash; do not edit after release; CI re-verifies every pack.

### 8.5 Scaling toward 20–30 vehicles

- Easy/medium levels stay small (roughly a handful to ~12 vehicles) so the loop is readable and fast. Hard/expert levels may grow to **20–30 vehicles**, but only after measurements:
  - measure reachable states, solve latency (desktop/offline and device), memory, and early-doom lookup size per candidate tier;
  - measure touch-target density, visual clutter and cascade duration on a phone;
  - track human fun/frustration by playtest — a level that is mathematically fine but visually cramped or tedious is rejected.
- Keep all ceiling decisions data-driven; do not hard-code "max 12" into the core or level format. Encoder/validator should support larger vehicle counts from the start, with generator filters and tier budgets doing the gating.
- If solver state spaces grow too fast for exact on-device early doom at 20–30 vehicles, precomputed losing-state sets / worker-thread solving are required, and content may need to cap counts where those fail. This is a planning risk, not a blocker for the 6–8-vehicle prototype.

**Generation approach:** start with a small library of hand-authored/template layouts per tier, then add constrained random generation. Random candidates are cheap; the solver is the gate. Plan-first construction (choose a target dispatching order and engineer queues/blockers so it wins) is useful for teaching mechanics and for unique-solution expert levels. Do not require uniqueness except where intentionally designing expert puzzles.

**Difficulty inputs (draft):** winning first moves, losing first moves, solution count (capped), forced states, trap states, colours, vehicle count (up to 20–30 on later hard tiers), average capacity, parking pressure `P`, waiting width `W`, queue pattern complexity, cascade length, auto-finish frequency, and hidden-tail dependence. Combine with playtest results; do not let one metric define difficulty. A level that mostly auto-finishes is not hard.

**Hidden-information fairness:** the solver uses the real feed. For easier tiers, prefer levels where early decisions remain winning across plausible next feed extensions or have many winning first moves; avoid "guess the unseen colour" traps. Expert levels may be tighter and require retries/memorisation. Call Frank (score-penalised next-move hints) is available when stuck; no free hints. The Vault is always available for skipping.

**Analysis tooling (optional but useful):** batch reports of solution counts, branches, forced/trap state maps, and per-level search node counts; a debug "show blockers/unblocked" overlay; replay-from-witness for QA.

### 8.6 Next-move hints (Call Frank)

- `Solver.next_winning_action(level, state)` returns one legal dispatch that leads to a winnable state whenever `solve(state).winnable` is true; null otherwise. It is read-only and must agree with full search/oracle tests.
- It uses the same exact solver/memo cache as early-doom checking; after every action the run-level cache already knows child winnability, so extracting the first winning child is cheap. If no cached result exists, run the search on demand (same latency budget as early doom; benchmark on device). If the packaging strategy for large levels uses only precomputed losing-state hashes, hints need an additional winning action/policy lookup or on-device search; otherwise Frank is unavailable on those levels (or they are excluded from such packaging). Milestone 3 chose on-device exact memoised solving for current/M4-sized levels with measured budgets (D-033) and worker-thread/precomputed lookup fallback for over-budget large levels. Never show a hint that has not been proven winning.
- Hints do not alter solver offline witness generation, level validation, solution counts or schema. Runtime hint calls only increment a UI/score counter and mark the run hinted; they do not mutate `GameState` until the player taps the highlighted bus.
- Frank can be called repeatedly on later READY states; each successful call costs another penalty. Calling on a doomed state returns no move and charges nothing.

---

## 9. Difficulty, scoring and content plan

### 9.1 Difficulty tiers

The visible level-explorer difficulty tiers use ARPG names and colors; `tier` values in level JSON are `common`, `uncommon`, `rare`, `epic`, `legendary`. At the post-M5 wrap-up, 25 verified levels (`level-0001`…`level-0025`) were sorted by scoring `baseScore` and balanced into 5 levels per tier (~20% each) by `tools/index_levels.php`:
- **Common (white/grey):** easiest / tutorial-range base score.
- **Uncommon (green):** easy range.
- **Rare (blue):** medium range.
- **Epic (purple):** hard range.
- **Legendary (orange/gold):** hardest range (e.g. highest baseScore levels; currently populated).

Each tier is its own unlock path: its first level is always playable, later levels unlock sequentially within that tier. Exact thresholds are tuned via solver reports + playtests; “more colours” is not automatically harder. `tools/index_levels.php` re-computes the quantile distribution whenever content changes (pre-release), renumbers files/IDs and updates pack manifests/specs; save progress is expected to reset when IDs change.

### 9.2 Scoring (finalized; `scoreVersion = 2`)

Final algorithm (documented in GAME_RULES §9; M3 placeholder used `scoreVersion = 1` and is superseded):
- `ratio = losingStates / max(1, winningStates)` from the offline exact solver metrics.
- `baseScore = 1000 + round(1000 * ratio)` (nearest integer, halves up); fixed per level version.
- Timer starts on first legal dispatch and stops at win/loss/auto-finish trigger. `elapsedSeconds = floor(elapsed_ms / 1000)`; `timeLoss = min(elapsedSeconds, floor(baseScore * 10 / 100))`; `cleanScore = max(0, baseScore - timeLoss)` (max 10% time deduction).
- Call Frank: `hintPenalty = floor(cleanScore * 10 / 100)` per successful call (fixed linear step, e.g. 7356 → 735 per hint); `finalScore = max(0, cleanScore - hintCalls * hintPenalty)`. Calls with no winning move are not charged. Hints mark the run `assisted`; clean and hinted bests are stored separately.
- Failed runs and Vaulting score nothing; Vaulting has no assisted flag/leaderboard entry.
- Result screen shows icon/number breakdown: base score, time loss, clean score, hint penalty, total. Auto-finish stops the timer at trigger; animation time is excluded.
- Save `rulesVersion`, `scoreVersion`, `levelId`, `score`, `assisted`; no per-factor breakdown persisted. Bump `scoreVersion` on any scoring change (`scoreVersion = 2` is the finalized formula; do not reuse placeholder scores).
- Leaderboards (paid-only, later) scoped to one level version; clean entries rank above hinted entries (never allow hinted to outrank clean); hinted score floors at 0. Vaulted levels never appear until actually solved.

### 9.3 Content volume

- Milestone 2–3: 1 prototype level.
- Milestone 4: 15–25 calibration levels across tiers; confirm capacity table, `W`/`P` bands (parking target 4–7), solver budgets, and vehicle-count limits per tier (up to 20–30 on hard/expert only if measurements allow).
- Milestone 5 (complete) + wrap-up: 25 verify-level campaign (`level-0001`…`level-0025`), including all five frozen vehicle types, mixed fleets (P5–P6) and two playtest levels with 10 and 16 waiting slots; balanced 5-per-ARPG-tier via `tools/index_levels.php`; PHP `tools/create_levels.php` wraps the Godot exact-solver generator with duplicate-hash rejection for new unique files. Broader expansion toward 50–100+ curated levels continues alongside human playtests; generator proposes, humans select and order — do not ship a level just because it says solvable; it must be readable and fun.
- Level order: introduce one new idea at a time (first cascade, first jam, first blocked colour, first multi-queue pattern, etc.). No tutorial prose: teach with level design, visual feedback and an optional demo mode.

### 9.4 Free and paid content split (draft; counts finalised after pipeline velocity)

- **Free edition:** complete, finite, fully playable experience — tutorial plus a substantial base pack spanning all mechanics and a satisfying difficulty ramp, with an ending/credits state (icon-based). No ads, no ads-for-levels, no purchases.
- **Paid edition:** includes the free pack plus multiple large additional packs (e.g. more easy/medium/hard/expert levels, larger 20–30-vehicle challenges, new queue/vehicle mixes) and later the paid-only per-level leaderboards. One-time purchase; no subscription/consumables.
- Build manifests keep paid levels absent from the free artifact. Both packs are verified by the same offline solver/CI pipeline.
- User-facing store copy explains content differences; the in-game UI does not nag or use prose.

---

## 10. Testing and quality strategy

### 10.1 Automated tests

- **Core unit tests:** run headlessly via Godot CLI (`godot --headless --path . --script res://tests/run_tests.gd`) or a thin custom runner; avoid test-framework dependency for core.
- **Scenario tests:** fixed JSON levels or in-memory states covering every rule in section 5.
- **Differential/oracle tests:** on tiny levels, brute-force enumerate all dispatch sequences and compare winnability, witness validity and solution count with the solver.
- **Property/fuzz tests:** generate valid random exit-corridor layouts/vehicles/feeds (single- and multi-corridor); apply random legal dispatch sequences; assert conservation, bounds, peeling/unblocked invariant, auto-finish correctness, deterministic outcome, no crashes.
- **Replay tests:** every shipped level's witness replays via the real engine with normal dispatch semantics (auto-finish disabled); event list deterministic.
- **Auto-finish tests:** property test that any `can_auto_finish` state yields a win via `auto_finish`; compare with solver; ensure initial states are rejected and timer behaviour is trigger-time.
- **Build flavor tests (CI):** export/inspect free artifact for absence of paid-only files, plugin libs, IDs, URLs and sentinel strings; verify paid artifact has them. Test that free build exposes no leaderboard UI or online code path.
- **Theme tests:** palette/token swap doesn't change outcomes; ink masks tint only ink areas; contrast checks on theme palettes (once themes exist).
- **Save tests:** load/save roundtrip, corrupt file fallback, best-score-only-if-higher, version migration.
- **CI:** run on pushes/PRs; fail on any test, level verification failure or leaked paid content in free artifact. Signed Android release builds are separate/tagged.

### 10.2 Manual QA checklist

- Android back on READY, during cascade, in AUTO_FINISHING, in dialogs, on win panel and while FAIL_OVERLAY is showing.
- Home/background/resume; kill process from recents; no partial resume; loss overlay survives pause/resume.
- Rapid multi-touch during cascade; double-tap same vehicle; taps on blocked/full states trigger the right bump/parking-full feedback and never change state/timer.
- Loss (deadlock and early doom): in-progress cascade finishes, compact fail notice appears over the upper screen, waiting row/parking/garage remain visible and frozen, no auto-reset, Restart resets, Back leaves.
- Auto-finish: triggered when expected, overlapped dispatch animation plays, final cascade wins, timer stops at trigger time; doesn't trigger when any garage vehicle is blocked, parking lacks room or garage is empty.
- Icon-driven comprehension with short text support: a first-time player can learn from tutorial levels/demo mode, with short English labels/warnings where helpful (English-only first release; i18n later). Frank's text remains in the localized table.
- **Vault flow:** vault button on READY/fail overlay; bank-vault-door icon + comic tourist suction animation; level disappears from auto-advance and appears in Vault; next non-vaulted level unlocks; vaulted level not solved/no score/no leaderboard entry; replay from Vault; win removes it from Vault; vaulting disabled during cascades; vault count/badge works; all-vaulted state doesn't crash; survives restart.
- **Call Frank flow:** “Better Call Frank” queue billboard while READY; angry bunny Frank face + short localized quip; exact garage bus highlighted (glow/outline/vibration, not colour-only); player taps the highlighted bus; no auto-dispatch; no winning move means no highlight and no hint charge; repeat calls add penalty; timer unaffected; highlighted bus is actually a winning move (oracle/QA); highlighted result fits on screen with many buses.
- **Hint scoring:** hinted result shows Frank/assisted badge; hinted score ≤ clean score, floor 0; clean and hinted bests stored separately; leaderboard ranking clean above hinted.
- Auto-play on idle: starts after 15s without input on any view (level select, Vault, fresh/resolved level screens) unless a run timer is active, no icon anywhere; real input resets timer (hover mouse motion ignored); setting toggle defaults on and can disable; plays automatically; Settings/About/Vault/Levels icons still run their action while demo stays demo; board/restart tap converts demo to a normal playable level reset to initial state (normal save/score/Next level); Android Back/Levels exit demo; no progress/score saved while in demo.
- Phone sizes 9:16, 9:19.5, 9:21; notch/punch-hole; gesture navigation. High-density garage layouts (up to 20–30 vehicles) remain tappable/readable.
- Low-end device frame pacing, cold start, app size, battery (no continuous heavy effects); solver latency on hard/large levels.
- Restart spam; restart immediately after win/loss; fresh install vs upgraded save.
- Light/Dark/System theme selector readability in bright light and low brightness; System follows phone dark mode by default; full alternative themes (colour-blind/retro) remain post-v1.
- Free and paid editions install side by side with distinct package IDs; free build shows no leaderboard entry points or online behavior.
- Complete all tutorial/easy levels without external explanation to validate clarity.

### 10.3 Useful diagnostics

- Debug build flags: show FPS, state/outcome, legal actions, exit corridors and nearest blockers, unblocked highlight, witness overlay, solver latency, animation queue status, auto-finish state. Disabled in release.
- A deterministic replay/seed log for local reproduction of any bug (no personal data).
- Build metadata screen/inspector (debug) shows flavor, game version, rules/schema/score versions and included pack IDs.

---

## 11. Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Rule ambiguity causes solver/game disagreement | Medium | High | Single shared rules module; exact spec; witness replay + tests; version bump and full re-verification on rule change. |
| Solver/state-space explosion on 20–30-vehicle levels | Medium | High | Measure state counts/latency per tier; generator filters; precomputed losing-state sets or worker-thread solve; cap vehicle counts where latency or fun degrades; keep large levels for later hard tiers. |
| Early-doom search too slow on device for larger levels | Medium | Medium | Check auto-finish before solving; benchmark early; target <50 ms; run during animation on worker thread; precompute losing-state lookup offline; reject over-budget levels. |
| Cascade animations too long or confusing | Medium | Medium | Resolve logically first; short timings; accelerate long cascades; event-order visual clarity (source bus→tourist→slot→refill); playtest. |
| Long/tall vehicles (long bus 16, double-decker 24) unreadable or not fitting bays | Medium | Medium | Prototype layout and silhouettes early; use 2-row bay layout if needed; calibrate capacity set (4/8/12/16 vs adding 24) on real phone; drop double-decker if unreadable. |
| Difficulty based on raw solution count is misleading | Medium | Medium | Use multiple solver metrics + human playtests; account for auto-finish frequency; tier thresholds revisited after data. |
| Hidden-info gotchas create frustrating expert levels | Medium | Medium | Constrain game design: few expert levels, intentional uniqueness, keep hidden-info-dependent traps out of easy/medium; Call Frank at score penalty and Vault skip are available. |
| Free edition leaks paid/leaderboard code or is bypassable | Medium | Medium | Physically exclude paid dirs/packs/plugins/IDs from free export; CI artifact scan; no runtime switch; server-side entitlement/score validation for real bragging rights; accept residual client-tamper limits. |
| Paid-only leaderboard integrity / free players polluting ranks | Medium | Medium | Limit submission/UI to paid builds; validate paid entitlement and score replays server-side; custom backend preferred over client-only Play Games scores. |
| Icon-driven UX is unclear to new players | Medium | Medium | Tutorial-through-play, bump feedback, optional solver-driven demo mode, Vault suction animation, icon usability tests; Frank quips are the only prose; playtest with first-time players. |
| Vault icon is unclear or tapped accidentally | Medium | Medium | Unmistakable bank-vault-door icon + comic suction animation + Vault screen; reversible because vaulted levels remain playable; no destructive loss; first-use bounce hint without text. |
| Vault breaks unlocking/progression or save | Medium | High | Treat `solved`, `vaulted` and unlocked state separately; vaulting skips current level for progression; tests for sequential/auto-next, all-vaulted, migration and restart. |
| Frank returns a wrong/losing move or is too slow | Low | High | `next_winning_action` derived from the same exact solver/cache as early doom and oracle-tested; never guess; measure latency; disable on packaging formats that cannot support proven hints. |
| Frank highlight unclear or mistaken for auto-play | Medium | Medium | Glow/outline/vibration on exact garage bus, theme-safe (not hue-only), player tap still required; tutorial/demo shows it once; tests on dense garage layouts. |
| Hinted runs outrank clean runs or go negative | Medium | High | Multiplicative hint penalty, zero floor, flagged `assisted` runs, clean-before-hinted leaderboard ordering/filter; clean and hinted bests stored separately. |
| Frank quips/localization creep | Low | Low | Tiny rotating quip table only; no instructions/tutorial text from Frank; store/legal text outside game; other UI keeps short English strings only (i18n deferred). |
| Auto-finish triggers wrongly or confuses scoring | Low | Medium | Formula tests (garage non-empty, all unblocked, free bays ≥ garage count); reject initial auto-finish levels; timer stops at trigger; compare with solver oracle. |
| Loss overlay hides the board or resets too fast | Low | Medium | Anchor compact fail notice to upper screen only; freeze board; no auto-reset; manual QA for both deadlock and early doom. |
| Play Games plugin/engine compatibility, Console friction or client-only score spoofing | Medium | Low (later) | Offline-first core; signed-AAB spike before paid leaderboard commitment; pin engine/plugin; custom backend for server validation if needed. |
| Themes/ink art pipeline scope creep | High | Medium | Base release ships only token architecture + ink masks + default theme; heavy themes are post-v1; accessibility theme first; themes never alter core. |
| Inconsistent tourist tint or unreadable palette | Medium | Medium | Mask layers instead of whole-sprite tint; automated palette contrast checks; test default + accessibility themes; keep ink shapes distinct. |
| App size larger than native | Low | Low | Release AAB, arm64 priority as allowed, strip unused resources, neutral art + ink masks instead of per-colour sprites; target <50 MB download. |
| Content feels repetitive | Medium | Medium | Multiple queue patterns, corridor topologies, vehicle types, parking widths, themes later; human curation. |
| Scope creep (themes, demo mode, leaderboards, Steam port) | High | Medium | Milestones gate extras; finish single-level mechanics and core pipeline first; backlog explicitly ordered. |
| Mid-level lifecycle edge cases lose/duplicate scores | Low | Medium | No mid-level persistence; atomic save on win only; explicit back/background design; test process death. |
| Unblocked invariant violated by a level | Low | High | Corridor geometry + peeling validator; runtime invariant check in validation; debug corridor overlay; CI rejects any deadlocked remaining subset. |
| Steam/desktop port grows UI/platform scope | Low | Medium | Keep core/presentation service boundaries platform-independent; defer desktop work until Android v1 stable; Godot desktop exports + GodotSteam; plan port as its own milestone. |

---

## 12. Milestones

Each milestone has explicit deliverables and exit criteria. Do not start content scaling or major art before Milestone 2 exits.

### Milestone 0 — Specification and repository (done; plan v1.1)

**Deliverables**
- Git repository initialized and pushed to <https://github.com/SimStim/Operator>.
- README, `.gitignore`, `GAME_RULES.md`, `LEVEL_FORMAT.md`, `IMPLEMENTATION_PLAN.md`.
- Design-review revision: exit-corridor geometry, auto-finish, loss-board preservation, icon-driven/demo plan, themes/ink pipeline, 20–30 vehicle ceiling, tourist-operation vehicle names, free/paid edition isolation, Steam path.
- Plan v1.2 additions: Vault skip/archive, Call Frank next-move hints (score penalty, quips, garage highlight), deferred clearing courier, AGENT.md/emulator orientation.

**Exit criteria**
- Rules reflect agreed priorities: fewest remaining seats first, oldest parked tie-break, sequential input-locked cascade, exit-only corridor garage, exact early doom, auto-finish, no undo/recall, no mid-level save, losses never auto-reset.
- No game code yet; next work is core.

### Milestone 1 — Core rules, tests and solver (no UI) (done)

**Deliverables**
- Godot project skeleton, pinned engine version, GDScript style baseline.
- `src/core/` implementation of LevelDef, GameState, feed builder, corridor/peeling validation, legal actions, resolver, events, outcomes, `can_auto_finish` / `auto_finish`.
- `tools/` headless validator, solver (including `next_winning_action` for Call Frank), witness replay, example runner.
- `tests/` unit/scenario/oracle tests from section 5 (including corridor geometry, peeling, auto-finish, next-winning-action oracle checks).
- Initial illustrative level file converted to validated JSON with witness and solution count.
- `docs/DECISIONS.md` only if new binding decisions emerge; otherwise rules stay unchanged.

**Exit criteria**
- All core tests pass; brute-force oracle agrees on tiny cases; witness replay (single-dispatch semantics) wins.
- Corridor derivation, peeling invariant and initial-auto-finish rejection validated.
- `can_auto_finish`/`auto_finish` tests pass and agree with solver oracle.
- Exact solver returns winnable, witness, count and metrics on the sample level; `next_winning_action` returns a proven winning dispatch or null and passes oracle tests.
- Early-doom latency measured on desktop and rough state counts reported; no UI required.

**Milestone 1 implementation record (2026-12-24):**
- Godot pinned to 4.8 in `project.godot`; pure core in `src/core/`, headless tools in `tools/`, tests in `tests/`, provisional type table in `data/vehicle_types.json`, validated example in `data/levels/proto-example.json`.
- Commands: `tests/run_tests.gd` (2077 checks across feed, corridors/peeling, rules, solver oracle, validator and deterministic property/fuzz tests), `tools/validate_levels.gd`, `tools/solve_level.gd`, `tools/replay_witness.gd`, `tools/update_level_proof.gd`.
- Desktop measurement on the example: 5 reachable states, 11 exact metrics keys, 4 winnable/witness cache entries, full exact solve/count/metrics ~0.7 ms headless on the development machine (GDScript; representational only, not a device benchmark). Early doom/Frank use the same memoised `is_winnable`/`next_winning_action` cache.
- Format clarifications discovered during implementation and recorded in `docs/LEVEL_FORMAT.md`: required top-level `garage` width/height for bounds/corridor edges, `exitPaths[k]` aligned with `exitDirections[k]` (blocker arrays compared as sets), canonical `contentHash` field list, and the provisional `vehicle_types.json` schema. At M1 exit `rulesVersion` was 1; superseded by the v2 oriented-garage revision below.

### Milestone 2 — Single-level grey-box prototype with all mechanics (implemented; physical-phone run outstanding)

**Deliverables**
- One verified prototype level file (capacity table provisional; 3 colours, 2 queues alternating, ~4–5 waiting slots, 4 parking bays, 6–8 vehicles, exit-corridor geometry, cascades and at least one potential early-doom mistake; initial state not auto-finish).
- Godot level screen: queue columns, waiting row, parking bays, garage; grey-box shapes with ink/neutral tourist masks; no required final art.
- Tap-to-dispatch with exit corridor animation and reappearance in parking; animation director replaying events in order; input lock during cascades.
- Blocked-tap bump + blocker shake feedback and distinct parking-full feedback.
- Auto-finish detection + overlapped final-dispatch animation + win.
- Outcome UI: icon/number-only win panel with placeholder score/time; fail overlay anchored over the upper screen (no full-screen modal) for deadlock and early doom; final board stays visible and frozen; Restart is the only reset; Back confirm.
- Timer start/pause/stop behaviour; no HUD timer.
- Desktop run + Android debug build on one physical phone.
- Thorough manual test pass using section 10 checklist.

**Exit criteria / Definition of Done**
- A new player can understand the loop from the screen, bump feedback and finish the level without prose instructions (tester observes; no text required).
- No way to dispatch while resolving or auto-finishing; no double-dispatch; state and display never diverge after 100 randomized tap/replay runs.
- Blocked/full taps produce minimum-viable bump/shake and parking-full feedback, never change state or timer.
- Auto-finish triggers only when required and stops timer at trigger; early doom fires correctly on constructed doomed branches and does not fire on winnable states.
- Loss overlay lets the cascade finish, shows over the upper screen, preserves final board, never auto-resets; Restart resets; Back flow works; orientation stays portrait.
- Rules remain unchanged from `rulesVersion = 1` at original M2 exit; superseded by the v2 oriented-garage revision below; any discovered ambiguity is written down and resolved explicitly before proceeding.

**Milestone 2 implementation record (2026-12-24):**
- Prototype level `data/levels/prototype-01.json`: 3 colours, 2 alternating queues (`pattern [0,1]`), 6 car vehicles (capacity 4), 4 waiting slots, 4 parking bays, single-corridor vertical blocker-chain geometry; validated with 85 reachable states, 30 solutions, witness `v0,v1,v2,v4,v5,v3`, and proven early-doom branch `v0 → v3` (and immediate-deadlock branch `v0 → v1 → v2 → v3`). Initial state is not auto-finish.
- Presentation in `src/presentation/` (`level_screen.tscn/.gd`, `board_view.gd`, `vehicle_view.gd`, `overlay_view.gd`, token art, UI state) plus `src/app/run_timer.gd`, `src/app/score_placeholder.gd` and default theme palette in `src/themes/default_palette.gd`. All visual state is driven from `Core` queries/`ActionResult` events; no rules logic was duplicated. Added only read-only core queries `Core.clear_corridor`, `Core.rejection_reason`, `Core.is_parking_full`; `rulesVersion` remains 1.
- Implemented grey-box queues/waiting row/parking/garage with neutral tourist/vehicle bodies and colour ink shapes, unblocked outline+chevron, event-ordered dispatch exit/reappear, boarding/refill/departure animation, blocked bump + blocker shake, distinct parking-full nudge/shake, auto-finish overlapped exit + cascade to win, icon/number-only win panel with placeholder score/time, upper-screen compact fail overlays (distinct deadlock/doom icons), icon-only forfeit confirm and menu placeholder, hidden run timer with background/confirm pause, Restart and portrait project settings.
- Verification: `tests/run_tests.gd` 2107 checks pass; `tests/run_ui_tests.gd` 4755 checks pass (including 100 randomized tap/core+visual consistency steps, double-dispatch input lock, auto-finish trigger/timing, deadlock and early-doom branches, fail panel upper placement, Back confirm pause/resume/cancel/forfeit, Restart and timer lifecycle); `tools/validate_levels.gd` validates both levels; desktop scene rendered via OpenGL screenshots.
- Android: headless debug export produced `build/operator-debug.apk` (~27 MB, package `eu.logophilia.operator`, ignored by git); installed and launched on the shared `medium_phone_36` emulator (API 36). Verified portrait rendering, touch dispatch `v0`, early-doom `v3`, Android Back confirm dialog, cancel restoring the frozen board, and no Godot script errors in logcat. No physical phone was attached, so the physical-phone debug install/manual pass is the only M2 deliverable still outstanding.
- Scoring/time on the win panel is a documented Milestone 2 placeholder (`src/app/score_placeholder.gd`, base 1000 + 50–200 bonus); final formula remains Milestone 5.

**Milestone 2 oriented-garage revision (2026-12-25, rulesVersion 2):**
- User decision: move to authoritative oriented arbitrary-angle geometry (Option B). Buses have rotated rectangular footprints at integer angles 0–359° and move only forward along their facing angle; a tapped blocked bus moves to exact contact with the nearest blocker and back. The garage is rendered as a separate camera viewport with clipped exits; dispatched buses reappear from the fixed right side into the parking area.
- Format/core: `schemaVersion = 2`, `rulesVersion = 2`; per-vehicle `pose {x,y,angle,length,width}` and flat `exitPaths`; single forward swept corridor to garage bounds; arbitrary blocker counts; fixed-point integer geometry with precomputed 360° trig table, convex swept hull + SAT intersection, monotonic binary-search contact distance, exact layout/sweep validation and peeling. Rules/solver/state transitions unchanged except geometry queries; all existing levels re-solved/re-proved (new content hashes, same gameplay metrics where blocker graphs preserved).
- Procedural layout creation: `tools/layout_generator.gd` deterministically places non-overlapping rotated buses at arbitrary angles inside the garage, derives forward blockers, filters peeling-valid layouts, and can update a schema-v2 level template; manual pose fixes remain possible. Tests cover generated layouts, deterministic seeds, independent float geometry oracle and validator compatibility.
- Levels migrated: `proto-example.json` uses vertical 270° poses; `prototype-01.json` uses three diagonal blocker chains at 225°/45°/135° preserving the original 6-vehicle blocker graph, 30 solutions, 85 states and early-doom branch `v0 → v3`. New contentHash values: proto-example `85deae96...`, prototype-01 `e185bf65...`.
- Presentation: `BoardView` draws a grid-free garage camera viewport with corner brackets; `VehicleView` is rotated to pose angle, front chevron on local +x; garage vehicles live in a clipped garage layer, parking vehicles in a parking layer; exit animation is clipped at the camera viewport edge, reappearance slides in from screen right; blocked bump travels exact core contact distance and shakes blocker; auto-finish overlaps all remaining camera-view exits.
- Tests after revision: core `tests/run_tests.gd` 2188 checks pass (including layout generator); UI `tests/run_ui_tests.gd` 5958 checks pass (including rotated visual/layer sync); validator validates both levels. Android debug APK rebuilt and re-verified on `medium_phone_36` emulator (see below).

### Milestone 3 — Single-level Android hardening and pipeline decisions (implemented; physical-phone/signed-AAB items outstanding)

**Deliverables**
- Local save of best score/solved status for prototype; icon-only settings placeholder.
- Performance measurements on device: cold start, frame time, solver latency, animation durations, AAB download size.
- Layout calibration for phone aspect ratios; initial vehicle capacity table trial (car 4, minibus 8, coaster 12, long bus 16, double-decker 24 candidate) and parking-bay arrangement, including dense garage layouts.
- First cut of free/paid build flavors with distinct IDs, explicit paid-file exclusion and CI artifact scan (leaderboard plugins not added yet).
- Play Games Services compatibility spike on a signed AAB (paid path only; not wired into gameplay yet); document result and chosen leaderboard route/backend.
- Freeze `schemaVersion = 2` / `rulesVersion = 2`, finalize `vehicle_types.json`, confirm `W` bands, `P` band (target 4–7) and capacity table.

**Exit criteria**
- Early-doom/auto-finish strategy chosen (on-device vs precomputed lookup) with measured numbers.
- Prototype runs smoothly on low/mid-range test device; no lifecycle defects in checklist.
- Free artifact scan passes (no paid-only sentinels); paid flavor builds correctly.
- Level format and validation tooling agreed; ready to scale content.

**Milestone 3 implementation record (2026-12-25):**
- Save/settings: `src/app/save_store.gd` implements `user://save.json` (`saveVersion = 1`) with atomic `.tmp`/`.bak` writes, corrupt-main backup recovery, clean-save fallback, schema migration/defaults, per-level `solved`, `solvedClean`, `vaulted`, clean/hinted bests, `rulesVersion`/`scoreVersion`/`updatedAt`, and sound/music settings. Level screen records wins via `ScorePlaceholder.SCORE_VERSION = 1` (placeholder formula until M5), reloads saved records/settings, and exposes icon-only settings (gear on READY/MENU, sound/music toggles, no prose) that pauses/resumes the hidden timer. Tests: `tests/test_save.gd` + UI flow save/settings scenarios.
- Format/content freeze: `rulesVersion = 2` / `schemaVersion = 2` unchanged (no gameplay rule changes; all levels re-validated with unchanged hashes); `data/vehicle_types.json` frozen at car 4, minibus 8, coaster 12, long bus 16, double-decker 24; `src/core/content_bounds.gd` freezes `waitingSlots` 2–7 and `parkingBays` 4–7 (validator default; synthetic fixtures can opt out); tier guidance documented in `LEVEL_FORMAT.md`; pack manifests `data/packs/free.json`/`paid.json` + dynamic `src/app/level_pack.gd`.
- Layout calibration: pure `src/presentation/board_layout.gd` shared by BoardView/tests/`tools/layout_calibration.gd`; two-row parking for P>=4; tests/calibration across 9:16, 9:19.5, 9:20 and 9:21 confirm no overlaps and readable vehicle sizes (P=7 worst case >= ~41 logical px short side; dense 30-car grid >=41.8 px at 9:16). Generator probe: 20 cars placed (31 attempts, ~764 ms), 30 cars exhausted 120 attempts (~4.75 s) at 170×75 in 1000×700 — M4 dense levels need template/tuned generator packing.
- Build flavors/isolation: `tools/export_presets.template.cfg` + `tools/generate_export_presets.py` (secrets injected from env at build time; ignored `export_presets.cfg`), presets for Android Debug/Free Debug/Paid Debug/Free Release/Paid Release with free package `eu.logophilia.operator` and paid `eu.logophilia.operator.paid`; free exclude list physically removes `src/paid/**`, `data/packs/paid.json`, `data/levels/paid/**`, tests/tools/docs; `tools/build_release.sh` exports and scans; `tools/scan_artifact.py` scans APK/AAB/PCK/dir for paid paths/classes/sentinels/endpoint/IDs/sync field; `tools/ci_checks.sh` runs tests + validator + free/paid PCK dry-run scans, and `.github/workflows/ci.yml` runs that gate on pushes/PRs. Local free/paid debug APKs built and scanned clean/expected; both install side by side and launch on emulator; signed release APKs also built with a disposable test keystore and scanned; no leaderboard plugin added.
- Measurements (detail in `docs/M3_MEASUREMENTS.md`): desktop cold solve 0.680 ms (`proto-example`, 5 states) and 13.306 ms (`prototype-01`, 85 states); emulator `medium_phone_36` (Android 16, 1080×2400, x86_64 emulator) free cold start TotalTime 737 ms (`ready_ms=2511`, fully drawn +2.871 s), idle 60 fps/16.67 ms, dispatch windows ~56 fps, first action 2.683 ms / subsequent 366 µs solver, free debug APK 27,596,111 bytes, paid 27,600,650 bytes (signed release APKs ~26.0 MB); physical-phone QA remains outstanding.
- Strategy/route decisions: on-device exact memoised solver retained with shared cache and measured latency budget (auto-finish structural check first; M4 rejects over-budget candidates and uses worker-thread/precomputed lookup fallback for large levels — no heuristics); leaderboard route D-016 revised to custom server-validated paid-only backend, Play Games plugin not added (spike desk-check found v3.4.0 tested around Godot 4.5.1 / requires custom Gradle build, Play Console/OAuth/SHA-1; signed-AAB run blocked by missing credentials/keystore and no established 4.8 compatibility).
- Tests: core `tests/run_tests.gd` 4971 checks pass (feed/corridors/rules/solver/validator/properties/timer/layout-generator/save/calibration); UI `tests/run_ui_tests.gd` 5993 checks pass; `tools/validate_levels.gd` validates both levels; `tools/ci_checks.sh` passes.

### Milestone 4 — Level pipeline, generator and calibration pack (implemented; human/physical playtests outstanding)

**Deliverables**
- Offline generator + validator (corridor geometry + peeling + auto-finish rejection) + exact solution counter + verifier integrated in CI.
- 15–25 hand-checked/generated levels across tutorial/easy/medium/hard tiers; pack index; free/paid manifests scaffolded.
- Level select screen (icon-only); local solved/best-score list; Next Level flow.
- **Vault feature:** Vault button on level screen/fail overlay, comic tourist-suction animation, vaulted flag in save, Vault screen listing vaulted levels, auto-next/unlocking skips vaulted levels, replay-from-Vault/solve removes from Vault; zero-text bank-vault-door icon.
- Scale measurements for 20–30-vehicle candidates: state counts, solve latency, memory, UI density; documented per-tier vehicle ceilings; hint-policy packaging feasibility for large levels.
- Difficulty report; capacity, `W`, `P` and vehicle-count budgets revisited with data.
- CI workflow running tests + level verification + artifact scan dry run.

**Exit criteria**
- Every level has witness, hash, solution count/metrics, and passes CI replay and validators.
- Difficulty ramp reviewed by human playtests; no unsolvable/invariant-breaking/trivially-auto-finish level.
- Removing a witness or corrupting a level fails CI; over-budget levels are rejected by the generator.
- Vault skip/archive flow works end to end: vaulting skips auto-advance, unlocking continues, save/reload preserves state, Vault replay and solve-removal work; zero text needed.

**Milestone 4 implementation record (2026-12-25):**
- Pipeline/tooling: `tools/level_pipeline.gd` builds full schema-v2 candidates from compact specs (frozen capacity table, deterministic feed/queues/pattern, **per-vehicle independent random placement** via `LayoutGenerator` — no lanes/chain grouping), validates structural/peeling/content bounds/initial-auto-finish, enforces layout-quality gates (distinct arbitrary facing angles, limited initial unblocked buses, blocker depth and `minDispatchesBeforeAllUnblocked` auto-finish delay), runs a capped reachable-state check before exact solving, rejects over-budget/off-target/unwinnable candidates, and produces proof JSON. `tools/generate_levels.gd` + `tools/campaign_specs.json` deterministically generated/verified all 18 shipped levels (the old M2 laned prototype levels were removed in M4 finalization; their gameplay graphs remain covered by test fixtures only). `tools/validate_levels.gd` now recursively validates `data/levels/**` and pack manifests (references, coverage, paid superset) with tier reachable-state budgets in `ContentBounds` (500/3000/12000/40000/60000); corrupt/missing witness/hash rejection covered in `tests/test_pipeline.gd`. `tools/difficulty_report.gd` + `tools/scale_probe.gd` generate reports. CI (`tools/ci_checks.sh` + `.github/workflows/ci.yml`) runs tests, recursive validation, and free/paid PCK artifact scans dry-run.
- Content: 18 verified campaign levels — 3 tutorial (`tutorial-01..03`), 5 easy (`easy-01..05`), 5 medium (`medium-01..05`), 5 hard (`hard-01..05`) — listed in both `data/packs/free.json` (priority 0) and `data/packs/paid.json` (priority 10, paid-only fields). All have contentHash, stored witness, exact solution count/metrics and pass validator/CI. Revised twice after playtest observations: all 18 new M4 levels now place every vehicle independently at a random arbitrary integer `(x,y,angle)` via `LayoutGenerator` (no lane/chain grouping; 8–18 distinct facing angles per new level, natural cross-bus blockers). Tutorials use 8–9 cars/32–36 tourists with 0 traps; easy 10–12 cars/40–48 tourists with modest traps; medium 16–18 cars/64–72 tourists, 5 colours, W6/P4 (reach 493–1590, forced avg 149.8, trap avg 172.4, losing 345–1377 — at least previous level-20 difficulty); hard 16–18 cars/64–72 tourists, 5 colours, W6/P4 (reach 1913–3998, forced avg 620.2, trap avg 808.4, losing 839–2813 — well beyond previous level-20). Forced/trap/losing floors are asserted in `tests/test_pipeline.gd`; `minDispatchesBeforeAllUnblocked` is 4–5 tutorial / 5–6 easy / 8–11 medium / 8–10 hard so auto-finish cannot trigger after only 2–4 clicks. Highest reachable state count 3998 (`hard-03`, 18 vehicles), cold desktop exact solve <=~985 ms; all inside frozen W 2–7/P 4–7 and budgets. Metrics/tier summary in `docs/M4_DIFFICULTY_REPORT.md`; current campaign vehicles are all cars (252; larger types frozen/available for M5, double-decker remains candidate).
- Progression/UI: `src/app/level_catalog.gd` selects highest-priority manifest present (free-only artifacts have only free pack; paid adds paid pack), `src/app/progression.gd` derives unlocking from prior `solved OR vaulted`, hides vaulted levels from main list, lists them in Vault, skips vaulted in `next_after`, removes solved-once-won levels from Vault and refuses vaulting solved levels. New main scene `src/presentation/app_root.tscn/.gd` switches level select ↔ level screen ↔ Vault; `src/presentation/level_select_view.gd` is icon/number-only (level number, tier pips, solved check, lock, best-score number, vault-door icon + count badge, all-vaulted empty state). `LevelScreen` win panel has Next Level when available; READY HUD and fail overlay expose Vault buttons; `UI.VAULTING` plays 0.55s suction/swirl/shrink into an opening vault door (input locked, timer stopped, no score/solved), resets presentation, emits vault/level-select signals; ignored during RESOLVING/AUTO_FINISHING and on solved levels.
- Scale measurements (`docs/M4_MEASUREMENTS.md`): individually placed 12-vehicle candidate 12,288 states / ~994 ms BFS / car 88.7×39.1 logical px; 16/20/24/30-vehicle individually placed candidates all hit the 20,000-state cap (~0.76–1.03 s BFS; ~0.1 KB/state observed) with displayed car shrinking to 66.5×29.3 at 30. Per-tier exact on-device reachable budgets retained (500/3k/12k/40k/60k); shipped independent-placement content keeps 16–18-vehicle hard levels at 1,913–3,998 states via quality gates, so vehicle count alone is not the gate (content guidance: tutorial 4–9 / easy 6–12 / medium 16–18 / hard 16–18). 20–30 vehicle levels remain blocked pending worker-thread and/or precomputed losing-state/winning-policy packaging; Frank hints on such levels require a packaged policy/on-device search (never unproven). Physical-device early-doom latency for the new ~2k–4k-state hard levels should be measured in the planned device pass (fallback applies if needed).
- Tests/verification: core `tests/run_tests.gd` 5,373 checks pass (incl. progression/pipeline + individual-placement/auto-finish-delay/difficulty-floor assertions); UI `tests/run_ui_tests.gd` 6,067 checks pass (incl. level select/Next Level/Vault READY/fail/all-vaulted/animated flows); recursive `tools/validate_levels.gd` validates 18/18 levels + free/paid packs; `tools/ci_checks.sh` passes. Human playtests and physical-device QA remain outstanding (planned after M4); no gameplay rules changed (`rulesVersion = 2` / `schemaVersion = 2`).

### Milestone 5 — Presentation, scoring and content build-out (complete 2026-12-26)

**Deliverables**
- Final art direction and production assets: neutral tourist base + ink masks, vehicle bodies/ink tokens, queue/tourist slots, parking, garage, background, icons, overlays.
- Default theme fully implemented on the theme-token architecture (full alternate themes remain post-v1).
- Final short animations (including bump/shake, parking-full cue, garage exit/reappear, auto-finish, fail overlay), audio cues and icon-only settings; optional haptics.
- **Call Frank feature:** interactive “Better Call Frank” queue billboard (READY only; original bunny-in-a-suit advert, no top HUD button), solver `next_winning_action` highlight on the exact garage bus (theme-safe pulse ring/vibration), angry bunny Frank face with rotating localized quip table, no-charge/no-highlight when doomed, repeat-call handling, hint-assisted result badge, clean-above-hinted scoring/leaderboard ordering, zero floor. Default bunny Frank art and highlight animations.
- Scoring formula finalized (`scoreVersion = 2`), icon/number result breakdown, best-score handling (clean/hinted separate); auto-finish timer and linear hint-penalty semantics locked.
- Tutorial-through-play levels, optional solver-driven demo mode and gentle difficulty curve; icon/number-only in play except Frank's localized quips.
- Expand to 50–100+ verified levels across tiers, including larger 20–30-vehicle levels only where solver and fun budgets pass.
- Broader playtests: first-time comprehension without prose (tutorial/demo), Vault discoverability, Frank usefulness/irritation balance, fun, time-per-level, frustration, demo-mode usefulness.

**Exit criteria**
- New players complete tutorial/easy without prose instructions and with no external explanation; demo mode teaches the loop; Vault and Frank icons are understood; measured average session works for commuting.
- Frank always highlights a proven winning bus or refuses without charge; hinted scores never outrank clean scores or go negative; Vault progression/save flows work.
- All levels pass CI; content reviewed for visual/corridor consistency and fun.
- No major visual/audio/feel defects on reference devices.

**Milestone 5 implementation record (2026-12-25):**
- **Scoring & Frank:** `src/app/scoring.gd` implements `scoreVersion = 2` exactly (base 1000 + half-up round(1000*losing/winning), whole-second capped 10% time loss, linear 10%-of-clean hint penalty floored at 0); old `score_placeholder.gd` removed. `LevelScreen` tracks `hint_calls`/`assisted`, uses `Solver.next_winning_action` for Call Frank (interactive “Better Call Frank” billboard in the upper queue area with original bunny-in-a-suit art + star −10% cue and no top HUD button; pulsing double-ring highlight on exact bus, optional 35 ms vibration, rotating 8-quip table from `data/i18n/frank_quips.json`, no highlight/charge when unwinnable, never mutates state/pauses timer; clears on input/dispatch/timeout/restart). `FrankArt`/`BoardLayout` place the billboard in the queue area with tourist columns below it; `OverlayView` uses a persistent top bar (Vault top-left / Levels next / Restart top-centre / Settings top-right) active during play/result/fail, no on-screen back button (Android Back/Escape/Levels), Vault forfeit warning confirm then Vault screen, short English dialog/settings labels, bunny Frank quip bubble, win panel breakdown (base, time loss, clean, hint penalty, final total; elapsed seconds omitted) + bunny assisted badge; `SaveStore.record_win` keeps clean/hinted bests separate with clean-first headline `bestScore`.
- **Presentation:** fully 2D top-down `VehicleView` directional art for all five types (front windshield/mirrors/headlights/destination board; rear engine louvres/exhaust/tail lights; type-specific roof pods/hatches/upper-deck panel) — chevrons and persistent blocked/unblocked outline/property removed; blocked discovery is bumper-car feedback only. `BoardLayout`/`BoardView` single-row 45° angled terminal above a drive lane with independent terminal scale (`parking_vehicle_visual`, `parking_platform_polygon`, `parking_lane_rect`); LevelScreen arrival from right lane → nose-in turn, full departure reverse-out → turn west → exit left; garage CRT bezel + `GarageFxView` scanline/vignette/reflection overlay. Verified via Godot desktop Compatibility screenshots (initial board, Frank quip/highlight, parked bus, score breakdown, all-type angle sheet).
- **Audio/demo/content/UI:** `AudioService` synthesizes 16 cue variants + soft 4 s loop in memory (dispatch, escalating boarding blips, refill, blocked, parking-full, departure, win, fail, vault whoosh, Frank, settings), wired to persisted sound/music toggles (runtime WAV music is non-looping and restarted on `finished` to avoid Godot 4.8 Android AudioTrack SIGSEGV on loop_mode); `LevelSelectView` has scroll support (touch/mouse drag + wheel, scrollbar) for >7 rows and idle-triggered auto-play (5s no input, no icon; `autoPlay` setting default on); `AppRoot._show_demo` plays `tutorial-01` witness-driven with no timer/save/score and full top bar. Campaign expanded to 23 verified levels (`easy-06..10` cover minibus/coaster/long_bus/double_decker/mixed fleets and P=6); specs/manifests/difficulty report updated (`docs/M5_DIFFICULTY_REPORT.md`).
- **Input queue, animation pacing & queue tokens (post-M5 fixes):** `LevelScreen` now accepts bus taps during `RESOLVING` and blocked/full feedback into `_dispatch_queue` and processes them FIFO one-by-one after the current action (`_dispatch_processing`; duplicate queued vehicle ignored; queue cleared on terminal outcome/restart/vault/forfeit/exit). Blocked bump phase 1 moves only the tapped bus to contact; at contact phase 2 starts the blocker shake while the tapped bus backs off. Queued legal taps precompute their action against the post-queue preview state and immediately start a clipped garage-exit tween on tap (visual state `transit` preserved across interim state applies); their arrival is replayed one-by-one from the right lane on queue turn. Garage exits match blocked-bump speed/easing (distance/420 logical px/s, QUAD EASE_IN) with board-speed lane/park/departure; boarding (~0.24 s) and refill (~0.16 s) animations visibly move tokens between waiting slots/buses/queue fronts; cascade speed-up reduced to 1.25×/1.5× at 12/24 events. Queue tourist tokens use fixed logical diameter 22.0 regardless of feed length, overflowing out of the visible queue area instead of shrinking. Full-bus departures run asynchronously so boarding into other buses continues while a bus drives off left; arrivals wait for prior departing buses to clear the viewport and lane movement is serialized (result/fail overlays wait for final departures; restart/vault/forfeit cancel them). UI tests cover concurrent boarding with visible departing bus. UI/core tests verify queueing, pre-exit movement, core equivalence, blocker timing and fixed token size.
- **Verification:** core tests (5813 checks incl. new `tests/test_scoring.gd`, 23-level calibration/pipeline/progression) pass; UI tests (6789 checks incl. Frank/scoring/timer, audio/settings, CRT/terminal sync, demo mode, Vault/progression/random taps) pass; recursive validator 23/23 levels + free/paid packs pass; `tools/ci_checks.sh` passes (tests, validation, free/paid PCK dry-run exports + artifact scans; raw Frank JSON packaged). Free/paid debug APKs rebuilt (~27.7 MB each), scanned, installed side by side and smoke-launched on `medium_phone_36` emulator (scrollable 23-card level select, level screen CRT/terminal/top-down buses, no script errors; emulator left running). Details/measurements: `docs/M5_MEASUREMENTS.md`.
- **Graphics asset status (M5):** three supplied final graphics (Frank billboard, mascot portrait, vault-door image) are integrated under `assets/`; remaining visuals (bunny quip face, vehicles, tourists, UI icons/chrome, CRT overlay) are still code-drawn placeholder art pending offline asset handoff (see `docs/ASSET_HANDOFF.md`).
- **Post-M5 wrap-up (2026-12-26):** final session changes verified together — demo mode highlights each witness bus before dispatch and plays one bus at a time (auto-resolution bypassed in demo), no score screen; Vault/Levels/Back confirmations only while run timer is active/resolved-idle direct; board vault door suction marks vaulted and auto-loads next non-vaulted level (hidden on solved); level files renamed generic `level-0001..0025`, 25 balanced into 5 ARPG tiers (5 each) with per-tier first-level unlock and paged color-coded explorer (tourist/bus counts, solved score, lock/vault emblems; vaulted visible non-selectable); persistent vault count badge in every view; top bar evenly spaced Vault/Levels/Restart/About/Settings; About with real Frank portrait, “Made with Godot”, official press-kit Godot icon (CC BY 4.0), scrollable MIT/CC BY licenses; all modals close on backdrop tap; result card uses Target/Timer/Frank words, real Frank portrait assisted badge, labelled Next level button, extra assisted-row padding; waiting-slot bound W 2–16 with two-row visual split >14 (later raised to W 2–30 in D-052); compact 5.5%-high waiting row, 137.5px approach lane (widest bus +25%) with unchanged platforms, full-height queues behind billboard with 44px tokens; boarding 0.72s/refill 0.48s, bus durations halved, auto-resolution 3× animation speed; loading transition screen with Frank; PHP create/index level scripts. Verification: core 6,281 checks pass; UI 7,152 checks pass; recursive validator 25/25 levels + free/paid packs pass; PHP lint clean; debug APK rebuilt/installed on `medium_phone_36`. Adds decision D-051 below.
- **Parallel non-blocking workflow overhaul (post-M5, user-requested):** core `Rules._dispatch_core` now resolves boarding in parallel-friendly sweep cycles: iterate waiting slots left-to-right (each slot boards at most one tourist into the deterministic same-colour bus with fewest remaining seats / oldest parked tie), refill immediately from the feed, then depart full buses after the sweep and repeat until no boardings; events carry a `cycle` index. Presentation `LevelScreen` no longer queues taps or awaits trigger tweens: accepted taps apply immediately to logical `GameState`, and the dispatched bus's garage exit/lane approach/park job runs first. **Boarding evaluation is triggered by arrival at the platform, not by the tap:** followup boarding/refill/departure events are held until the bus parks (bay availability/queue handoff after departure triggers; followups applied in dispatch order), and a full bus's reverse-out waits for its boarding flight duration so it cannot park and leave before boarding is shown. **Vacant-bay preference & dynamic reassignment:** when dispatching, presentation checks visual platform occupancy and uses any currently vacant bay (`_choose_visual_bay`; chosen bay synced into parked record). If no bay is vacant, the bus joins `_approach_wait_queue` unassigned (`_preferred_bays` keeps its core preference); when any bus leaves a platform, `_assign_waiting_approaches` re-evaluates the FIFO waiting line and assigns the newly vacant slot to the first bus in line (syncing the parked bay), so no bus is stuck waiting for one specific slot while another is free. **Shared-lane traffic rule:** one bus uses the terminal drive lane at a time; approaching buses queue FIFO with priority over departures, and departures check that no other departure or approaching bus is active/waiting before reversing out (no sprite overlap). All visual triggers (token flights, refills, arrivals/park, departures, feedback) are fire-and-forget jobs; per-vehicle motion chains sequentially only for the same bus while different buses/slots run concurrently outside the lane. Outcome overlays wait only for active jobs to settle; manual win/loss stops the timer at logical outcome; steady-state auto-resolution (presentation actions pass `auto_finish:false`) starts only in idle state and stops the timer then, allowing manual taps during animations to prevent it. All 23 level solver proofs/metrics/witnesses were regenerated for the new transition order (gameplay fields/content hashes unchanged, `rulesVersion = 2`), docs updated, core tests 5,845 checks + UI tests 7,008 checks pass, validator 23/23 + packs pass. Note: score base values derived from regenerated metrics changed for affected levels.
- **Milestone 5 completion (2026-12-26):** Milestone 5 is complete. Release signing configured using keys outside the repo in Nextcloud `Documents/keystores/` via git-ignored `keystore.properties` matching Embers (`operator-release.keystore`, alias `operator`, `CN=Operator Release, OU=Mobile, O=Logophilia, C=DE`, password file beside it; env overrides supported for CI). AAB build workflow added: `Android Free AAB` / `Android Paid AAB` Gradle presets (`gradle_build/use_gradle_build=true`, `gradle_build/export_format=1`, using `android_source.zip` from the Godot 4.8 export templates), `tools/build_release.sh <flavor> aab` outputting `build/operator-<flavor>-release.aab`, automatic isolation scan and signing-config preflight. First real-key signed free/paid AABs built and scanned clean/expected at version `0.0.1` (version code `2` after the initial code-1 Play upload; with R8 minification 31,795,695 / 31,799,055 bytes, ~30.3 MiB each; certificates verified against the operator release keystore; R8 mapping embedded and copied beside each AAB, D-055). App name is **Operator** everywhere (remaining old working-title references removed). Remaining carry-forward is fine-tuning and level generation: physical-phone QA/Play Console testing, human playtests/fun curation, remaining placeholder art, broader 50–100+ curated levels and 20–30-vehicle fallback packaging; themes, paid online backend/leaderboards and Steam port remain post-v1. Adds decision D-054 below.

### Milestone 6 — Fine-tuning, level generation and Android launch (free + paid) — next

**Deliverables**
- Final app title, two package IDs (free and paid), launcher/adaptive icons, splash, store listings and screenshots.
- Free edition: complete base game pack only; paid edition: extra level packs; both built from the same source via release build script, both containing Vault and Call Frank with their scoring/assisted rules.
- Signed free and paid release AABs (build/signing workflow configured; first AABs built 2026-12-26); Play Console internal/closed testing; target API/policy compliance; CI artifact scan verifies free build contains no paid/online sentinels.
- Fine-tuning and level generation: manual checklist + human playtests, feel/polish adjustments, and additional solver-verified levels curated toward 50–100+ across tiers.
- Final QA sweep across device matrix; crash/lifecycle checks; performance/size verification; install both editions side by side.
- Privacy posture: offline, no ads/analytics SDKs. Paid-only leaderboards may follow in Milestone 7; no Play Games/networking code in either launch artifact unless that feature ships.

**Exit criteria**
- Closed testing feedback triaged; no blocker bugs; both level packs frozen and re-verified.
- Free and paid AABs pass install/update tests from Play testing track; free artifact scan clean.
- Paid content is present only in paid edition; level counts/pricing match store listings.

### Milestone 7 — Post-launch enhancements (optional, in order)

1. **Paid-only per-level leaderboards:** server-validated score submission with offline sync queue, level/scoring version scoping, paid entitlement check (Play licensing/receipt), replay/anti-cheat stance. Custom backend preferred; no gameplay blocked by network. Free build still ships no leaderboard code.
2. **Themes:** accessibility/colour-blind symbol theme first, then Commodore 64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set and other themes; implemented via theme tokens/ink masks/renderer overrides, never rules forks.
3. **PC/Steam port (paid edition):** Windows/Linux desktop exports first, GodotSteam for Steamworks, Steam Deck-friendly input/layout, achievements/cloud/leaderboards; free Steam demo build from the free pack; core/rules untouched. macOS later only if justified.
4. **Tourist expressions / cosmetic polish:** annoyance reactions driven by dispatch count, not real-time pressure; still no gameplay effect.
5. **More level packs** with new queue patterns/corridor topologies/vehicle mixes, including further 20–30-vehicle hard/expert content; any gameplay change bumps rules version and revalidates.

Not scheduled: the clearing/wildcard courier (section 4.10.2). It would be a new rules version with a changed win condition, not a drop-in feature; Vault + Frank cover skipping and stuck-help for v1.

---

## 13. Decision log

| ID | Decision | Status |
| --- | --- | --- |
| D-001 | Use Godot 4.x + GDScript, 2D Compatibility renderer. Android phones in portrait first; PC/Steam later from the same project via desktop exports + GodotSteam. | Accepted (revised 2026-12-24) |
| D-002 | One pure deterministic rules core shared by game, solver, validator, tests. | Accepted |
| D-003 | Rules version 1 frozen; pre-implementation revisions allowed before code/levels exist; changes after implementation require re-solve/re-validation of all levels. | Accepted |
| D-004 | Garages are exit-only; vehicles exit along straight-line corridors; unblocked iff corridor clear; peeling invariant validates the blocker graph. | Accepted (revised 2026-12-24; superseded by D-029 oriented single-forward-corridor geometry 2026-12-25) |
| D-005 | Boarding eligibility: parked, free seat, matching colour waiting. Pick fewest remaining seats; tie-break oldest parked; board one tourist, refill immediately, depart when full, re-scan. | Accepted (updated from oldest-first-only) |
| D-006 | Cascades are strictly sequential; player input is locked during resolution and animation. Logic resolves before animation. | Accepted |
| D-007 | No undo, recall, cheats, auto-playing hints, special vehicles or decoys. Unlimited restart. Frank is a manual highlight-only hint meta feature (D-026); Vault is a skip/archive meta feature (D-025). | Accepted (revised 2026-12-24) |
| D-008 | Lose immediately when no legal dispatch remains; additionally end early only on exact solver proof of no winning continuation. Check auto-finish before early-doom solving. | Accepted |
| D-009 | `sum(capacities) = total tourists` and per-colour capacity = per-colour tourists; win = all vehicles departed. | Accepted |
| D-010 | No timer display during play; timer starts on first legal dispatch; stops at win/loss or auto-finish trigger; completion time applies a bounded deduction capped at 10% of base score; failed runs no score. | Accepted (updated 2026-12-25) |
| D-011 | No mid-level save; back button confirms forfeit; save local solved/vaulted flags, clean/hinted best scores + settings; Vaulting discards the run with no score; leaderboard sync queue only in paid build. | Accepted (revised 2026-12-24) |
| D-012 | Full themes are post-v1: colour-blind/symbol-only accessibility theme, C64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set; colour IDs stay theme-independent. Neutral base + ink masks for tourists/vehicles from day 1. Tourist expressions remain post-v1. | Accepted (revised 2026-12-24) |
| D-013 | Two editions from one source: Free (fully playable base game) and Paid (one-time purchase: many more levels + later paid-only leaderboards). No ads, consumables, subscriptions or boosters. Free build physically excludes paid-only code/packs/plugins/IDs and CI scans artifacts; server validation handles real leaderboard/entitlement integrity later. | Accepted (replaces earlier no-monetisation note) |
| D-014 | Vehicle types/capacities are data: car 4, minibus 8, coaster 12, long bus 16, double-decker 24 frozen in Milestone 3 from the trial table; parking bays 4–7 band; double-decker readability/fun to confirm in M4/M5 playtests; any capacity change re-validates affected levels/contentHash. "School bus" naming removed. | Accepted (frozen M3 2026-12-25) |
| D-015 | **Scoring finalized (2026-12-25, `scoreVersion = 2`):** `ratio = losingStates / max(1, winningStates)`; `baseScore = 1000 + round(1000 * ratio)`; `elapsedSeconds = floor(elapsed_ms/1000)`; `timeLoss = min(elapsedSeconds, floor(baseScore * 10 / 100))`; `cleanScore = max(0, baseScore - timeLoss)`; successful Call Frank call: `hintPenalty = floor(cleanScore * 10 / 100)` linear per call, `finalScore = max(0, cleanScore - hintCalls * hintPenalty)`; failed/Vaulted runs no score; clean/hinted bests separate; clean ranks above hinted; auto-finish timer stops at trigger. | Accepted (2026-12-25) |
| D-016 | Leaderboard backend: **custom server-validated paid-only backend chosen** (Milestone 3 spike, 2026-12-25). Play Games plugin v3.4.0 is documented around Godot 4.5.x, needs a custom Gradle build + Play Console/OAuth/SHA-1, has no established Godot 4.8 compatibility, and the signed-AAB spike is blocked by missing Play Console/OAuth/keystore credentials here. No Play Games plugin is added; paid-only online code stays isolated behind `src/paid/online/` and the free build ships only a no-op port stub. Revisit Play Games only if later justified with a real signed-AAB test. | Accepted (revised 2026-12-25) |
| D-017 | Icon/number-only in-play UI with one deliberate text exception: Frank's short localized angry-face quips (rotating string table). Tutorial-through-play plus optional solver-driven demo/attract mode; store/legal/platform text outside gameplay. | Accepted (revised 2026-12-24) |
| D-018 | Auto-finish obvious-win shortcut: non-empty garage, every remaining garage vehicle unblocked, free bays ≥ garage count → stop timer, auto-dispatch all, cascade to win. Initial states must not auto-finish. | Accepted |
| D-019 | Loss UX: let cascade finish; compact fail overlay over upper screen; waiting row, parking and garage remain visible/frozen; no auto-reset; only explicit Restart resets. | Accepted |
| D-020 | Vehicle-count ceiling is not hard-coded; start small, later/harder levels may reach 20–30 vehicles, gated by solver performance, UI density and fun measurements. | Accepted |
| D-021 | Blocked tap gives bump-into-nearest-blocker + blocker shake feedback; parking-full has a distinct cue; both presentation-only, no state/timer change. | Accepted |
| D-022 | Garage has no fixed exit gate/target spot; dispatched vehicles drive off-screen along a clear exit corridor and reappear in parking; route between not shown. | Accepted |
| D-023 | PC/Steam is a later paid-edition target using Godot desktop exports + GodotSteam (Windows/Linux first; Steam Deck-friendly; Steam demo can use the free pack). | Accepted |
| D-024 | Theme/ink architecture: neutral tourist/vehicle art tinted via ink masks and theme palette tokens; no whole-sprite tint that colours skin/hair; full theme renderers are later. | Accepted |
| D-025 | **Vault** definitely included: bank-vault-door icon; tap plays comic tourist-suction-into-vault animation; marks level `vaulted` (not solved, no score/leaderboard/earning), skips it in auto-advance/unlocking, never offers it automatically again; Vault screen lists vaulted levels for replay; win from Vault marks solved/removes from Vault. No core rule/solver changes. | Accepted |
| D-026 | **Call Frank** included: on-demand next-move hint from exact solver at current state; angry Frank face + short localized quip from small rotating table (the only in-game prose); highlights the garage bus to tap with glow/outline/vibration; no auto-dispatch; no winning move = no highlight and no charge; each successful call applies a linear 10%-of-clean-score penalty (floored, cumulative floor 0), marks run hinted; clean scores rank above hinted; available in both editions. | Accepted (updated 2026-12-25) |
| D-027 | Clearing/wildcard courier deferred, not in v1. If ever adopted, it requires a new `rulesVersion` changing the win condition to “all tourists are in buses”, solver/witness/solution/auto-finish updates, and an explicit courier removal/refill rule; removing tourists alone can still jam parking because buses only depart when full. | Deferred |
| D-028 | Add `AGENT.md` orientation for future sessions (plus `AGENTS.md` pointer) covering authority order, rule invariants, Vault/Frank/courier status, repo state, and Android emulator startup from the shared `medium_phone_36` AVD; emulator is shared, GUI detached start, never wipe. | Accepted |
| D-029 | **Oriented arbitrary-angle garage geometry (rulesVersion 2 / schemaVersion 2):** vehicles have rotated rectangular footprints at integer angles 0–359° and move only forward along their facing angle; one forward swept corridor per vehicle to garage bounds; arbitrary blocker counts; exact fixed-point integer geometry; procedural layout generator; garage presentation is a separate camera viewport with clipped exits and fixed-right-side parking arrival. | Accepted (2026-12-25; supersedes cardinal grid corridors of D-004/D-022) |
| D-030 | **Local save + icon-only settings (M3):** versioned `user://save.json` stores solved/solvedClean/vaulted, clean/hinted bests, rulesVersion/scoreVersion/updatedAt and sound/music settings; atomic `.tmp`+`.bak` writes, backup/clean fallback, migration; no mid-level state; free save omits paid sync fields. Icon-only settings placeholder pauses/resumes hidden timer; no prose. | Accepted (2026-12-25) |
| D-031 | **Format/capacity/content freezes (M3):** `schemaVersion = 2` / `rulesVersion = 2` frozen (no rule change); `vehicle_types.json` frozen at 4/8/12/16/24; content bounds W 2–7 and P 4–7 enforced by validator with tier guidance (W upper bound raised to 16 in D-051 and to 30 in D-052; P unchanged); two-row parking for P>=4 calibrated across 9:16–9:21 phones (terminal superseded by single-row 45° in M5). | Accepted (2026-12-25) |
| D-032 | **Free/paid build flavors + artifact isolation (M3):** presets generate free (`eu.logophilia.operator`) and paid (`eu.logophilia.operator.paid`) builds with explicit exclude lists removing `src/paid/**`/paid packs from free artifacts; build script + artifact scanner gate CI; no leaderboard plugins added; release secrets injected only at build time. | Accepted (2026-12-25) |
| D-033 | **Early-doom/auto-finish strategy (M3):** keep exact memoised on-device solver with shared per-level cache (auto-finish structural check first) gated by measured latency/state budgets; M4 rejects over-budget levels and uses worker-thread/precomputed lookup fallback for large 20–30-vehicle candidates; never heuristic hints/doom. | Accepted (2026-12-25) |
| D-034 | **M4 campaign pipeline + progression + Vault:** 18 verified levels (3 tutorial/5 easy/5 medium/5 hard) generated by offline pipeline with tier reachable-state budgets and recursive level+pack validation in CI; active pack = highest-priority manifest present; derived unlock treats solved OR vaulted as passed, main list hides vaulted, Vault screen lists/replays them, win removes from Vault, Next Level skips vaulted; icon/number-only UI with vault suction animation and zero prose. | Accepted (2026-12-25) |
| D-035 | **M4 scale ceilings/hint packaging:** exact on-device strategy remains for shipped content (16–18 buses on medium/hard with independently placed random poses, 493–3,998 states); vehicle count alone is not the ceiling—reachable-state budgets and layout-quality gates constrain content (guidance counts: tutorial 4–9/easy 6–12/medium 16–18/hard 16–18; not a core hard limit). Dense 20–30 vehicle candidates exceed 20k states under probe and require worker-thread and/or offline precomputed losing-state/winning-policy packaging before shipping; Frank hints must use proven solver/policy, never heuristics. | Accepted (2026-12-25; revised after playtest observations) |
| D-036 | **M5 visual language (presentation-only, no rulesVersion bump):** fully 2D top-down vehicle art rotated in-plane with clear front/rear cues per type (windshield/mirrors/headlights/destination sign vs louvred engine deck/exhaust/tail lights); **remove chevrons and all persistent blocked/unblocked markers** — blocked discovery via bumper-car bump/shake is a skill feature; CRT camera-feed garage with scanline/vignette overlay; single horizontal row of 45° platforms above a drive lane, arrivals from right nose-in, full buses reverse out and exit left; independent terminal vs garage display scale. Call Frank pulsing ring is the only temporary bus highlight. | Accepted (2026-12-25) |
| D-037 | **M5 scoring/Frank/audio/demo:** implement finalized `scoreVersion = 2` (`src/app/scoring.gd`) with icon/number result breakdown and clean-over-hinted local best ranking; Call Frank queue billboard/quips table (`data/i18n/frank_quips.json`)/highlight/no-charge-when-unwinnable; procedural in-memory audio cues + music loop honoring sound/music settings; solver-witness demo mode with no save/timer; level select scrolls for larger grids. | Accepted (2026-12-25) |
| D-038 | **M5 content:** expand verified campaign to 23 levels (3 tutorial/10 easy/5 medium/5 hard), adding `easy-06..10` to exercise every frozen vehicle type and a P=6 mixed-fleet terminal; keep rules/format/levels frozen otherwise. Broader 50–100+ curated content, 20–30-vehicle fallback packaging and human playtests remain outstanding. | Accepted (2026-12-25) |
| D-039 | **Call Frank billboard (user-requested M5 UX fix):** remove the top HUD Frank button; place an interactive “Better Call Frank” roadside billboard in the upper queue area with an original human-sized anthropomorphic bunny-in-a-suit ad (not a copy of any character), localized billboard headline and a star “-10%” cost cue; tourist columns sit below the billboard/posts; tapping it invokes the same proven next-move hint/penalty/quip flow; quip/badge face is the angry bunny. In-play prose exception expanded to billboard headline + Frank quips; no core rule/solver change. | Accepted (2026-12-25) |
| D-040 | **Graphics assets unfinished in M5 (user decision):** mark all final graphics assets as unfinished/pending offline art; current code-drawn visuals are placeholders. User will supply offline images/placement notes; recommended Godot formats PNG/WebP (alpha/crisp UI/sprites), JPEG for opaque full-bleed art, SVG for simple vectors; convert AVIF reference to PNG/WebP. See `docs/ASSET_HANDOFF.md`. | Accepted (2026-12-25) |
| D-041 | **Sequential tap queue + bump impact timing (user-requested behavior fix):** allow bus taps any active time including cascades/feedback; queue FIFO and dispatch one-by-one after current action using same sequential arrival flow as auto-play (never ignore taps, never skip animations, no state mutation mid-cascade; duplicates ignored; clear queue on terminal/restart/vault/forfeit); blocked bump moves tapped bus to contact first, then blocker shakes only at contact as bus backs off. Presentation/input behavior only; core rules/rulesVersion unchanged. | Accepted (2026-12-25) |
| D-042 | **Animation pacing + fixed queue tourist size (user-requested behavior fix):** departing buses use the blocked-bump drive speed/easing over clipped viewport travel distance; terminal/lane/boarding/refill animations slowed with visible token flights; tower/queue tourist tokens have fixed diameter 22.0 with overflow out of view instead of shrinking. Presentation-only; no rules/solver/level changes. | Accepted (2026-12-25) |
| D-043 | **Continuous boarding + road-clear queue (user-requested behavior fix):** full-bus reverse-out/drive-left animations are non-blocking background tweens so boarding/refill into other buses continues continuously; only buses entering/using the lane wait until road is clear (earlier departing bus left viewport), arrivals and departures serialize through the lane; overlays wait for final departures and cancellation on restart/vault/forfeit. Presentation-only; core rules/state unchanged. | Accepted (2026-12-25) |
| D-044 | **Top-bar menu buttons always active (user-requested behavior fix):** Back/Settings/Vault/Restart HUD buttons remain tappable and full-opacity during RESOLVING/AUTO_FINISHING/feedback; Restart aborts in-flight tweens/coroutines/queues (generation-checked cancellation) and immediately rebuilds initial state; Back confirm/Settings pause tracked animations + hidden timer and resume on cancel/close; Vault mid-cascade/auto-finish aborts action, stops timer, syncs to last applied state and runs vault flow; solved levels still cannot vault. Presentation/input/lifecycle only; core state/rules unchanged. | Accepted (2026-12-25) |
| D-045 | **Parallel non-blocking boarding/animation workflow (user-requested overhaul):** permitted to change rule implementation sequence but not fundamental rules. Core boarding cycle sweeps waiting slots left-to-right (each slot boards at most one tourist with immediate feed refill, deterministic same-colour bus choice kept: fewest remaining seats/oldest parked), then departs full buses after the sweep and repeats until quiescent; events carry `cycle`. Presentation triggers all effects non-blocking with parallel token flights/refills/arrivals/departures and per-vehicle motion chains (no lane road-clear serialization); taps during animations/feedback apply immediately against latest logical state (no FIFO queue); overlays wait for trigger settlement while logical outcomes/timers stop immediately. **Arrival-trigger refinement:** boarding evaluation followup events wait until the dispatched bus has arrived/parked at its platform (waiting at lane approach if the bay is occupied; bay handoff after departure trigger; followups in dispatch order); full-bus reverse-out begins after boarding flight time so buses do not park and leave before boarding is shown. Approaching buses prefer any visually vacant platform bay right now over waiting for an occupied bay to be vacated (chosen bay synced into the parked record; fallback wait unchanged). **Shared-lane rule:** `_lane_owner_vid`/`_lane_arrival_queue`/`_lane_departure_queue` serialize the terminal drive lane one bus at a time; approaching buses queue FIFO with priority over departures, and departures wait until lane is free of other departures and approaches so sprites never run over each other. **Dynamic bay handoff:** buses without a vacant bay wait in `_approach_wait_queue` without a locked bay; after any departure vacates a platform, `_assign_waiting_approaches` gives the first waiting bus that newly vacant slot (bay metadata synced via `_reassign_state_parked_bay`), keeping platforms utilized. **Steady-state auto-resolution (post-M5):** `LevelScreen` resolves player actions with `auto_finish:false`; `_maybe_start_auto_resolution`/`_is_steady_idle` check `Core.can_auto_finish` only when mode is READY, no visual jobs/lane/approach queues/feedback are active, and no terminal pending outcome exists. Only then does `_start_auto_resolution` (`auto_resolution_count`) stop the timer, set AUTO_FINISHING, send remaining buses via `Core.auto_finish`, and finish WIN. Player taps during animations apply normally and can prevent auto-resolution entirely; tests cover idle trigger and manual-faster-than-animation win. Level solver proofs/metrics/witnesses regenerated; gameplay rules/version 2 unchanged; score bases derive from refreshed metrics. | Accepted (2026-12-25) |
| D-046 | **UI consistency + short English text (user-requested):** persistent top bar across all views — Vault top-left, Restart top-centre in the level view, Settings top-right; all top-bar controls visible/actionable across play/result/fail (demo included); remove on-screen Back button entirely and trigger leave-confirm via Android Back/Escape (Vault screen/dialogs back closes/cancels); Vault in a level now confirms with short warning “Entering the Vault will forfeit the current level.”; abandon icon-only rule in favour of short English text for first release (i18n later), keeping Frank billboard/quips in the localized JSON table. Presentation/UI only; no rules/scoring/level changes. | Accepted (2026-12-25) |
| D-047 | **Idle auto-play + setting (user-requested):** remove all auto-play/demo icons; trigger solver demo/attract mode after 5 seconds without taps/input on the main level-select screen (any input resets; settings/Vault/active levels don't trigger). Add persisted Settings toggle “Auto Play on Idle” (`autoPlay`, default on for fresh installs and missing in migrations), available in all views' settings modal (Sound / Music / Auto Play). Demo remains no-save/no-timer and loops; exit via Android Back/Restart/Settings/Vault. Presentation/settings only; no rules/scoring/level changes. | Accepted (2026-12-25) |
| D-048 | **Stoppable auto-play + Levels icon (user-requested):** board tap during auto-play stops it and returns to level select [stop semantics superseded by D-049: stays on level screen unless Levels icon tapped]; add persistent top-bar Levels (choose level) icon next to Vault in every view — returns to level select directly from Vault/auto-play, and uses the leave-level confirm (forfeit run, no vaulting) from an active level; Vault icon always opens/shows vaulted levels (in a level keeps forfeit warning, vaults current level, and lands on Vault screen instead of level select). Presentation/navigation only; no rules/scoring/level changes. | Accepted (2026-12-25) |
| D-049 | **Auto-play stop semantics + settings fix (user-requested):** any tap during auto-play switches auto-play off but is not swallowed — if it hit an icon, execute that icon action; otherwise only stop auto-play and stay on the level screen (level selector only via Levels icon). Demo LevelScreen gets a 5s idle timer and serial-guarded playback loop that waits through Settings/confirm modals, handles all settings toggles in demo mode, and restarts auto-play on idle when `autoPlay` is on; toggling off stops auto-play, toggling back on + closing settings resumes after 5s idle. Fixes demo settings toggle handling and auto-play loop ending when Settings opens. Presentation/settings only. | Accepted (2026-12-25) |
| D-051 | **Post-M5 UI/content wrap-up (2026-12-26, user-requested):** demo one-bus-at-a-time highlighted witness playback + no score screen; confirmation dialogs only while run timer active (Vault/Levels/Back direct otherwise); board vault suction auto-loads next non-vaulted level & hides on solved; generic level IDs `level-0001..0025`; ARPG tiers Common/Uncommon/Rare/Epic/Legendary balanced 5 each by `baseScore` via PHP indexer, PHP creator wrapper, per-tier first-level unlock; paged tier-tab explorer with color-tinted cards/tourist+bus counts/solved score/lock/vault emblems and visible non-selectable vaulted cards; persistent vault count badge; evenly spaced Vault/Levels/Restart/About/Settings top bar; About with official Godot press-kit icon (CC BY 4.0) + scrollable MIT license; modal backdrop close; Target/Timer/Frank score rows, real-Frank portrait badges/quip/loading; labelled Next Level button; W bound 2–16 + two-row >14 (later raised to 2–30 in D-052); compact waiting row 5.5%, lane 137.5px (widest bus +25%), full-height feed queues + 44px tokens; animation pacing (boarding 0.72/refill 0.48s, buses 2× speed, auto-resolution 3×); loading transition; documentation/tests updated. Presentation/UI/content tooling only; core rules & `rulesVersion = 2` unchanged. | Accepted (2026-12-26) |
| D-052 | **Waiting-slot template ranges iteration (2026-12-26, user-requested):** initial fixed template `waitingSlots` (3–6) were too low for fun playtesting; campaign template specs now use inclusive `[min, max]` ranges spanning 10–30 with overlapping per-tier ranges (common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30). `tools/level_pipeline.gd` samples the range deterministically per candidate seed (same seed reproduces the same waiting slots), with matching tier defaults and `ContentBounds.TIER_GUIDANCE`; global validator bound raised to W 2–30 (legacy shipped levels W 3–6 remain valid). `tools/create_levels.php --min-waiting-slots=N` floors int or range template values (`N` 10–30; ranges become `[max(lo,N), max(hi,N)]`), `tools/index_levels.php` re-syncs matched specs to their new tier range when re-tiering, and usage is documented in `tools/README.md`. Core rules/`rulesVersion = 2` unchanged; existing shipped level files are not modified. | Accepted (2026-12-26) |
| D-050 | **Final graphics integration (user-supplied assets):** import derived copies into `assets/` without editing `art-src/` originals (billboard 1152×384, portrait 648×864, vault door 512×512, composed splash PNG 720×1280, app icon 512×512); use billboard image in queue header (3:1 layout shared with square vault-door button), use vault-door image as interactive Level-page vaulting trigger and suction target (overlay vault icon removed; top-left Vault now only opens/abandons to Vault screen), show portrait on boot splash, app icon and new Settings→About page; art-src excluded from exports. | Accepted (2026-12-25) |
| D-053 | **Post-M5 polish & session wrap-up (2026-12-26, user-requested):** fail modal now shows “Out of valid moves” text + large in-modal Restart icon (symbol helpers removed); level creation template `waitingSlots` switched to overlapping per-tier `[min,max]` ranges across 10–30 sampled deterministically per seed, global validator bound widened to W 2–30, PHP `create_levels.php --min-waiting-slots=N` floor documented in `tools/README.md`, indexer re-syncs spec ranges on re-tier; brand fonts Comfortaa (headings/labels) + EB Garamond regular/italic (body/quips/score) added with OFL files and license-page attributions; Settings theme selector System/Light/Dark (System default follows phone setting) using Logophilia Light (Pearled Ivory) and Dark (Bright Cobalt) palettes; loading text Comfortaa/bigger; star-only tier tabs and Comfortaa level cards; removed vertical feed guide boxes, slot boxes/rounded borders, and parking boxes; final CRT monitor overlay, bus-platforms background, and terminal-indoors upper background integrated; refill token/queue shift speed +50% and queue/refill animations serialized; core boarding cycle separated into waiting-slot sweep → departures → refill sweep (same final states, solver/proofs unchanged); auto-play delay 15s, global across views except active run timer, hover-motion ignored, board/restart tap converts demo to normal playable level (reset initial, normal save/Next wiring), fonts/themes/assets/boarding phases documented; test suites updated (core 7,659 checks; UI 7,499 checks; validator 25/25 + packs; PHP lint clean). Core rules/`rulesVersion = 2` unchanged. | Accepted (2026-12-26) |
| D-054 | **Release signing, AAB packaging, app name and Milestone 5 completion (2026-12-26, user-requested):** release signing mirrors Embers — keystore and password live outside the repo in Nextcloud `Documents/keystores/operator-release.keystore` + `operator-release-KEYSTORE-PASSWORD.txt` (RSA 4096, alias `operator`, `CN=Operator Release, OU=Mobile, O=Logophilia, C=DE`), pointed at by git-ignored `keystore.properties` at repo root; `tools/generate_export_presets.py` reads it with `OPERATOR_KEYSTORE_RELEASE*` env overrides, and `tools/build_release.sh` rejects release/AAB builds without signing config. Add Gradle AAB presets `Android Free AAB`/`Android Paid AAB` (`gradle_build/use_gradle_build=true`, `gradle_build/export_format=1`, using `android_source.zip` from the Godot export templates; generated `android/` git-ignored) and `aab` build kind in `tools/build_release.sh`; scan artifact automatically. App name is **Operator** (removed remaining old working-title references in README/AGENT/project description). Milestone 5 marked complete; remaining work is fine-tuning and level generation. First real-key signed free/paid AABs built and scanned clean/expected at version `0.0.1` (version code `1`, later superseded by the R8-minified code-2 AABs in D-055; ~31.5 MiB each pre-minification; cert SHA-256 `17:3A:19:6D:16:5C:35:96:3C:DE:01:3A:36:06:A5:19:AB:ED:73:D4:DF:4F:0A:CD:64:78:E1:F0:8D:5C:02:A5`). No secrets committed. | Accepted (2026-12-26) |
| D-055 | **Enable R8 minification for AAB builds (2026-12-26, user-requested):** set `gradle_build/minification=true` on both Gradle AAB presets (`Android Free AAB`/`Android Paid AAB`; release APK presets remain prebuilt-template). `tools/build_release.sh <flavor> aab` copies the generated R8 mapping from `android/build/build/outputs/mapping/standardRelease/mapping.txt` beside the artifact as `build/operator-<flavor>-release-mapping.txt`; the mapping is also embedded in the AAB at `BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map`, which clears Play Console's deobfuscation warning (issue #126000 confirms Godot's `gradle_build/minification=true` drops that warning). Measured: free AAB 33,066,879 → 31,795,695 bytes (~3.8% smaller), paid 33,070,175 → 31,799,055 bytes; compressed DEX 1,785,932 → 249,595 bytes (~86% smaller, ~250 KB). Install-time ART cost is negligible; R8/JNI risk mitigated by Godot's broad keep rules in `proguard-rules.pro`. Native debug symbols warning (1) remains advisory because official Godot 4.8 Android templates ship stripped libraries with `debugSymbolLevel='NONE'`; useful symbols require building custom Android templates with `debug_symbols=yes separate_debug_symbols=yes`. Default Android version code bumped to `2` (versionName `0.0.1`) since Play Console consumed code `1` for the first upload. | Accepted (2026-12-26) |

---

## 14. Immediate next actions

1. Proceed with post-M5 fine-tuning and level generation: Play Console internal testing of the signed AAB on a physical device, manual checklist + human playtests (comprehension without prose, Vault/Frank discoverability, demo usefulness, terminal/CRT/audio feel, double-decker/mixed-fleet readability), fix defects found, finalize title/launcher/splash/store assets, and generate/curate additional solver-verified levels toward 50–100+ across tiers. M5 implementation (Call Frank/quips/highlight, scoreVersion 2 breakdown/clean-first bests, top-down art/no chevrons-or-markers, CRT garage, single-row 45° terminal, procedural audio/settings, demo mode, 25 verified levels in 5 ARPG tiers, release signing/AAB workflow) is complete.
2. Continue content/curation with playtest data toward 50–100+ levels and revisit 20–30-vehicle fallback packaging/latency budgets (D-033/D-035) as needed; keep shipped level IDs immutable and re-verify via CI.
3. Release signing and R8-minified AAB builds are configured (D-054/D-055): build with `tools/build_release.sh android-free aab` / `android-paid aab`; upload keys live in Nextcloud `Documents/keystores/` and are never committed. Play Console internal/closed testing and store listings remain.
4. Keep the clearing courier out of v1 (deferred D-027); Vault and Frank are implemented (D-025/D-026/D-037).
