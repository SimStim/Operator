# Operator — Level Data Format v2

**Status:** `schemaVersion = 2` tied to `rulesVersion = 2` (2026-12-25 oriented arbitrary-angle revision; format frozen in Milestone 3 on 2026-12-25; unchanged through Milestone 5; post-M5 parallel sweep-cycle workflow regenerated solver proofs/metrics/witnesses without changing gameplay fields or the schema; post-M5 wrap-up 2026-12-26 renumbered/redistributed the campaign to 25 verified levels `level-0001.json`…`level-0025.json` and raised the waiting-slot content bound; subsequent 2026-12-26 template iteration raised the global bound to W 2–30 and switched campaign template specs to overlapping per-tier `waitingSlots` ranges across 10–30 sampled deterministically per seed; post-M5 polish session clarified the core boarding cycle phases (waiting sweep → departures → separate refill sweep; final states/schema unchanged) and added Light/Dark themes, Comfortaa/EB Garamond fonts, and final CRT/terminal assets). Shipped levels are immutable data files; the game never generates or edits levels at runtime. Validated levels live under `data/levels/`, indexed by `data/packs/free.json` and `data/packs/paid.json` in five balanced ARPG difficulty tiers — Common, Uncommon, Rare, Epic, Legendary (5 levels each, assigned by sorting `baseScore` via `tools/index_levels.php`). Two added playtest levels use 10 and 16 waiting slots. Content bands: `waitingSlots` 2–30 (UI splits >14 into two rows inside the same row height; new template ranges are common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30), `parkingBays` 4–7; vehicle capacities: car 4, minibus 8, coaster 12, long bus 16, double-decker 24. M5's single-row 45° terminal is presentation-only (`parkingBays` remains abstract interchangeable bays with no schema change); its approach lane height is 137.5 logical px (widest bus width 110 + 25%) with platform zone unchanged and a compact 5.5%-height waiting row.

---

## 1. Design principles

- **Self-contained gameplay data.** A level file plus the vehicle-type table contains everything the rules engine needs. Art/theme metadata is separate from logical blocking.
- **Oriented geometry drives blocking.** Each vehicle has an oriented rectangular footprint and facing angle in a rectangular garage design space. Its single forward exit corridor is the sweep of that footprint along its facing angle to the garage boundary. `exitPaths` records the exact blocker set derived from that geometry; the validator recomputes and verifies it.
- **Solver fields are build artefacts.** `solver`, `contentHash` and difficulty metrics are written by tooling and verified again in CI. The runtime rules never trust them to decide legality.
- **Immutable IDs.** A shipped level is never edited in place. Any gameplay data change produces a new `contentHash` and requires re-verification. If players could have solved the old version, give it a new `id`.
- **No hidden counts in presentation.** Numeric totals in the file are internal data and must never leak into the in-play HUD.
- **Theme-independent colours.** Levels refer only to logical colour IDs. Themes map those IDs to display colours and symbols; the level does not know which theme is active.

---

## 2. File locations and naming

- Levels live under `data/levels/<id>.json`.
- IDs are lowercase kebab-case and stable; the current campaign uses sequential generic IDs `level-0001`…`level-0025` (difficulty is stored in `tier`, not encoded in filenames).
- Level packs are ordered manifests under `data/packs/<pack>.json`: currently `free.json` (base pack) and `paid.json` (marked `paidOnly`, superset of free levels). Free and paid editions use different pack manifests, not different level formats. Shared `src/app/level_pack.gd` discovers manifests dynamically; free exports physically omit the paid manifest and future `data/levels/paid/**` files.
- Vehicle type definitions live in `data/vehicle_types.json` (art + capacity class: frozen M3 trial types car, minibus, coaster, long bus and double-decker).
- Offline placement helper: `tools/layout_generator.gd` procedurally places vehicle footprints at arbitrary integer angles, checks non-overlap/bounds, derives `exitPaths` and filters for the peeling invariant. Generated or manually edited poses still pass the normal validator and solver.
- Content tooling: `tools/generate_levels.gd`/`tools/level_pipeline.gd` + `tools/campaign_specs.json` generate and solve campaign candidates; PHP `tools/create_levels.php` wraps the Godot generator/solver to create unique solver-verified `level-XXXX.json` files (rejecting duplicate `contentHash`), and `tools/index_levels.php` re-indexes all levels by `baseScore` into equal ~20% Common/Uncommon/Rare/Epic/Legendary tiers, renames IDs/files and updates pack manifests/campaign specs (pre-release save reset expected).
- Active theme tokens live in `src/themes/default_palette.gd` (Light Pearled Ivory / Dark Bright Cobalt / System; default System) and map logical colour IDs to display colours/shapes without changing level data. `data/themes/<theme-id>/` remains reserved for future full alternate themes (post-v1).

