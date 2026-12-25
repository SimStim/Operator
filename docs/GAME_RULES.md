# Operator — Game Rules v1

**Status:** frozen for the first prototype (`rulesVersion = 1`).

These rules are the single source of truth for the game, the solver, the level validator and the level generator. Any change to a rule requires a new `rulesVersion` and a full re-solve and re-verification of every level. The implementation must not contain a second, informal copy of these rules.

---

## 1. Terminology

| Term | Meaning |
| --- | --- |
| **Tourist** | A single waiting passenger with exactly one colour. |
| **Colour** | A logical destination/colour identifier. Colours are data, not hard-coded art. |
| **Queue** | A vertical column of tourists at the top of the screen. Front/next tourist first. |
| **Feed stream** | The merged, deterministic sequence of tourists produced by the queues and the level's feed pattern. |
| **Waiting slot** | One place in the horizontal waiting row. Each slot holds zero or one tourist. |
| **Waiting row** | All waiting slots of the level, in visual left-to-right order. Position has no gameplay effect. |
| **Vehicle (bus)** | A car, minibus, coaster, school bus, etc. with one colour and a seat capacity. |
| **Garage** | The Rush Hour-style area at the bottom holding all not-yet-dispatched vehicles. |
| **Exit-only** | Garage vehicles can only leave to parking; they cannot be moved inside the garage or returned to it. |
| **Blocker** | A vehicle that must leave the garage before another vehicle's exit path is clear. |
| **Unblocked** | A garage vehicle with no remaining blockers. |
| **Parking bay** | One space in the parking area. It can hold one parked vehicle of any size. |
| **Parked vehicle** | A dispatched vehicle that has not yet filled. |
| **Departed vehicle** | A full vehicle that has permanently left the game. |
| **Dispatch** | The player's only action: sending one unblocked vehicle from the garage to a free parking bay. |
| **Cascade** | The complete automatic boarding/refill/departure resolution triggered by a dispatch. |
| **Remaining seats** | `capacity - onboard` for a parked vehicle. |

---

## 2. Level setup

A level defines:

- `W` waiting slots (`W >= 1`).
- `P` parking bays. Content targets the band 4–7; the exact value is level data.
- One or more queues and a cyclic `feedPattern` of queue indices.
- One or more vehicle definitions, each with a colour, capacity, garage identity, and blocker list.
- A palette mapping logical colour IDs to display colours.

Before the first move, the game builds the feed stream and fills the board:

1. The **feed stream** is built by repeatedly drawing the next tourist according to `feedPattern` and the queues. The stream contains every tourist exactly once and has length `N`.
2. The first `W` feed tourists fill the waiting slots. Slots are filled left-to-right; this placement is visual only.
3. All vehicles start in the garage. The parking area starts empty.
4. No vehicle has boarded anyone yet.
5. The timer is armed but does not run.

### 2.1 Feed stream construction

- `feedPattern` is a non-empty cyclic list of **preferred** queue indices.
- Maintain a pattern cursor starting at the first pattern entry. For each draw:
  1. Read the preferred queue index at the pattern cursor and advance the pattern cursor by one (cyclically).
  2. If the preferred queue is non-empty, take its front tourist.
  3. Otherwise scan the queues in index order starting at the preferred index, wrapping around (`preferred, preferred+1, ..., Q-1, 0, ...`), and take the front tourist from the first non-empty queue.
  4. If every queue is empty, the feed is exhausted.
  5. Record the supplying queue and append the tourist to the feed.
- The same process supplies the initial waiting row and every later refill.
- `feedPattern = [0]` drains queue 0, then queue 1, then queue 2, and so on.
- `feedPattern = [0, 1]` alternates queues while both are non-empty; once one is empty, the remaining queue supplies the feed.
- `feedPattern = [0, 0, 1, 1]` feeds two from queue 0, two from queue 1, and so on, with the same empty-queue fallback.
- The engine must support any number of queues (`Q >= 1`) and any non-empty pattern with entries in `0..Q-1`.

