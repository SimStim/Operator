# Operator — Game Rules v2

**Status:** frozen (`rulesVersion = 2`). Revision 2026-12-25 changes the garage geometry from cardinal grid corridors to oriented footprints at arbitrary angles 0–359° with a single forward exit corridor per bus; the garage is a separate camera-viewport location from the tourist waiting/parking area. Boarding priority, feed, outcomes, auto-finish, loss handling, Vault/Frank meta features and scoring contract are unchanged from rules v1. Both prototype levels were re-solved and re-verified for v2 (they were later removed from shipping in M4 finalization); schemaVersion is 2. Milestone 3 (2026-12-25) froze the format/capacity table/content bands without changing gameplay rules; Milestone 4 (2026-12-25) added the campaign pipeline, level select/progression and Vault UI/save flow; Milestone 5 (2026-12-25) implemented final `scoreVersion = 2` scoring, the interactive “Better Call Frank” queue billboard + bunny-Frank quips/highlight and presentation-only visual changes (top-down directional bus art without chevrons/unblocked markers, CRT garage feed, single-row 45° angled bus terminal, procedural audio, demo mode). Post-M5 workflow overhaul (2026-12-25): boarding is resolved as parallel-friendly waiting-slot sweep cycles (see §4), all presentation triggers are non-blocking/concurrent with arrival-triggered boarding evaluation, shared single-occupancy lane with approach priority, dynamic FIFO bay reassignment, and steady-idle-triggered auto-resolution (see §6.2); fundamental colour/seat/outcome rules, priority tie-break, Vault/Frank/scoring rules and `rulesVersion = 2` are unchanged, and all level solver proofs/metrics were regenerated for the new transition order. Post-M5 wrap-up (2026-12-26): content expanded/re-indexed to 25 verified levels (`level-0001..0025`) distributed evenly across ARPG difficulty tiers Common/Uncommon/Rare/Epic/Legendary (5 each, per-tier first level always unlocked); waiting-slot content bound raised to W 2–30 with two-row presentation above 14 (campaign template specs now sample overlapping per-tier waiting-slot ranges across 10–30); queue columns extend full panel height behind the billboard with 44px tokens; lane height targets widest bus +25% with unchanged platform zone and compact waiting row; UI/navigation/scoring-card/docs updates (tier explorer paging/colored cards, visible non-selectable vaulted cards, persistent vault badge, direct Vault/Levels/Back when no active run timer, board vault auto-loads next level, About/Godot icon/license, modal backdrop close, loading transition, word-labelled score rows, slower tourist flights/faster buses, 3× auto-resolution animation speed); core rules/`rulesVersion = 2` unchanged. Existing levels were renumbered/re-tiered with solver proofs/hashes regenerated (two new playtest levels with W10 and W16 added). Post-M5 polish/session wrap-up (2026-12-26): boarding cycles now run explicit phases (waiting-slot sweep boards and empties slots; full buses depart; separate refill sweep fills vacant slots from the feed) with identical final states and unchanged `rulesVersion = 2`; presentation replays cycles in phase order with sequential refill flights + queue slide animations (refill 50% faster). Auto-play now starts after 15s idle on any view unless a run timer is active, and board/restart taps during demo convert it into a normal playable level (resetting to initial state); Vault, settings/theme, fonts (Comfortaa/EB Garamond), Light/Dark themes with System default, fail modal text/restart, borderless waiting slots, and final CRT/terminal background assets were added as documented below.

These rules are the single source of truth for the game, the solver, the level validator and the level generator. Any change to a rule after implementation starts requires a new `rulesVersion` and a full re-solve and re-verification of every level. The implementation must not contain a second, informal copy of these rules.

---

## 1. Terminology

| Term | Meaning |
| --- | --- |
| **Tourist** | A single waiting passenger with exactly one colour. |
| **Colour** | A logical destination/colour identifier. Colours are theme-independent data; active themes map them to display colours and symbols. |
| **Queue** | A vertical column of tourists at the top of the screen. Front/next tourist first. |
| **Feed stream** | The merged, deterministic sequence of tourists produced by the queues and the level's feed pattern. |
| **Waiting slot** | One place in the horizontal waiting row. Each slot holds zero or one tourist. |
| **Waiting row** | All waiting slots of the level, in visual left-to-right order. Position has no gameplay effect. |
| **Vehicle (bus)** | A car, minibus, coaster, long bus, double-decker, etc. with one colour and a seat capacity. |
| **Garage** | The Rush Hour-style area at the bottom holding all not-yet-dispatched vehicles. |
| **Facing angle** | A vehicle's orientation in the garage, an integer 0–359° (level format defines 0° = screen right/east and clockwise positive). |
| **Footprint** | The vehicle's oriented rectangle (length along facing, width across), positioned at its garage pose. Buses can only move forward along their facing angle (and back after a bump). |
| **Exit corridor** | The straight swept path of a vehicle's oriented footprint from its garage pose forward along its facing angle to the boundary of the garage viewport. Each vehicle has exactly one forward corridor. |
| **Exit-only** | Garage vehicles can only leave forward to parking; they cannot be steered, moved sideways inside the garage or returned to it. |
| **Blocker** | A remaining garage vehicle whose oriented footprint intersects another vehicle's forward swept corridor, making that corridor impassable. Arbitrarily many blockers may lie in one corridor. |
| **Unblocked** | A garage vehicle whose forward corridor contains no remaining blocker. |
| **Parking bay** | One space in the parking area. It can hold one parked vehicle of any size. |
| **Parked vehicle** | A dispatched vehicle that has not yet filled. |
| **Departed vehicle** | A full vehicle that has permanently left the game. |
| **Dispatch** | The player's only action: sending one unblocked vehicle from the garage to a free parking bay. |
| **Cascade** | The complete automatic boarding/refill/departure resolution triggered by a dispatch. |
| **Remaining seats** | `capacity - onboard` for a parked vehicle. |
| **Auto-finish** | A shortcut triggered when every remaining move is guaranteed to win: all remaining garage vehicles are unblocked and fit in free parking bays. The game sends them all itself. |