---

## 3. Top-level schema

| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `schemaVersion` | int | yes | Format version; `2` for this format. |
| `rulesVersion` | int | yes | Gameplay rules version; `2` for oriented-garage rules. |
| `id` | string | yes | Stable lowercase kebab-case level ID. |
| `title` | string | yes | Internal/debug title for editors, packs and QA. Not shown during play. |
| `tier` | string | yes | ARPG difficulty tier: `common`, `uncommon`, `rare`, `epic` or `legendary`. |
| `colors` | string[] | yes | Logical colour IDs used in this level, in canonical order. |
| `garage` | object | yes | Rectangular garage camera-viewport design space: `{"width": int, "height": int}`, both positive. Footprints must lie inside this rectangle; forward corridors sweep to its boundary. |
| `feed` | object | yes | Queue definitions and feed pattern. |
| `waitingSlots` | int | yes | `W`, number of waiting slots. Content band: 2–30 (two-row UI above 14). Generator template specs accept an int or inclusive `[min, max]` range and currently use overlapping per-tier ranges across 10–30 (common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30). |
| `parkingBays` | int | yes | `P`, number of parking bays. Frozen content band: 4–7. |
| `vehicles` | object[] | yes | All vehicles in the level. |
| `contentHash` | string | shipped | Canonical hash of gameplay-relevant level data + `rulesVersion`. Generated by tooling. |
| `solver` | object | shipped | Proof, witness and difficulty metrics generated offline. |

### 3.1 `feed`

| Field | Type | Description |
| --- | --- | --- |
| `pattern` | int[] | Non-empty cyclic list of **preferred** queue indices (see GAME_RULES §2.1). |
| `queues` | string[][] | One array per queue; each array lists tourist colour IDs from front/next to back. All queues must be non-empty. |

The feed stream is not stored in the shipped file; it is deterministically derived from `feed` at load time. Each draw uses the next pattern entry; if that preferred queue is empty, queues are scanned in cyclic index order until a non-empty one is found. The merged stream length is the total number of tourists `N`.

### 3.2 `vehicles[]`

| Field | Type | Description |
| --- | --- | --- |
| `id` | string | Unique non-empty vehicle ID, e.g. `v0`. Stable within the level. |
| `type` | string | Vehicle type ID from `data/vehicle_types.json` (art + capacity class). |
| `color` | string | Logical colour ID; must be listed in `colors`. |
| `capacity` | int | Seats. Must equal the capacity for `type` in the type table. |
| `pose` | object | Oriented garage footprint: `x`, `y`, `angle`, `length`, `width`. See below. |
| `exitPaths` | string[] | Flat list of every other garage vehicle whose footprint intersects this vehicle's forward swept corridor. Empty array = initially clear corridor. |

**`pose` fields**

| Field | Type | Description |
| --- | --- | --- |
| `x`, `y` | int | Footprint center in garage design coordinates (integers; no grid required). |
| `angle` | int | Facing angle in degrees, `0..359`. `0` points screen right/east; angles increase clockwise in screen coordinates (`90` = down, `180` = left, `270` = up). The bus moves forward along this angle only. |
| `length` | int | Positive footprint length along the facing angle. |
| `width` | int | Positive footprint width perpendicular to the facing angle. |

The footprint is the oriented rectangle centered at `(x, y)`, rotated by `angle`, with half-extents `length/2` along the heading and `width/2` across. It must lie fully inside the `garage` rectangle; footprints of different vehicles must not overlap or touch.

**Forward corridor / `exitPaths` semantics**

- Each vehicle has exactly one forward corridor: the convex swept region of its oriented footprint translated forward along `angle` from distance 0 until it leaves the garage rectangle.
- Another vehicle blocks the corridor iff its oriented footprint intersects that swept region (closed polygon intersection; boundary contact counts). Arbitrarily many vehicles may block one corridor.
- Removing a vehicle can only clear corridors, never add blockers. Peeling repeatedly removes unblocked vehicles; every vehicle must be removed (equivalently, each non-empty remaining subset has at least one unblocked vehicle). With one forward corridor per vehicle this is the blocker DAG acyclicity condition.
- `exitPaths` must equal the set of intersecting blockers computed from the poses. Order inside the array is not gameplay-significant; the validator compares sets while rejecting duplicates, self-references and unknown IDs. Tooling writes blockers in level vehicle order.
- `length`/`width` are footprint data, not necessarily the same numbers used to draw art; renderers scale the pose into the garage viewport.

