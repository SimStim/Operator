# Tools

This folder contains the offline level-generation pipeline, validation and reporting tools, and release scripts. All commands below are run from the repository root.

## Level creation and indexing (PHP)

Two PHP scripts manage campaign content:

- **`tools/create_levels.php`** creates new, unique, solver-verified levels from spec templates and writes them as `data/levels/level-XXXX.json`.
- **`tools/index_levels.php`** redistributes all existing levels across the five tiers by difficulty and updates level IDs, pack manifests, and campaign specs.

### Requirements

- PHP 8+ CLI (`php --version`).
- A Godot 4.8 binary. Find order: `--godot=PATH`, the `GODOT` environment variable, `/tmp/opencode/godot/Godot_v4.8-stable_linux.x86_64`, then `godot`/`godot4` on `PATH`.
- The Godot Android export/tools setup is not required; the scripts invoke the headless level pipeline only.

### Create new levels

```sh
php tools/create_levels.php [count] [options]
```

`count` may also be passed as `--count=N` (default `1`).

| Option | Description |
| --- | --- |
| `--count=N` | Number of new levels to create (default `1`). If fewer matching templates exist than `N`, templates are reused cyclically. |
| `--tier=TIER` | Only use spec templates from one tier: `common`, `uncommon`, `rare`, `epic`, or `legendary`. |
| `--from-level=ID` | Use only the spec template whose `id` matches `ID` (for example `--from-level=level-0004`). IDs follow the current `tools/campaign_specs.json` after indexing. |
| `--specs=PATH` | Spec templates file, relative to the repository root or absolute (default `tools/campaign_specs.json`). |
| `--seed=N` | Starting seed. Seeds increment across every attempt; when omitted, random seeds are used. |
| `--attempts=N` | Maximum seed attempts per requested level (default `20`). Each attempt runs the Godot generator once for one seed. |
| `--min-waiting-slots=N` | Raise every generated candidate's `waitingSlots` to at least `N`. Must be `10..30` (template waiting-slot range). Templates/ranges already at or above `N` are unchanged. |
| `--godot=PATH` | Explicit Godot 4.8 binary path (overrides `$GODOT` and auto-detection). |
| `--help`, `-h` | Print the script's usage text. |

Both `--option=value` and `--option value` forms are accepted for value options.

#### Waiting-slot ranges and `--min-waiting-slots`

Template specs use a `waitingSlots` parameter that may be either a fixed integer or an inclusive `[min, max]` array. The default campaign specs use overlapping per-tier ranges across 10–30:

| Tier | Waiting-slots range |
| --- | --- |
| `common` | 10–14 |
| `uncommon` | 12–18 |
| `rare` | 16–22 |
| `epic` | 20–26 |
| `legendary` | 24–30 |

When a template omits `waitingSlots`, the pipeline uses the matching tier default range above (`tools/level_pipeline.gd` / `src/core/content_bounds.gd`). For each candidate seed, the pipeline samples an integer from the template range deterministically, so regenerating with the same seed chooses the same `waitingSlots`.

Passing `--min-waiting-slots=N` applies a floor to each candidate spec before generation:

- Fixed template value: `max(value, N)`.
- Range `[lo, hi]`: `[max(lo, N), max(hi, N)]`. For example, `uncommon` `[12, 18]` with `--min-waiting-slots=16` becomes `[16, 18]`; with `--min-waiting-slots=20` it becomes `[20, 20]`.

Notes:

- The template range is `10..30`; values outside that range are rejected by the script.
- The global validator content band is `waitingSlots` `2..30`, which keeps existing shipped levels (W 3–6) valid while allowing the new 10–30 template ranges.
- The validator also requires `waitingSlots <= total tourists`, so a minimum larger than the template's total seats cannot produce a valid candidate and will fail after the configured attempts.
- A higher waiting row generally changes solvability and the exact-solver search budget (`ContentBounds.TIER_MAX_REACHABLE_STATES`), so expect more rejected seeds or attempts on tight tiers.

#### Generation workflow

For each requested level and attempt, `create_levels.php`:

1. Picks the next matching template and assigns a temporary candidate ID, title, seed, and optional `waitingSlots` floor.
2. Runs `tools/generate_levels.gd` headlessly with `--write --max-seeds 1`, which samples the waiting-slot range for that seed, builds the oriented layout, and runs structural validation plus the exact solver.
3. Rejects failed candidates and duplicate `contentHash` values (including duplicates already present in `data/levels` and earlier levels created in the same run).
4. Writes the next free number as `data/levels/level-XXXX.json`, replacing the temporary ID/title with `level-XXXX` / `Level XXXX`.
5. Cleans up its temporary spec/output directories under the system temp directory.

The script prints `CREATED ...` lines with seed/vehicle/solver metrics and exits non-zero if any requested level failed. Existing shipped level files are never overwritten.

Run `php tools/index_levels.php` after creating levels to redistribute tiers and update pack manifests and specs.

#### Examples

```sh
# Create one level from any template
php tools/create_levels.php

# Create 5 uncommon levels with at least 16 waiting slots and deterministic
# seeds starting at 12345
php tools/create_levels.php --count=5 --tier=uncommon --seed=12345 --min-waiting-slots=16

# Create 3 levels from a specific template, allowing more attempts per level
php tools/create_levels.php --count=3 --from-level=level-0007 --attempts=50 --min-waiting-slots=20

# Use a custom specs file and an explicit Godot binary
php tools/create_levels.php --specs=tools/my_specs.json --godot=/path/to/godot
```

### Index and redistribute levels

```sh
php tools/index_levels.php [--dry-run]
```

`index_levels.php` reads every `data/levels/*.json` file, requires a stored solver proof with `solver.winnable = true`, and computes:

```text
baseScore = 1000 + floor((2000 * losingStates + winningStates) / (2 * winningStates))
```

It sorts levels easiest to hardest (`baseScore`, then `reachableStates`, `losingStates`, and old ID), splits them into five balanced quantile buckets (`common`, `uncommon`, `rare`, `epic`, `legendary`), and renumbers them sequentially as `level-0001.json`, `level-0002.json`, ...

Without `--dry-run`, it:

- Rewrites each level's `id` and `tier` fields.
- Updates `data/packs/free.json` and `data/packs/paid.json` so pack level lists follow the new IDs.
- Updates matching `id` and `tier` values in `tools/campaign_specs.json`, and resets each matched template's `waitingSlots` to its new tier's range (common 10–14, uncommon 12–18, rare 16–22, epic 20–26, legendary 24–30).

`--dry-run` prints the mapping and tier distribution without changing files. `--help` / `-h` prints the script usage.

**Caution:** renumbering changes level IDs. Existing local saves keyed by old level IDs will no longer match. This is a pre-release utility; run `--dry-run` first and commit/back up level files before indexing.

### Related Godot level tools

The PHP wrapper calls the same pipeline used directly by these headless tools:

```sh
# Generate/verify levels directly from specs (use --write to emit <id>.json files)
"$GODOT" --headless --path . --script res://tools/generate_levels.gd -- \
  --specs tools/campaign_specs.json [--only level-0004] [--max-seeds 20] [--write]

# Validate all levels, proofs, hashes, tier budgets and pack manifests
"$GODOT" --headless --path . --script res://tools/validate_levels.gd

# Validate one level
"$GODOT" --headless --path . --script res://tools/validate_levels.gd -- data/levels/level-0001.json

# Recompute and store contentHash + solver proof for a level
"$GODOT" --headless --path . --script res://tools/update_level_proof.gd -- data/levels/level-0001.json

# Solve a level and print proof/metrics/next winning action
"$GODOT" --headless --path . --script res://tools/solve_level.gd -- data/levels/level-0006.json

# Replay a stored witness through runtime Core.apply_action
"$GODOT" --headless --path . --script res://tools/replay_witness.gd -- data/levels/level-0006.json
```

See `AGENT.md` and `docs/LEVEL_FORMAT.md` for the specs schema, schema/rules versions, content bounds, and full validation rules.
