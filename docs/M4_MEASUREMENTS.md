# Milestone 4 — Pipeline, content, Vault and scale measurements

> Historical M4 record. M5 (2026-12-25) supersedes the parking layout (single-row 45° terminal), scoring (`scoreVersion = 2`), and campaign count (now 25 verified levels after post-M5 re-index; see M5_MEASUREMENTS.md wrap-up); see [M5_MEASUREMENTS.md](M5_MEASUREMENTS.md) and [M5_DIFFICULTY_REPORT.md](M5_DIFFICULTY_REPORT.md).

Date: 2026-12-25. Rules/format unchanged (`rulesVersion = 2`, `schemaVersion = 2`); no gameplay rule changes and all levels re-verified after content addition.

## 1. Content pipeline and verification

- `tools/level_pipeline.gd`: offline generator/builder for compact campaign specs (`tools/campaign_specs.json`). Builds schema-v2 data (vehicles from frozen capacity table, deterministic feed/queues/pattern, **per-vehicle random placement** via `LayoutGenerator` — no lane/chain grouping), derives `exitPaths` from oriented poses via the core geometry, validates structural/peeling/content bands/initial-auto-finish, checks geometry-quality gates (distinct arbitrary facing angles, initial unblocked count, blocker depth, and `minDispatchesBeforeAllUnblocked` = N − maximum independent set of the blocker graph), performs a capped reachable-state check **before** exact solving, rejects over-budget/off-target/unwinnable candidates, then runs the exact solver/counter/metrics.
- `tools/generate_levels.gd`: CLI (`-- --write [--only id]`) that regenerates/verifies campaign levels with stored proof/hash/witness from per-vehicle random placement specs (no lane grouping).
- `tools/validate_levels.gd`: recursive validation of all `data/levels/**/*.json` (structural + geometry + peeling + content bands + hash + witness replay + exact solver metrics + tier reachable-state budget) plus pack manifest validation (references exist, every level covered by a pack, paid manifest supersets free). Corrupt/missing witness/corrupt hash inputs fail validation (covered in `tests/test_pipeline.gd`).
- `tools/difficulty_report.gd`: generates the Markdown difficulty table from verified proofs + layout-quality metrics (saved as [M4_DIFFICULTY_REPORT.md](M4_DIFFICULTY_REPORT.md)).
- CI: `.github/workflows/ci.yml` runs `tools/ci_checks.sh` (core/UI tests, recursive level+pack validator, free/paid PCK dry-run exports + artifact isolation scans). `tests/run_tests.gd` includes progression/pipeline suites; `tests/run_ui_tests.gd` includes level-select, Next Level and Vault flows.
- Frozen per-tier search budgets (`src/core/content_bounds.gd`): tutorial 500, easy 3,000, medium 12,000, hard 40,000, expert 60,000 reachable canonical states. Generator rejects over-budget candidates; validator rejects shipped levels exceeding budget. Highest shipped level is 3,998 states (`hard-03`, 18 vehicles), still below the hard budget.

## 2. Campaign levels and difficulty data

- 18 shipped levels: 3 tutorial, 5 easy, 5 medium, 5 hard; all have valid `contentHash`, stored witness, exact solution count/metrics, and pass recursive validator/CI. Full table is in [M4_DIFFICULTY_REPORT.md](M4_DIFFICULTY_REPORT.md). The old M2 laned prototype levels were removed in M4 finalization.
- Campaign revised after playtest observations (all 18 M4 levels regenerated with individual random placement):
  - **Individual random placements (no lanes):** every new level places each bus independently at its own random integer `(x,y,angle)` inside the garage via `LayoutGenerator`, checked against bounds/non-overlap/SAT shedding and peeling; campaign specs contain no lane/geometry grouping. New levels exhibit 8–18 distinct facing angles (effectively one per bus), including natural cross-bus blockers not tied to any lane.
  - **More buses / longer queues:** new level sizes: tutorial 8–9 cars (32–36 tourists), easy 10–12 cars (40–48 tourists), medium 16–18 cars (64–72 tourists), hard 16–18 cars (64–72 tourists); W=6/P=4 on medium/hard gives 64–72-long feeds and tight parking pressure.
  - **Auto-finish delay:** `minDispatchesBeforeAllUnblocked` lower bound: 4–5 tutorial, 5–6 easy, 8–11 medium, 8–10 hard; non-tutorial levels cannot auto-finish after only 2–4 clicks. Initial unblocked buses are 2–4; blocker depth 2–11.
  - **Medium difficulty floor (at least previous level-20 difficulty):** 16–18 buses, 5 colours, W6/P4, reachable 493–1590, solutions 1,032–118,860, winning first moves 2–4 (two levels allow one losing first), losing states 345–1377, trap states 87–280, forced decisions 56–338 (tier avg forced 149.8/trap 172.4). Previous level-20 (`hard-05` in the earlier revision) had 15 buses/578 states/trap 145/forced 115/lose 399.
  - **Hard levels (way beyond previous level-20):** 16–18 buses, 5 colours, W6/P4, reachable 1,913–3,998, solutions 26,388–171,472, losing states 839–2,813, trap states 492–1,271, forced decisions 421–1,008 (tier avg forced 620.2/trap 808.4).
- Vehicle-type usage: all 252 current shipped vehicles are cars (capacity 4); larger types remain frozen/available for future M5 content, double-decker still candidate pending readability/fun playtests. W/P stay inside frozen bands W 2–7 / P 4–7; two-row parking applies.
- Human playtests are still pending (metrics/static review complete); user physical-device/playtest pass planned after M4.

## 3. Scale probe 12–30 vehicles

