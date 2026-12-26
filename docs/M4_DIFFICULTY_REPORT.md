# Milestone 4 — Level difficulty report

> Historical M4 18-level record; see [M5_DIFFICULTY_REPORT.md](M5_DIFFICULTY_REPORT.md) for the M5/post-M5 campaign (now 25 levels after re-index; see M5_MEASUREMENTS.md) (M5 adds easy-06..10 with all frozen vehicle types).

Active pack: `paid` (priority-selected); levels verified by exact solver (rulesVersion 2).

| # | id | tier | vehicles | colours | W | P | queues/pattern | angles | initial unblocked | depth | earliest all-unblocked | solutions | reachable | winning/losing first | forced | trap | losing | cold solve ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 1 | `tutorial-01` | tutorial | 8 | 2 | 3 | 4 | 1/[0] | 8 | 3 | 2 | 4 | 1050 | 127 | 3/0 | 21 | 0 | 0 | 31.90 |
| 2 | `tutorial-02` | tutorial | 8 | 3 | 4 | 4 | 2/[0, 1] | 8 | 2 | 5 | 4 | 10 | 27 | 2/0 | 17 | 0 | 0 | 6.55 |
| 3 | `tutorial-03` | tutorial | 9 | 3 | 4 | 4 | 2/[0, 1] | 9 | 4 | 2 | 5 | 1858 | 106 | 4/0 | 27 | 0 | 0 | 25.65 |
| 4 | `easy-01` | easy | 10 | 3 | 4 | 4 | 2/[0, 1] | 10 | 2 | 4 | 5 | 320 | 88 | 2/0 | 25 | 17 | 24 | 17.48 |
| 5 | `easy-02` | easy | 10 | 3 | 4 | 4 | 3/[0, 1, 2] | 9 | 4 | 5 | 5 | 664 | 159 | 4/0 | 48 | 13 | 20 | 38.84 |
| 6 | `easy-03` | easy | 11 | 3 | 5 | 5 | 2/[0, 1] | 11 | 2 | 4 | 5 | 1420 | 266 | 2/0 | 56 | 61 | 71 | 75.10 |
| 7 | `easy-04` | easy | 10 | 3 | 4 | 4 | 2/[0, 0, 1, 1] | 9 | 3 | 4 | 5 | 796 | 200 | 3/0 | 60 | 42 | 72 | 40.32 |
| 8 | `easy-05` | easy | 12 | 3 | 5 | 5 | 3/[0, 1, 2] | 12 | 4 | 5 | 6 | 11970 | 409 | 4/0 | 71 | 30 | 30 | 125.11 |
| 9 | `medium-01` | medium | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 16 | 4 | 9 | 10 | 1472 | 757 | 4/0 | 176 | 166 | 457 | 133.64 |
| 10 | `medium-02` | medium | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 7 | 9 | 9900 | 1590 | 3/1 | 116 | 194 | 1377 | 213.78 |
| 11 | `medium-03` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 17 | 3 | 11 | 11 | 1032 | 493 | 2/1 | 56 | 87 | 389 | 74.45 |
| 12 | `medium-04` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 18 | 4 | 6 | 8 | 27300 | 1132 | 3/1 | 63 | 135 | 945 | 157.97 |
| 13 | `medium-05` | medium | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 6 | 9 | 118860 | 1179 | 4/0 | 338 | 280 | 345 | 274.75 |
| 14 | `hard-01` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 4 | 9 | 10 | 26388 | 2570 | 4/0 | 421 | 492 | 1730 | 394.67 |
| 15 | `hard-02` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 3 | 7 | 10 | 143572 | 1913 | 3/0 | 444 | 540 | 839 | 410.02 |
| 16 | `hard-03` | hard | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 6 | 10 | 171472 | 3998 | 4/0 | 511 | 931 | 2813 | 778.79 |
| 17 | `hard-04` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 3 | 6 | 8 | 65430 | 3887 | 3/0 | 1008 | 1271 | 1662 | 973.04 |
| 18 | `hard-05` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 5 | 8 | 61888 | 2643 | 4/0 | 717 | 808 | 1072 | 604.16 |

