# Operator — Implementation Plan

**Plan version:** 1.0 (2026-12-24)
**Rules version:** 1 (see [GAME_RULES.md](GAME_RULES.md))
**Status:** pre-production; this document is the working plan for the first prototype and the route to release.

---

## 1. Product summary

### 1.1 One-sentence pitch

A commute-friendly Android puzzle game: unblock the right vehicles from a cramped exit-only garage, park them next to the waiting tourists, and trigger satisfying colour-matching cascades before the parking area jams.

### 1.2 Core loop

1. Tourists are visible in vertical queues at the top and in the horizontal waiting row.
2. The garage at the bottom holds vehicles of different types, colours and seat capacities. Most are blocked; at least one is always unblocked.
3. The player taps an unblocked vehicle to dispatch it to a free parking bay.
4. Automatic boarding begins:
   - parked vehicles of the matching colour take tourists;
   - a freed waiting slot is refilled immediately from the top queues;
   - vehicles that fill depart and free their bay;
   - the cascade continues until no parked vehicle can board.
5. The player wins when all vehicles have departed. The level is lost if parking jams with no useful dispatch, or earlier if the exact solver proves no winning continuation remains.
6. A finished level yields a score based on pre-calculated difficulty plus a small completion-time multiplier. Best scores and solved levels are saved locally.

### 1.3 Design pillars

- **Fairness:** every level is proven solvable offline; a losing state is detected exactly, never guessed.
- **Clarity:** the player always knows why something happened. Animations are short, sequential and readable.
- **Generosity:** no pay-to-win, no ads, no boosters, no cheats, no energy. Restart is unlimited and free.
- **Focus:** one input (dispatch a vehicle), one screen, portrait phones, offline play.
- **Testability:** rules are pure, deterministic and shared with the solver, generator, tests and CI.

### 1.4 Why this is tractable

- The garage is **exit-only**, so every player action permanently removes one garage vehicle. The game graph is acyclic and has depth = number of vehicles.
- Blocking reduces to an acyclic prerequisite graph. The "always at least one unblocked vehicle" invariant is validated structurally.
- With immediate refills, the waiting row is uniquely determined by which tourists have boarded. The solver does not need to search over queue animations or timing.
- The board is small: a handful of parking bays, a handful to a dozen vehicles, a short waiting row.
- All animation and timing live outside the rules engine. There are no physics, no real-time input and no randomness at runtime.

The hard parts are therefore **clarity of rules, feel of the cascade, level curation and Android/UI polish**, not feasibility.

---

## 2. Scope

### 2.1 In scope for the first release

- Android phones, portrait only.
- One deterministic rule set: v1.
- All core mechanics: queues + feed pattern, waiting row, parking, dispatch, priority cascade, departures, immediate deadlock, exact early doom, win.
- A single-level prototype with grey-box visuals, then real art and audio.
- Pre-built, offline-verified levels with stored witnesses and solution counts.
- Unlimited restart, back-button forfeit confirmation, no mid-level save.
- Hidden timer with bounded score multiplier; local best score per level; local solved progress.
- Level select, settings (audio on/off), basic onboarding/tutorial levels.
- Free, offline-first, no ads/IAP/analytics SDKs.

### 2.2 Deliberately later

- Per-level online leaderboards and score sync.
- Colour-blind icon overlays / alternate palettes.
- Cosmetic tourist expressions and annoyance reactions.
- Cloud save / accounts; supporter edition; localisation beyond English.
- Additional platforms.

### 2.3 Explicit non-goals

- Undo, recall, hints, solutions for sale, boosters, extra delivery buses, cheat moves.
- Mid-level persistence.
- Real-time timers, failing on elapsed time, energy systems.
- Decoy vehicles; levels always use every vehicle and every seat.

---

## 3. Technology choices