### 3.3 `solver`

| Field | Type | Description |
| --- | --- | --- |
| `solvedWithRulesVersion` | int | Rules version used for this proof. Must equal `rulesVersion` (`2`). |
| `winnable` | bool | Must be `true` for every shipped level. |
| `witness` | string[] | Full vehicle dispatch order that wins from the initial state under normal single-dispatch rules. Replayed by the engine in CI. |
| `solutionCount` | string | Exact count of winning dispatch sequences as a decimal string, or the configured cap value when `solutionCountCapped` is true (default validation/tooling cap: `1000000`). |
| `solutionCountCapped` | bool | True if counting stopped at the configured cap. |
| `metrics` | object | Difficulty/search statistics from the exact solver. |

Metrics keys (written by tooling; the validator requires every key below to be present and equal to a fresh recomputation; unknown extra keys are allowed):

| Key | Meaning |
| --- | --- |
| `legalFirstMoves` | Legal dispatches in the initial state. |
| `winningFirstMoves` | Initial legal dispatches that leave a winnable state. |
| `losingFirstMoves` | Initial legal dispatches that leave an unwinnable state. |
| `reachableStates` | Distinct reachable canonical states explored from the initial state. |
| `winningStates` | Reachable states from which a win is still possible. |
| `losingStates` | Reachable non-won states from which no win is possible (includes terminal deadlocks). |
| `decisionStates` | Winnable, non-terminal reachable states with at least one legal dispatch. |
| `forcedStates` | Decision states with exactly one winning legal dispatch. |
| `trapStates` | Decision states with at least one losing legal dispatch. |
| `autoFinishStates` | Reachable ongoing states that satisfy the auto-finish condition (all remaining garage vehicles unblocked and free bays ≥ garage count). |
| `maxSolutionDepth` | Maximum number of dispatches in a winning sequence (always the vehicle count when every vehicle must be dispatched). |

`metrics` may grow in later schema versions; unknown extra keys are allowed.

### 3.4 `data/vehicle_types.json` (frozen in Milestone 3)

Milestone 3 froze the trial capacity table (schema unchanged):

```json
{
  "schemaVersion": 1,
  "types": {
    "car": { "capacity": 4 },
    "minibus": { "capacity": 8 },
    "coaster": { "capacity": 12 },
    "long_bus": { "capacity": 16 },
    "double_decker": { "capacity": 24 }
  }
}
```

The validator loads this table and requires each vehicle's `type` to exist and its `capacity` to match. Capacities are frozen for the current content pipeline: car 4, minibus 8, coaster 12, long bus 16, double-decker 24 (double-decker remains the candidate top class to validate in playtests). Changing a capacity requires re-validating every affected level and updating its `contentHash`; rules-semantics changes still require a `rulesVersion` bump.

### 3.5 Pack manifests

`data/packs/<id>.json` files are ordered level indexes:

| Field | Type | Description |
| --- | --- | --- |
| `schemaVersion` | int | `1` for pack manifests. |
| `id` | string | Stable pack ID (`free`, `paid`). |
| `title` | string | Internal/store-facing pack title. |
| `priority` | int | Optional active-pack priority (default `0`); the highest-priority manifest present in the artifact is active (free artifact ships only `free.json` priority 0; paid adds `paid.json` priority 10). |
| `paidOnly` | bool | Optional; true only on paid-edition manifests. |
| `levels` | string[] | Ordered level IDs; each must resolve to `data/levels/<id>.json`. |

Free artifacts bundle only `data/packs/free.json`; paid artifacts also bundle `data/packs/paid.json`. Both currently index the same 25 verified levels (`level-0001`…`level-0025`) as the shared campaign base; later paid-only packs can be added under `data/levels/paid/**`. Paid build-isolation placeholder fields live only in the paid manifest/isolated `src/paid/**` tree and are scanned out of free artifacts by `tools/scan_artifact.py`.

### 3.6 `contentHash` canonicalisation

`contentHash` is the SHA-256 hex digest (lowercase) of a canonical JSON string over gameplay-relevant data plus `rulesVersion`:

- `rulesVersion`, `colors` (stored order), `garage.width`, `garage.height`
- `feed.pattern`, `feed.queues`
- `waitingSlots`, `parkingBays`
- `vehicles` in file order, each with `id`, `type`, `color`, `capacity`, `exitPaths`, and `pose` (`x`, `y`, `angle`, `length`, `width`)

`id`, `title`, `tier`, `contentHash` and `solver` are excluded, so a title/ID-only edit leaves the hash unchanged while any gameplay data edit changes it. The implementation is `LevelDef.canonical_gameplay_json()` / `LevelDef.content_hash()`.

