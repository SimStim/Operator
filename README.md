# Operator

**Operator** (working title: *Tour Operator*) is a portrait-orientation Android puzzle game that combines a simple Rush Hour-style exit-only garage with colour-matching, bus loading and forward planning.

Tourists queue at the top. A limited waiting row sits in the middle. Parked vehicles fill from the waiting row and depart when full. The player's only action is choosing which unblocked vehicle to send from the cramped garage to the parking bays.

The game is:

- **Offline-first** and free, with no ads, purchases, boosters or cheats.
- **Deterministic**: all rules are integer-based and time-independent.
- **Data-driven**: every level is pre-built offline and proven solvable before it ships.
- **Bug-free by construction where practical**: the game and the solver share one rules implementation.

## Status

Pre-production. The rules and implementation plan are written; no game code exists yet.

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v1 gameplay rules, priorities, outcome rules and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | Draft level data format, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, milestones, testing, risks and rollout plan |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer, Android phones in portrait only.
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **No undo, recall or hints.** Unlimited restarts. A run is lost on deadlock or when the exact solver proves no winning continuation remains.
- **No mid-level save.** Back button asks for confirmation before forfeiting the level.
- **Levels:** every shipped level has an offline proof, a stored winning witness and solution statistics.
- **Later:** per-level online leaderboards, colour-blind icon overlays, cosmetic tourist expressions, optional supporter edition.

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
│   └── app/               # save data, lifecycle, audio, navigation
├── data/levels/           # verified level JSON files
├── tests/                 # headless core tests and replays
├── tools/                 # solver/validator/generator scripts
└── build/                 # local exports, ignored
```

## Remote

<https://github.com/SimStim/Operator>