| Area | Choice | Notes |
| --- | --- | --- |
| Engine | **Godot 4.x**, 2D, GDScript | Current stable at start is Godot 4.8 (Dec 2026). Pin the exact engine version in the repo and CI. Before adding Play Games, verify plugin compatibility with the pinned engine. |
| Renderer | Compatibility (OpenGL ES 3 / ANGLE) | Best battery/lifecycle posture and broad device reach for a 2D puzzle; no 3D or Vulkan needed. |
| Platforms | Android phones, portrait | No landscape, no tablets in v1; test 9:16 through 9:21+ tall phones, notches and punch-holes. |
| Rules location | `src/core/` pure GDScript classes, no scene tree nodes | One implementation shared by runtime, solver, validator, tests and CI. |
| Presentation | `src/presentation/` scenes and scripts | Animations consume **events** produced by the core. They never mutate rules state. |
| Persistence | Versioned JSON in `user://`, atomic writes | No mid-level state; save settings, solved levels and best scores only. |
| Solver/tools | Headless Godot scripts, GDScript first | Benchmark early-doom search. Fallback options: precomputed losing-state sets for device lookup, or a faster offline solver that still replays witnesses through the GDScript engine. |
| CI | GitHub Actions (planned) | Headless core tests + level verification on every push; Android build on demand/tags. |
| Online (later) | Play Games Services plugin or custom backend | Not needed for v1. Keep score records versioned and an offline sync queue in mind. |
| Monetisation | None | No ads, IAP, subscriptions or boosters. A separate identical "supporter" SKU can be considered after release. |

### 3.1 Godot version and Play Games compatibility

- The actively maintained community plugin `godot-sdk-integrations/godot-play-game-services` supports Play Games Services SDK v2 (current plugin v3.4.x, Godot 4.3+, tested around 4.5.x at time of writing).
- Do not add the plugin in Milestone 1. Before committing to leaderboards, run a short compatibility spike on a **signed release AAB**: sign-in, submit a dummy score, show a leaderboard. If the plugin does not yet support the chosen Godot version, either pin an engine/plugin pair that works or plan a small custom backend. This does not affect offline play.
- The same Google Play Console configuration burden (game registration, OAuth clients, SHA-1 for debug/release/upload keys, test accounts) applies regardless of engine.

### 3.2 App-size expectation

