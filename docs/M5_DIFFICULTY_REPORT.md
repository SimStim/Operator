Godot Engine v4.8.stable.official.6b1d9928d - https://godotengine.org

> Post-M5 wrap-up note (2026-12-26): the campaign is now 25 verified levels (`level-0001..0025`), re-indexed and redistributed into 5 equal ARPG difficulty tiers (Common/Uncommon/Rare/Epic/Legendary, 5 each) by `baseScore` via `tools/index_levels.php`; the 23-level table below is the historical M5 report before that re-index and the two W10/W16 playtest additions.

# Milestone 5 — Level difficulty report

Active pack: `paid` (priority-selected); levels verified by exact solver (rulesVersion 2). Metrics/proofs regenerated after the post-M5 parallel sweep-cycle workflow (gameplay fields unchanged).

| # | id | tier | vehicles | colours | W | P | queues/pattern | angles | initial unblocked | depth | earliest all-unblocked | solutions | reachable | winning/losing first | forced | trap | losing | cold solve ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 1 | `tutorial-01` | tutorial | 8 | 2 | 3 | 4 | 1/[0] | 8 | 3 | 2 | 4 | 1050 | 127 | 3/0 | 21 | 0 | 0 | 31.55 |
| 2 | `tutorial-02` | tutorial | 8 | 3 | 4 | 4 | 2/[0, 1] | 8 | 2 | 5 | 4 | 10 | 24 | 2/0 | 14 | 0 | 0 | 5.18 |
| 3 | `tutorial-03` | tutorial | 9 | 3 | 4 | 4 | 2/[0, 1] | 9 | 4 | 2 | 5 | 1858 | 109 | 4/0 | 30 | 0 | 0 | 26.92 |
| 4 | `easy-01` | easy | 10 | 3 | 4 | 4 | 2/[0, 1] | 10 | 2 | 4 | 5 | 320 | 93 | 2/0 | 27 | 17 | 24 | 18.81 |
| 5 | `easy-02` | easy | 10 | 3 | 4 | 4 | 3/[0, 1, 2] | 9 | 4 | 5 | 5 | 664 | 160 | 4/0 | 44 | 13 | 20 | 40.38 |
| 6 | `easy-03` | easy | 11 | 3 | 5 | 5 | 2/[0, 1] | 11 | 2 | 4 | 5 | 1420 | 265 | 2/0 | 57 | 61 | 71 | 81.84 |
| 7 | `easy-04` | easy | 10 | 3 | 4 | 4 | 2/[0, 0, 1, 1] | 9 | 3 | 4 | 5 | 796 | 200 | 3/0 | 60 | 42 | 72 | 37.20 |
| 8 | `easy-05` | easy | 12 | 3 | 5 | 5 | 3/[0, 1, 2] | 12 | 4 | 5 | 6 | 11970 | 451 | 4/0 | 70 | 30 | 30 | 145.87 |
| 9 | `easy-06` | easy | 10 | 3 | 5 | 5 | 2/[0, 1] | 10 | 2 | 5 | 5 | 200 | 93 | 2/0 | 31 | 10 | 12 | 29.93 |
| 10 | `easy-07` | easy | 10 | 3 | 5 | 5 | 2/[0, 1] | 9 | 4 | 4 | 5 | 3460 | 494 | 4/0 | 138 | 71 | 101 | 218.16 |
| 11 | `easy-08` | easy | 10 | 3 | 6 | 5 | 2/[0, 1] | 10 | 4 | 3 | 5 | 1305 | 508 | 4/0 | 162 | 153 | 183 | 203.85 |
| 12 | `easy-09` | easy | 10 | 3 | 6 | 5 | 2/[0, 1] | 10 | 4 | 3 | 5 | 4068 | 476 | 4/0 | 64 | 60 | 60 | 450.18 |
| 13 | `easy-10` | easy | 10 | 3 | 6 | 6 | 2/[0, 1] | 10 | 4 | 4 | 5 | 891 | 1147 | 4/0 | 390 | 255 | 504 | 387.84 |
| 14 | `medium-01` | medium | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 16 | 4 | 9 | 10 | 1472 | 925 | 4/0 | 228 | 211 | 514 | 192.46 |
| 15 | `medium-02` | medium | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 7 | 9 | 9900 | 1797 | 3/1 | 146 | 244 | 1535 | 275.55 |
| 16 | `medium-03` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 17 | 3 | 11 | 11 | 1032 | 428 | 2/1 | 55 | 81 | 329 | 66.31 |
| 17 | `medium-04` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 18 | 4 | 6 | 8 | 27300 | 970 | 3/1 | 63 | 114 | 804 | 141.63 |
| 18 | `medium-05` | medium | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 6 | 9 | 118860 | 1268 | 4/0 | 321 | 331 | 409 | 361.38 |
| 19 | `hard-01` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 4 | 9 | 10 | 26388 | 2828 | 4/0 | 460 | 556 | 1888 | 517.87 |
| 20 | `hard-02` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 3 | 7 | 10 | 143572 | 1694 | 3/0 | 395 | 463 | 727 | 465.58 |
| 21 | `hard-03` | hard | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 6 | 10 | 171472 | 4464 | 4/0 | 580 | 1100 | 3077 | 1035.56 |
| 22 | `hard-04` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 3 | 6 | 8 | 65430 | 4795 | 3/0 | 1266 | 1591 | 2071 | 1399.36 |
| 23 | `hard-05` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 5 | 8 | 61888 | 2664 | 4/0 | 735 | 765 | 1062 | 722.95 |

## Tier summary

| tier | levels | avg vehicles | avg/max reachable | reachable budget | solution range | avg forced | avg trap |
| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |
| tutorial | 3 | 8.3 | 87 / 127 | 500 | 10–1858 | 21.7 | 0.0 |
| easy | 10 | 10.3 | 389 / 1147 | 3000 | 200–11970 | 104.3 | 71.2 |
| medium | 5 | 17.6 | 1078 / 1797 | 12000 | 1032–118860 | 162.6 | 196.2 |
| hard | 5 | 17.2 | 3289 / 4795 | 40000 | 26388–171472 | 687.2 | 895.0 |

_Note: solution counts can inflate on repeated colour/vehicle choices; use reachable states, forced/trap counts, winning/losing first moves, layout metrics and playtest readability together._

## Milestone 5 curation notes

- Campaign: **23 verified levels** — 3 tutorial, 10 easy, 5 medium, 5 hard. `easy-06..10` introduce every frozen vehicle type (`minibus` 8, `coaster` 12, `long_bus` 16, `double_decker` 24) and a P=6 wide terminal (`easy-10`); all 23 levels retain individually placed arbitrary-angle poses, stored witnesses, hashes and exact proofs.
- Vehicle-type coverage: cars (original 18 levels), plus easy-06 minibus fleet, easy-07 coaster fleet, easy-08 long-bus fleet, easy-09 double-decker fleet, easy-10 mixed minibus/coaster/long-bus fleet with six platforms.
- Human playtests/fun curation remain outstanding; the 23-level set is the verified M5 campaign base, with expansion toward 50–100+ curated levels planned alongside physical playtests. 20–30-vehicle dense candidates remain gated on fallback packaging/measured latency.
- All timings are cold desktop headless runtimes from `tools/difficulty_report.gd`; on-device verification remains part of the physical-device QA pass.