---

## 2. Level setup

A level defines:

- `W` waiting slots (`W >= 1`).
- `P` parking bays. Content targets the band 4–7; the exact value is level data.
- One or more queues and a cyclic `feedPattern` of queue indices.
- One or more vehicle definitions, each with a colour, capacity, oriented garage footprint/pose and facing angle (which determines its forward exit corridor).
- A theme/palette mapping logical colour IDs to display colours and symbols. Themes do not affect rules.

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
- Every vehicle has an oriented footprint and facing angle; its single forward exit corridor is the sweep of that footprint along its facing angle to the garage boundary. `exitPaths` lists every other vehicle whose footprint intersects that corridor. Referenced IDs exist and contain no duplicates or self-references.
- **Peeling invariant:** repeatedly removing unblocked vehicles (those with a clear forward corridor) must eventually remove every vehicle. Equivalently, every non-empty subset of garage vehicles contains at least one unblocked vehicle (see section 7).
- `exitPaths` and the oriented garage geometry agree: footprints lie inside the garage rectangle and do not overlap or touch, and every forward corridor produces exactly its listed blockers.
- There is at least one winning dispatch sequence. This is proven offline and checked by the validator.
- The **initial state does not already satisfy the auto-finish condition** (section 6.2). Levels must require at least one real player decision.

---

## 3. The player action: dispatch

The player may dispatch a garage vehicle if and only if:

1. The vehicle is **unblocked** (its forward exit corridor has no remaining blockers), and
2. At least one parking bay is free.

A legal dispatch does the following:

1. The vehicle leaves the garage along its clear forward corridor, driving straight ahead at its facing angle out of the garage camera viewport. The garage is a separate location/viewport from the tourist waiting and parking area; there is no fixed exit gate or target spot in the garage. The route after leaving the camera view is not shown; the vehicle reappears in orderly fashion in the parking area (presentation uses a fixed side, e.g. entering from the right, then parking neatly).
2. It occupies any free bay; bays are interchangeable. Visually a free bay is selected deterministically; presentation prefers the core-assigned bay if it is vacant right now, otherwise it prefers any visually vacant platform bay over waiting for an occupied bay to be vacated. If no bay is currently vacant, the approaching bus waits without a locked bay; whenever any platform becomes vacant, waiting approaches are re-evaluated FIFO and the first bus in line is assigned that newly vacant slot.
3. It becomes the newest parked vehicle and starts with zero tourists onboard.
4. The boarding cascade (section 4) runs to completion.
5. The next state/outcome (section 6) is evaluated.

A blocked vehicle or a dispatch when parking is full is not a legal action and does not change game state or start the timer. It still produces short presentation-only feedback (section 4.4).

The first legal dispatch starts the level timer. The timer runs until the level reaches a terminal outcome (win, auto-finish trigger, immediate deadlock loss or early doom loss).

There is no separate core "load", "unload", recall or undo action. The optional Frank hint meta feature (section 12) does not change this: it only highlights a legal garage vehicle for the player to tap; it never dispatches or auto-plays.

---

## 4. Boarding cascade

All boarding is automatic. After the dispatched vehicle has been added to parking as the newest parked vehicle, repeat the following parallel-friendly sweep cycles until a cycle boards nobody:

1. **Waiting-slot sweep:** sweep the waiting slots left-to-right. For each slot whose tourist colour matches a parked vehicle with at least one free seat (`onboard < capacity`):
   - pick that vehicle deterministically: **fewest remaining seats** (`capacity - onboard`), tie → **oldest parked** (earliest dispatch order);
   - remove that one waiting tourist, increment the vehicle's `onboard` count by one, and leave the slot empty.
   A slot boards at most one tourist per cycle; slots in the same cycle are independent and may board concurrently in presentation. Do not refill during this sweep.
2. **Departure phase:** after the waiting-slot sweep, iterate parked vehicles and depart every full vehicle (`onboard == capacity`) immediately and permanently, freeing its bay and removing it from the parked set (with its arrival order), oldest-first.
3. **Separate refill phase:** after departures, sweep vacant waiting slots left-to-right and pull replacements from the feed stream; if no feed tourist remains, the slot stays empty. A tourist refilled into a slot can board on a later cycle.
4. **Platform handoff:** any dispatched vehicle waiting to enter the terminal may now occupy a newly vacant bay. In runtime play the next player dispatch is still a separate action evaluated after the current cascade completes; presentation may overlap its garage exit/arrival with remaining animations.
5. If the waiting-slot sweep boarded at least one tourist, start another cycle; otherwise stop the cascade.