Ballpark release figures, excluding large audio assets: Kotlin/Compose ~5–10 MB per-device download; Godot 4 2D ~20–35 MB per-device download from an AAB. Universal APKs are larger. Target Godot AAB download under 50 MB, ideally under 35 MB; measure in Milestone 3. This is acceptable for the target device class and not a reason to change engine.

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
│  LevelDef, GameState, legal_actions, apply_action, resolver  │
│  Outcome, SolveResult, Event                                 │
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
| `LevelDef` | Immutable parsed level: queues, pattern, derived `feedStream`, waiting slots `W`, parking bays `P`, vehicle list, colour palette IDs, `blockedBy`, layout metadata, `rulesVersion`, solver metadata. |
| `VehicleDef` | `id`, `type`, `colour`, `capacity`, `layout`. |
| `GameState` | Immutable snapshot: waiting slots (`colour` or empty), feed cursor, garage vehicle set, parked vehicles in dispatch order with `onboard` counts, departed set, outcome enum, action count. |
| `Action` | Dispatch `vehicleId`. |
| `Event` | Presentation-neutral fact: `vehicle_dispatched`, `tourist_boarded`, `slot_refilled`, `vehicle_departed`, `outcome_changed`. |
| `ActionResult` | `ok`, `stateAfter`, `events`, `outcome`. |
| `SolveResult` | `winnable`, `witness`, optional exact/capped `solutionCount`, metrics. |
| `LevelValidator` | Structural validation + blocker DAG check + solver checks. |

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
Core.apply_action(level, state, vehicle_id) -> ActionResult
Core.resolve_dispatch(level, state, vehicle_id) -> ActionResult
Solver.solve(level, state) -> SolveResult               # exact, memoised per level
Solver.count_solutions(level) -> SolutionCountResult    # offline / tests
```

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
4. Determine outcome:
   - all departed → `WIN`;
   - no legal dispatch remains → `DEADLOCK_LOSS`;
   - otherwise call exact solver on the new state; if not winnable → `DOOMED_LOSS`;
   - else `ONGOING`.
5. Return events in causal order.

Input is accepted only when the state is `ONGOING` and the UI lock is free.

### 4.6 Exact-solver integration

- Early doom is checked after each cascade. For the prototype, run `Solver.solve(level, state)` synchronously before re-enabling input and measure latency.
- Target: negligible input delay on a mid-range Android phone (aim for well under 50 ms per action; benchmark on device). If a level exceeds budget, the production strategy is:
  1. run the search on a worker thread while the cascade animation plays; or
  2. precompute the complete losing-state set offline and ship a compact lookup table for that level.
- The fallback must never become a heuristic. If a lookup is missing or invalid, the level fails validation at build time, not at runtime.
- The solver cache is scoped to the immutable `LevelDef` and can persist across restarts of the same level.
- The solver proves **existence of any winning continuation**, not player knowledge of it. Early doom may trigger because of tourists not yet visible; this is intended and correct under the rules.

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
- No-op/rejected dispatch does not emit events, change state or start the timer.

**Outcomes and invariants**
- Full parking at rest and not won → immediate deadlock loss.
- Garage empty with unfinished parked vehicles → immediate deadlock loss.
- State with legal dispatches but no winning continuation → exact solver marks `DOOMED_LOSS`.
- State with legal continuing dispatch → no premature loss.
- Win only when all vehicles departed; board empty guaranteed by validation counts.
- All reachable states preserve per-colour conservation and bay count.
- Blocker DAG validator rejects cycles, self-blockers, unknown IDs; unblocked invariant holds at every reachable state for generated random DAGs.

**Determinism**
- Replaying the same dispatch sequence yields identical state + event sequence.
- Witness replay through runtime `apply_action` wins.
- Solver `Win(state)` agrees with brute-force enumeration on tiny levels; solution count agrees with brute-force count on tiny levels.

**Lifecycle (UI-level tests/manual)**
- Timer starts only on first legal dispatch; paused in modal/background; stops on outcome.
- Rapid tapping during cascade cannot dispatch a second vehicle.
- Restart from any state returns to exact initial state; repeated restarts do not leak state.
- Back during READY opens confirm; Cancel resumes; Forfeit returns with no score.
- App background/kill produces no mid-level resume.

---

## 6. Presentation and UX

### 6.1 Screen structure (portrait)

From top to bottom:

1. **Queue area:** vertical columns of tourists, clipped viewport; front tourist nearest waiting row; scrolling reveal as feed advances. Backgrounds neutral and low-contrast so colours read clearly.
2. **Waiting row:** `W` single-tourist slots, horizontal; empty slots visibly vacant. This area visually connects queues to parking.
3. **Parking area:** `P` bays (4–7), parked vehicles, loading/boarding animation. May be arranged in one or two rows if one row cannot give long vehicles enough length on a phone; decide in layout spike.
4. **Garage:** tightly packed vehicles of different lengths with clear exit direction. Blocked vehicles should visually read as blocked; unblocked ones subtly highlighted. No counts.
5. **Minimal HUD:** back/exit, maybe sound toggle; no running timer, no counts, no score during play.

When the level is small, empty vertical space is fine; do not stretch buses into unreadable shapes. Layout uses anchors/safe-area insets so tall phones and notches work.

### 6.2 Visual language

- Vehicle types are distinct silhouettes and lengths, tied to capacity classes. Provisional table to calibrate in Milestone 3–4:

  | Type | Provisional seats | Notes |
  | --- | ---: | --- |
  | Car | 4 | Shortest; baseline unit |
  | Minibus | 8 | |
  | Coaster | 12 | |
  | School bus | 16 | |
  | Long bus | 24 | Candidate only; check phone readability, parking-bay fit and solver cost before committing |

  These numbers are **not frozen**. Capacities live in `data/vehicle_types.json`; changing them requires re-validating every level using that type. Four or five well-separated classes are easier to read than many close sizes. The chosen set may be spread differently (e.g. 4/8/12/16 or 4/6/10/16) after playtesting.
- No numeric labels, seat pips or counts on vehicles. Length and type must carry capacity intuitively. If players cannot predict when a vehicle fills, adjust silhouette/scale or reduce capacity classes rather than adding numbers.
- Parking bays must physically fit the longest vehicle in the level while keeping smaller vehicles readable. Prototype this early; a 24-seat bus may force a two-row parking layout or may be dropped.
- Colour is the only matching channel in v1. Define palette IDs in data (`red`, `blue`, `green`, `yellow`, `purple`, `orange`) and keep art mapping separate. Choose distinct hues and luminance now; icon overlays for colour-blind accessibility are a later addition.
- No raw emoji for gameplay-critical colour coding; custom art later. Emoji-style faces may inspire tourist characters.
- No annoyed expressions in v1; tourist idle animation can be subtle (blink, sway) and purely cosmetic.

### 6.3 Animation and input lock

- The UI state machine: `BOOT → READY → RESOLVING → READY | WON | DEADLOCK_LOSS | DOOMED_LOSS`; modals add `CONFIRM_FORFEIT` and `RESULT_PANEL`.
- In `READY`, taps on vehicles are accepted. In every other state, gameplay input is ignored or handled by the modal.
- On valid dispatch: call core once, set `RESOLVING`, play `events` in order, then evaluate/show the outcome and return to `READY`.
- Invalid tap (blocked vehicle, full parking): short shake/red flash feedback, no state change, timer not started.
- Starting animation durations (tune by feel, keep snappy):
  - vehicle leaves garage and parks: ~180–250 ms;
  - each boarding step + refill: ~70–120 ms;
  - departure: ~180–250 ms;
  - outcome panel appears after a short pause (~150 ms).
- Long cascades must not become tedious. Since all events are already computed, presentation can accelerate after a threshold (e.g. speed ×1.5 after 8 events, ×2 after 16) or shorten refill flights while keeping boarding readable. Target maximum perceived wait per action around 2 seconds even on large cascades. Test on device.
- Never let tweens or animation callbacks change state. Restart while resolving should either be disabled or safely kill the animation queue before rebuilding the board.
- No mid-cascade skip input; no queueing extra dispatches.

### 6.4 Outcome presentation

- **Win:** vehicles all gone, result panel with time, base score, multiplier, total, best score badge; buttons: Next Level (when available), Restart, Back to level select. First win unlocks next level.
- **Immediate deadlock:** short clear modal: parking is jammed / no more buses can leave the garage; Restart (primary), Back. No score.
- **Early doom:** distinct, honest copy: "No way to finish this level from here." Restart (primary), Back. No score. Do not reveal hidden queue details.
- **Back confirm:** "Leave this level? Your current run will be lost." Cancel (resume) / Leave (forfeit).
- Copy is short, translatable, and avoids blaming the player.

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
- Save version migrations should be small pure functions with tests.

### 7.2 Input and Android lifecycle

- Force portrait orientation at project/Android manifest level; handle display cutouts with safe-area margins.
- Intercept Android back:
  - in `READY`: open forfeit-confirmation modal and pause timer;
  - in `RESOLVING`: ignore or defer until cascade animation finishes, then behave as READY (do not interrupt state machine mid-event);
  - in modal: Cancel/closes modal; otherwise navigate only via modal buttons.
- App pause/background: pause timer; if process survives, continue in-memory on resume with timer paused. If OS kills process, unfinished run is lost; next launch returns to menu/level select.
- No save-writing during active level (except settings). No mid-level crash recovery.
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
- Search memoises `winnable(state)` by canonical state key. For exact counts, memoise both boolean and count.
- The same function powers early doom, witness extraction, solution counting and CI validation. Do not maintain a separate "runtime heuristic".

### 8.2 Solution counting

- A **solution** is a complete sequence of vehicle IDs dispatched from the initial state that ends in a win. All vehicles appear exactly once in a winning sequence.
- Automatic boarding order is fixed by rules and is not a choice.
- Count via DP: `count(win_state)=1`; for non-terminal state, `count(s)=sum(count(next(s,a)))` over legal actions `a`; losing states contribute 0.
- Use arbitrary-precision counting offline (decimal strings in JSON). For giant counts, cap at a threshold (e.g. 1,000,000) and set `solutionCountCapped = true`.
- Buses with identical appearance in different garage positions are still separate IDs and count as distinct first actions. Raw counts can inflate on symmetric layouts; use them as one metric, not the sole difficulty measure.

### 8.3 Early-doom UX and solver performance

- After every cascade, if outcome is not win/deadlock, ask the solver whether the new state is winnable.
- If not winnable, set `DOOMED_LOSS`, stop the timer, play remaining events, then show the early-doom modal.
- This can end a run while legal dispatches remain. That is the desired "automatic judgment" and must be exact.
- Performance strategy:
  1. Benchmark `Solver.solve` per action on a low/mid-range Android device for the prototype level and for denser generated levels.
  2. Keep per-action solver time below the animation time where possible by running it during the cascade animation on a worker thread (returning to main thread via `call_deferred`).
  3. If state spaces grow too large for a quick exact on-device proof, precompute the reachable state graph offline. Ship either a compact set of losing-state hashes (with collision-free checking at build time) or a small decision table. Validation rejects levels whose proof cannot be packaged reliably.
- The user never sees a progress spinner for doom detection; if it cannot be made instant, the level is not eligible for that packaging format.

### 8.4 Offline level pipeline (Milestone 4+)

1. **Define candidate:** choose tier, `W`, `P`, colours, vehicle capacities, queue colours, feed pattern and garage blocker DAG. Ensure colour capacity/tourist equality by construction.
2. **Solve and count:** exact solver proves winnability, extracts one witness and counts/caps solutions; collect metrics.
3. **Filter:** reject unsolvable, over-budget search, trivial, or degenerate candidates.
4. **Validate:** structural + blocker DAG + solver + layout checks.
5. **Curate:** human reviews readability, fun, cascade feel and fairness; adjust templates/parameters.
6. **Freeze:** write canonical JSON + solver metadata + content hash; do not edit after release; CI re-verifies every pack.

**Generation approach:** start with a small library of hand-authored/template layouts per tier, then add constrained random generation. Random candidates are cheap; the solver is the gate. Plan-first construction (choose a target dispatching order and engineer queues/blockers so it wins) is useful for teaching mechanics and for unique-solution expert levels. Do not require uniqueness except where intentionally designing expert puzzles.

**Difficulty inputs (draft):** winning first moves, losing first moves, solution count (capped), forced states, trap states, colours, vehicle count, average capacity, parking pressure `P`, waiting width `W`, queue pattern complexity, cascade length, and hidden-tail dependence. Combine with playtest results; do not let one metric define difficulty.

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
- no score on loss; no visible timer during play; score breakdown on result screen.

Draft tuning to test:
- `base = tierBase[tier] * contentScale(N) + featureBonus`, tuned so levels in a similar tier are comparable but not identical.
- Time multiplier from 1.00 to 1.20 using per-level par and slow thresholds from playtests; never below 1.00.
- Round final score to integer; store `rulesVersion`, `scoreVersion`, `levelId`, `score`. No need to store factor breakdown.
- Per-level leaderboards make cross-level score comparability irrelevant; keep each board scoped to one level version.

### 9.3 Content volume

- Milestone 2–3: 1 prototype level.
- Milestone 4: 15–25 calibration levels across tiers; confirm capacity table, `W`/`P` bands (parking target 4–7), solver budgets.
- Milestone 5: expand toward 50–100+ curated levels; generator proposes, humans select and order. Do not ship a level just because the solver says it is solvable; it must be readable and fun.
- Level order: introduce one new idea at a time (first cascade, first jam, first blocked colour, first multi-queue pattern, etc.). Tutorial text is minimal and visual; no lengthy manual.

---

## 10. Testing and quality strategy

### 10.1 Automated tests

- **Core unit tests:** run headlessly via Godot CLI (`godot --headless --path . --script res://tests/run_tests.gd`) or a thin custom runner; avoid test-framework dependency for core.
- **Scenario tests:** fixed JSON levels or in-memory states covering every rule in section 5.
- **Differential/oracle tests:** on tiny levels, brute-force enumerate all dispatch sequences and compare winnability, witness validity and solution count with the solver.
- **Property/fuzz tests:** generate random DAG blockers/vehicles/feeds; apply random legal dispatch sequences; assert conservation, bounds, unblocked invariant, deterministic outcome, no crashes.
- **Replay tests:** every shipped level's witness replays via the real engine; event list deterministic.
- **Save tests:** load/save roundtrip, corrupt file fallback, best-score-only-if-higher, version migration.
- **CI:** run on pushes/PRs; fail on any test or level verification failure. Android release build is separate/tagged.

