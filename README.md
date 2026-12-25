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

**Milestone 3 implemented.** Milestone 2 delivered the pure deterministic core, oriented arbitrary-angle garage geometry/validator, exact solver, procedural layout generator, validated levels (`proto-example.json`, `prototype-01.json`), grey-box level screen with clipped garage camera viewport/animations/feedback/auto-finish/fail overlays/hidden timer/Back confirm, and Android debug APK verification on the shared `medium_phone_36` emulator. Milestone 3 adds local versioned save/progression storage (`src/app/save_store.gd`: solved status, clean/hinted best scores, vaulted flags, icon-only sound/music settings placeholder), calibrated two-row parking layout for P=4–7 across phone aspect ratios, frozen `vehicle_types.json` (4/8/12/16/24) and frozen format/content bands (`schemaVersion = 2`, `rulesVersion = 2`, W 2–7, P 4–7, contentHashes unchanged), free/paid build-flavor presets with compile-time paid-file exclusion and artifact scans, device/solver measurements, and the leaderboard-route decision (custom paid-only backend preferred; Play Games plugin not added). No gameplay rules changed. Physical-phone QA and signed release AABs remain outstanding; next: Milestone 4. See [docs/M3_MEASUREMENTS.md](docs/M3_MEASUREMENTS.md).

| Document | Purpose |
| --- | --- |
| [docs/GAME_RULES.md](docs/GAME_RULES.md) | Frozen v2 gameplay rules, oriented exit corridors, auto-finish, outcome handling and invariants |
| [docs/LEVEL_FORMAT.md](docs/LEVEL_FORMAT.md) | v2 level data format, oriented pose geometry, validation rules and solver output |
| [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) | Architecture, solver, UX, Vault/Frank, editions, themes, Steam path, milestones, testing and risks |
| [docs/M3_MEASUREMENTS.md](docs/M3_MEASUREMENTS.md) | Milestone 3 save/build isolation/layout calibration/device measurements and leaderboard-route spike |
| [AGENT.md](AGENT.md) | Quick orientation for future implementation sessions, including Android emulator instructions |

## Key decisions

- **Engine:** Godot 4.x with GDScript, 2D, Compatibility renderer. Android phones in portrait first; PC/Steam later via desktop exports and Steamworks (GodotSteam).
- **Core design:** one pure deterministic rules module used by the game, headless solver, validator and tests.
- **Boarding priority:** among parked vehicles that can board, the one with the fewest remaining seats boards first; ties go to the oldest parked vehicle.
- **Garage:** a separate exit-only camera viewport with no grid; buses are parked chaotically at arbitrary integer angles 0–359° and can only move forward along their facing angle. Each bus has a rotated rectangular footprint; its forward corridor is the swept footprint to the garage boundary, blocked by any other garage vehicle footprint intersecting it (arbitrarily many blockers). Unblocked buses drive out of the camera viewport and reappear from the right into parking; blocked taps move to exact contact with the nearest blocker and return while it shakes. Always at least one garage vehicle is unblocked (peeling/acyclic blocker graph).
- **No undo, recall, cheats or auto-play hints.** Unlimited restarts. A run is lost on deadlock or when the exact solver proves no winning continuation remains.
- **Vault (skip):** bank-vault-door icon; tapping comically sucks the tourists into the vault, marks the level vaulted (not solved), skips it in normal progression and keeps it playable in the Vault screen. No score/leaderboard effect; zero text.
- **Call Frank (hint):** angry Frank quips (short localized text) + solver highlights the garage bus for the next winning move; the player taps it. Each successful call costs score, marks the run hint-assisted, never drops below zero; clean scores rank above hinted ones. No winning move = no charge.
- **Leaderboards/route:** paid-only, planned for later; custom server-validated backend chosen over the Play Games plugin (see M3 spike/decision D-016). No leaderboard plugin or online code is wired into gameplay yet; free build ships only a no-op port stub.
- **Save/settings:** local versioned `user://save.json` stores solved/vaulted flags, clean/hinted bests, rules/score versions and sound/music settings; atomic write + backup fallback; no mid-level save.
- **Deferred:** a clearing courier / wildcard bus is not in v1; if ever added it requires changing the win condition to “all tourists are in buses” and bumping `rulesVersion`.
- **Loss UX:** let the cascade finish, show a compact fail overlay over the upper screen, keep the final board visible, and reset only when the player restarts.
- **Auto-finish:** when all remaining vehicles are unblocked and fit in free parking bays, the game auto-plays all remaining dispatches; the timer stops at trigger time.
- **No mid-level save.** Back button asks for confirmation before forfeiting the level.
- **Levels:** every shipped level has an offline proof, a stored winning witness and solution statistics. Vehicle counts start small (a handful to a dozen) and may reach 20–30 on later hard levels, subject to solver and fun budgets. Format/rules v2, `vehicle_types.json` capacities (car 4, minibus 8, coaster 12, long bus 16, double-decker 24) and content bands (W 2–7, P 4–7) were frozen in Milestone 3; prototypes use two-row parking for P>=4. Pack manifests live under `data/packs/` (`free.json`, `paid.json`), and free/paid builds are generated from `tools/build_release.sh` with artifact scanning (`tools/scan_artifact.py`).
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
│   ├── app/               # run timer, placeholder score, SaveStore, level packs, no-op leaderboard port
│   └── paid/              # paid-only modules/placeholders; physically excluded from free exports
├── data/
│   ├── vehicle_types.json # frozen vehicle type capacity table (4/8/12/16/24)
│   ├── levels/            # verified level JSON files (proto-example.json, prototype-01.json)
│   ├── packs/             # free/paid pack manifests (free.json, paid.json)
│   └── themes/            # planned: theme definitions (post-v1)
├── tests/                 # headless core + UI flow tests/custom runners (incl. save/layout calibration)
├── tools/                 # headless validator, solver/benchmark, witness replay, proof updater, layout generator/calibration, build flavors + artifact scan
└── build/                 # local exports, ignored (operator-debug.apk)
```

Headless tests: `godot --headless --path . --script res://tests/run_tests.gd` and `godot --headless --path . --script res://tests/run_ui_tests.gd` (Godot 4.8; see `AGENT.md` for desktop/validator/solver/benchmark/calibration/build-flavor/artifact-scan/Android commands).

## Remote

<https://github.com/SimStim/Operator>