---

## 4. Illustrative example

This tiny hand-checked example is an illustrative schema/rules v2 level (the original M1/M2 laned prototype files were removed from the shipping set in M4 finalization; this JSON remains only as a format illustration), generated with `tools/update_level_proof.gd` and checked by `tools/validate_levels.gd`.

```json
{
  "schemaVersion": 2,
  "rulesVersion": 2,
  "id": "example-level",
  "title": "Example Level",
  "tier": "common",
  "colors": [
    "red",
    "blue",
    "green"
  ],
  "garage": {
    "width": 1000,
    "height": 1000
  },
  "feed": {
    "pattern": [
      0,
      1
    ],
    "queues": [
      [
        "red",
        "blue",
        "red",
        "green",
        "red",
        "blue",
        "red",
        "green"
      ],
      [
        "red",
        "blue",
        "red",
        "green",
        "red",
        "blue",
        "red",
        "green"
      ]
    ]
  },
  "waitingSlots": 3,
  "parkingBays": 4,
  "vehicles": [
    {
      "id": "v0",
      "type": "car",
      "color": "red",
      "capacity": 4,
      "exitPaths": [],
      "pose": {
        "x": 500,
        "y": 130,
        "angle": 270,
        "length": 200,
        "width": 80
      }
    },
    {
      "id": "v1",
      "type": "car",
      "color": "blue",
      "capacity": 4,
      "exitPaths": [
        "v0"
      ],
      "pose": {
        "x": 500,
        "y": 360,
        "angle": 270,
        "length": 200,
        "width": 80
      }
    },
    {
      "id": "v2",
      "type": "car",
      "color": "green",
      "capacity": 4,
      "exitPaths": [
        "v0",
        "v1"
      ],
      "pose": {
        "x": 500,
        "y": 590,
        "angle": 270,
        "length": 200,
        "width": 80
      }
    },
    {
      "id": "v3",
      "type": "car",
      "color": "red",
      "capacity": 4,
      "exitPaths": [
        "v0",
        "v1",
        "v2"
      ],
      "pose": {
        "x": 500,
        "y": 820,
        "angle": 270,
        "length": 200,
        "width": 80
      }
    }
  ],
  "contentHash": "85deae96bceab67cbf194e9f30807274d03ae6b188139875ae3e24a7ec672bc1",
  "solver": {
    "solvedWithRulesVersion": 2,
    "winnable": true,
    "witness": [
      "v0",
      "v1",
      "v2",
      "v3"
    ],
    "solutionCount": "1",
    "solutionCountCapped": false,
    "metrics": {
      "legalFirstMoves": 1,
      "winningFirstMoves": 1,
      "losingFirstMoves": 0,
      "reachableStates": 5,
      "winningStates": 5,
      "losingStates": 0,
      "decisionStates": 4,
      "forcedStates": 4,
      "trapStates": 0,
      "autoFinishStates": 1,
      "maxSolutionDepth": 4
    }
  }
}
```

Feed produced by the example: `red, red, blue, blue, red, red, green, green, red, red, blue, blue, red, red, green, green`.

- Totals: 16 seats, 16 tourists; red 8/8, blue 4/4, green 4/4.
- Garage: four cars in a vertical lane at angle `270°` (up), centers `y = 130, 360, 590, 820`, length `200`, width `80`, in a `1000×1000` garage. `v0`'s forward corridor is clear; `v1` is blocked by `v0`, `v2` by `v0` and `v1`, and `v3` by `v0`, `v1` and `v2`. Only `v0` is initially unblocked, so the only legal dispatch order is `v0, v1, v2, v3`. Once dispatched, a car leaves the garage set and no longer blocks remaining garage vehicles even while parked.
- Initial waiting row: `red, red, blue`.
- The sequence demonstrates the cascade and priority rules:
  - During `v2`'s dispatch, `v1` (blue, older) boards a blue tourist produced by a refill, fills and departs before the cascade ends.
  - During `v3`'s dispatch (in a pure single-dispatch replay), `v3` and the already-parked `v2` are both eligible with 2 remaining seats; the tie goes to older `v2`. Once `v2` reaches 1 remaining seat, it has the fewest remaining and boards the next refilled tourist, fills and departs; `v3` then finishes and departs.
- **Auto-finish in real UI play:** after `v2`'s cascade completes, `v0` and `v1` are gone from the garage and only unblocked `v3` remains with free parking space. The game stops the timer and automatically sends `v3` (overlapped exit animation), then plays the final cascade to a win. The stored witness remains the full four-dispatch sequence for solver validation.
- The initial state does **not** satisfy auto-finish (three of four vehicles are blocked), so the example is valid.
- The original M2 laned prototype levels were removed from shipping in M4 finalization; test fixtures under `tests/fixtures/` retain the old gameplay graphs for unit/UI coverage using individually placed rotated poses.