### 10.2 Manual QA checklist

- Android back on READY, during cascade, in modals, on win/loss panels.
- Home/background/resume; kill process from recents; no partial resume.
- Rapid multi-touch during cascade; double-tap same vehicle; taps on blocked/full states.
- Phone sizes 9:16, 9:19.5, 9:21; notch/punch-hole; gesture navigation.
- Low-end device frame pacing, cold start, app size, battery (no continuous heavy effects).
- Restart spam; restart immediately after win/loss; fresh install vs upgraded save.
- Palette readability in bright light and low brightness; v1 does not include icon overlays.
- Complete all tutorial/easy levels without external explanation to validate clarity.

### 10.3 Useful diagnostics

- Debug build flags: show FPS, state/outcome, legal actions, unblocked highlight, witness overlay, solver latency, animation queue status. Disabled in release.
- A deterministic replay/seed log for local reproduction of any bug (no personal data).

---

## 11. Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Rule ambiguity causes solver/game disagreement | Medium | High | Single shared rules module; exact spec; witness replay + tests; version bump and full re-verification on rule change. |
| Early-doom search too slow on device for larger levels | Medium | Medium | Benchmark early; target <50 ms; run during animation on worker thread; precompute losing-state lookup offline; reject over-budget levels. |
| Cascade animations too long or confusing | Medium | Medium | Resolve logically first; short timings; accelerate long cascades; event-order visual clarity (source bus→tourist→slot→refill); playtest. |
| Long vehicles (up to 24 seats) unreadable / don't fit parking bays | Medium | Medium | Prototype layout and silhouettes early; use 2-row bay layout if needed; calibrate capacity set (4–16 or 4/8/12/16/24) on real phone. |
| Difficulty based on raw solution count is misleading | Medium | Medium | Use multiple solver metrics + human playtests; tier thresholds revisited after data. |
| Hidden-info gotchas create frustrating expert levels | Medium | Medium | Constrain game design: few expert levels, intentional uniqueness, keep hidden-info-dependent traps out of easy/medium; no hints. |
| Play Games plugin/engine compatibility or Console friction | Medium | Low (later) | Offline-first core; do a signed-AAB spike before leaderboard commitment; pin engine/plugin; fallback custom backend. |
| App size larger than native | Low | Low | Release AAB, arm64 priority as allowed, strip unused resources, measure; target <50 MB download. |
| Content feels repetitive | Medium | Medium | Multiple queue patterns, blocker topologies, vehicle types, parking widths; human curation; tier-specific twists later. |
| Scope creep (leaderboards, art polish, colorblind extras) | High | Medium | Milestones gate extras; finish single-level mechanics first; backlog explicitly deferred. |
| Mid-level lifecycle edge cases lose/duplicate scores | Low | Medium | No mid-level persistence; atomic save on win only; explicit back/background design; test process death. |
| Unblocked invariant violated by a level | Low | High | Blocker DAG validator + runtime invariant check in validation; never generate cycles; debug overlay; CI rejects. |