## Tier summary

| tier | levels | avg vehicles | avg/max reachable | reachable budget | solution range | avg forced | avg trap |
| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |
| tutorial | 3 | 8.3 | 87 / 127 | 500 | 10–1858 | 21.7 | 0.0 |
| easy | 5 | 10.6 | 224 / 409 | 3000 | 320–11970 | 52.0 | 32.6 |
| medium | 5 | 17.6 | 1030 / 1590 | 12000 | 1032–118860 | 149.8 | 172.4 |
| hard | 5 | 17.2 | 3002 / 3998 | 40000 | 26388–171472 | 620.2 | 808.4 |

_Note: solution counts can inflate on repeated colour/vehicle choices; use reachable states, forced/trap counts, winning/losing first moves, layout metrics and playtest readability together._

## Curation and pacing review (metrics + static review)

- **Campaign shape:** 18 levels: 3 tutorial, 5 easy, 5 medium, 5 hard (the old M2 laned prototype levels were removed in M4 finalization). Tutorials are independently identified by `losingStates == 0` / zero failure moves, not by a quota; three tutorials is below the 20% rarity-bucket threshold.
- **Individual placement only (no lanes):** all 18 levels use `LayoutGenerator` — every vehicle gets its own independent random `(x, y, angle)` placement inside the garage, with bounds/non-overlap/peeling checked by the core oriented geometry. No lane grouping or lane geometry exists in the generator or campaign specs. New levels have 8–18 distinct facing angles (nearly one per bus; see `angles`), and blockers arise naturally between arbitrarily placed buses, including cross-chain blockers.
- **Tutorials/easy:** tutorials use 8–9 cars (32–36 tourists), W3–4, P4, 8–9 distinct angles, `losingStates = 0`, `trapStates = 0` (no hidden traps). Easy uses 10–12 cars (40–48 tourists), W4–5, P4–5, 9–12 angles, modest trap/losing counts and high winning-path counts.
- **Medium (5 levels):** all use 16–18 buses, 5 colours, W6, P4, 64–72 tourists, 16–18 distinct angles; tier averages: reachable 1030 (max 1590), forced 149.8, trap 172.4, losing states 345–1377 (and two medium levels have a losing initial move).
- **Hard (5 levels):** all use 16–18 buses, 5 colours, W6, P4, 64–72 tourists, 16–18 distinct angles; tier averages: reachable 3002 (max 3998), forced 620.2, trap 808.4, losing states 839–2813.
- **Auto-finish delay:** `minDispatchesBeforeAllUnblocked` lower bound (N − maximum independent set of the blocker graph): 4–5 tutorial, 5–6 easy, 8–11 medium, 8–10 hard. Non-tutorial levels cannot auto-play after only 2–4 clicks.
- **Capacity/W/P data:** frozen car capacity 4 is used for all 252 current shipped vehicles (larger types remain frozen/available for M5 content; double-decker still candidate pending readability playtests). W=6 and P=4 drive most medium/hard parking pressure; tutorials/easy use W3–5, P4–5. All remain inside frozen bands W 2–7 / P 4–7; two-row parking applies.
- **Budget/latency:** all 18 levels pass witnesses/hashes/recursive validation and tier budgets; highest reachable state count is 3998 (`hard-03`, 18 buses), cold desktop exact solve is <= ~985 ms for the largest hard level (medium levels ~75–290 ms). On-device early-doom latency for the new hard levels still needs measurement on the physical-device pass; if needed, M5 can add worker-thread/precomputed packaging (D-033/D-035) without changing rules.
- **Scoring/difficulty naming:** finalized `scoreVersion = 2` scoring uses `baseScore = 1000 + round(1000 * losingStates / max(1, winningStates))`; future level-set finalization will sort non-tutorial levels by baseScore into common/uncommon/rare/epic/legendary buckets with a generated index (see plan §9.2/§14). Current `tier` labels are provisional authoring/budget labels pending that index pass.
- **Human playtest status:** metrics/static review complete; human playtests for fun/frustration, phone readability and tutorial comprehension without prose remain pending (user physical-device pass planned after M4).
