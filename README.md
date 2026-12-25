# Operator

**Operator** (working title: *Tour Operator*) is a portrait-orientation Android puzzle game that combines a simple Rush Hour-style exit-only garage with colour-matching, bus loading and forward planning. A PC/Steam release is a planned later target from the same Godot source.

Tourists queue at the top. A limited waiting row sits in the middle. Parked vehicles fill from the waiting row and depart when full. The player's only action is choosing which unblocked vehicle to send from the cramped garage to the parking bays.

The game is:

- **Offline-first**, with no ads, consumable purchases, boosters, energy or cheats.
- **Two editions from one source:** a fully playable free edition and a one-time paid edition with many more levels (and, later, per-level leaderboards). Paid-only code is physically excluded from the free build, not hidden behind a flag.
- **Deterministic:** all rules are integer-based and time-independent.
- **Data-driven:** every level is pre-built offline and proven solvable before it ships.
- **Icon-driven in play:** icon/number-only HUD, tutorial-through-play and an optional solver-driven demo mode. The only planned in-game prose is Frank's short localized quips when calling for a hint.
- **Player-respecting:** losses leave the final board visible to study and never auto-reset; an obviously won position auto-finishes itself; the **Vault** lets players skip any level without penalty and revisit it later.
- **Help when wanted:** *Call Frank* gives one solver-chosen next move (highlighting the bus to tap, not auto-playing) for a score penalty; hinted runs rank below clean runs.
- **Theme-ready:** logical colours are separate from art; neutral tourist artwork with ink masks allows recolouring and later themes (colour-blind symbols, C64, ZX Spectrum, ASCII/Hack-style).

## Status

**Milestone 2 implemented (rulesVersion 2).** The pure deterministic core rules, oriented arbitrary-angle garage geometry/validator, exact solver (including `next_winning_action` for Call Frank) and procedural layout generator are joined by validated levels (`proto-example.json`, `prototype-01.json` with buses at 225°/45°/135°), a grey-box single-level screen with queues/waiting/parking and a separate clipped garage camera viewport, event-driven animations, exact-contact blocked bump + parking-full feedback, auto-finish, icon/number-only win/fail/confirm UI, hidden run timer and Back/forfeit flow. Core and UI flow tests pass; the Android debug APK was built and verified on the shared `medium_phone_36` emulator. No physical phone was attached, so the physical-phone pass is outstanding. **Rules version 2** replaces v1 cardinal grid corridors with oriented footprints at integer angles 0–359° and forward-only swept corridors; boarding, feed, outcomes, auto-finish and scoring contract are unchanged. Next: Milestone 3.

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v2 gameplay rules, oriented exit corridors, auto-finish, outcome handling and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | v2 level data format, oriented pose geometry, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, solver, UX, Vault/Frank, editions, themes, Steam path, milestones, testing and risks |
| [AGENT.md](AGENT.md) | Quick orientation for future implementation sessions, including Android emulator instructions |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer. Android phones in portrait first; PC/Steam later via desktop exports and Steamworks (GodotSteam).
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **Garage:** a separate exit-only camera viewport with no grid; buses are parked chaotically at arbitrary integer angles 0–359° and can only move forward along their facing angle. Each bus has a rotated rectangular footprint; its forward corridor is the swept footprint to the garage boundary, blocked by any other garage vehicle footprint intersecting it (arbitrarily many blockers). Unblocked buses drive out of the camera viewport and reappear from the right into parking; blocked taps move to exact contact with the nearest blocker and return while it shakes. Always at least one garage vehicle is unblocked (peeling/acyclic blocker graph).
- **No undo, recall, cheats or auto-play hints.** Unlimited restarts. A run is lost on deadlock or when the exact solver proves no winning continuation remains.
- **Vault (skip):** bank-vault-door icon; tapping comically sucks the tourists into the vault, marks the level vaulted (not solved), skips it in normal progression and keeps it playable in the Vault screen. No score/leaderboard effect; zero text.
- **Call Frank (hint):** angry Frank quips (short localized text) + solver highlights the garage bus for the next winning move; the player taps it. Each successful call costs score, marks the run hint-assisted, never drops below zero; clean scores rank above hinted ones. No winning move = no charge.
- **Deferred:** a clearing courier / wildcard bus is not in v1; if ever added it requires changing the win condition to “all tourists are in buses” and bumping `rulesVersion`.
- **Loss UX:** let the cascade finish, show a compact fail overlay over the upper screen, keep the final board visible, and reset only when the player restarts.
- **Auto-finish:** when all remaining vehicles are unblocked and fit in free parking bays, the game auto-plays all remaining dispatches; the timer stops at trigger time.
- **No mid-level save.** Back button asks for confirmation before forfeiting the level.
- **Levels:** every shipped level has an offline proof, a stored winning witness and solution statistics. Vehicle counts start small (a handful to a dozen) and may reach 20–30 on later hard levels, subject to solver and fun budgets.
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
│   └── IMPLEMENTATION_PLAN.md
├── project.godot          # Godot 4.8 project skeleton / portrait main scene
├── src/
│   ├── core/              # pure rules, solver, validator, geometry (no nodes/time/floats/RNG)
│   ├── presentation/      # level screen, board/vehicle/overlay views, tokens, event animation
│   ├── themes/            # default grey-box palette/ink colour+shape tokens
│   ├── app/               # run timer, placeholder score (save/progression planned M3)
│   └── paid/              # planned: paid-edition-only modules; excluded from free exports
├── data/
│   ├── vehicle_types.json # provisional vehicle type capacity table
│   ├── levels/            # verified level JSON files (proto-example.json, prototype-01.json)
│   ├── packs/             # planned: free/paid pack manifests
│   └── themes/            # planned: theme definitions (post-v1)
├── tests/                 # headless core + UI flow tests/custom runners
├── tools/                 # headless validator, solver/example runner, witness replay, proof updater, layout generator
└── build/                 # local exports, ignored (operator-debug.apk)
```

Headless tests: `godot --headless --path . --script res://tests/run_tests.gd` and `godot --headless --path . --script res://tests/run_ui_tests.gd` (Godot 4.8; see `AGENT.md` for desktop/validator/solver/Android commands).

## Remote

<https://github.com/SimStim/Operator>