---

## 12. Milestones

Each milestone has explicit deliverables and exit criteria. Do not start content scaling or major art before Milestone 2 exits.

### Milestone 0 — Specification and repository (done with this commit)

**Deliverables**
- Git repository initialized and pushed to <https://github.com/SimStim/Operator>.
- README, `.gitignore`, `GAME_RULES.md`, `LEVEL_FORMAT.md`, `IMPLEMENTATION_PLAN.md`.

**Exit criteria**
- Rules reflect agreed priorities: fewest remaining seats first, oldest parked tie-break, sequential input-locked cascade, exit-only DAG garage, exact early doom, no undo/recall, no mid-level save.
- No game code yet; next work is core.

### Milestone 1 — Core rules, tests and solver (no UI)

**Deliverables**
- Godot project skeleton, pinned engine version, GDScript style baseline.
- `src/core/` implementation of LevelDef, GameState, feed builder, legal actions, resolver, events, outcomes.
- `tools/` headless validator, solver, witness replay, example runner.
- `tests/` unit/scenario/oracle tests from section 5.
- Initial illustrative level file converted to validated JSON with witness and solution count.
- `docs/DECISIONS.md` only if new binding decisions emerge; otherwise rules stay unchanged.

**Exit criteria**
- All core tests pass; brute-force oracle agrees on tiny cases; witness replay wins.
- Blocker DAG/unblocked invariant validated.
- Exact solver returns winnable, witness, count and metrics on the sample level.
- Early-doom latency measured on desktop and rough state counts reported; no UI required.

