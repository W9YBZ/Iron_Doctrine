# Arena Track v0

## Purpose

`Arena Track v0` is the first self-play style training lane for Iron Doctrine.

It does **not** replace the fixed-opponent benchmark track.

Instead, it gives the project a second lane:

- `Benchmark Track`
  - fixed red baseline
  - stable leaderboard
  - reproducible external comparison
- `Arena Track`
  - blue and red both vary
  - candidate pools play each other
  - useful for discovering stronger doctrine variants and generating future frozen baselines

The point of `Arena Track v0` is to create a practical loop that can already run in the current doctrine-search architecture without introducing deep RL, policy gradients, or a new runtime contract.

## Scope

Version `v0` intentionally stays narrow:

- doctrine-only search
- no command-track learning
- no neural policy learning
- no self-play replay buffer
- no gradient-based RL
- only one map/episode family at first: fair crossroads

The first objective is:

`generate stronger blue/red doctrine populations and freeze better red baselines`

## Core Loop

One arena run works like this:

1. Load arena config
2. Sample a `blue_pool`
3. Sample a `red_pool`
4. Build pairings between blue and red candidates
5. Run all scheduled matches through the existing episode/result pipeline
6. Aggregate ratings and per-candidate statistics
7. Rank blue and red populations separately
8. Save a `hall_of_fame` snapshot for the strongest candidates

`Arena Track v0` does not mutate candidates across generations yet.

It is a single-round league evaluator with population search.

That keeps it aligned with the current deterministic random-search implementation style.

## Candidate Model

Each candidate is still an in-memory doctrine variant dict built from:

- `base_doctrine_path`
- `doctrine_id`
- `display_name`
- `rule_overrides`

Blue and red use the same mechanism.

The only difference is:

- blue candidates are evaluated as attackers / benchmark candidates
- red candidates are evaluated as opposition / baseline candidates

For the first fair-crossroads arena setup:

- blue `recon` unit gets a recon doctrine template
- blue `inf / at / tank` share one assault doctrine template
- red `recon` unit gets a recon doctrine template
- red `inf / at / tank` share one assault doctrine template

## Match Structure

Each match uses the normal episode/result contract:

- one `episode_path`
- one `seed`
- one blue doctrine assignment
- one red doctrine assignment
- one `EpisodeResult`

The arena does not invent a new sim result format.

Instead it writes higher-level league artifacts on top of the existing benchmark outputs.

## Rating and Ranking

`Arena Track v0` uses lightweight ranking, not full RL reward optimization.

Each candidate stores:

- `matches_played`
- `wins`
- `draws`
- `losses`
- `mean_score_total`
- `mean_score_diff`
- `mean_objective_control`
- `mean_friendly_survival`

Initial ranking rule:

1. `win_rate`
2. `mean_score_diff`
3. `mean_score_total`
4. `mean_friendly_survival`

Optional Elo can be added later, but `v0` does not require it.

## Match Outcome Rule

Each match compares blue result vs red result indirectly from the same run.

The first simple rule should be:

- blue win:
  - blue `outcome == success`
  - and blue controls the central objective at end state
- red win:
  - blue run fails mission success
- draw:
  - optional only if later episodes allow symmetric stalemates

For the fair-crossroads training lane, `v0` can start with:

- `success` = blue win
- `timeout` / `failure` = red win

## Hall of Fame

Arena output should freeze strong candidates into:

- `hall_of_fame/blue/`
- `hall_of_fame/red/`

Each frozen artifact should include:

- candidate summary JSON
- assault variant JSON
- recon variant JSON
- representative bundle

The red hall of fame is especially important.

Those frozen red candidates become future:

- `red_baseline_standard`
- `red_baseline_hard`
- `regression opponents`

## Output Layout

Arena runs should write to:

`.logs/training/<run_id>/`

At minimum:

- `arena_manifest.json`
- `arena_matches.jsonl`
- `blue_leaderboard.json`
- `red_leaderboard.json`
- `hall_of_fame/blue/`
- `hall_of_fame/red/`

Optional later:

- `pairing_matrix.json`
- `rating_history.json`
- `match_bundles/`

## Config Shape

The arena config should include:

- `run_id`
- `episode_path`
- `trainer_seed`
- `eval_seeds`
- `pool_sizes`
- `matches_per_candidate`
- `team_mode`
- `doctrine_templates`
- `unit_groups`
- `blue_search_space`
- `red_search_space`
- optional `constraints`
- `hall_of_fame_size`

## First Recommended Defaults

For the first fair-crossroads arena pass:

- `blue_pool_size = 16`
- `red_pool_size = 16`
- each blue candidate plays `4` red opponents
- each pairing runs across `2` seeds for smoke or `4` seeds for overnight
- `hall_of_fame_size = 3`

## Implementation Phases

### Phase 1

Add a dry-run capable arena script that:

- loads config
- validates schema
- prints pairing counts
- creates output directories

### Phase 2

Add population sampling and deterministic pair scheduling.

### Phase 3

Run actual matches via the current headless bridge.

### Phase 4

Aggregate leaderboards and export hall-of-fame candidates.

## Recommended Next Code Units

- `tools/python_sdk/training/run_doctrine_arena.py`
- `tools/python_sdk/training/configs/fair_crossroads_arena_01.json`

Optional later:

- `tools/python_sdk/training/arena_rating.py`
- `tools/python_sdk/training/arena_pairing.py`

## Why This Is Better Than Jumping Straight To RL

It preserves current advantages:

- deterministic sim
- stable doctrine variant contract
- simple JSON artifacts
- easy tmux overnight runs

And it reduces current risks:

- no unstable policy learning loop yet
- no replay buffer infra yet
- no need to redesign benchmark contract

In short:

`Arena Track v0` is the safest bridge from fixed-baseline doctrine search to future self-play training.
