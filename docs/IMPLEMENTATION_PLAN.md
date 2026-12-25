# Operator — Implementation Plan

**Plan version:** 1.1 (2026-12-24) — revised with design-review notes
**Rules version:** 1 (see [GAME_RULES.md](GAME_RULES.md))
**Status:** pre-production; this document is the working plan for the first prototype and the route to release.

---

## 1. Product summary

### 1.1 One-sentence pitch

A commute-friendly, text-free Android puzzle game (with a planned PC/Steam port): unblock the right vehicles from a cramped exit-only garage, park them next to waiting tourists, and trigger satisfying colour-matching cascades before the parking area jams.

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
7. A finished level yields a score based on pre-calculated difficulty plus a small completion-time multiplier. Best scores and solved levels are saved locally.

### 1.3 Design pillars

- **Fairness:** every level is proven solvable offline; a losing state is detected exactly, never guessed; lost boards stay visible for learning.
- **Clarity:** the player always knows why something happened. Animations are short, sequential and readable; block feedback is visual, not textual.
- **Generosity:** the free edition is fully playable; the paid edition adds lots more levels and, later, paid-only leaderboards. No ads, consumables, boosters, energy, cheats or pay-to-win. Restart is unlimited and free.
- **Focus:** one input (dispatch a vehicle), one screen, text-free in-play UI, portrait phones first, offline play.
- **Craft over fluff:** gameplay must read instantly; themes, animation polish and cosmetic expressions are optional layers on top.
- **Testability:** rules are pure, deterministic and shared with the solver, generator, tests and CI.

### 1.4 Why this is tractable

- The garage is **exit-only**, so every player action permanently removes one garage vehicle. The game graph is acyclic and has depth = number of vehicles.
- Blocking is static and monotonic: an unblocked vehicle has at least one clear straight-line exit corridor to a screen edge. The "always at least one unblocked vehicle" invariant is validated by peeling (a single-corridor DAG is the special case).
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
- Icon-only, text-free in-play interface; tutorial-through-play levels; optional solver-driven demo/attract mode using stored witnesses or live solving.
- Level select, settings (icon-based audio toggles), no written instructions.
- Two launch editions from one source: **Free** (fully playable base game) and **Paid** (one-time purchase, many more levels). Leaderboards ship later as a paid-only feature.
- Offline-first; no ads, consumables, analytics SDKs or gameplay boosters. Free build physically excludes paid-only code and plugins.

### 2.2 Deliberately later

- Paid-only per-level online leaderboards and score sync, with server-side score validation/entitlement checks.
- Full themes/skins: high-contrast colour-blind/symbol-only accessibility theme first, then Commodore 64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set, and other palettes/renderers. The neutral-art + ink-mask pipeline is set up in the base release so themes are mostly data/art.
- Cosmetic tourist expressions and annoyance reactions.
- PC/Steam port (Windows/Linux first; Steam Deck-friendly), with Steam achievements/cloud/leaderboards as appropriate.
- Cloud save / accounts.
- Store-listing, legal and platform text localisation. In-game text is intentionally absent.

### 2.3 Explicit non-goals

- Undo, recall, hints, solutions for sale, boosters, extra delivery buses, cheat moves.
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

### 3.1 Godot version and Play Games compatibility

- The actively maintained community plugin `godot-sdk-integrations/godot-play-game-services` supports Play Games Services SDK v2 (current plugin v3.4.x, Godot 4.3+, tested around 4.5.x at time of writing).
- Do not add the plugin in Milestone 1. Before committing to leaderboards, run a short compatibility spike on a **signed release AAB**: sign-in, submit a dummy score, show a leaderboard. If the plugin does not yet support the chosen Godot version, either pin an engine/plugin pair that works or plan a small custom backend. This does not affect offline play.
- The same Google Play Console configuration burden (game registration, OAuth clients, SHA-1 for debug/release/upload keys, test accounts) applies regardless of engine.

### 3.2 App-size expectation