### Milestone 2 — Single-level grey-box prototype with all mechanics

**Deliverables**
- One verified prototype level file (capacity table provisional; 3 colours, 2 queues alternating, ~4–5 waiting slots, 4 parking bays, 6–8 vehicles, DAG blockers, cascades and at least one potential early-doom mistake).
- Godot level screen: queue columns, waiting row, parking bays, garage; grey-box shapes with colour only; no required final art.
- Tap-to-dispatch, animation director replaying events in order, input lock during cascades, blocked/full feedback.
- Outcome UI: win panel with placeholder score/time, deadlock modal, early-doom modal, restart, back-confirm modal.
- Timer start/pause/stop behavior; no HUD timer.
- Desktop run + Android debug build on one physical phone.
- Thorough manual test pass using section 10 checklist.

**Exit criteria / Definition of Done**
- A new player can understand the loop from the screen alone (or with a one-line hint from tester) and complete the level.
- No way to dispatch while resolving; no double-dispatch; state and display never diverge after 100 randomized tap/replay runs.
- Early doom fires correctly on constructed doomed branches and does not fire on winnable states.
- Back modal, restart, win/deadlock/doom flows all work; orientation stays portrait.
- Rules remain unchanged from `rulesVersion = 1`; any discovered ambiguity is written down and resolved explicitly before proceeding.