---

## 5. Validation phases

### 5.1 Structural and geometry validation (before any solving)

- JSON parses; required fields exist with correct types; no unknown critical fields.
- `schemaVersion` and `rulesVersion` are supported (`2`).
- `id` matches filename and ID pattern; `tier` is known.
- `colors` has no duplicates; every colour used by a tourist or vehicle is listed and used at least once on both sides.
- `feed.pattern` is non-empty; every index is in range; all queues are non-empty; feed stream length `N >= waitingSlots`.
- `waitingSlots` in content band 2–30; `parkingBays` in content band 4–7. The validator enforces these content bounds by default; synthetic unit-test fixtures may pass `{"enforce_content_bounds": false}`. Per-tier template guidance in `src/core/content_bounds.gd` uses the ARPG tier keys common/uncommon/rare/epic/legendary with overlapping `waitingSlots` ranges across 10–30 (common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30); the validator enforces the global bands while the pipeline samples the template range deterministically per seed.
- Tier reachable-state solver budgets are enforced by the validator/generator (`ContentBounds.TIER_MAX_REACHABLE_STATES`): common 500, uncommon 3,000, rare 12,000, epic 40,000, legendary 60,000. Over-budget levels are rejected offline and in CI; see `docs/M4_MEASUREMENTS.md` for scale ceilings.
- Vehicle IDs are unique; capacities are positive and match the type table.
- Every vehicle has a `pose` with integer `x`, `y`, `angle` in `0..359`, and positive integer `length`/`width`.
- Each rotated footprint lies inside the garage rectangle; distinct footprints do not overlap or touch (separating-axis test on oriented rectangles).
- Recomputing each forward swept corridor's blockers from pose geometry produces exactly the flat `exitPaths` set; all referenced IDs exist, exclude self, and each blocker list has no duplicates. Old nested v1 `exitPaths` are rejected.
- `sum(vehicles[*].capacity) == N`.
- For every colour: vehicle capacity sum equals tourist count sum.
- Peeling check: repeatedly remove any vehicle whose forward blocker set intersects neither remaining set; all vehicles must be removed. In particular, at least one vehicle is unblocked initially.
- Initial auto-finish check: the initial state must **not** satisfy `garage non-empty AND all garage vehicles unblocked AND free bays >= garage count`.

### 5.2 Solver validation

- Initial state is winnable under `rulesVersion`.
- Stored `witness` is the full dispatch sequence; it is legal at every step and ends in a win under normal single-dispatch semantics. (The UI auto-finish shortcut is presentation automation and does not rewrite the witness.)
- Recomputing `contentHash` matches stored `contentHash`; `solutionCount`, `solutionCountCapped` and all required `metrics` keys match a fresh exact recomputation (or report a stale artefact).
- If metrics are recorded, `losingStates > 0` for non-trivial levels; tutorial levels may have only forced moves.
- `solvedWithRulesVersion == rulesVersion`.

### 5.3 CI validation

For every level in the repository, CI must:

1. Parse and structurally/geometrically validate the file, including pose bounds/overlap, forward-sweep blocker derivation and peeling.
2. Recompute the content hash and compare it with `contentHash`.
3. Replay `witness` through the **real runtime engine** with normal dispatch semantics (auto-finish disabled during witness replay) and assert a win with no rejected action.
4. Re-run the exact solver and compare winnability, solution count and metrics.
5. Reject the build if any level fails or is missing a proof.

---

## 6. Versioning and change control

| Change | Required action |
| --- | --- |
| Typo in `title` only | Update title; proof/hash unaffected. |
| Any gameplay data change (capacity, queues, poses/angles/footprints, exitPaths, garage bounds, bays, waiting slots, colours) | New `contentHash`, re-run solver + witness + CI. If players could have solved the old version, treat as a new level ID or bump pack version so leaderboards stay per-level-version. |
| Vehicle-type capacity change | Re-validate every level using that type; update `contentHash`; bump `rulesVersion` only if the rules engine semantics changed. |
| Gameplay rule or format geometry change | Bump `rulesVersion`/`schemaVersion`; re-solve and re-verify every level and solver artefact. |
| Scoring formula change | Bump `scoreVersion`; keep old leaderboards separate. |

The runtime will reject levels whose `rulesVersion` is not supported or whose `contentHash` does not match the bundled manifest.
