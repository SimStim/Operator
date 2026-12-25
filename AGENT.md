# AGENT.md — Operator session orientation

Read this first, then `README.md`, `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md` and `docs/IMPLEMENTATION_PLAN.md`. Milestone 1 is complete; for implementation work, continue at Milestone 2 in the plan.

## What this project is

**Operator** (working title *Tour Operator*) is a portrait Android puzzle game built in **Godot 4.x / GDScript**: an exit-only Rush Hour-style garage, colour-matching vehicles and automatic boarding cascades. A PC/Steam release is a planned later target from the same source. The game is offline-first, deterministic, data-driven and solver-verified.

**Current status:** Milestone 1 complete. The repository has `project.godot` pinned to Godot 4.8, the pure deterministic rules core in `src/core/`, the corridor/peeling validator, the exact solver (including `next_winning_action` for Call Frank), headless tests, CLI tools and one validated example level (`data/levels/proto-example.json`). Rules remain `rulesVersion = 1`; no rules were changed. No presentation/UI yet — next is Milestone 2 (single-level grey-box prototype).

## Authority order

1. **The user's current request** — highest authority; it outranks this file and the docs. If it contradicts the rules or plan, update the docs before/with implementation.
2. **Code and tests** once they exist — ground truth for current behaviour. Trust them over stale prose and fix the prose.
3. **The docs** — `README.md`, `docs/GAME_RULES.md`, `docs/LEVEL_FORMAT.md`, `docs/IMPLEMENTATION_PLAN.md`. They record decisions, rationale and open tuning items.

If a decision is changed after levels/code exist, bump `rulesVersion`, re-solve and re-verify all levels, and update the docs. Before code exists, the docs are the working specification.

## Non-negotiables