### 2.2 Setup invariants

Every valid level must satisfy all of the following:

- `sum(all vehicle capacities) == N`.
- For every colour `c`: `sum(capacity of vehicles of colour c) == count(tourists of colour c in the feed)`.
- Every tourist colour has at least one vehicle of that colour, and every vehicle colour has at least one tourist.
- `W <= N`; every vehicle capacity is a positive integer.
- Blockers are existing vehicle IDs, no vehicle lists itself as a blocker, and the blocker graph is acyclic (see section 7).
- Every vehicle can eventually become unblocked; no closed blocker cycle exists.
- There is at least one winning dispatch sequence. This is proven offline and checked by the validator.

---

## 3. The player action: dispatch

The player may dispatch a garage vehicle if and only if:

1. The vehicle is **unblocked** (none of its blockers remain in the garage), and
2. At least one parking bay is free.

A legal dispatch does the following:

1. The vehicle leaves the garage.
2. It occupies any free bay; bays are interchangeable. Visually a free bay is selected deterministically (for example, leftmost free bay).
3. It becomes the newest parked vehicle and starts with zero tourists onboard.
4. The boarding cascade (section 4) runs to completion.
5. The outcome (section 6) is evaluated.

A blocked vehicle or a dispatch when parking is full is not a legal action and does nothing. It does not start the timer.

The first legal dispatch starts the level timer. The timer runs until the level reaches a terminal outcome (win, deadlock loss or early doom loss).

There is no separate "load" or "unload" action, no recall, no undo and no hint action.

---

## 4. Boarding cascade

All boarding is automatic. After the dispatched vehicle has been added to parking as the newest parked vehicle, repeat the following loop until no parked vehicle can board:

1. **Build the eligible set:** all parked vehicles that
   - have at least one free seat (`onboard < capacity`), and
   - have at least one tourist of their colour in the waiting row.
2. If the eligible set is empty, stop the cascade.
3. **Choose exactly one vehicle:** pick the eligible vehicle with the **fewest remaining seats** (`capacity - onboard`).
   - If several eligible vehicles have the same number of remaining seats, pick the **oldest parked** vehicle (the one dispatched earliest).
   - Dispatch order is total, so this choice is always unique.
4. **Board one tourist:** remove one waiting tourist of the chosen vehicle's colour from the waiting row and increment the vehicle's `onboard` count by one. If multiple matching tourists wait, the visually leftmost matching slot is used; this affects animation only.
5. **Refill immediately:** if the feed stream has a next tourist, place it into the slot just vacated. Otherwise the slot stays empty.
6. **Departure check:** if the vehicle is now full (`onboard == capacity`), it departs immediately and permanently, its parking bay becomes free, and it is removed from the parked set. Its arrival order is removed with it.
7. Return to step 1 and re-evaluate the eligible set from scratch.

The newly dispatched vehicle has no special batch shortcut. It participates in the same rule as every other parked vehicle. A vehicle that is not full when the cascade ends stays parked indefinitely until later refills allow it to board again.

### 4.1 Consequences

- A single dispatch can trigger a chain reaction of multiple boardings, refills and departures.
- A refill can immediately trigger another boarding in the same cascade, including by a vehicle that was already parked.
- A vehicle with fewest remaining seats can pre-empt an older vehicle with more remaining seats. This is intentional: the rule supports the player by finishing the vehicle closest to departure.
- A vehicle may fill and leave while other waiting tourists of its colour remain; another vehicle must serve them.
- Waiting a long time does not make a parked vehicle leave. Only filling every seat makes it leave.
- Parking a second vehicle of a colour while an earlier one still waits is legal; the priority rule handles it deterministically.
- Empty waiting slots can exist only after the feed stream is exhausted.
- The cascade is strictly sequential. The player cannot dispatch another vehicle while it is resolving or animating.

### 4.2 Example: priority and cascade

