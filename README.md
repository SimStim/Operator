# Operator

**Operator** (working title: *Tour Operator*) is a portrait-orientation Android puzzle game that combines a simple Rush Hour-style exit-only garage with colour-matching, bus loading and forward planning. A PC/Steam release is a planned later target from the same Godot source.

Tourists queue at the top. A limited waiting row sits in the middle. Parked vehicles fill from the waiting row and depart when full. The player's only action is choosing which unblocked vehicle to send from the cramped garage to the parking bays.

The game is:

- **Offline-first**, with no ads, consumable purchases, boosters, energy or cheats.
- **Two editions from one source:** a fully playable free edition and a one-time paid edition with many more levels (and, later, per-level leaderboards). Paid-only code is physically excluded from the free build, not hidden behind a flag.
- **Deterministic:** all rules are integer-based and time-independent.
- **Data-driven:** every level is pre-built offline and proven solvable before it ships.
- **Text-free in play:** icon-only HUD, tutorial-through-play and an optional solver-driven demo mode; in-game text and localisation are not needed.
- **Player-respecting:** losses leave the final board visible to study and never auto-reset; an obviously won position auto-finishes itself.
- **Theme-ready:** logical colours are separate from art; neutral tourist artwork with ink masks allows recolouring and later themes (colour-blind symbols, C64, ZX Spectrum, ASCII/Hack-style).

## Status

Pre-production. The rules and implementation plan are revised and written; no game code exists yet.

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v1 gameplay rules, exit corridors, auto-finish, outcome handling and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | Draft level data format, corridor geometry, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, solver, UX, editions, themes, Steam path, milestones, testing and risks |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer. Android phones in portrait first; PC/Steam later via desktop exports and Steamworks (GodotSteam).
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **Garage:** exit-only, no fixed exit gate. A vehicle is unblocked if any allowed straight-line exit corridor to a screen edge is clear; it drives off-screen and reappears in parking. A blocked tap bumps the nearest blocker and makes it shake. Always at least one garage vehicle is unblocked.
- **No undo, recall or hints.** Unlimited restarts. A run is lost on deadlock or when the exact solver proves no winning continuation remains.
- **Loss UX:** let the cascade finish, show a compact fail overlay over the upper screen, keep the final board visible, and reset only when the player restarts.
- **Auto-finish:** when all remaining vehicles are unblocked and fit in free parking bays, the game auto-plays all remaining dispatches; the timer stops at trigger time.
- **No mid-level save.** Back button asks for confirmation before forfeiting the level.
- **Levels:** every shipped level has an offline proof, a stored winning witness and solution statistics. Vehicle counts start small (a handful to a dozen) and may reach 20–30 on later hard levels, subject to solver and fun budgets.
- **Later:** paid-only per-level online leaderboards, themes/skins (colour-blind/symbol-only, C64, ZX Spectrum, ASCII/Hack-style), cosmetic tourist expressions, PC/Steam port.

## Repository layout (planned)

```text
.
├── README.md
├── .gitignore
├── docs/
│   ├── GAME_RULES.md
│   ├── LEVEL_FORMAT.md
│   └── IMPLEMENTATION_PLAN.md
├── project.godot          # added in Milestone 1
├── src/
│   ├── core/              # pure rules, solver, validation (no Godot nodes)
│   ├── presentation/      # scenes, animation, input locking
│   ├── themes/            # palette/ink/renderer theme resources
│   ├── paid/              # paid-edition-only modules; excluded from free exports
│   └── app/               # save data, lifecycle, audio, navigation
├── data/
│   ├── levels/            # verified level JSON files
│   ├── packs/             # free/paid pack manifests
│   └── themes/            # theme definitions (post-v1)
├── tests/                 # headless core tests, replays, artifact checks
├── tools/                 # solver/validator/generator/build scripts
└── build/                 # local exports, ignored
```

## Remote

<https://github.com/SimStim/Operator>