- **Single rules core:** `src/core/` is pure deterministic GDScript with no scene-tree nodes, time, floats or randomness. Game, solver, validator, tests and CI all use the same rules implementation. Presentation renders `GameState`/events and never computes legality, boarding, outcomes or solvability.
- **Rules version 1 (frozen spec):** any post-implementation rule change bumps `rulesVersion` and requires re-solving/re-verifying every level. Shipped levels are immutable; gameplay edits create a new `contentHash`/level id. No runtime level generation.
- **No undo, recall, boosters, cheats, special delivery vehicles or decoy vehicles.** Unlimited Restart is always allowed. No mid-level save; Back opens a confirm and forfeits; process death loses an unfinished run.
- **Counts/win:** `sum(vehicle capacities) = total tourists`; per colour, vehicle seats = tourists. Win = all vehicles departed (clean play). Initial levels must **not** already satisfy auto-finish.
- **Boarding priority:** eligible parked vehicle = free seat + matching-colour waiting tourist. Pick fewest remaining seats; tie → oldest parked. Board one tourist, refill that slot immediately from the feed, depart immediately when full, re-scan from scratch. Newly arrived vehicle gets no batch shortcut.
- **Feed:** queues + cyclic preferred `feedPattern`; if preferred queue is empty, scan queues in cyclic index order to the next non-empty one. Initial waiting row = first `W` feed tourists.
- **Exit-only garage (corridors):** no fixed gate or parking target. Each vehicle has footprint + allowed straight-line exit corridors to screen edges (`exitPaths` lists blockers per corridor). Unblocked iff at least one allowed corridor has no remaining blockers. Removing vehicles only clears corridors; validator proves the **peeling invariant** (every non-empty remaining subset has an unblocked vehicle; single-corridor DAG is the special case). Dispatched vehicles drive off-screen along a clear corridor and reappear parked; route between is not shown.
- **Loss/auto-finish:** after a cascade check in order: win → auto-finish trigger → immediate deadlock → exact solver early-doom. **Auto-finish** = non-empty garage, every remaining garage vehicle unblocked, free bays ≥ garage vehicle count → timer stops at trigger; auto-dispatch all remaining (overlapped) and cascade to win; animation time excluded from score. **Immediate loss** = no legal dispatch and not won. **Early doom** = legal moves remain but exact solver proves no win. Losses: let cascade finish, show compact fail overlay over the **upper** screen, keep waiting row/parking/garage visible and frozen, **never auto-reset**; Restart/Back only.
- **Timer:** hidden during play; starts on first legal dispatch; pauses in background/back-confirm; stops on win, loss or auto-finish trigger.
- **Block feedback:** blocked tap → vehicle bumps nearest blocker along a blocked corridor and returns; blocker shakes. Parking-full tap gets a distinct cue. Both presentation-only; no state/timer change. Highlighting of gated actions never relies on hue alone.
- **Text/localization:** in-play UI is icon/number-driven (no instructions/labels). **Only exception:** Call Frank's short localized angry-face quips. Store/legal/platform text is outside gameplay.
- **Vault (skip/archive) — definitely included:** large bank-vault-door icon on level screen (READY) and fail overlay. Tap → comic animation of all tourists being sucked into the vault; run abandoned, no score/win/solved/leaderboard/earning entry. Level gets `vaulted=true`, is never offered automatically again and is skipped for progression/unlocking; lives in the **Vault** screen for later play. Winning from Vault marks it solved and removes it from Vault. No core rule/solver changes. See plan §4.9, §6.5.
- **Call Frank (hint) — included, score-penalised:** button while READY; solver's `next_winning_action(state)` returns one legal winning dispatch from the current state. Angry Frank face pops up with a rotating short localized quip (e.g. “I'm busy”, “You again”, “Did your operator license expire?”) and the exact garage bus is highlighted (glow/outline/vibration). Player still taps it; no auto-play. If no winning move exists, no highlight and **no charge** (early-doom overlay applies). Every successful call marks the run hinted and applies a multiplicative score penalty (initial proposal ×0.5 per call, floor 0); clean scores always rank above hinted; clean/hinted bests stored separately. Available in both editions. See plan §4.10.1, §6.6, §9.2.
- **Clearing / wildcard courier — deferred, not v1:** removing waiting tourists breaks seat counts under the current win condition. If ever adopted it requires a new `rulesVersion` changing the win condition to “all tourists are in buses”, solver/witness/solution-count/auto-finish updates, and an explicit courier removal/refill rule; it still needs exact doom checks because buses only depart when full. See plan §4.10.2 / D-027.
- **Themes/ink:** logical colour IDs are theme-independent. Neutral tourist/vehicle art + ink masks (tint only ink layers via modulate/shader/palette tokens; never tint skin/hair). Full themes are post-v1: colour-blind/symbol-only accessibility first, then C64-style 16-colour pixel, ZX Spectrum-style 8-colour + bright, ASCII/Hack-style; tourist expressions also post-v1.
- **Editions:** Free = fully playable complete base game; Paid = one-time purchase, many more levels + later paid-only leaderboards. Both build from one source with **compile-time isolation**: free export physically omits `src/paid/**`, paid packs, Play Games/Steam plugins, IDs, URLs and sync fields; CI scans free artifacts. No ads, consumables, boosters or subscriptions. Real leaderboard integrity/entitlement checks are server-side later.
- **Vehicles:** provisional car 4, minibus 8, coaster 12, long bus 16, double-decker 24 seats; parking bays 4–7; no school buses. Vehicle counts start small and may reach 20–30 on later hard levels, gated by solver latency/state counts, screen density and fun measurements.
- **Platform:** Android phones portrait first; PC/Steam later via Godot desktop exports + GodotSteam (Windows/Linux first, Steam Deck-friendly); keep platform SDKs behind service ports and out of core.
- **Hint/demo solver limits:** exact solver is required for early doom and Frank hints. `next_winning_action` must return a proven winning move or null. Large levels using precomputed losing-state-only lookup need extra policy/precompute for hints or must handle hint unavailability; never show an unproven hint.

## Repo map and current gaps

```text
README.md                     project summary + key decisions
AGENT.md / AGENTS.md          this orientation (AGENTS.md is a pointer for tool discovery)
project.godot                 Godot 4.8 project skeleton
docs/GAME_RULES.md            rules v1 + meta features (Vault, Frank, deferred courier)
docs/LEVEL_FORMAT.md          v1 schema/example/validation (garage grid, exitPaths, peeling, contentHash)
docs/IMPLEMENTATION_PLAN.md   plan v1.2: architecture, UX, editions, themes, Steam, milestones, risks, decisions
data/vehicle_types.json       provisional vehicle type capacity table (car 4, minibus 8, coaster 12, long_bus 16, double_decker 24)
data/levels/proto-example.json validated illustrative level with witness, count, metrics and contentHash
src/core/                     pure deterministic rules/solver/validator/geometry/feed (no scene nodes, time, floats or randomness)
tests/                        custom headless test runner + unit/scenario/oracle/property tests
tools/                        headless validator, solver/example runner, witness replay, proof updater
```