The newly dispatched vehicle has no special batch shortcut. It participates in the same sweep as every other parked vehicle. A vehicle that is not full when the cascade ends stays parked indefinitely until later refills allow it to board again.

This is a deterministic synchronous state transition in the core (same rules, priorities and outcomes for every action); presentation replays the ordered events grouped by cycle and phase (boarding tokens, departures, then sequential refills), with cycles/batches serialized so later cycles never overwrite waiting slots out of order (each cycle event carries its cycle index). **Arrival trigger:** a dispatched bus's garage exit/lane approach/park runs first; the boarding-evaluation followup triggers (tourist/refill tokens, full-bus departure) are held until that bus has actually parked at its platform. A bus whose target platform is still occupied waits unassigned; any visually vacant bay is preferred immediately, and when no bay is vacant the first waiting approach is assigned whichever platform slot becomes vacant next (bay assignment is interchangeable/presentation metadata, synced into the parked record). Arrivals/boardings from multiple rapid taps are applied in dispatch/logical order. **Lane traffic:** the terminal drive lane carries one bus at a time; approaching buses queue FIFO and have priority over departures, and a full bus's reverse-out begins only when the lane is free of other departures and approaching buses (after its boarding token flight duration so it does not park and leave before boarding is shown).

### 4.1 Consequences

- A single dispatch can trigger a chain reaction of multiple boardings, refills and departures.
- A refill can trigger another boarding in a later cycle of the same cascade, including by a vehicle that was already parked.
- A vehicle with fewest remaining seats can pre-empt an older vehicle with more remaining seats. This is intentional: the rule supports the player by finishing the vehicle closest to departure.
- A vehicle may fill and leave while other waiting tourists of its colour remain; another vehicle must serve them.
- Waiting a long time does not make a parked vehicle leave. Only filling every seat makes it leave.
- Parking a second vehicle of a colour while an earlier one still waits is legal; the priority rule handles it deterministically.
- Empty waiting slots can exist only after the feed stream is exhausted.
- The cascade is logically resolved in one deterministic core step per dispatch; presentation replays its triggers non-blockingly in parallel. The player may tap another garage vehicle while previous animations/feedback are still running: the tap is evaluated immediately against the latest logical state (post-M5 workflow).

### 4.2 Example: priority and cascade

Suppose parked vehicle A (blue, 4 seats, 3 onboard, 1 remaining seat) and parked vehicle B (blue, 12 seats, 9 onboard, 3 remaining seats) are both eligible, and a blue tourist is waiting. A boards the tourist, because 1 remaining seat is fewer than 3, even if B arrived later. If both had the same remaining seats, the older vehicle would board.

Suppose a red vehicle arrives, boards a red tourist, and the refill is blue. A waiting blue vehicle with a free seat then becomes eligible and boards that blue tourist in a later cycle of the same cascade. If it fills, it departs in that cycle's departure phase and frees its bay; the cascade continues until a cycle boards nobody.

### 4.3 Resolution and non-blocking animation

The rules engine resolves the entire dispatch in one deterministic step and produces an ordered event list (boarding/refill/departure events carry a cycle index). Presentation triggers all effects non-blockingly and concurrently.

- The rules engine resolves each dispatch completely before the next dispatch can begin; game state transitions never interleave with a cascade. Presentation runs garage exits, lane arrivals, parking, departures and feedback triggers non-blockingly; slot token flights within a boarding phase can run concurrently, while refill animations are sequential (token into slot, then source queue slide) and cycles/batches are serialized in logical order. Only motion of the same bus is chained (exit → arrival/park → later departure), and the shared terminal drive lane is serialized (one bus in the lane at a time; approaching buses have priority over departures).
- Animation duration and frame rate never influence the game state.
- **Non-blocking parallel triggers (post-M5 workflow):** the presentation layer accepts bus taps at any active time, including while previous cascades, token flights, arrivals or departures are still animating and during blocked/full feedback. Each accepted tap is evaluated **immediately** against the latest logical `GameState` (no FIFO wait): legal dispatch updates the state at once, and its visual triggers (garage exit, lane arrival, park, tourist/refill token flights, departure) start non-blocking. **Boarding evaluation waits for platform arrival:** the dispatched bus exits the garage and parks first (waiting unassigned before the lane if no platform is vacant, then taking the first bay that frees); only then do that action's boarding/refill/departure followup triggers fire (in dispatch order). No trigger awaits another trigger's tween; same-bus motion (garage exit → lane → park → later departure) is serialized only per vehicle, while different buses and boarding token flights can run concurrently; refill animations are sequential within their phase and cycles/batches are serialized so waiting slots update in logical order. The shared drive lane itself is serialized one bus at a time with approaching buses taking priority over waiting departures. Cascades are still logically resolved completely in one deterministic core step before the next dispatch; queued/preview state is no longer required. On win/loss the logical outcome and timer stop immediately; reaching an auto-finish candidate keeps the run ONGOING and accepts manual taps until all visual jobs settle into an idle state, where auto-resolution then starts (stops timer) and locks input, active visual triggers finish concurrently, and only then the result/fail overlay appears. Persistent evenly spaced top-bar controls (Vault left, Levels centered between Vault/Restart, Restart centre on level page, About center-right, Settings right) remain tappable at all active times including RESOLVING/AUTO_FINISHING and result/fail states: Android Back/Escape, Levels or Settings opens its modal/confirm and pauses animations/timer; Levels confirms leaving only during an active run and otherwise returns directly to level select; Restart immediately aborts animations/jobs and rebuilds the initial state; Vault opens a short forfeit warning only during an active run, then confirming aborts the in-progress action/animations, stops the timer, vaults the level and opens the vaulted-levels screen. This is an input/presentation behavior; fundamentals and `rulesVersion` remain unchanged. Presentation replays each cycle in phases: waiting-slot boardings (tokens fly to buses, slots empty), full-bus departures, then sequential refills (a token flies into an empty slot, then its source queue slides down one tourist; refill flight 0.32s + queue shift 0.133s; repeat). Followup event batches are processed in logical order so later cycles never overwrite waiting slots out of order. Board animations: tourist boarding 0.72s, bus travel timings halved (2× speed); auto-resolution plays all animations at 3× speed. Queue columns animate downward one tourist per refill; waiting slots are drawn without background/border boxes over the terminal-indoors background.

