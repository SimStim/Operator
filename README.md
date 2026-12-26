# Operator

**Operator** (working title: *Tour Operator*) is a portrait-orientation Android puzzle game that combines a simple Rush Hour-style exit-only garage with colour-matching, bus loading and forward planning. A PC/Steam release is a planned later target from the same Godot source.

Tourists queue at the top. A limited waiting row sits in the middle. Parked vehicles fill from the waiting row and depart when full. The player's only action is choosing which unblocked vehicle to send from the cramped garage to the parking bays.

The game is:

- **Offline-first**, with no ads, consumable purchases, boosters, energy or cheats.
- **Two editions from one source:** a fully playable free edition and a one-time paid edition with many more levels (and, later, per-level leaderboards). Paid-only code is physically excluded from the free build, not hidden behind a flag.
- **Deterministic:** all rules are integer-based and time-independent.
- **Data-driven:** every level is pre-built offline and proven solvable before it ships.
- **Icon-driven with short text:** clean icon/number layout, tutorial-through-play and an idle-triggered solver auto-play/attract mode (after 5 seconds without taps on level select; no demo icon; any tap switches auto-play off without swallowing the tap — icon taps still work and board taps only stop auto-play; “Auto Play on Idle” setting defaults on). Short English text is allowed for clarity/warnings (English-only for first release; i18n later), alongside the localized “Better Call Frank” queue billboard (an original human-sized anthropomorphic bunny-in-a-suit ad with a star −10% cost cue) and Frank's short localized quips when calling for a hint.
- **Player-respecting:** losses leave the final board visible to study and never auto-reset; an obviously won position auto-finishes itself; the **Vault** lets players skip any level without penalty and revisit it later.
- **Help when wanted:** *Call Frank* is advertised by the interactive “Better Call Frank” billboard in the queue area; tapping it gives one solver-chosen next move (highlighting the bus to tap, not auto-playing) for a score penalty; hinted runs rank below clean runs.
- **Theme-ready:** logical colours are separate from art; neutral tourist artwork with ink masks allows recolouring and later themes (colour-blind symbols, C64, ZX Spectrum, ASCII/Hack-style).

## Status