`tools/scale_probe.gd` builds individually placed random candidates (cars, 5 colours, W=5, P=5, shuffled 2-queue feed, no lanes), validates geometry, and measures a BFS of reachable canonical states with a 20,000-state cap, elapsed time, observed static-memory delta and displayed car size at the 720×1600 logical phone viewport:

| Vehicles | Garage design | Distinct angles | States (cap 20k) | Capped | BFS elapsed | Displayed car (logical px) |
| ---: | --- | ---: | ---: | --- | ---: | --- |
| 12 | 1200×900 | 12 | 12,288 | no | ~994 ms | 88.7×39.1 |
| 16 | 1300×1000 | 16 | 20,001 | yes | ~980 ms | 81.9×36.1 |
| 20 | 1400×1100 | 20 | 20,001 | yes | ~784 ms | 76.0×33.5 |
| 24 | 1500×1200 | 22 | 20,001 | yes | ~761 ms | 70.9×31.3 |
| 30 | 1600×1300 | 29 | 20,001 | yes | ~1,028 ms | 66.5×29.3 |

Observed memory ~993 KB for 12,288 states and ~1 MB for 20k states (~0.1 KB/state); later deltas read 0 KB due allocator reuse. The 12-vehicle individually-placed candidate is searchable under the cap (12,288 states); 16+ independent-placement candidates blow past 20k states before completing exact search, and displayed car short side drops toward the M3 readability floor at 20–30 vehicles.

### Chosen per-tier budgets / ceilings (current exact on-device strategy)

- **Generator/validator reachable-state budgets:** tutorial 500, easy 3,000, medium 12,000, hard 40,000, expert 60,000.
- **Shipped vehicle counts (revised after playtest feedback) / exact-solver gate:** tutorial 4–9, easy 6–12, medium 16–18, hard 16–18. Vehicle count alone is not the gate: independent-placement quality gates keep 16–18-vehicle hard levels at 1,913–3,998 states (desktop cold solve <= ~985 ms), while 16–30 independent-placement scale-probe candidates exceed 20k states. Keep the reachable-state budget and geometry-quality gates as the hard constraint; these counts are content guidance, not a core/format hard limit (bitmask supports up to 62).
- **20–30 vehicle fallback / latency requirement:** with current exact solver, 16+ dense independent-placement candidates exceed 20k states quickly and full search/count is not viable under the 50 ms input budget. Supporting 20–30-vehicle hard/expert levels later requires worker-thread solving and/or offline precomputed losing-state/policy lookup tables; `next_winning_action` (Call Frank) then needs a packaged winning-action policy or on-device search, otherwise those levels must be excluded from hint packaging. No heuristic/guessing hint or doom path will be shipped. Medium/hard content is now 16–18 independent-placement buses; physical-device latency for early-doom on the ~2k–4k-state hard levels should be measured in the planned device pass (D-033/D-035 fallback applies if needed).

## 4. Vault and progression implementation notes

- Progression lives in `src/app/progression.gd` over the active pack + `SaveStore`: `solved`/`vaulted` clear progression past a level (derived unlock), main level list hides vaulted levels, Vault list shows them, winning from Vault marks solved and removes from Vault, solved levels cannot be vaulted, `next_after` skips vaulted levels.
- Active catalog `src/app/level_catalog.gd` reads manifests dynamically and chooses highest-priority present manifest (`free` priority 0; `paid` priority 10; free artifacts only ship free manifest). Pack manifests now list all 18 shipped levels.
- Level select/Vault screen `src/presentation/level_select_view.gd` is icon/number-only: level number, tier pips, solved check, lock, best-score number, bank-vault-door icon + count badge; Vault screen has back + vaulted cards; all-vaulted main path shows an empty state with Vault still reachable (UI tests cover).
- `src/presentation/app_root.gd/.tscn` is the new main scene: level select ↔ level screen ↔ Vault screen with shared SaveStore/catalog/progression. Win panel adds a Next Level button when a next non-vaulted level exists; level screen/fail overlay expose a Vault button; Vault animation (`UI.VAULTING`) plays a 0.55s suction/shrink/swirl into an opening vault door in the upper area and resets presentation state; timer stops immediately, no score/solved mark, input locked during animation. Vault is ignored during RESOLVING/AUTO_FINISHING and on solved levels.
- Tests: core `tests/run_tests.gd` now 5,373 checks (incl. progression/pipeline + individual-placement/auto-finish-delay/difficulty-floor assertions); UI `tests/run_ui_tests.gd` 6,067 checks (incl. level-select/NEXT/VAULT flows), passing.
- Emulator QA (paid debug APK on `medium_phone_36`): cold launch on main scene, level-select grid rendered (18 cards, locks, solved/best score persisted from prior save, tier pips, vault badge), opened level screen with Vault button, vaulted two levels via suction animation returning to select with 2 hidden cards and badge 2, opened Vault screen with both vaulted cards, no script errors after fixing synchronous navigation input-handling guard; free/paid debug APKs rebuilt (~27.65 MB each) and artifact scans pass; revised individually placed/longer levels are packaged in the final APKs (scanned clean/expected).

## 5. Outstanding / carry-forward

- Human playtests (fun, clarity without prose, pacing, tier tuning) and physical-phone QA remain outstanding (emulator only so far; user will test physical device after M4).
- Call Frank UI/quips/scoring remains Milestone 5 (`Solver.next_winning_action` already exists); final scoring formula/scoreVersion=2 remains M5; double-decker content usage and 20–30-vehicle fallback packaging remain gated on M5+ measurements.
- Release signing/AAB packaging resolved 2026-12-26 (D-054): signed free/paid AABs build and scan with the real Nextcloud release key; Play Console testing remains.