### Milestone 3 — Single-level Android hardening and pipeline decisions

**Deliverables**
- Local save of best score/solved status for prototype; settings placeholder.
- Performance measurements on device: cold start, frame time, solver latency, animation durations, AAB download size.
- Layout calibration for phone aspect ratios; initial vehicle capacity table trial (e.g. 4/8/12/16; 24 candidate) and parking-bay arrangement.
- Play Games Services compatibility spike on a signed AAB (not wired into gameplay yet); document result and chosen leaderboard route.
- Freeze `schemaVersion = 1`, finalize `vehicle_types.json`, confirm `W` bands, `P` band (target 4–7) and rules version.

**Exit criteria**
- Early-doom strategy chosen (on-device vs precomputed lookup) with measured numbers.
- Prototype runs smoothly on low/mid-range test device; no lifecycle defects in checklist.
- Level format and validation tooling agreed; ready to scale content.

### Milestone 4 — Level pipeline, generator and calibration pack

**Deliverables**
- Offline generator + validator + exact solution counter + verifier integrated in CI.
- 15–25 hand-checked/generated levels across tutorial/easy/medium/hard tiers; pack index.
- Level select screen; local solved/best-score list; Next Level flow.
- Difficulty report; capacity, `W` and `P` decisions revisited with data.
- CI workflow running tests + level verification.

**Exit criteria**
- Every level has witness, hash, solution count/metrics, and passes CI replay.
- Difficulty ramp reviewed by human playtests; no unsolvable or invariant-breaking level.
- Removing a witness or corrupting a level fails CI.

### Milestone 5 — Presentation, scoring and content build-out

**Deliverables**
- Final art direction and production assets for vehicle types, tourists, queue/tourist slots, parking, garage, background, buttons, modals.
- Final short animations, audio cues and settings (sound/music toggles); optional haptics.
- Scoring formula finalised (`scoreVersion = 1`), result breakdown, best-score handling.
- Onboarding/tutorial levels and gentle difficulty curve.
- Expand to 50–100+ verified levels (target only once pipeline velocity is known).
- Broader playtests: comprehension, fun, time-per-level, frustration points.