### 4.4 Blocked-tap and rejection feedback

When the player taps a vehicle that cannot be dispatched, the presentation layer gives immediate visual feedback without changing the board or starting the timer:

- **Blocked vehicle:** the tapped vehicle moves forward along its facing angle until it reaches contact with the nearest blocking vehicle in its forward corridor (the blocker stays still during the approach), then at contact the blocker shakes/vibrates while the tapped vehicle backs off to its garage spot. The contact/nearest blocker is read from the core; the bump animation is presentation-only. **M5 presentation decision:** every vehicle's forward direction is communicated by its top-down vehicle art — a large dark front windshield/cab glass, front mirrors/headlights/destination board at the front, and a darker rear engine deck with louvres/exhaust/tail lights at the back — rather than a chevron. There are **no persistent blocked/unblocked markers or outlines**; players discover blocking by experimentation/bumper-car taps. Core still computes unblocked legality exactly. (Call Frank's temporary pulsing hint highlight is a separate on-demand hint, not a state marker.)
- **Parking full:** a different short cue shows that parking is the problem (for example the vehicle nudges toward the full parking area while the terminal/platforms shake). It must be distinguishable from the blocked-vehicle bump.
- Feedback is non-blocking presentation-only: it never triggers a cascade, changes state, or affects the timer, and other legal bus taps can still be accepted while it plays. Repeated blocked taps while feedback is already active do not change state.

---

## 5. Waiting row, queues and icon-driven presentation

