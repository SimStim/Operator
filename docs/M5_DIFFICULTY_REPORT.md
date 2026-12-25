Godot Engine v4.8.stable.official.6b1d9928d - https://godotengine.org

# Milestone 5 — Level difficulty report

Active pack: `paid` (priority-selected); levels verified by exact solver (rulesVersion 2).

| # | id | tier | vehicles | colours | W | P | queues/pattern | angles | initial unblocked | depth | earliest all-unblocked | solutions | reachable | winning/losing first | forced | trap | losing | cold solve ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 1 | `tutorial-01` | tutorial | 8 | 2 | 3 | 4 | 1/[0] | 8 | 3 | 2 | 4 | 1050 | 127 | 3/0 | 21 | 0 | 0 | 33.60 |
| 2 | `tutorial-02` | tutorial | 8 | 3 | 4 | 4 | 2/[0, 1] | 8 | 2 | 5 | 4 | 10 | 27 | 2/0 | 17 | 0 | 0 | 5.05 |
| 3 | `tutorial-03` | tutorial | 9 | 3 | 4 | 4 | 2/[0, 1] | 9 | 4 | 2 | 5 | 1858 | 106 | 4/0 | 27 | 0 | 0 | 25.86 |
| 4 | `easy-01` | easy | 10 | 3 | 4 | 4 | 2/[0, 1] | 10 | 2 | 4 | 5 | 320 | 88 | 2/0 | 25 | 17 | 24 | 19.86 |
| 5 | `easy-02` | easy | 10 | 3 | 4 | 4 | 3/[0, 1, 2] | 9 | 4 | 5 | 5 | 664 | 159 | 4/0 | 48 | 13 | 20 | 37.19 |
| 6 | `easy-03` | easy | 11 | 3 | 5 | 5 | 2/[0, 1] | 11 | 2 | 4 | 5 | 1420 | 266 | 2/0 | 56 | 61 | 71 | 73.71 |
| 7 | `easy-04` | easy | 10 | 3 | 4 | 4 | 2/[0, 0, 1, 1] | 9 | 3 | 4 | 5 | 796 | 200 | 3/0 | 60 | 42 | 72 | 37.08 |
| 8 | `easy-05` | easy | 12 | 3 | 5 | 5 | 3/[0, 1, 2] | 12 | 4 | 5 | 6 | 11970 | 409 | 4/0 | 71 | 30 | 30 | 123.47 |
| 9 | `easy-06` | easy | 10 | 3 | 5 | 5 | 2/[0, 1] | 10 | 2 | 5 | 5 | 200 | 95 | 2/0 | 33 | 10 | 12 | 30.70 |
| 10 | `easy-07` | easy | 10 | 3 | 5 | 5 | 2/[0, 1] | 9 | 4 | 4 | 5 | 3460 | 476 | 4/0 | 138 | 71 | 101 | 257.64 |
| 11 | `easy-08` | easy | 10 | 3 | 6 | 5 | 2/[0, 1] | 10 | 4 | 3 | 5 | 1305 | 506 | 4/0 | 161 | 153 | 183 | 249.23 |
| 12 | `easy-09` | easy | 10 | 3 | 6 | 5 | 2/[0, 1] | 10 | 4 | 3 | 5 | 4068 | 479 | 4/0 | 63 | 60 | 60 | 600.21 |
| 13 | `easy-10` | easy | 10 | 3 | 6 | 6 | 2/[0, 1] | 10 | 4 | 4 | 5 | 891 | 1148 | 4/0 | 390 | 255 | 504 | 387.84 |
| 14 | `medium-01` | medium | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 16 | 4 | 9 | 10 | 1472 | 757 | 4/0 | 176 | 166 | 457 | 128.62 |
| 15 | `medium-02` | medium | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 7 | 9 | 9900 | 1590 | 3/1 | 116 | 194 | 1377 | 206.19 |
| 16 | `medium-03` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 17 | 3 | 11 | 11 | 1032 | 493 | 2/1 | 56 | 87 | 389 | 73.65 |
| 17 | `medium-04` | medium | 18 | 5 | 6 | 4 | 2/[0, 0, 1, 1] | 18 | 4 | 6 | 8 | 27300 | 1132 | 3/1 | 63 | 135 | 945 | 158.77 |
| 18 | `medium-05` | medium | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 6 | 9 | 118860 | 1179 | 4/0 | 338 | 280 | 345 | 276.65 |
| 19 | `hard-01` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 4 | 9 | 10 | 26388 | 2570 | 4/0 | 421 | 492 | 1730 | 388.71 |
| 20 | `hard-02` | hard | 18 | 5 | 6 | 4 | 3/[0, 1, 2] | 18 | 3 | 7 | 10 | 143572 | 1913 | 3/0 | 444 | 540 | 839 | 415.89 |
| 21 | `hard-03` | hard | 18 | 5 | 6 | 4 | 2/[0, 1] | 18 | 4 | 6 | 10 | 171472 | 3998 | 4/0 | 511 | 931 | 2813 | 786.62 |
| 22 | `hard-04` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 3 | 6 | 8 | 65430 | 3887 | 3/0 | 1008 | 1271 | 1662 | 952.12 |
| 23 | `hard-05` | hard | 16 | 5 | 6 | 4 | 2/[0, 1] | 16 | 4 | 5 | 8 | 61888 | 2643 | 4/0 | 717 | 808 | 1072 | 594.14 |

## Tier summary

| tier | levels | avg vehicles | avg/max reachable | reachable budget | solution range | avg forced | avg trap |
| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |
| tutorial | 3 | 8.3 | 87 / 127 | 500 | 10–1858 | 21.7 | 0.0 |
| easy | 10 | 10.3 | 383 / 1148 | 3000 | 200–11970 | 104.5 | 71.2 |
| medium | 5 | 17.6 | 1030 / 1590 | 12000 | 1032–118860 | 149.8 | 172.4 |
| hard | 5 | 17.2 | 3002 / 3998 | 40000 | 26388–171472 | 620.2 | 808.4 |

_Note: solution counts can inflate on repeated colour/vehicle choices; use reachable states, forced/trap counts, winning/losing first moves, layout metrics and playtest readability together._

## Milestone 5 curation notes

- Campaign: **23 verified levels** — 3 tutorial, 10 easy, 5 medium, 5 hard. `easy-06..10` introduce every frozen vehicle type (`minibus` 8, `coaster` 12, `long_bus` 16, `double_decker` 24) and a P=6 wide terminal (`easy-10`); all 23 levels retain individually placed arbitrary-angle poses, stored witnesses, hashes and exact proofs.
- Vehicle-type coverage: cars (original 18 levels), plus easy-06 minibus fleet, easy-07 coaster fleet, easy-08 long-bus fleet, easy-09 double-decker fleet, easy-10 mixed minibus/coaster/long-bus fleet with six platforms.
- Human playtests/fun curation remain outstanding; the 23-level set is the verified M5 campaign base, with expansion toward 50–100+ curated levels planned alongside physical playtests. 20–30-vehicle dense candidates remain gated on fallback packaging/measured latency.
- All timings are cold desktop headless runtimes from `tools/difficulty_report.gd`; on-device verification remains part of the physical-device QA pass.