**Exit criteria**
- New players complete tutorial/easy without external explanation; measured average session works for commuting.
- All levels pass CI; content reviewed for visual/blocker consistency and fun.
- No major visual/audio/feel defects on reference devices.

### Milestone 6 — Release candidate and Android launch

**Deliverables**
- Final app title, package ID, launcher/adaptive icons, splash, store listing copy and screenshots.
- Release AAB signed with upload key; Play Console internal/closed testing; target API and policy compliance.
- Final QA sweep across device matrix; crash/lifecycle checks; performance and size verification.
- Privacy posture: offline, no ads/analytics SDKs; if Play Games used, document sign-in and score submission.

**Exit criteria**
- Closed testing feedback triaged; no blocker bugs; level pack frozen and re-verified.
- Release AAB passes install/update test from Play testing track.

### Milestone 7 — Post-launch enhancements (optional, in order)

1. **Per-level leaderboards:** signed score submission with offline sync queue, level/scoring version scoping, basic anti-cheat stance. No gameplay blocked by network.
2. **Colour-blind icon overlays / alternate palette:** add icon IDs and shapes without changing logical colours or rules.
3. **Tourist expressions / cosmetic polish:** annoyance reactions driven by dispatch count, not real-time pressure; still no gameplay effect.
4. **Supporter edition:** separate paid, feature-identical SKU if desired; no boosters or exclusive levels.
5. **More level packs** with new queue patterns/vehicle mixes; any gameplay change bumps rules version and revalidates.

---

## 13. Decision log

| ID | Decision | Status |
| --- | --- | --- |
| D-001 | Use Godot 4.x + GDScript, 2D Compatibility renderer, Android portrait phones only. | Accepted |
| D-002 | One pure deterministic rules core shared by game, solver, validator, tests. | Accepted |
| D-003 | Rules version 1 frozen; changes require re-solve/re-validation of all levels. | Accepted |
| D-004 | Garages are exit-only; blockers form a DAG; every non-empty garage has at least one unblocked vehicle. | Accepted |
| D-005 | Boarding eligibility: parked, free seat, matching colour waiting. Pick fewest remaining seats; tie-break oldest parked; board one tourist, refill immediately, depart when full, re-scan. | Accepted (updated from oldest-first-only) |
| D-006 | Cascades are strictly sequential; player input is locked during resolution and animation. Logic resolves before animation. | Accepted |
| D-007 | No undo, recall, hints, cheats, special vehicles or decoys. Unlimited restart only. | Accepted |
| D-008 | Lose immediately when no legal dispatch remains; additionally end early only on exact solver proof of no winning continuation. | Accepted |
| D-009 | `sum(capacities) = total tourists` and per-colour capacity = per-colour tourists; win = all vehicles departed. | Accepted |
| D-010 | No timer display during play; timer starts on first legal dispatch; speed contributes only 5–20% multiplier; failed runs no score. | Accepted |
| D-011 | No mid-level save; back button confirms forfeit; save only settings + solved/best score + version metadata. | Accepted |
| D-012 | Colour-blind icon overlays and tourist expressions are post-v1; colour IDs/palettes stay data-driven. | Accepted |
| D-013 | Offline-first; leaderboards later; no ads/IAP/monetisation in v1. | Accepted |
| D-014 | Vehicle types/capacities are data, provisional band 4–24 seats; parking bays 4–7 band; exact values tuned with solver/playtest. | Accepted as tuning area |
| D-015 | Exact scoring formula and tier thresholds deferred to Milestone 5. | Open (tuning) |
| D-016 | Play Games plugin vs custom leaderboard backend deferred until compatibility spike in Milestone 3. | Open (later) |

---

## 14. Immediate next actions

1. Review and confirm this plan and the frozen rules (especially D-005 tie-breaking and D-007/D-008).
2. Create the Godot project skeleton pinned to a chosen Godot 4.x version.
3. Implement `LevelDef`, feed construction, `GameState`, `legal_actions`, `resolve_dispatch`, outcomes and the event list.
4. Implement the headless solver: winnable, witness, exact/capped solution count, metrics.
5. Implement the validator and tests; convert the illustrative example into a validated prototype level.
6. Build the grey-box single-level screen and run the Milestone 2 manual/automated test pass.