- Each waiting slot contains zero or one tourist.
- A tourist may wait in any slot; slot position does not affect matching or boarding.
- When a slot is emptied by boarding, it stays empty through departures and is refilled during the cycle's separate refill phase from the feed stream.
- Vertical queues display the not-yet-drawn feed tourists grouped by their source queue. The front tourist of each queue is nearest the waiting row. During each refill, the front tourist flies into the waiting slot first, then that queue animates down one tourist position and deeper tourists are revealed. Queue columns span the full queue panel height (cut only at the panel top below the top menu) on the terminal-indoors wall background, with no per-column guide boxes; the billboard/vault header is drawn over the upper portion. Queue tokens use a fixed 44 logical-unit diameter so their colour shapes remain legible.
- There is no separate "hidden queue" mechanic. The feed stream is fixed; the top of the queues simply limits what the player can see ahead.
- The waiting row is a compact horizontal row (5.5% of screen height) over the terminal-indoors background; slots themselves are borderless (no background or border boxes) so tourists sit directly on the artwork. Above 14 waiting slots (content bound W 2–30), positions are split across two rows inside the same vertical waiting-row height (odd second row centered) rather than growing vertically.
- The HUD never shows exact tourist counts, seat counts, queue lengths or bus counts. Levels never contain decoy vehicles. Level cards in the explorer may show tourist/bus totals as selection metadata outside play.
- **Icon-driven intent:** the in-play interface uses icons, numbers and visual feedback with short English text where it clarifies actions/warnings and consistent brand typography (Comfortaa headings/navigation/labels, EB Garamond body/quips/score text, OFL licenses available in About → Licenses). Active theme defaults to System (follows phone dark/light setting); Settings offers System/Light/Dark using the Logophilia Light (Pearled Ivory) and Dark (Bright Cobalt) palettes. Reading rules is taught by tutorial levels and an idle-triggered auto-playing demo mode (section 6.6), plus the Vault/Frank meta features (section 12). The level explorer groups levels into five colour-coded ARPG difficulty tabs (Common, Uncommon, Rare, Epic, Legendary), pages levels within a tier based on screen fit, displays solved check + score, lock/vault emblems and tourist/bus counts, and keeps vaulted levels visible but non-selectable. A brief loading transition (“Let's get you set up!” with Frank) appears after selecting a level until the board is ready; all modals (Settings, About, License popover, leave/Vault confirms) close on a tap outside the panel.
- **Text policy:** short English text is used alongside icons/numbers where it clarifies controls or warnings (Vault/license/confirm/settings labels, About credits). UI text is English-only for the first release; broader internationalization is deferred. The localized “Better Call Frank” billboard headline and Frank's angry-bunny quips (section 12.2) remain in the Frank text table. Store, legal and platform text is outside the game rules and may be localized separately.
- **Feedback explains blocks:** tapping a blocked vehicle uses section 4.4 so the player can see which vehicle is in the way without text.

---

## 6. Outcomes and obvious-win shortcut

After the cascade ends, the following checks are applied in order:

1. Win (section 6.1).
2. Auto-finish trigger (section 6.2).
3. Immediate deadlock loss (section 6.3).
4. Early doom loss (section 6.4).

### 6.1 Win

**Win:** all vehicles have departed.

Because per-colour vehicle capacity equals per-colour tourist count, this is equivalent to the whole board being empty: waiting row empty, queue feed exhausted, parking empty, garage empty.

### 6.2 Auto-finish (obvious-win shortcut)

At rest after a cascade, if the level is not yet won and:

1. at least one vehicle remains in the garage,
2. **every** remaining garage vehicle is unblocked, and
3. the number of free parking bays is at least the number of vehicles remaining in the garage,

then the position is an **auto-finish** state.

Why it is guaranteed to win: all remaining vehicles can be dispatched immediately; after that every not-yet-departed vehicle is parked, so no further parking space can ever be needed. For each colour, the remaining free seats across parked vehicles equal the remaining tourists of that colour, so boarding can never stop before every tourist is served. The order of the remaining dispatches cannot change the outcome.

Behaviour:

- **Steady-state auto-resolution (post-M5 workflow):** reaching an auto-finish-candidate logical state does not immediately lock input. The player may keep tapping remaining garage buses manually while arrivals/boarding/departures animate; the auto-resolution tool only starts in an **idle/stable** state (no buses approaching or queued for platforms, no tourists boarding/refilling, no active departure/feedback visuals, no pending taps). Identification/trigger is hooked after boarding-cycle work settles; if the player finishes manually faster than animations, auto-resolution never triggers.
- When auto-resolution starts in that idle state, the timer stops; time spent watching the auto-finish animation does not count.
- The game automatically sends every remaining garage vehicle to parking at the same time (overlapped animation), lets the boarding cascade play out, and declares a **Win**. No further player input is required once auto-resolution starts (AUTO_FINISHING locks gameplay input). Auto-resolution uses a dedicated 3× animation speed multiplier for all its tweens/waits so the process remains followable but brisk; this does not change the score (timer already stopped at trigger).
- Auto-finish is a presentation/automation shortcut over legal dispatches, not a new player action or a different win condition.
- An initial level state must not satisfy the auto-finish condition (section 2.2); levels must require at least one player decision.
- The solver still treats the game with normal single dispatches; auto-finish only skips moves whose outcome is already forced. A solver witness may still list the full dispatch order for validation.

### 6.3 Immediate deadlock loss

**Immediate deadlock loss:** the level is not won and no legal dispatch exists.

A legal dispatch exists if and only if the garage has an unblocked vehicle and at least one parking bay is free. Therefore immediate deadlock occurs when:

- parking is full at rest, or
- no unblocked vehicle remains in the garage (including the case where the garage is empty but unfinished vehicles are still parked).

At the end of a cascade, no parked vehicle is eligible to board. If parking is full at that point, no waiting tourist can board any parked vehicle. This is the primary deadlock case described in the game concept.

### 6.4 Early doom loss

**Early doom loss:** the level is not won, auto-finish has not triggered, legal dispatches still exist, but the exact solver determines that the current state has no winning continuation.

- Early doom is evaluated before accepting the next player input, after checking win, auto-finish and immediate deadlock.
- It is declared only when the exact solver returns "not winnable" for the current state. Heuristics, depth limits and "looks stuck" guesses are forbidden for this decision.
- The solver uses the real feed stream, including tourists not yet visible to the player.
- The engine and solver share the same rules implementation, so the result is exact for the level's `rulesVersion`.
- A doomed state ends the run immediately in the logical sense; its visual handling follows section 6.5.

### 6.5 Loss presentation and preservation of the final board

- On any loss (immediate deadlock or early doom), any cascade animation already in progress plays out to completion first.
- The failure notice appears as a compact overlay/modal over the **upper part of the screen** (for example over the queue region), leaving the waiting row, parking area and garage visible. The player can study the final board and understand the bad move.
- The level is **not reset automatically**. The board stays frozen until the player explicitly chooses Restart (which rebuilds the initial state), or leaves via Back. Gameplay input other than Restart/Back is ignored.
- The timer stops at the logical loss outcome, not after the overlay animation. Failed runs score nothing.
- The same preservation rule applies to immediate deadlock and early doom. The compact fail modal displays “Out of valid moves” and an in-modal Restart icon (larger than the top-bar icon) with restart functionality; the board remains inspectable.

### 6.6 Auto-play / demo mode (presentation aid)

- There is no auto-play/demo icon anywhere. Auto-play triggers after **15 seconds of player idleness** on any view (level select, Vault, fresh/resolved level screens) unless a level run timer is active (running or paused; resolving/auto-finishing/vaulting also block it). Hover mouse motion does not reset the idle timer; taps, drags, wheel/key events do. While a run timer is running (the player is actually playing a level), auto-play does not trigger.
- It is controlled by the persisted Settings toggle **“Auto Play on Idle”** (`autoPlay`), which defaults to **on** on first install/migration.
- Auto-play plays level-0001 automatically from its initial state using the solver witness, without player input. It does not affect saved progress, scores or leaderboards. For tutorial clarity it highlights each garage bus with Call Frank's pulsing ring before dispatching it, plays the witness one bus at a time (auto-resolution is bypassed in demo so exits never overlap), and shows no score screen at the end (loops/restarts instead). Settings/About/Vault/Levels icon taps allow those icon actions while demo remains demo; tapping the board or Restart during demo converts the screen into a normal playable level reset to its initial state (timer idle, normal save/score/progression and Next level button active). Android Back/Escape also exits demo to level select. Demo restarts after 15 seconds of idleness when enabled.
- Demo/auto-play mode is a presentation feature for teaching the loop; it adds no gameplay rules and does not alter solvability.

### 6.7 Outcomes and scoring

- Only a win can produce a score.
- A failed run (deadlock or early doom) produces no score and stops the timer.
- The timer does not stop when the player merely pauses to think.
- Auto-resolution stops the timer when it starts in the steady idle state, before its animation; the auto-play animation never reduces the score. While the auto-finish candidate state is still animating or the player keeps dispatching manually, the timer continues (manual win/loss stops it at that outcome).

---

## 7. Garage, exit corridors and invariants

- The garage is **exit-only**. A vehicle can only be dispatched to a free parking bay. It cannot move within the garage, move back to the garage, or be removed other than by dispatching it.
- The garage is a separate location from the waiting/parking area, viewed like a camera feed. Vehicles are parked chaotically at arbitrary integer angles 0–359° with oriented rectangular footprints. They can only move forward along their facing angle (or return to their spot after a visual bump); there is no grid, steering, sideways movement or recall.
- A vehicle's **exit corridor** is the straight swept path of its oriented footprint from its pose forward along its facing angle to the boundary of the garage viewport. Moving buses are blocked by other garage vehicles: any other remaining garage vehicle whose footprint intersects that swept corridor blocks it. Parked and departed vehicles never block garage vehicles.
- A vehicle is **unblocked** if and only if its forward corridor has no remaining blockers. Removing vehicles can only clear corridors, never create new blockers; blocking is static and monotonic. A corridor may contain any number of blockers; the nearest blocker drives the visual bump animation.
- There is no fixed exit gate, no parking-lot target spot and no requirement to show the route between the garage camera viewport and the parking area. A dispatched vehicle drives straight forward at its angle out of the garage viewport and reappears in orderly fashion in the parking area from a fixed side.
- **Unblocked invariant:** in every reachable state with a non-empty garage, at least one garage vehicle is unblocked. Equivalently, every non-empty subset of the initial garage vehicles contains at least one unblocked vehicle. Level validation computes this by **peeling**: repeatedly remove unblocked vehicles; if any vehicle remains, the level is invalid. With one forward corridor per vehicle this is the directed blocker graph acyclicity check; each vehicle may still have arbitrarily many blockers.
- Level validation must verify that oriented footprints, forward sweeps and flat `exitPaths` agree exactly. Footprints must lie inside the garage rectangle and must not overlap or touch. A debug overlay/debug tools may display poses, forward corridors, clear/blocked state and nearest blockers.
- The invariant applies at every point in play, including after earlier vehicles have departed. A configuration where two vehicles mutually block each other (or any blocker cycle remains) is invalid and must never ship.

---

## 8. Timer, restart and lifecycle

### 8.1 Timer

- Starts on the first legal dispatch (not on level load, setup animations or invalid taps).
- Stops on win, auto-resolution start in steady idle state, immediate deadlock loss or early doom loss. A logical auto-finish-candidate state that is still animating or being played manually does not stop the timer until auto-resolution actually starts or the player wins/loses manually.
- Pauses while the app is backgrounded and while the back-button confirmation dialog is open.
- Is never displayed as a countdown or running clock during play. Elapsed time is not shown on the result screen; only the time-loss penalty is displayed.
- Auto-finish animation time is not counted.
- The final score's time component is bounded and secondary (see section 9).

### 8.2 Restart

- Restart is unlimited and free.
- It rebuilds the exact initial state from the immutable level definition, resets the timer and clears all outcomes and animations.
- Restart does not skip or alter any rule.
- Restart resets the run's timer; no partial run is saved.
- Losses never reset the level automatically; Restart is always an explicit choice.

### 8.3 Leaving a level and process death

- There is no mid-level save. No progress inside an unfinished level is persisted.
- Android back button (or Escape on desktop; there is no on-screen Back button) and the Levels icon follow the active-run rule: while the hidden run timer is running (including cascades/auto-finish not yet settled) leaving opens a confirmation warning that the current run will be forfeited; confirming aborts the run/animations and returns to level select with no score; cancelling resumes. Before the first dispatch (timer not started) and after the level is fully resolved in an idle state (win score already saved or fail settled), leaving is direct with no confirmation. The Vault button uses the same rule: confirmation only during an active run, otherwise it opens the Vault screen directly. Modals close when tapping outside their panel. Android Back on the Vault screen or in a dialog closes/cancels it.
- If the app goes to the background and the operating system keeps the process alive, returning resumes the in-memory run with the timer paused. If the process is killed, the unfinished run is lost.
- After a win, the result panel is modal (top-bar Restart/About/Settings remain available; Android Back leaves directly once the run is resolved). Result rows use the words `Target` (base score), `Timer` (time loss) and, when hinted, `Frank` (hint penalty), omitting the old clean-score row; total shows in the star header with a real Frank portrait assisted badge. After a loss, the compact fail notice is shown over the upper part of the screen and the board remains visible and inspectable; no gameplay action is accepted; Restart, Vault, About, Settings and Android Back remain available (Back leaves directly because the run is resolved).

---

## 9. Scoring contract

The scoring algorithm is finalized as follows and implemented in Milestone 5 (`src/app/scoring.gd`; rulesVersion is independent; the current scoring version is `scoreVersion = 2`, superseding the M3 placeholder `scoreVersion = 1`):

- **Base score:** derived from the level's pre-calculated exact solver state graph:
  - `ratio = losingStates / max(1, winningStates)` (from the stored exact solver metrics; post-M5 workflow proofs/metrics were regenerated for the waiting-slot sweep transition order without changing this formula)
  - `baseScore = 1000 + round(1000 * ratio)`, rounded to the nearest integer (halves up).
  - Base score is fixed per level version and depends only on the offline proof, never on runtime search.
- **Time adjustment (bounded deduction):**
  - `elapsedSeconds = floor(elapsed_ms / 1000)` where the timer starts on the first legal dispatch and stops at win, loss, or auto-finish trigger.
  - `timeLoss = min(elapsedSeconds, floor(baseScore * 10 / 100))` — at most a 10% deduction for slow completion.
  - `cleanScore = max(0, baseScore - timeLoss)`.
  - Auto-finish animation time is excluded because the timer stops at trigger.
- **Call Frank hint penalty (linear, constant per call):**
  - Every **successful** Call Frank call (a proven winning action was returned and highlighted) increments the run's hint count; calls with no winning move are not charged.
  - `hintPenalty = floor(cleanScore * 10 / 100)` — fixed at 10% of the calculated clean level score (e.g. a clean score of 7356 subtracts 735 per hint).
  - `finalScore = max(0, cleanScore - hintCalls * hintPenalty)` — each hint subtracts the same amount, never below 0.
  - The run is marked hinted/assisted; clean and hinted bests are stored separately, and every clean score ranks above every hinted score for the same level.
- Failed runs score nothing. Vaulting a level produces no score, no assisted flag and no leaderboard entry; it is not a win.
- The in-play HUD never shows a running timer or counts. The result screen shows the word/number breakdown: `Target` (base score), `Timer` (time loss), and `Frank` (hint penalty, when hinted), plus the final total in the star header.
- Only the final score and identifying/version metadata are saved locally:
  - `levelId`
  - `score`
  - `rulesVersion`
  - `scoreVersion`
- Individual scoring factors do not need to be persisted.
- Per-level best score and solved status are saved locally (clean/hinted bests separate); online sync is a later, paid-edition, offline-first enhancement.

---

## 10. Explicitly out of scope for rules version 1

The following are intentionally not part of gameplay rules version 1:

- Undo, cheats, boosters, extra "special delivery" vehicles or any paid solution.
- Recall or early departure of a parked vehicle.
- Mid-level save/resume.
- Online leaderboards, accounts, cloud sync or any network requirement (later; leaderboards are planned as a paid-edition feature).
- Ads, consumable purchases, subscriptions or pay-to-win mechanics. The planned free/paid **editions** share these rules; paid edition content and leaderboard gating are app/build-layer concerns covered in the implementation plan, not core gameplay rules.
- The deferred clearing-courier idea (rule-changing; not in current rules v1/v2). If ever adopted, it requires changing the win condition to "all tourists are in buses" (a new `rulesVersion`) and updating solver, witness and auto-finish semantics; see section 12.3.
- Full themes and alternate renderers: colour-blind/symbol-only accessibility themes, Commodore 64-style 16-colour pixel theme, ZX Spectrum-style 8-colour + bright theme, ASCII/Hack-style icon theme, and other palettes. Logical colour IDs and theme mapping are kept separate from day one so these can be added later.
- Cosmetic tourist facial expressions and annoyance animations.
- Landscape orientation, tablet-specific layouts, and PC/Steam/other platform builds in v1. Desktop/Steam is a later target using the same rules core.

---

## 11. Level validation checklist

A level is accepted into the game only if all checks pass under `rulesVersion`:

- [ ] Schema is valid and IDs are unique.
- [ ] `sum(capacity) == total tourists`.
- [ ] Per-colour vehicle capacity equals per-colour tourist count.
- [ ] Every colour used by tourists and vehicles is in the theme mapping and is used on both sides.
- [ ] All capacities are positive integers.
- [ ] Every vehicle has a valid facing angle (0–359°), positive length/width, and an oriented footprint lying inside the garage rectangle; footprints do not overlap or touch.
- [ ] `exitPaths` is the flat list of the exact garage vehicles whose footprints intersect the forward swept corridor; all references are valid, with no duplicates or self-references.
- [ ] Peeling removes every vehicle; at least one vehicle is unblocked in the initial state.
- [ ] The initial state does **not** satisfy the auto-finish condition.
- [ ] Content bands are respected: `waitingSlots` in 2–30 and `parkingBays` in 4–7 (synthetic unit fixtures may opt out; shipped levels use the tier guidance in LEVEL_FORMAT; new template specs sample overlapping per-tier `waitingSlots` ranges across 10–30: common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30). Vehicle types/capacities match the frozen `data/vehicle_types.json`.
- [ ] Feed stream consumes every queue exactly once.
- [ ] At least one winning solution exists; the stored witness replays to a win through the exact game rules.
- [ ] The solver's stored solution count and difficulty metrics match a fresh computation.
- [ ] The level's `rulesVersion` and `contentHash` match the current solver and engine.

---

## 12. Meta features (outside core rules)

These are planned app-layer features. They do not change the core gameplay `rulesVersion` (currently `2`); they alter progression, hints and scoring only.

### 12.1 Vault (skip/archive) — definitely included

- A Vault button (bank-vault-door icon) is always in the top-left corner in every view and always opens the **Vault** screen listing vaulted levels. Its count badge is drawn whenever the vault is non-empty (including level/demo screens). Tapping it in a level opens a short warning that entering the Vault will forfeit the current level **only while an active run timer/running cascade exists**; confirming abandons the run and opens the Vault screen without adding the current level to the Vault. Before the first dispatch or after a resolved run, it opens the Vault screen directly.
- On the Level page, a separate interactive **vault-door** image (beside the Frank billboard) triggers the **vaulting** action: during an active run it shows the same forfeit warning; otherwise it starts directly. It plays a comic animation of the queue/waiting tourists being sucked into that on-page vault door, marks the level as **vaulted** (not solved), abandons the run with no score/no win/no assisted or courier flags/no leaderboard entry, and automatically loads the next non-vaulted level in the board view (level select if none). Cancelling returns to the previous mode and resumes the timer/animations. Solved levels hide the board vault door.
- A separate top-bar **Levels** button (centered between Vault and Restart when the level page is active) returns to level selection. From an active run it uses the leave-level confirmation first (forfeiting the run without vaulting); before the first dispatch, after a resolved run, from the Vault screen or from auto-play it returns directly.
- A vaulted level is **not solved** and is skipped for auto-advance/next-level progression, but remains visible (dimmed, non-selectable, vault emblem bottom-right) in the level explorer category along with all other levels.
- Vaulted levels are listed in the separate **Vault** screen (Vault stays top-left/active, Levels next to it returns to level select, About/Settings stay top-right). The player can replay them at will; winning there marks the level solved normally and removes it from the Vault. The level explorer unlocks each difficulty tier from its first level (first level of every tier always playable; later levels sequential within the tier) and pages levels that exceed the fitting card grid.
- No core solver or level changes.

### 12.2 Call Frank (next-move hint) — included, score-penalised (implemented in M5)

- Call Frank is advertised by an interactive roadside billboard in the upper queue area (localized headline “Better Call Frank”, original human-sized anthropomorphic bunny-in-a-suit artwork, star −10% cost cue; no top HUD button). It can be tapped while the board is READY.
- The exact solver computes **one legal winning next move from the current state** (`Solver.next_winning_action`). Frank never auto-plays the level; he highlights the garage vehicle to tap with a temporary pulsing double-ring highlight (plus optional vibration; theme-safe shape/pulse, not hue-only) and leaves the tap to the player. Highlight/quip clear on the next input/dispatch/timeout.
- If the current state has no winning move, Frank cannot help: return no highlight and do not charge a hint (the early-doom overlay still applies).
- Each successful call raises Frank's real portrait (`frank-portrait.webp`) with a short localized quip from a rotating list, e.g. “I'm busy”, “You again”, “Did your operator license expire?”. Quips live in `data/i18n/frank_quips.json` (localized; English originals with optional locale fields in the JSON table). The About page shows “Made with Godot”, the official Godot icon from the press kit, and a scrollable license popover with the Godot Engine MIT license and CC BY 4.0 icon attribution; top-bar icons are evenly spaced Vault / Levels / Restart / About / Settings.
- Each successful call applies a linear score penalty of 10% of the calculated clean level score (floored, e.g. 7356 → 735 per hint; cumulative penalty capped at 0) and marks the run as hint-assisted. Clean scores always rank above hinted scores on leaderboards; hinted scores never go below zero. Local saves keep clean/hinted bests separately and the headline best prefers clean.
- Available in both editions; leaderboard separation matters in the paid edition. No level or core-rule changes; solver must expose a next-winning-action query. A hint call never dispatches, changes state or pauses the hidden timer.

### 12.3 Clearing courier — deferred, not in v1

- Calling a wildcard courier to remove waiting tourists is **not** part of rules v1.
- If revisited later, it requires a new `rulesVersion` with the win condition changed to “all tourists are in buses” (so unused/partially filled buses do not block a win), plus solver, witness, auto-finish and count checks, and a fully specified courier boarding/refill rule. It is not a no-rule-change feature.
- The Vault is the primary skip mechanism; Frank covers next-move help; no courier work is planned for the first release.