Ballpark release figures, excluding large audio assets: Kotlin/Compose ~5–10 MB per-device download; Godot 4 2D ~20–35 MB per-device download from an AAB. Universal APKs are larger. Target Godot AAB download under 50 MB, ideally under 35 MB; measure in Milestone 3. This is acceptable for the target device class and not a reason to change engine.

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
| `LevelDef` | Immutable parsed level: queues, pattern, derived `feedStream`, waiting slots `W`, parking bays `P`, vehicle list, logical colour IDs, `exitPaths` per allowed exit corridor, layout metadata (footprints + exit directions), `rulesVersion`, solver metadata. |
| `VehicleDef` | `id`, `type`, `colour`, `capacity`, `layout`, derived corridor blocker sets. |
| `GameState` | Immutable snapshot: waiting slots (`colour` or empty), feed cursor, garage vehicle set, parked vehicles in dispatch order with `onboard` counts, departed set, outcome enum, action count. |
| `Action` | Dispatch `vehicleId`. |
| `Event` | Presentation-neutral fact: `vehicle_dispatched`, `tourist_boarded`, `slot_refilled`, `vehicle_departed`, `outcome_changed`. Auto-finish events may be emitted by the `auto_finish` helper using the same event types. |
| `ActionResult` | `ok`, `stateAfter`, `events`, `outcome`. |
| `SolveResult` | `winnable`, `witness`, optional exact/capped `solutionCount`, metrics. |
| `LevelValidator` | Structural + corridor geometry + peeling validation + solver checks. |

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
Core.is_unblocked(level, state, vehicle_id) -> bool     # at least one clear exit corridor
Core.blocked_feedback(level, state, vehicle_id) -> {corridor, blocker_id, ...}  # read-only hint for bump animation
Core.can_auto_finish(level, state) -> bool              # all remaining garage vehicles unblocked + free bays >= garage count
Core.auto_finish(level, state) -> ActionResult          # all remaining dispatches + final cascade; outcome WIN
Core.apply_action(level, state, vehicle_id) -> ActionResult
Core.resolve_dispatch(level, state, vehicle_id) -> ActionResult
Solver.solve(level, state) -> SolveResult               # exact, memoised per level
Solver.count_solutions(level) -> SolutionCountResult    # offline / tests
```

`blocked_feedback` is a pure query used only to choose the bump animation target; it never mutates state. `auto_finish` is allowed only when `can_auto_finish` is true and is equivalent to dispatching every remaining garage vehicle; it is not exposed as a player action. Witness replay in CI uses normal `apply_action` calls (auto-finish disabled) so the solver witness remains a full dispatch order.

### 4.5 Dispatch and cascade implementation

The core implementation must mirror [GAME_RULES.md](GAME_RULES.md):

1. Reject if the vehicle is not in the garage, blocked, or parking is full.
2. Remove vehicle from garage, add to parking as newest (`onboard = 0`), emit `vehicle_dispatched`.
3. Fixed-point loop:
   - find eligible parked vehicles (`onboard < capacity` and matching colour in waiting row);
   - if none, stop;
   - choose min by `(capacity - onboard, arrival_index)`;
   - remove one matching tourist, emit `tourist_boarded`;
   - refill that slot from feed if available, emit `slot_refilled`;
   - if `onboard == capacity`: remove from parking, emit `vehicle_departed`.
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
| **Paid** | One-time purchase; free pack plus many additional level packs | Paid-only per-level leaderboards added later; server-validated | e.g. `eu.logophilia.operator.full` |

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
- Single-corridor case behaves as static prerequisite DAG; multiple corridors mean "unblocked iff any corridor clear".
- Corridor blockers are derived from footprints + exit directions and match `exitPaths`; invalid geometry rejected.
- Peeling removes all vehicles, and every non-empty subset produced by random removal keeps an unblocked vehicle.
- Validator rejects levels with a deadlocked remaining subset, empty exit directions, overlapping/out-of-bounds footprints or mismatched exitPaths.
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
- Rapid tapping during cascade cannot dispatch a second vehicle.
- Restart from any state returns to exact initial state; repeated restarts do not leak state.
- Back during READY opens confirm; Cancel resumes; Forfeit returns with no score.
- App background/kill produces no mid-level resume.
- A loss (immediate deadlock or early doom) lets the current cascade finish, shows the fail overlay only over the upper screen, leaves the waiting row/parking/garage visible and frozen, and does not auto-reset; only Restart resets.
- Auto-finish overlaps remaining dispatches, plays the final cascade, stops accepting input and shows the win result; timer value is the trigger time.

**Build flavors, themes and text-free checks**
- Free export contains no `src/paid/**`, paid pack IDs, leaderboard/Play Games resources, SDK libraries, endpoints or online secrets; scanning the artifact fails CI if any sentinel is found. Paid export contains them.
- Free build has no config/flag that enables leaderboards; the no-op port is unused.
- Theme/palette swap tests: same level, same actions and outcomes under default and test palettes; ink mask recolours only mask regions, not skin/base; logical colour IDs unchanged.
- In-play UI contains no prose instructions/labels (icon/number only); tutorial and demo path can be completed without textual help.
- Demo mode plays a stored witness/level to completion without changing save progress/scores; input can leave demo at any time.

---

## 6. Presentation and UX

### 6.1 Screen structure (portrait)

From top to bottom:

1. **Queue area:** vertical columns of tourists, clipped viewport; front tourist nearest waiting row; scrolling reveal as feed advances. Backgrounds neutral and low-contrast so colours read clearly.
2. **Waiting row:** `W` single-tourist slots, horizontal; empty slots visibly vacant. This area visually connects queues to parking.
3. **Parking area:** `P` bays (4–7), parked vehicles, loading/boarding animation. May be arranged in one or two rows if one row cannot give long vehicles enough length on a phone; decide in layout spike.
4. **Garage:** the chaotic Rush Hour-style area, using as much screen real estate as useful. There is no fixed exit lane or target spot; an unblocked vehicle drives straight off-screen along a clear exit corridor, disappears, and reappears in parking. Blocked vehicles get the bump-and-shake feedback on tap; unblocked ones are subtly highlighted. No counts.
5. **Minimal HUD:** icon-only back and sound controls; no running timer, counts, score or text during play.

When the level is small, empty vertical space is fine; do not stretch vehicles into unreadable shapes. Layout uses anchors/safe-area insets so tall phones and notches work. Later hard levels may have 20–30 vehicles; garage density and touch-target size then become the limiting layout factors and must be tested before accepting such levels.

### 6.2 Visual language

- Vehicle types are distinct silhouettes and lengths, tied to capacity classes. Tourist-operation naming: no school buses. Provisional table to calibrate in Milestone 3–4:

  | Type | Provisional seats | Notes |
  | --- | ---: | --- |
  | Car | 4 | Shortest; baseline unit |
  | Minibus | 8 | |
  | Coaster | 12 | |
  | Long bus | 16 | Replaces the former "school bus" label |
  | Double-decker | 24 | Candidate only; tall and long; check phone readability, parking-bay fit and solver cost before committing |

  These numbers are **not frozen**. Capacities live in `data/vehicle_types.json`; changing them requires re-validating every level using that type. Four or five well-separated classes are easier to read than many close sizes. The chosen set may be spread differently (e.g. 4/8/12/16 or 4/6/10/16; a double-decker may be dropped or kept as the top tier) after playtesting.
- No numeric labels, seat pips or counts on vehicles. Length/height and type must carry capacity intuitively. If players cannot predict when a vehicle fills, adjust silhouette/scale or reduce capacity classes rather than adding numbers.
- Parking bays must physically fit the longest/tallest vehicle in the level while keeping smaller vehicles readable. Prototype this early; a 16-seat long bus or 24-seat double-decker may force a two-row parking layout or may be dropped.
- **Themes and colour:** logical palette IDs (`red`, `blue`, `green`, `yellow`, `purple`, `orange`) live in data and map through the active theme (section 4.8). Default theme chooses distinct hues and luminance. All themes — including colour-blind/symbol-only, C64-style 16-colour pixel, ZX Spectrum-style 8-colour + bright and ASCII/Hack-style — are defined by theme token tables and optional renderers, never by rules changes.
- **Ink-mask art:** tourists share one neutral base + colourable ink masks; only masks are tinted by the tourist's logical colour. Vehicles likewise use neutral body art tinted by ink plus theme icon overlays. This reduces artwork and package size and makes themes cheap.
- No raw emoji for gameplay-critical colour coding; custom art later. Emoji-style faces may inspire tourist characters.
- No annoyed expressions in v1; tourist idle animation can be subtle (blink, sway) and purely cosmetic.
- **Text-free:** the in-play UI uses symbols and numbers only; no written instructions, labels or localised prose. Settings/back/restart/win/fail are icon-based.

### 6.3 Animation and input lock

- The UI state machine: `BOOT → READY → RESOLVING → READY | AUTO_FINISHING | WON | DEADLOCK_LOSS | DOOMED_LOSS`; overlays/dialogs add `CONFIRM_FORFEIT`, `FAIL_OVERLAY` and `RESULT_PANEL`.
- In `READY`, taps on vehicles are accepted. In every other state, gameplay input is ignored or handled by the overlay.
- On valid dispatch: call core once, set `RESOLVING`, play `events` in order, then evaluate outcome/auto-finish and return to `READY` or the appropriate end state.
- **Blocked tap:** tapped vehicle pulls a short distance along a blocked exit corridor, bumps into the nearest blocking vehicle and returns to its spot; the bumped vehicle shakes briefly. Keep it fast (~150–300 ms total), readable and informational; if several exit corridors are blocked, pick one deterministically for the bump. State, timer and save are untouched.
- **Parking-full tap:** distinct quick cue (vehicle nudges toward parking while the parking indicator/bays shake), no state change, timer not started. Must not look identical to a blocked-vehicle bump.
- **Garage exit/arrival animation:** an unblocked vehicle drives straight off-screen along its clear exit corridor; no route between garage edge and parking is shown. It reappears in an orderly parking bay. Starting durations (tune by feel):
  - vehicle leaves garage / reappears and parks: ~180–250 ms;
  - each boarding step + refill: ~70–120 ms;
  - departure: ~180–250 ms;
  - outcome/overlay appears after a short pause (~150 ms).
- **Auto-finish animation:** after detection, stop the timer and lock gameplay input; send all remaining garage vehicles off-screen/into parking with overlapped or simultaneous animations, then play the final boarding cascade to the win result. Presentation may simplify/overlap dispatch travel as long as the result is understandable.
- **Loss preservation:** when deadlock/early doom is determined, finish any in-progress cascade animation first, then show the compact fail overlay over the upper screen. Do not dim or replace the main board with a full-screen modal; leave waiting row, parking and garage visible. Do not auto-reset; Restart is the only reset action.
- Long cascades must not become tedious. Since all events are already computed, presentation can accelerate after a threshold (e.g. speed ×1.5 after 8 events, ×2 after 16) or shorten refill flights while keeping boarding readable. Target maximum perceived wait per action around 2 seconds even on large cascades. Test on device.
- Never let tweens or animation callbacks change state. Restart while resolving should either be disabled or safely kill the animation queue before rebuilding the board.
- No mid-cascade skip input; no queueing extra dispatches.

### 6.4 Outcome presentation and text-free onboarding

- **No prose in gameplay:** win, fail, back-confirm, settings, level select, theme picker and tutorial cues use icons/numbers/colour only. No in-game localisation is required. Store/legal/platform-owned text lives outside the game.
- **Win:** all vehicles gone; icon-based result panel shows time, base score, multiplier, total and best-score badge; controls: Next Level (when available), Restart, Back. First win unlocks the next level.
- **Fail overlay (immediate deadlock and early doom):** compact icon-based fail notice over the upper part of the screen while the final board stays visible and frozen; Restart is primary and Back remains available. No score. Use a distinct visual/audio accent for "parking jammed" versus "no way to finish from here" without revealing hidden queue details. Never auto-reset; the player studies the board as long as desired, then restarts when ready.
- **Auto-finish:** no extra prompt; overlapped dispatch animation, final cascade and then the normal win panel.
- **Back confirm:** icon-only dialog (cancel/back arrow versus forfeit/exit icon) warning that the current run is lost. Timer pauses while it is open; cancelling resumes.
- **Tutorial through play + demo mode:** tutorial levels introduce one mechanic at a time without words. An optional demo/attract mode can auto-play a level from its initial state using a stored solver witness or live solver; it shows the loop to a new player, ignores gameplay taps (except a clear exit), loops or returns to menu, and never writes progress or scores. A demo entry icon can appear on the title/tutorial screens.

### 6.5 Audio (polish phase)

- Short, non-fatiguing cues: dispatch putter, boarding blip (pitch rises with cascade length), departure chime, invalid tap thud, win jingle, deadlock tone. No continuous engine noise.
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
      "bestScore": 1234,
      "rulesVersion": 1,
      "scoreVersion": 1,
      "updatedAt": "2026-12-24T12:00:00Z"
    }
  },
  "pendingLeaderboardScores": []
}
```

- Write atomically: write `save.json.tmp`, fsync/close, replace `save.json`, keep a backup. On load failure, fall back to backup or start clean without crashing.
- Never store mid-level state. Restart/forfeit leaves saved results untouched.
- Update a level record only on win; keep the higher score. Keep solved status independent from score.
- `pendingLeaderboardScores` and any sync fields belong to the **paid** build only; the free build omits the queue, URLs, IDs and related code. Local solved/best-score records exist in both editions.
- Save version migrations should be small pure functions with tests.

### 7.2 Input and Android lifecycle

- Force portrait orientation at project/Android manifest level; handle display cutouts with safe-area margins.
- Intercept Android back:
  - in `READY`: open the icon-only forfeit-confirmation dialog and pause timer;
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

1. **Define candidate:** choose tier, `W`, `P`, colours, vehicle capacities, queue colours, feed pattern and garage layout. Give each vehicle footprint and allowed exit directions, derive corridor blockers, and ensure colour capacity/tourist equality by construction.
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

**Hidden-information fairness:** the solver uses the real feed. For easier tiers, prefer levels where early decisions remain winning across plausible next feed extensions or have many winning first moves; avoid "guess the unseen colour" traps. Expert levels may be tighter and require retries/memorisation. No hints in v1.

**Analysis tooling (optional but useful):** batch reports of solution counts, branches, forced/trap state maps, and per-level search node counts; a debug "show blockers/unblocked" overlay; replay-from-witness for QA.

---

## 9. Difficulty, scoring and content plan

### 9.1 Difficulty tiers

- **Tutorial:** 1–2 colours, small `W`, obvious order, large fraction of winning moves, no hidden-info traps, teaches cascade/refill/departure.
- **Easy:** 2–3 colours; multiple winning paths; parking jams require several mistakes; many first moves win.
- **Medium:** 3–4 colours; fewer winning first moves; parking pressure meaningful; some trap states; occasional forced choices.
- **Hard:** 4–5 colours; tight parking; solution counts in the hundreds or fewer; chain planning required.
- **Expert:** minimal solutions, potentially one; hidden-tail knowledge may matter; use sparingly and label honestly.

Exact thresholds are tuned via solver reports + playtests. “More colours” is not automatically harder; blocked availability and queue order matter more.

### 9.2 Scoring (formula finalised in Milestone 5)

Contract (frozen):
- base score from pre-calculated difficulty and tourists served;
- speed multiplier 5–20%;
- no score on loss; no visible timer during play; score breakdown on result screen;
- auto-finish stops the timer at trigger; auto-play animation time never affects score.

Draft tuning to test:
- `base = tierBase[tier] * contentScale(N) + featureBonus`, tuned so levels in a similar tier are comparable but not identical.
- Time multiplier from 1.00 to 1.20 using per-level par and slow thresholds from playtests; never below 1.00.
- Round final score to integer; store `rulesVersion`, `scoreVersion`, `levelId`, `score`. No need to store factor breakdown.
- Per-level leaderboards make cross-level score comparability irrelevant; keep each board scoped to one level version. Leaderboards are paid-only when introduced.

### 9.3 Content volume

- Milestone 2–3: 1 prototype level.
- Milestone 4: 15–25 calibration levels across tiers; confirm capacity table, `W`/`P` bands (parking target 4–7), solver budgets, and vehicle-count limits per tier (up to 20–30 on hard/expert only if measurements allow).
- Milestone 5: expand toward 50–100+ curated levels; generator proposes, humans select and order. Do not ship a level just because it says solvable; it must be readable and fun.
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
- Zero-text comprehension: a first-time player can learn from tutorial levels and/or demo mode with no prose; icon-only controls are unambiguous.
- Demo mode: plays automatically, exit works, no progress/score saved.
- Phone sizes 9:16, 9:19.5, 9:21; notch/punch-hole; gesture navigation. High-density garage layouts (up to 20–30 vehicles) remain tappable/readable.
- Low-end device frame pacing, cold start, app size, battery (no continuous heavy effects); solver latency on hard/large levels.
- Restart spam; restart immediately after win/loss; fresh install vs upgraded save.
- Default palette readability in bright light and low brightness; v1 has no full theme picker.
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
| Hidden-info gotchas create frustrating expert levels | Medium | Medium | Constrain game design: few expert levels, intentional uniqueness, keep hidden-info-dependent traps out of easy/medium; no hints. |
| Free edition leaks paid/leaderboard code or is bypassable | Medium | Medium | Physically exclude paid dirs/packs/plugins/IDs from free export; CI artifact scan; no runtime switch; server-side entitlement/score validation for real bragging rights; accept residual client-tamper limits. |
| Paid-only leaderboard integrity / free players polluting ranks | Medium | Medium | Limit submission/UI to paid builds; validate paid entitlement and score replays server-side; custom backend preferred over client-only Play Games scores. |
| Zero-text UX is unclear to new players | Medium | Medium | Tutorial-through-play, bump feedback, optional solver-driven demo mode, icon usability tests, no prose; playtest with first-time players. |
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
- Design-review revision: exit-corridor geometry, auto-finish, loss-board preservation, text-free/demo plan, themes/ink pipeline, 20–30 vehicle ceiling, tourist-operation vehicle names, free/paid edition isolation, Steam path.

**Exit criteria**
- Rules reflect agreed priorities: fewest remaining seats first, oldest parked tie-break, sequential input-locked cascade, exit-only corridor garage, exact early doom, auto-finish, no undo/recall, no mid-level save, losses never auto-reset.
- No game code yet; next work is core.

### Milestone 1 — Core rules, tests and solver (no UI)

**Deliverables**
- Godot project skeleton, pinned engine version, GDScript style baseline.
- `src/core/` implementation of LevelDef, GameState, feed builder, corridor/peeling validation, legal actions, resolver, events, outcomes, `can_auto_finish` / `auto_finish`.
- `tools/` headless validator, solver, witness replay, example runner.
- `tests/` unit/scenario/oracle tests from section 5 (including corridor geometry, peeling, auto-finish).
- Initial illustrative level file converted to validated JSON with witness and solution count.
- `docs/DECISIONS.md` only if new binding decisions emerge; otherwise rules stay unchanged.

**Exit criteria**
- All core tests pass; brute-force oracle agrees on tiny cases; witness replay (single-dispatch semantics) wins.
- Corridor derivation, peeling invariant and initial-auto-finish rejection validated.
- `can_auto_finish`/`auto_finish` tests pass and agree with solver oracle.
- Exact solver returns winnable, witness, count and metrics on the sample level.
- Early-doom latency measured on desktop and rough state counts reported; no UI required.

### Milestone 2 — Single-level grey-box prototype with all mechanics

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
- Rules remain unchanged from `rulesVersion = 1`; any discovered ambiguity is written down and resolved explicitly before proceeding.

### Milestone 3 — Single-level Android hardening and pipeline decisions

**Deliverables**
- Local save of best score/solved status for prototype; icon-only settings placeholder.
- Performance measurements on device: cold start, frame time, solver latency, animation durations, AAB download size.
- Layout calibration for phone aspect ratios; initial vehicle capacity table trial (car 4, minibus 8, coaster 12, long bus 16, double-decker 24 candidate) and parking-bay arrangement, including dense garage layouts.
- First cut of free/paid build flavors with distinct IDs, explicit paid-file exclusion and CI artifact scan (leaderboard plugins not added yet).
- Play Games Services compatibility spike on a signed AAB (paid path only; not wired into gameplay yet); document result and chosen leaderboard route/backend.
- Freeze `schemaVersion = 1`, finalize `vehicle_types.json`, confirm `W` bands, `P` band (target 4–7) and rules version.

**Exit criteria**
- Early-doom/auto-finish strategy chosen (on-device vs precomputed lookup) with measured numbers.
- Prototype runs smoothly on low/mid-range test device; no lifecycle defects in checklist.
- Free artifact scan passes (no paid-only sentinels); paid flavor builds correctly.
- Level format and validation tooling agreed; ready to scale content.

### Milestone 4 — Level pipeline, generator and calibration pack

**Deliverables**
- Offline generator + validator (corridor geometry + peeling + auto-finish rejection) + exact solution counter + verifier integrated in CI.
- 15–25 hand-checked/generated levels across tutorial/easy/medium/hard tiers; pack index; free/paid manifests scaffolded.
- Level select screen (icon-only); local solved/best-score list; Next Level flow.
- Scale measurements for 20–30-vehicle candidates: state counts, solve latency, memory, UI density; documented per-tier vehicle ceilings.
- Difficulty report; capacity, `W`, `P` and vehicle-count budgets revisited with data.
- CI workflow running tests + level verification + artifact scan dry run.

**Exit criteria**
- Every level has witness, hash, solution count/metrics, and passes CI replay and validators.
- Difficulty ramp reviewed by human playtests; no unsolvable/invariant-breaking/trivially-auto-finish level.
- Removing a witness or corrupting a level fails CI; over-budget levels are rejected by the generator.

### Milestone 5 — Presentation, scoring and content build-out

**Deliverables**
- Final art direction and production assets: neutral tourist base + ink masks, vehicle bodies/ink tokens, queue/tourist slots, parking, garage, background, icons, overlays.
- Default theme fully implemented on the theme-token architecture (full alternate themes remain post-v1).
- Final short animations (including bump/shake, parking-full cue, garage exit/reappear, auto-finish, fail overlay), audio cues and icon-only settings; optional haptics.
- Scoring formula finalised (`scoreVersion = 1`), icon/number result breakdown, best-score handling; auto-finish timer semantics locked.
- Tutorial-through-play levels, optional solver-driven demo mode and gentle difficulty curve; zero in-play text.
- Expand to 50–100+ verified levels across tiers, including larger 20–30-vehicle levels only where solver and fun budgets pass.
- Broader playtests: first-time comprehension without words, fun, time-per-level, frustration, demo-mode usefulness.

**Exit criteria**
- New players complete tutorial/easy with no prose instructions and no external explanation; demo mode teaches the loop; measured average session works for commuting.
- All levels pass CI; content reviewed for visual/corridor consistency and fun.
- No major visual/audio/feel defects on reference devices.

### Milestone 6 — Release candidate and Android launch (free + paid)

**Deliverables**
- Final app title, two package IDs (free and paid), launcher/adaptive icons, splash, store listings and screenshots.
- Free edition: complete base game pack only; paid edition: extra level packs; both built from the same source via release build script.
- Signed free and paid release AABs; Play Console internal/closed testing; target API/policy compliance; CI artifact scan verifies free build contains no paid/online sentinels.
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

---

## 13. Decision log

| ID | Decision | Status |
| --- | --- | --- |
| D-001 | Use Godot 4.x + GDScript, 2D Compatibility renderer. Android phones in portrait first; PC/Steam later from the same project via desktop exports + GodotSteam. | Accepted (revised 2026-12-24) |
| D-002 | One pure deterministic rules core shared by game, solver, validator, tests. | Accepted |
| D-003 | Rules version 1 frozen; pre-implementation revisions allowed before code/levels exist; changes after implementation require re-solve/re-validation of all levels. | Accepted |
| D-004 | Garages are exit-only; vehicles exit along straight-line corridors to allowed screen edges; unblocked iff at least one corridor is clear; peeling invariant replaces sole reliance on DAG acyclicity. | Accepted (revised 2026-12-24) |
| D-005 | Boarding eligibility: parked, free seat, matching colour waiting. Pick fewest remaining seats; tie-break oldest parked; board one tourist, refill immediately, depart when full, re-scan. | Accepted (updated from oldest-first-only) |
| D-006 | Cascades are strictly sequential; player input is locked during resolution and animation. Logic resolves before animation. | Accepted |
| D-007 | No undo, recall, hints, cheats, special vehicles or decoys. Unlimited restart only. | Accepted |
| D-008 | Lose immediately when no legal dispatch remains; additionally end early only on exact solver proof of no winning continuation. Check auto-finish before early-doom solving. | Accepted |
| D-009 | `sum(capacities) = total tourists` and per-colour capacity = per-colour tourists; win = all vehicles departed. | Accepted |
| D-010 | No timer display during play; timer starts on first legal dispatch; stops at win/loss or auto-finish trigger; speed contributes only 5–20% multiplier; failed runs no score. | Accepted (updated 2026-12-24) |
| D-011 | No mid-level save; back button confirms forfeit; save local solved/best scores + settings; leaderboard sync queue only in paid build. | Accepted |
| D-012 | Full themes are post-v1: colour-blind/symbol-only accessibility theme, C64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon set; colour IDs stay theme-independent. Neutral base + ink masks for tourists/vehicles from day 1. Tourist expressions remain post-v1. | Accepted (revised 2026-12-24) |
| D-013 | Two editions from one source: Free (fully playable base game) and Paid (one-time purchase: many more levels + later paid-only leaderboards). No ads, consumables, subscriptions or boosters. Free build physically excludes paid-only code/packs/plugins/IDs and CI scans artifacts; server validation handles real leaderboard/entitlement integrity later. | Accepted (replaces earlier no-monetisation note) |
| D-014 | Vehicle types/capacities are data: provisional car 4, minibus 8, coaster 12, long bus 16, double-decker 24; parking bays 4–7 band; exact values/number of types tuned with solver/playtest. "School bus" naming removed. | Accepted as tuning area (revised) |
| D-015 | Exact scoring formula and tier thresholds deferred to Milestone 5; auto-finish stops timer at trigger and never penalises score. | Open (tuning) |
| D-016 | Leaderboard backend: Play Games plugin vs custom backend deferred until compatibility spike in Milestone 3; paid-only; custom backend preferred for server validation/paid entitlement. | Open (later) |
| D-017 | Zero in-play text/instructions; icon- and number-only UI; no in-game localisation needed. Tutorial-through-play plus optional solver-driven demo/attract mode. Store/legal text handled outside gameplay. | Accepted |
| D-018 | Auto-finish obvious-win shortcut: non-empty garage, every remaining garage vehicle unblocked, free bays ≥ garage count → stop timer, auto-dispatch all, cascade to win. Initial states must not auto-finish. | Accepted |
| D-019 | Loss UX: let cascade finish; compact fail overlay over upper screen; waiting row, parking and garage remain visible/frozen; no auto-reset; only explicit Restart resets. | Accepted |
| D-020 | Vehicle-count ceiling is not hard-coded; start small, later/harder levels may reach 20–30 vehicles, gated by solver performance, UI density and fun measurements. | Accepted |
| D-021 | Blocked tap gives bump-into-nearest-blocker + blocker shake feedback; parking-full has a distinct cue; both presentation-only, no state/timer change. | Accepted |
| D-022 | Garage has no fixed exit gate/target spot; dispatched vehicles drive off-screen along a clear exit corridor and reappear in parking; route between not shown. | Accepted |
| D-023 | PC/Steam is a later paid-edition target using Godot desktop exports + GodotSteam (Windows/Linux first; Steam Deck-friendly; Steam demo can use the free pack). | Accepted |
| D-024 | Theme/ink architecture: neutral tourist/vehicle art tinted via ink masks and theme palette tokens; no whole-sprite tint that colours skin/hair; full theme renderers are later. | Accepted |

---

## 14. Immediate next actions

1. Review and confirm this revised plan/rules (especially exit-corridor authoring defaults, auto-finish condition, loss overlay UX and free/paid edition boundaries).
2. Create the Godot project skeleton pinned to a chosen Godot 4.x version.
3. Implement `LevelDef` (corridors/exitPaths), feed construction, `GameState`, `legal_actions`, `blocked_feedback`, `can_auto_finish`/`auto_finish`, `resolve_dispatch`, outcomes and the event list.
4. Implement the headless solver: winnable, witness, exact/capped solution count, metrics.
5. Implement the validator (corridor geometry + peeling + initial-auto-finish check) and tests; convert the illustrative example into a validated prototype level.
6. Build the grey-box single-level screen with bump feedback, auto-finish, loss overlay preserving the board, and run the Milestone 2 manual/automated test pass.