- Not yet implemented: `src/presentation/`, `src/themes/`, `src/paid/`, `src/app/`, level packs/generator, additional levels, UI/scenes, save/lifecycle. These are Milestones 2+.
- Remote: <https://github.com/SimStim/Operator> (`main`).
- Open tuning/open decisions: exact scoring formula/tier thresholds (D-015), leaderboard backend (D-016), exit-direction authoring defaults, `W`/`P`/vehicle capacity calibration, hint penalty factor.
- Do not resurrect abandoned ideas without a decision: Joker tourist, in-garage wildcard bus, call-in clearing courier (deferred, D-027).
- Milestone 1 format clarifications (documented in `docs/LEVEL_FORMAT.md`; no rule change): levels now require top-level `garage: {width, height}` for footprint bounds/corridor edges; `exitPaths[k]` aligns with `exitDirections[k]` with blocker arrays treated as sets; `contentHash` canonical field list is fixed; `vehicle_types.json` has a documented provisional schema. Vehicle IDs are unique non-empty strings; level IDs are lowercase kebab-case.

## Working agreements

- Prefer small, typed, testable GDScript. Run headless Godot tests/validator/solver; keep CLI/test commands documented here when created.
- Update docs when behaviour/decisions change; keep `GAME_RULES.md`, `LEVEL_FORMAT.md` and `IMPLEMENTATION_PLAN.md` consistent. If the user changes a rule, bump `rulesVersion` and update validation/tests.
- Never commit `.idea/`, `build/`, keystores, API keys, tokens or signing secrets. Never commit `export_presets.cfg` if it contains keystore passwords; inject secrets at build time.
- Before release/build changes, verify the free-artifact scan and level verification in CI (see plan §4.7, §12).
- Keep the Icon/number-only UI rule: no prose except Frank's localized quips; add new UI strings only when explicitly agreed.

## Headless commands (Godot 4.8)

Set `GODOT` to a Godot 4.8-stable binary (Godot is pinned via `project.godot` `config/features`). Run from the repository root:

```sh
# Core test suite (feed, corridors/peeling, rules, solver oracle, validator, property/fuzz)
"$GODOT" --headless --path . --script res://tests/run_tests.gd

# Validate every data/levels/*.json (structural + geometry + peeling + hash + proof replay + exact solver)
"$GODOT" --headless --path . --script res://tools/validate_levels.gd
"$GODOT" --headless --path . --script res://tools/validate_levels.gd -- data/levels/proto-example.json

# Solve a level / print contentHash + solver proof + metrics + next winning action + timing
"$GODOT" --headless --path . --script res://tools/solve_level.gd -- data/levels/proto-example.json

# Replay a stored witness through runtime Core.apply_action (auto-finish/early-doom shortcuts disabled)
"$GODOT" --headless --path . --script res://tools/replay_witness.gd -- data/levels/proto-example.json

# Recompute contentHash + solver block and write them back (does not edit gameplay fields)
"$GODOT" --headless --path . --script res://tools/update_level_proof.gd -- data/levels/proto-example.json
```

Core API: `src/core/core.gd` is the runtime facade (`apply_action`, `auto_finish`, `blocked_feedback`, `evaluate_outcome`, `can_auto_finish`, `legal_actions`); `src/core/rules.gd` holds the pure transitions and canonical key; `src/core/solver.gd` exposes exact `is_winnable`, `solve`, `witness`, `next_winning_action`, `count_solutions` and `collect_metrics` (static, optional shared cache via `Solver.new_cache()`; pass `{"solver_cache": cache}` to `Core.apply_action` for runtime early-doom/Frank reuse). `Core.apply_action` options `{auto_finish:false, early_doom:false}` are used for witness replay.

## Android emulator and SDK (shared with the user)

The emulator is **shared with the user** and may contain other apps' data. Do not wipe data, do not uninstall other apps, do not run tests that clear shared AVD state. Check first; if an emulator is already running, use it and do not start another.

Paths (not all on default `PATH`):

- adb: `~/Android/Sdk/platform-tools/adb`
- emulator: `~/Android/Sdk/emulator/emulator`
- Android SDK root: `~/Android/Sdk`
- JDK bundled with Android Studio: `~/Android/studio/jbr` (system `java` exists, but no system compiler assumptions; verify per Godot export setup)
- Working AVD for Operator: **`medium_phone_36`** (API 36). `medium_phone_29` is seeded with Embers app data and is for Embers/compat checks; `medium_phone` is older; **Android 37 images crash on this machine** — do not use them.
- AVD files: `~/.android/avd/`.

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
- Install Operator debug APKs with `adb -s emulator-5554 install -r <path-to-apk>` once a build exists; Operator gets its own package id, so it can coexist with other apps. If installing fails with a signature mismatch for the same package, resolve explicitly with the user rather than uninstalling data silently.
- Leave the emulator running when done. Shut it down only if necessary by closing its window or `adb -s emulator-5554 emu kill`.
- If boot does not complete, check `/tmp/opencode/emulator-gui.log` and `pgrep -af qemu-system-x86_64`; do not relaunch a live instance.