**Milestone 5 implemented (code/behavior), post-M5 wrap-up completed 2026-12-26; remaining final graphics assets are UNFINISHED except the supplied/integrated art.** Integrated graphics: Frank billboard (`better-call-frank.webp`), Frank portrait (`frank-portrait.webp` for splash/About/app icon/loading/quips/assisted badge), vault-door art (`vault-door.webp`), and the official Godot icon (`godot-icon.png` from the Godot press kit, CC BY 4.0); other code-drawn visuals remain temporary placeholders pending offline art (see [docs/ASSET_HANDOFF.md](docs/ASSET_HANDOFF.md)). On top of the deterministic core, oriented-garage geometry/solver, campaign pipeline and progression/Vault work, the game includes **Call Frank** (interactive billboard, exact-solver next-move highlight, rotating localized quips, 10% hint penalty/assisted scoring), finalized **`scoreVersion = 2` scoring** (result card rows labelled Target / Timer / Frank), **procedural audio cues/music**, solver-driven **idle auto-play** (5s idle on level select, no demo icon, tap stops without swallowing icon actions, one-bus-at-a-time highlighted moves, no score screen, restarts on idle), and a **loading transition** with Frank (“Let's get you set up!”) while the board builds. Presentation is 2D top-down with directional vehicle art (no chevrons/markers), CRT garage feed, single-row 45° terminal (drive lane height = widest bus width +25% = 137.5 logical px, platforms unchanged, waiting row compact at 5.5% screen height), full-height feed queues behind the billboard with 44px tourist tokens, and two-row waiting slots above 14 (content bound W 2–30; templates sample overlapping tier ranges across 10–30). Campaign: **25 verified levels** named `level-0001.json`…`level-0025.json`, redistributed by `baseScore` into five balanced ARPG tiers — **Common / Uncommon / Rare / Epic / Legendary** (5 each) — with per-tier unlock progression (first level of each tier always playable). The level explorer has tier tabs, fit-based paging, colored cards with tourist/bus counts, solved/score, lock/vault emblems; vaulted levels stay visible but are non-selectable; vault count badge shows in every view. Persistent top bar is evenly spaced: Vault left, Levels centered between Vault/Restart, Restart centre on the level page, About centered between centre/Settings, Settings right; all modals close on backdrop tap; About has “Made with Godot”, the official Godot icon, and a scrollable Godot MIT + icon-license popover. Score breakdown rows use words Target / Timer / Frank and real Frank portrait badges; Next Level is labelled “Next level” with glyph. Animation pacing: boarding/refill 0.72s/0.48s, bus travel timings halved (2× speed), auto-resolution plays all its animations at 3× speed. PHP tooling: `tools/create_levels.php` creates unique solver-verified `level-XXXX` files and `tools/index_levels.php` re-indexes/redistributes levels and updates packs/specs. Rules/format remain `rulesVersion = 2` / `schemaVersion = 2`; physical-phone QA, signed release AABs, human playtests and broader 50–100+ curated content / 20–30-vehicle fallback packaging remain outstanding. Next: Milestone 6 (release candidate and Android launch).

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v2 gameplay rules, oriented exit corridors, auto-finish, outcome handling and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | v2 level data format, oriented pose geometry, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, solver, UX, Vault/Frank, editions, themes, Steam path, milestones, testing and risks |
| [docs/ASSET_HANDOFF.md](docs/ASSET_HANDOFF.md) | M5 graphics asset status (UNFINISHED placeholders), Godot formats and placement contract |
| [docs/M5_MEASUREMENTS.md](docs/M5_MEASUREMENTS.md) | Milestone 5 presentation redesign, Frank/scoring, audio, demo, terminal calibration and test measurements |
| [docs/M5_DIFFICULTY_REPORT.md](docs/M5_DIFFICULTY_REPORT.md) | Milestone 5 23-level difficulty table/summary and curation review |
| [docs/M3_MEASUREMENTS.md](docs/M3_MEASUREMENTS.md) | Milestone 3 save/build isolation/layout calibration/device measurements and leaderboard-route spike |
| [docs/M4_MEASUREMENTS.md](docs/M4_MEASUREMENTS.md) | Milestone 4 pipeline/Vault/scale-probe measurements, per-tier budgets/ceilings and hint-policy feasibility |
| [docs/M4_DIFFICULTY_REPORT.md](docs/M4_DIFFICULTY_REPORT.md) | Milestone 4 generated level difficulty metrics and curation review |
| [AGENT.md](AGENT.md) | Quick orientation for future implementation sessions, including Android emulator instructions |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer. Android phones in portrait first; PC/Steam later via desktop exports and Steamworks (GodotSteam).
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **Garage & terminal:** the garage is a separate exit-only CRT camera viewport with no grid; top-down 2D buses sit at arbitrary integer angles 0–359° and move only forward along their facing angle. Each bus has a rotated rectangular footprint; its forward corridor is swept to the garage boundary and blocked by any intersecting remaining bus (arbitrarily many blockers). Direction comes from the bus art (windshield/mirrors/headlights front, louvred engine deck/exhaust rear), with **no chevrons or blocked/unblocked markers**; blocked taps do the bumper-car contact-and-return with blocker shake. The terminal is one horizontal row of 45° platforms above a drive lane: buses arrive from the right, turn nose-in, and full buses back out and exit left. Always at least one garage vehicle is unblocked (peeling/acyclic blocker graph).
- **No undo, recall, cheats or auto-play hints.** Unlimited restarts. A run is lost on deadlock or when the exact solver proves no winning continuation remains.
- **Vault (skip):** bank-vault-door button top-left in every view opens the vaulted-levels screen; its count badge is persistent whenever the vault is non-empty. Confirmation is only shown while a run is active (timer running / unresolved cascade): before first dispatch and once a level is resolved, Vault opens directly. The on-board vault-door image triggers the suction vaulting action (confirmation only while a run is active), marks the level vaulted (not solved), then automatically loads the next non-vaulted level in the board view. Solved levels hide the board vault door. Vaulted levels remain visible in the explorer (non-selectable, vault emblem bottom-right) and in the Vault screen; winning from Vault marks solved and removes it from the Vault. No score/leaderboard effect. Levels icon/Android Back follow the same active-run confirmation rule.
- **Call Frank (hint):** implemented in M5 — interactive “Better Call Frank” billboard in the upper queue area (original human-sized bunny-in-a-suit ad, star −10% cue; localized JSON text table; no top HUD button), angry bunny-Frank quips + solver highlights the exact garage bus for the next winning move with a pulsing ring/vibration; the player still taps it. Each successful call subtracts a fixed 10% of the calculated clean level score (floored, cumulative floor 0), marks the run hint-assisted; clean scores rank above hinted ones. No winning move = no charge/no highlight.
- **Leaderboards/route:** paid-only, planned for later; custom server-validated backend chosen over the Play Games plugin (see M3 spike/decision D-016). No leaderboard plugin or online code is wired into gameplay yet; free build ships only a no-op port stub.
- **Save/settings:** local versioned `user://save.json` stores solved/vaulted flags, clean/hinted bests, rules/score versions and `sound`/`music`/`autoPlay` settings (Auto Play on Idle defaults on); atomic write + backup fallback; no mid-level save.
- **Deferred:** a clearing courier / wildcard bus is not in v1; if ever added it requires changing the win condition to “all tourists are in buses” and bumping `rulesVersion`.
- **Scoring (finalized `scoreVersion = 2`):** base 1000 + round-half-up(1000 × losingStates/winningStates) from exact solver metrics; bounded time deduction (floor(elapsed seconds), max 10% of base); linear 10%-of-clean-score hint penalty per successful Call Frank call with 0 floor; clean/hinted bests separate with clean ranked above hinted; failed/Vaulted runs score nothing.
- **Parallel non-blocking workflow:** core boarding sweeps waiting slots left-to-right per cycle (same-colour bus choice keeps fewest-remaining-seats/oldest-parked priority; immediate feed refill; full buses depart together after the sweep; repeat until quiescent). Presentation triggers tourist/refill flights, garage exits, lane arrivals, parking, departures and feedback non-blockingly; **boarding evaluation waits until the dispatched bus has arrived/parked at its platform** (buses use any currently vacant platform bay; if none is vacant, waiting approaches are re-evaluated FIFO whenever any platform slot is vacated and the first in line takes that slot; followups run in dispatch order; full buses depart after their boarding flight). Different buses/slots run concurrently and only same-bus motion chains sequentially, while the shared terminal drive lane carries one bus at a time: approaching buses have priority and departures wait until the lane is free of other departures and approaching buses. Taps during animations/feedback apply immediately against the latest logical state (no FIFO queue); overlays wait for active triggers to settle while logical outcomes/timers stop immediately.
- **Animation pacing & queue tokens:** boarding 0.72s / refill 0.48s with visible token flights; bus travel timings halved from original (2× speed); auto-resolution runs all its animations at 3× speed. Feed queues span the full queue panel height behind the billboard (cut only at the panel top below menu) with fixed 44px tourist tokens; waiting row is compact (5.5% screen height) and splits into two rows inside the same height above 14 waiting slots.
- **Top-bar always active & evenly spaced:** Vault left, Levels centered between Vault and Restart, Restart centre on the level page, About centered between centre and Settings, Settings right; positions are consistent across views (centre slot left open on explorer/Vault). No on-screen back button. Modals (Settings, About, License popover, leave/Vault confirms) close on backdrop tap; About has “Made with Godot”, official Godot icon, and scrollable MIT/icon license popover. Confirmation dialogs are only shown while the timer is running/active; leaving/vaulting before first dispatch or after a resolved run is direct.
- **Blocked-bump timing:** blocked feedback moves the tapped bus to contact first, then the blocker shakes as the tapped bus backs off; feedback is non-blocking while legal taps can still apply.
- **Loss UX:** let the cascade finish, show a compact fail overlay over the upper screen, keep the final board visible, and reset only when the player restarts.
- **Auto-finish:** when all remaining vehicles are unblocked and fit in free parking bays, the game auto-plays all remaining dispatches, but only once the board reaches a steady idle state (no buses approaching/queued for platforms, no boarding/departure/feedback animations). Reaching the candidate condition does not lock input: the player can keep manually dispatching remaining buses while animations play and may prevent auto-resolution entirely; when auto-resolution starts at idle it stops the timer and locks input.
- **No mid-level save.** Android Back/Escape/Levels/leaving/vaulting asks for confirmation only while the run timer is active (before first dispatch and after a resolved run it exits directly).
- **Levels:** 25 verified levels named `level-0001.json`…`level-0025.json`, each with offline proof, stored winning witness, exact solution count/metrics, contentHash and tier solver-budget check; redistributed into 5 balanced tiers (Common, Uncommon, Rare, Epic, Legendary; 5 levels each) by `baseScore` via `tools/index_levels.php`. Existing `tools/generate_levels.gd` pipeline plus `tools/create_levels.php` (PHP wrapper with solver check + contentHash duplicate rejection + `level-XXXX` writing) and `tools/index_levels.php` (re-index/redistribute/update manifests/specs) manage content. Format/rules v2, `vehicle_types.json` capacities (car 4, minibus 8, coaster 12, long bus 16, double-decker 24) and content bands (W 2–30, P 4–7) remain frozen; campaign template specs use overlapping per-tier `waitingSlots` ranges spanning 10–30 (`common` 10–14, `uncommon` 12–18, `rare` 16–22, `epic` 20–26, `legendary` 24–30). Pack manifests live under `data/packs/` (`free.json`, `paid.json`); free/paid builds are generated from `tools/build_release.sh` with artifact scanning (`tools/scan_artifact.py`). Broader 50–100+ curated levels and 20–30 vehicle levels remain gated on human playtests and fallback packaging/measurements (see `docs/M5_MEASUREMENTS.md`, `docs/M4_MEASUREMENTS.md`).
- **Later:** paid-only per-level online leaderboards, themes/skins (colour-blind/symbol-only, C64, ZX Spectrum, ASCII/Hack-style), cosmetic tourist expressions, PC/Steam port.

## Repository layout

```text
.
├── README.md
├── AGENT.md               # quick orientation for future sessions + headless commands
├── AGENTS.md              # pointer to AGENT.md for tool auto-discovery
├── .gitignore
├── docs/
│   ├── GAME_RULES.md
│   ├── LEVEL_FORMAT.md
│   ├── IMPLEMENTATION_PLAN.md
│   ├── M5_MEASUREMENTS.md
│   ├── M5_DIFFICULTY_REPORT.md
│   └── ...                # M3/M4 historical measurements/reports
├── project.godot          # Godot 4.8 project skeleton / portrait main scene
├── src/
│   ├── core/              # pure rules, solver, validator, geometry (no nodes/time/floats/RNG)
│   ├── presentation/      # app shell, tiered/paged level explorer + Vault/demo, loading transition, level screen, board/vehicle/overlay/CRT views, tokens, animation
│   ├── themes/            # default palette/ink colour+shape tokens
│   ├── app/               # SaveStore, scoring (v2), Frank quips, audio service, level catalog/pack loader, progression, timer, no-op leaderboard port
│   └── paid/              # paid-only modules/placeholders; physically excluded from free exports
├── data/
│   ├── vehicle_types.json # frozen vehicle type capacity table (4/8/12/16/24)
│   ├── levels/            # 25 verified level JSON files (level-0001..level-0025; 5 per ARPG tier)
│   ├── packs/             # free/paid pack manifests (free.json, paid.json)
│   ├── i18n/              # frank_quips.json (localized Frank quips)
│   └── themes/            # planned: theme definitions (post-v1)
├── tests/                 # headless core + UI flow tests/custom runners (incl. save/layout/progression/pipeline)
├── tools/                 # validator, solver/benchmark, campaign generator/pipeline, PHP create/index levels scripts, layout generator/calibration, difficulty/scale reports, build flavors + artifact scan
└── build/                 # local exports, ignored (operator-debug.apk)
```

Headless tests: `godot --headless --path . --script res://tests/run_tests.gd` and `godot --headless --path . --script res://tests/run_ui_tests.gd` (Godot 4.8; see `AGENT.md` for desktop/validator/solver/benchmark/campaign-generation/difficulty/scale/build-flavor/artifact-scan/Android commands).

## Remote

<https://github.com/SimStim/Operator>