Suppose parked vehicle A (blue, 4 seats, 3 onboard, 1 remaining seat) and parked vehicle B (blue, 12 seats, 9 onboard, 3 remaining seats) are both eligible, and a blue tourist is waiting. A boards the tourist, because 1 remaining seat is fewer than 3, even if B arrived later. If both had the same remaining seats, the older vehicle would board.

Suppose a red vehicle arrives, boards a red tourist, and the refill is blue. A waiting blue vehicle with a free seat then becomes eligible and boards that blue tourist during the same cascade. If it fills, it departs and frees its bay immediately; the cascade continues.

### 4.3 Sequential resolution and animation

The rules engine resolves the entire dispatch in one deterministic step and produces an ordered event list. Presentation then replays those events as short animations.

- Input is locked from the moment a legal dispatch is accepted until all animations for that dispatch have finished.
- Animation duration and frame rate never influence the game state.
- The player cannot add a vehicle to parking while a cascade is playing out.
- Because no new player action can interleave with a cascade, the only ordering decisions are the explicit priority rule in section 4 and the fixed resolution order above.

---

## 5. Waiting row and queue presentation

- Each waiting slot contains zero or one tourist.
- A tourist may wait in any slot; slot position does not affect matching or boarding.
- When a slot is emptied by boarding, it is refilled immediately from the feed stream.
- Vertical queues display the not-yet-drawn feed tourists grouped by their source queue. The front tourist of each queue is nearest the waiting row. When a tourist is drawn, that queue visually shifts toward the waiting row and deeper tourists are revealed.
- There is no separate "hidden queue" mechanic. The feed stream is fixed; the top of the queues simply limits what the player can see ahead.
- The HUD never shows exact tourist counts, seat counts, queue lengths or bus counts. Levels never contain decoy vehicles.

---

## 6. Outcomes

After the cascade ends, exactly one of the following outcomes is applied.

### 6.1 Win

**Win:** all vehicles have departed.

Because per-colour vehicle capacity equals per-colour tourist count, this is equivalent to the whole board being empty: waiting row empty, queue feed exhausted, parking empty, garage empty.

### 6.2 Immediate deadlock loss

**Immediate deadlock loss:** the level is not won and no legal dispatch exists.

A legal dispatch exists if and only if the garage has an unblocked vehicle and at least one parking bay is free. Therefore immediate deadlock occurs when:

- parking is full at rest, or
- no unblocked vehicle remains in the garage (including the case where the garage is empty but unfinished vehicles are still parked).

At the end of a cascade, no parked vehicle is eligible to board. If parking is full at that point, no waiting tourist can board any parked vehicle. This is the primary deadlock case described in the game concept.

### 6.3 Early doom loss

**Early doom loss:** the level is not won, legal dispatches still exist, but the exact solver determines that the current state has no winning continuation.

- Early doom is evaluated after every cascade, before accepting the next player input.
- It is declared only when the exact solver returns "not winnable" for the current state. Heuristics, depth limits and "looks stuck" guesses are forbidden for this decision.
- The solver uses the real feed stream, including tourists not yet visible to the player.
- The engine and solver share the same rules implementation, so the result is exact for the level's `rulesVersion`.
- A doomed state ends the run immediately with a "No way to finish" message and a Restart action.

### 6.4 Outcomes and scoring

- Only a win can produce a score.
- A failed run (deadlock or early doom) produces no score and stops the timer.
- The timer does not stop when the player merely pauses to think.

---

## 7. Garage and blocker invariants

- The garage is **exit-only**. A vehicle can only be dispatched to a free parking bay. It cannot move within the garage, move back to the garage, or be removed other than by dispatching it.
- Every garage vehicle has a fixed set of blockers. It is unblocked if and only if none of its blockers are still in the garage.
- Parked and departed vehicles never block garage vehicles.
- The blocker relation is static for the level and must be a directed acyclic graph (DAG). A cycle is invalid level data and must be rejected before play.
- **Unblocked invariant:** in every reachable state with a non-empty garage, at least one garage vehicle is unblocked. A DAG guarantees this for every subset of remaining vehicles: every non-empty subset has a vehicle with no blockers inside the subset.
- Level validation must also verify that blockers are visually consistent with the garage layout. A debug overlay should display each vehicle's exit path and blockers.
- The invariant applies at every point in play, including after all earlier vehicles have departed. A configuration where the last two vehicles mutually block each other is invalid and must never ship.

