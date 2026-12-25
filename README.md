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

**Milestone 1 complete.** The pure deterministic core rules, corridor/peeling validator, exact solver (including `next_winning_action` for Call Frank), headless tests and one validated example level are implemented in Godot 4.8 / GDScript. Rules remain `rulesVersion = 1`; no rules changed. Presentation/UI is next (Milestone 2).

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v1 gameplay rules, exit corridors, auto-finish, outcome handling and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | v1 level data format, corridor geometry, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, solver, UX, Vault/Frank, editions, themes, Steam path, milestones, testing and risks |
| [AGENT.md](AGENT.md) | Quick orientation for future implementation sessions, including Android emulator instructions |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer. Android phones in portrait first; PC/Steam later via desktop exports and Steamworks (GodotSteam).
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **Garage:** exit-only, no fixed exit gate. A vehicle is unblocked if any allowed straight-line exit corridor to a screen edge is clear; it drives off-screen and reappears in parking. A blocked tap bumps the nearest blocker and makes it shake. Always at least one garage vehicle is unblocked.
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
├── project.godot          # Godot 4.8 project skeleton
├── src/
│   ├── core/              # pure rules, solver, validator, geometry (implemented; no nodes/time/floats/RNG)
│   ├── presentation/      # planned: scenes, animation, input locking
│   ├── themes/            # planned: palette/ink/renderer theme resources
│   ├── paid/              # planned: paid-edition-only modules; excluded from free exports
│   └── app/               # planned: save data, lifecycle, audio, navigation
├── data/
│   ├── vehicle_types.json # provisional vehicle type capacity table
│   ├── levels/            # verified level JSON files (proto-example.json)
│   ├── packs/             # planned: free/paid pack manifests
│   └── themes/            # planned: theme definitions (post-v1)
├── tests/                 # headless core tests + custom runner
├── tools/                 # headless validator, solver/example runner, witness replay, proof updater
└── build/                 # local exports, ignored
```

Headless core tests: `godot --headless --path . --script res://tests/run_tests.gd` (Godot 4.8; see `AGENT.md` for validator/solver/replay commands).

## Remote

<https://github.com/SimStim/Operator>