---

## 8. Timer, restart and lifecycle

### 8.1 Timer

- Starts on the first legal dispatch (not on level load, setup animations or invalid taps).
- Stops on win, immediate deadlock loss or early doom loss.
- Pauses while the app is backgrounded and while the back-button confirmation modal is open.
- Is never displayed as a countdown or running clock during play. Elapsed time may be shown on the result screen.
- The final score's time component is bounded and secondary (see section 9).

### 8.2 Restart

- Restart is unlimited and free.
- It rebuilds the exact initial state from the immutable level definition, resets the timer and clears all outcomes and animations.
- Restart does not skip or alter any rule.
- Restart resets the run's timer; no partial run is saved.

### 8.3 Leaving a level and process death

- There is no mid-level save. No progress inside an unfinished level is persisted.
- Android back button during a level opens a confirmation modal that warns the current run will be forfeited. Confirming returns to the level-select/main screen with no score; cancelling resumes the run.
- If the app goes to the background and the operating system keeps the process alive, returning resumes the in-memory run with the timer paused. If the process is killed, the unfinished run is lost.
- After a win or loss, the outcome panel is modal; the run cannot be continued.

---

## 9. Scoring contract

The exact formula is deliberately tuned later, but the contract is fixed now:

- A level's **base score** depends on its pre-calculated difficulty and the amount of content served (number of tourists / vehicles as designed). Base score is fixed per level version.
- Completion speed contributes a bounded multiplier of **5–20%** on top of the base. Slow completion never reduces the score below the base.
- Failed runs score nothing.
- The result screen shows the score breakdown (base, time multiplier, total).
- Only the final score and identifying/version metadata are saved locally:
  - `levelId`
  - `score`
  - `rulesVersion`
  - `scoreVersion`
- Individual scoring factors do not need to be persisted.
- Per-level best score and solved status are saved locally; online sync is a later, offline-first enhancement.

---

## 10. Explicitly out of scope for v1

The following are intentionally not part of rules version 1:

- Undo, hints, cheats, boosters, extra "special delivery" vehicles or any paid solution.
- Recall or early departure of a parked vehicle.
- Mid-level save/resume.
- Online leaderboards, accounts, cloud sync or any network requirement.
- Ads, purchases or monetisation of any kind.
- Colour-blind icon overlays, alternate palettes and other accessibility themes. (Logical colour IDs and palette data are kept separate from day one so these can be added later.)
- Cosmetic tourist facial expressions and annoyance animations.
- Landscape orientation, tablet-specific layouts or non-Android platforms.

---

## 11. Level validation checklist

A level is accepted into the game only if all checks pass under `rulesVersion`:

- [ ] Schema is valid and IDs are unique.
- [ ] `sum(capacity) == total tourists`.
- [ ] Per-colour vehicle capacity equals per-colour tourist count.
- [ ] Every colour used by tourists and vehicles is in the palette and is used on both sides.
- [ ] All capacities are positive integers.
- [ ] Blocker graph is acyclic and every vehicle can become unblocked.
- [ ] At least one unblocked vehicle exists in the initial state.
- [ ] `W >= 1`, `P >= 1`, and the configured parameter bounds for the level's tier are respected.
- [ ] Feed stream consumes every queue exactly once.
- [ ] At least one winning solution exists; the stored witness replays to a win through the exact game rules.
- [ ] The solver's stored solution count and difficulty metrics match a fresh computation.
- [ ] The level's `rulesVersion` and `contentHash` match the current solver and engine.
