from __future__ import annotations

import argparse
import json
import random
import shutil
import sys
from pathlib import Path
from typing import Any, Dict, Iterable, List, Tuple


PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
SDK_ROOT = PROJECT_ROOT / "tools" / "python_sdk"
if str(SDK_ROOT) not in sys.path:
    sys.path.insert(0, str(SDK_ROOT))

from client import IronDoctrineClient


DEFAULT_CONFIG_PATH = PROJECT_ROOT / "tools" / "python_sdk" / "training" / "configs" / "fair_crossroads_arena_01.json"


def main() -> None:
    args = _parse_args()
    config = _load_config(Path(args.config))
    _apply_cli_overrides(config, args)
    _validate_config(config)

    rng = random.Random(int(config["trainer_seed"]))
    blue_pool = _sample_side_pool(config, side="blue", pool_size=int(config["pool_sizes"]["blue"]), rng=rng)
    red_pool = _sample_side_pool(config, side="red", pool_size=int(config["pool_sizes"]["red"]), rng=rng)
    pairings = _build_pairings(
        blue_count=len(blue_pool),
        red_count=len(red_pool),
        matches_per_candidate=int(config["matches_per_candidate"]),
        rng=rng,
    )

    run_id = str(config["run_id"])
    output_dir = PROJECT_ROOT / ".logs" / "training" / run_id

    summary = {
        "run_id": run_id,
        "episode_path": str(config["episode_path"]),
        "track_type": str(config["track_type"]),
        "team_mode": str(config["team_mode"]),
        "eval_seeds": [int(seed) for seed in config["eval_seeds"]],
        "blue_pool_size": len(blue_pool),
        "red_pool_size": len(red_pool),
        "matches_per_candidate": int(config["matches_per_candidate"]),
        "scheduled_matches": len(pairings),
        "hall_of_fame_size": int(config["hall_of_fame_size"]),
        "output_dir": str(output_dir),
        "dry_run": bool(args.dry_run),
    }

    print("Arena Track v0 summary")
    print(json.dumps(summary, indent=2, sort_keys=True))
    print("")
    print("Sample blue candidate:")
    print(json.dumps(blue_pool[0], indent=2, sort_keys=True))
    print("")
    print("Sample red candidate:")
    print(json.dumps(red_pool[0], indent=2, sort_keys=True))
    print("")
    print("First 8 pairings:")
    for index, pairing in enumerate(pairings[:8], start=1):
        print(f"  {index:02d}. {pairing['blue_candidate_id']} vs {pairing['red_candidate_id']}")

    if args.dry_run:
        return

    if output_dir.exists():
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    client = IronDoctrineClient.local_headless(project_root=PROJECT_ROOT, godot_bin=args.godot_bin)
    arena_manifest = {
        "run_id": run_id,
        "episode_path": str(config["episode_path"]),
        "track_type": str(config["track_type"]),
        "team_mode": str(config["team_mode"]),
        "trainer_seed": int(config["trainer_seed"]),
        "eval_seeds": [int(seed) for seed in config["eval_seeds"]],
        "blue_pool_size": len(blue_pool),
        "red_pool_size": len(red_pool),
        "matches_per_candidate": int(config["matches_per_candidate"]),
        "scheduled_matches": len(pairings),
        "hall_of_fame_size": int(config["hall_of_fame_size"]),
        "config": config,
    }
    _write_json(output_dir / "arena_manifest.json", arena_manifest)
    _write_json(output_dir / "blue_pool.json", blue_pool)
    _write_json(output_dir / "red_pool.json", red_pool)

    match_log_path = output_dir / "arena_matches.jsonl"
    blue_stats = {candidate["candidate_id"]: _init_candidate_stats(candidate, side="blue") for candidate in blue_pool}
    red_stats = {candidate["candidate_id"]: _init_candidate_stats(candidate, side="red") for candidate in red_pool}

    for match_index, pairing in enumerate(pairings, start=1):
        blue_candidate = blue_pool[pairing["blue_index"]]
        red_candidate = red_pool[pairing["red_index"]]
        match_record = _run_pairing(
            client=client,
            episode_path=str(config["episode_path"]),
            eval_seeds=[int(seed) for seed in config["eval_seeds"]],
            run_id=run_id,
            match_index=match_index,
            blue_candidate=blue_candidate,
            red_candidate=red_candidate,
        )
        with match_log_path.open("a", encoding="utf-8") as handle:
            handle.write(json.dumps(match_record, sort_keys=True) + "\n")

        _update_candidate_stats(blue_stats[blue_candidate["candidate_id"]], red_stats[red_candidate["candidate_id"]], match_record)

        print(
            "[{current}/{total}] {blue} vs {red}: blue_win_rate={blue_win:.2f} mean_blue_score={score:.1f}".format(
                current=match_index,
                total=len(pairings),
                blue=blue_candidate["candidate_id"],
                red=red_candidate["candidate_id"],
                blue_win=float(match_record["blue_win_rate"]),
                score=float(match_record["mean_blue_score_total"]),
            )
        )

    blue_leaderboard = _build_leaderboard(list(blue_stats.values()))
    red_leaderboard = _build_leaderboard(list(red_stats.values()))
    _write_json(output_dir / "blue_leaderboard.json", blue_leaderboard)
    _write_json(output_dir / "red_leaderboard.json", red_leaderboard)

    _export_hall_of_fame(
        client=client,
        episode_path=str(config["episode_path"]),
        output_dir=output_dir,
        hall_of_fame_size=int(config["hall_of_fame_size"]),
        blue_leaderboard=blue_leaderboard,
        red_leaderboard=red_leaderboard,
        blue_pool={candidate["candidate_id"]: candidate for candidate in blue_pool},
        red_pool={candidate["candidate_id"]: candidate for candidate in red_pool},
        run_id=run_id,
    )

    print("")
    print("Arena Track v0 complete.")
    print(f"Run id: {run_id}")
    if blue_leaderboard:
        best_blue = blue_leaderboard[0]
        print(
            "  Blue #1 {candidate}: win_rate={win:.2f} score_diff={diff:.1f} mean_score={score:.1f}".format(
                candidate=best_blue["candidate_id"],
                win=float(best_blue["win_rate"]),
                diff=float(best_blue["mean_score_diff"]),
                score=float(best_blue["mean_score_total"]),
            )
        )
    if red_leaderboard:
        best_red = red_leaderboard[0]
        print(
            "  Red  #1 {candidate}: win_rate={win:.2f} score_diff={diff:.1f} mean_score={score:.1f}".format(
                candidate=best_red["candidate_id"],
                win=float(best_red["win_rate"]),
                diff=float(best_red["mean_score_diff"]),
                score=float(best_red["mean_score_total"]),
            )
        )


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Arena Track v0 doctrine self-play runner.")
    parser.add_argument("--config", default=str(DEFAULT_CONFIG_PATH), help="Path to the arena config JSON.")
    parser.add_argument("--dry-run", action="store_true", help="Validate config and print planned pairings without running matches.")
    parser.add_argument("--run-id", default="", help="Optional run id override.")
    parser.add_argument("--pool-size-blue", type=int, default=0, help="Optional blue pool size override.")
    parser.add_argument("--pool-size-red", type=int, default=0, help="Optional red pool size override.")
    parser.add_argument("--matches-per-candidate", type=int, default=0, help="Optional match count override.")
    parser.add_argument("--eval-seeds", default="", help="Comma-separated evaluation seeds override.")
    parser.add_argument("--hall-of-fame-size", type=int, default=0, help="Optional hall-of-fame size override.")
    parser.add_argument("--godot-bin", default="godot4", help="Godot binary to use for headless bridge calls.")
    return parser.parse_args()


def _load_config(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _apply_cli_overrides(config: Dict[str, Any], args: argparse.Namespace) -> None:
    if args.run_id:
        config["run_id"] = args.run_id
    if args.pool_size_blue > 0:
        config.setdefault("pool_sizes", {})["blue"] = args.pool_size_blue
    if args.pool_size_red > 0:
        config.setdefault("pool_sizes", {})["red"] = args.pool_size_red
    if args.matches_per_candidate > 0:
        config["matches_per_candidate"] = args.matches_per_candidate
    if args.eval_seeds:
        config["eval_seeds"] = [int(token.strip()) for token in args.eval_seeds.split(",") if token.strip()]
    if args.hall_of_fame_size > 0:
        config["hall_of_fame_size"] = args.hall_of_fame_size


def _validate_config(config: Dict[str, Any]) -> None:
    required_keys = [
        "run_id",
        "episode_path",
        "trainer_seed",
        "eval_seeds",
        "track_type",
        "team_mode",
        "pool_sizes",
        "matches_per_candidate",
        "hall_of_fame_size",
        "doctrine_templates",
        "unit_groups",
        "blue_search_space",
        "red_search_space",
    ]
    for key in required_keys:
        if key not in config:
            raise RuntimeError(f"Missing arena config key: {key}")

    for side in ("blue", "red"):
        if side not in config["pool_sizes"]:
            raise RuntimeError(f"Missing pool size for side: {side}")
        if int(config["pool_sizes"][side]) <= 0:
            raise RuntimeError(f"Invalid pool size for side: {side}")

    if int(config["matches_per_candidate"]) <= 0:
        raise RuntimeError("matches_per_candidate must be positive")
    if int(config["hall_of_fame_size"]) <= 0:
        raise RuntimeError("hall_of_fame_size must be positive")


def _sample_side_pool(config: Dict[str, Any], side: str, pool_size: int, rng: random.Random) -> List[Dict[str, Any]]:
    search_space_key = f"{side}_search_space"
    doctrine_assault_key = f"{side}_assault"
    doctrine_recon_key = f"{side}_recon"
    if search_space_key not in config:
        raise RuntimeError(f"Missing search space for side: {side}")

    resolved = {block: _resolved_block(params) for block, params in config[search_space_key].items()}
    constraints = config.get("constraints", {}).get(side, [])

    candidates: List[Dict[str, Any]] = []
    for index in range(pool_size):
        blocks = _sample_candidate_blocks(resolved, constraints, rng, int(config.get("constraint_max_attempts", 1000)))
        assault_values = blocks["assault"]
        recon_values = blocks["recon"]

        assault_variant = _build_variant_dict(
            base_doctrine_path=str(config["doctrine_templates"][doctrine_assault_key]),
            doctrine_id=f"{side}_{index:03d}_assault",
            display_name=f"{side.title()} Assault {index:03d}",
            flat_values=assault_values,
        )
        recon_variant = _build_variant_dict(
            base_doctrine_path=str(config["doctrine_templates"][doctrine_recon_key]),
            doctrine_id=f"{side}_{index:03d}_recon",
            display_name=f"{side.title()} Recon {index:03d}",
            flat_values=recon_values,
        )

        unit_doctrine_variants: Dict[str, Any] = {}
        for unit_id in config["unit_groups"][doctrine_assault_key]:
            unit_doctrine_variants[str(unit_id)] = assault_variant
        for unit_id in config["unit_groups"][doctrine_recon_key]:
            unit_doctrine_variants[str(unit_id)] = recon_variant

        candidates.append(
            {
                "candidate_id": f"{side}_{index:03d}",
                "side": side,
                "assault_values": assault_values,
                "recon_values": recon_values,
                "assault_variant": assault_variant,
                "recon_variant": recon_variant,
                "unit_doctrine_variants": unit_doctrine_variants,
            }
        )
    return candidates


def _sample_candidate_blocks(
    search_space: Dict[str, Dict[str, List[Any]]],
    constraints: Iterable[Dict[str, Any]],
    rng: random.Random,
    max_attempts: int,
) -> Dict[str, Dict[str, Any]]:
    for _ in range(max_attempts):
        sampled_blocks = {
            "assault": _sample_param_block(search_space["assault"], rng),
            "recon": _sample_param_block(search_space["recon"], rng),
        }
        if _satisfies_constraints(sampled_blocks, constraints):
            return sampled_blocks
    raise RuntimeError("Unable to sample arena candidate satisfying configured constraints.")


def _resolved_block(parameters: Dict[str, Any]) -> Dict[str, List[Any]]:
    return {str(key): _discrete_values(spec) for key, spec in parameters.items()}


def _discrete_values(spec: Dict[str, Any]) -> List[Any]:
    minimum = float(spec["min"])
    maximum = float(spec["max"])
    step = float(spec["step"])
    values: List[Any] = []
    current = minimum
    while current <= maximum + 1e-6:
        rounded = round(current, 4)
        if abs(rounded - round(rounded)) < 1e-6:
            values.append(int(round(rounded)))
        else:
            values.append(rounded)
        current += step
    return values


def _sample_param_block(space: Dict[str, List[Any]], rng: random.Random) -> Dict[str, Any]:
    sampled: Dict[str, Any] = {}
    for parameter_name in sorted(space.keys()):
        sampled[parameter_name] = rng.choice(space[parameter_name])
    return sampled


def _satisfies_constraints(sampled_blocks: Dict[str, Dict[str, Any]], constraints: Iterable[Dict[str, Any]]) -> bool:
    for constraint in constraints:
        constraint_type = str(constraint.get("type", "comparison"))
        if constraint_type != "comparison":
            raise RuntimeError(f"Unsupported arena constraint type: {constraint_type}")
        lhs = _resolve_constraint_operand(sampled_blocks, str(constraint["lhs"]))
        rhs = _resolve_constraint_operand(sampled_blocks, str(constraint["rhs"]))
        operator = str(constraint.get("op", "=="))
        if operator == ">=":
            passed = lhs >= rhs
        elif operator == "<=":
            passed = lhs <= rhs
        elif operator == ">":
            passed = lhs > rhs
        elif operator == "<":
            passed = lhs < rhs
        elif operator == "==":
            passed = lhs == rhs
        elif operator == "!=":
            passed = lhs != rhs
        else:
            raise RuntimeError(f"Unsupported arena constraint operator: {operator}")
        if not passed:
            return False
    return True


def _resolve_constraint_operand(sampled_blocks: Dict[str, Dict[str, Any]], operand: str) -> Any:
    block_name, _, parameter_name = operand.partition(".")
    if not block_name or not parameter_name:
        raise RuntimeError(f"Invalid arena constraint operand: {operand}")
    if block_name not in sampled_blocks:
        raise RuntimeError(f"Unknown arena constraint block: {block_name}")
    block = sampled_blocks[block_name]
    if parameter_name not in block:
        raise RuntimeError(f"Unknown arena constraint parameter: {operand}")
    return block[parameter_name]


def _build_variant_dict(base_doctrine_path: str, doctrine_id: str, display_name: str, flat_values: Dict[str, Any]) -> Dict[str, Any]:
    rule_overrides: Dict[str, Any] = {}
    for parameter_path, value in flat_values.items():
        path_parts = parameter_path.split(".")
        if len(path_parts) < 2:
            raise RuntimeError(f"Unsupported doctrine parameter path: {parameter_path}")
        rule_id = path_parts[0]
        rule_overrides.setdefault(rule_id, {})
        if len(path_parts) == 2 and path_parts[1] == "priority":
            rule_overrides[rule_id]["priority"] = value
            continue
        if len(path_parts) != 3:
            raise RuntimeError(f"Unsupported doctrine parameter path: {parameter_path}")
        param_group = path_parts[1]
        param_key = path_parts[2]
        rule_overrides[rule_id].setdefault(param_group, {})
        rule_overrides[rule_id][param_group][param_key] = value

    return {
        "base_doctrine_path": base_doctrine_path,
        "doctrine_id": doctrine_id,
        "display_name": display_name,
        "rule_overrides": rule_overrides,
    }


def _build_pairings(blue_count: int, red_count: int, matches_per_candidate: int, rng: random.Random) -> List[Dict[str, Any]]:
    pairings: List[Dict[str, Any]] = []
    red_indices = list(range(red_count))
    for blue_index in range(blue_count):
        shuffled = red_indices[:]
        rng.shuffle(shuffled)
        for red_index in shuffled[:matches_per_candidate]:
            pairings.append(
                {
                    "blue_index": blue_index,
                    "red_index": red_index,
                    "blue_candidate_id": f"blue_{blue_index:03d}",
                    "red_candidate_id": f"red_{red_index:03d}",
                }
            )
    return pairings


def _run_pairing(
    client: IronDoctrineClient,
    episode_path: str,
    eval_seeds: List[int],
    run_id: str,
    match_index: int,
    blue_candidate: Dict[str, Any],
    red_candidate: Dict[str, Any],
) -> Dict[str, Any]:
    seed_results: List[Dict[str, Any]] = []
    for seed in eval_seeds:
        episode = client.load_episode(episode_path, seed)
        if not episode:
            raise RuntimeError(f"Failed to load episode {episode_path!r} for seed {seed}.")

        for unit_id, variant in blue_candidate["unit_doctrine_variants"].items():
            client.set_doctrine_variant(str(unit_id), dict(variant))
        for unit_id, variant in red_candidate["unit_doctrine_variants"].items():
            client.set_doctrine_variant(str(unit_id), dict(variant))

        time_limit_ticks = int(episode.get("time_limit_ticks", 0))
        if time_limit_ticks > 0:
            client.step_ticks(time_limit_ticks)

        result = client.evaluate_episode(
            agent_id=f"{run_id}_match_{match_index:03d}_{blue_candidate['candidate_id']}_vs_{red_candidate['candidate_id']}_seed_{seed}",
            track_type="doctrine",
        )
        objective_status = result.get("objective_status", {})
        center_anchor = objective_status.get("crossroads_center", {})
        controller = str(center_anchor.get("controller", ""))

        blue_eval = _evaluate_arena_side(result, episode, "blue")
        red_eval = _evaluate_arena_side(result, episode, "red")

        blue_score_total = float(blue_eval["score_total"])
        red_score_total = float(red_eval["score_total"])
        blue_survival = float(blue_eval["friendly_survival"])
        red_survival = float(red_eval["friendly_survival"])
        blue_score_diff = round(blue_score_total - red_score_total, 1)
        red_score_diff = -blue_score_diff
        blue_outcome = str(blue_eval["outcome"])
        red_outcome = str(red_eval["outcome"])
        if blue_score_total > red_score_total:
            blue_win = True
            red_win = False
        elif red_score_total > blue_score_total:
            blue_win = False
            red_win = True
        else:
            blue_win = False
            red_win = False

        seed_results.append(
            {
                "seed": seed,
                "blue_score_total": blue_score_total,
                "red_score_total": red_score_total,
                "blue_score_diff": blue_score_diff,
                "red_score_diff": red_score_diff,
                "blue_outcome": blue_outcome,
                "red_outcome": red_outcome,
                "blue_win": blue_win,
                "red_win": red_win,
                "objective_controller": controller,
                "blue_survival": blue_survival,
                "red_survival": red_survival,
                "result": result,
            }
        )

    mean_blue_score_total = round(sum(entry["blue_score_total"] for entry in seed_results) / len(seed_results), 3)
    mean_red_score_total = round(sum(entry["red_score_total"] for entry in seed_results) / len(seed_results), 3)
    blue_win_rate = round(sum(1 for entry in seed_results if entry["blue_win"]) / len(seed_results), 3)
    red_win_rate = round(sum(1 for entry in seed_results if entry["red_win"]) / len(seed_results), 3)
    mean_blue_score_diff = round(sum(entry["blue_score_diff"] for entry in seed_results) / len(seed_results), 3)
    mean_blue_survival = round(sum(entry["blue_survival"] for entry in seed_results) / len(seed_results), 3)
    mean_red_survival = round(sum(entry["red_survival"] for entry in seed_results) / len(seed_results), 3)

    return {
        "match_id": f"match_{match_index:03d}",
        "blue_candidate_id": blue_candidate["candidate_id"],
        "red_candidate_id": red_candidate["candidate_id"],
        "blue_win_rate": blue_win_rate,
        "red_win_rate": red_win_rate,
        "mean_blue_score_total": mean_blue_score_total,
        "mean_red_score_total": mean_red_score_total,
        "mean_blue_score_diff": mean_blue_score_diff,
        "mean_red_score_diff": -mean_blue_score_diff,
        "mean_blue_survival": mean_blue_survival,
        "mean_red_survival": mean_red_survival,
        "seed_results": seed_results,
    }


def _evaluate_arena_side(result: Dict[str, Any], episode: Dict[str, Any], side: str) -> Dict[str, Any]:
    opponent = "red" if side == "blue" else "blue"
    objective_status = result.get("objective_status", {})
    unit_losses = result.get("unit_losses", {})
    tick_count = int(result.get("tick_count", 0))
    time_limit_ticks = int(result.get("time_limit_ticks", episode.get("time_limit_ticks", 0)))
    weights = dict(episode.get("score_weights", {}))

    victory_conditions = episode.get("arena_victory_conditions") or []
    mission_success = 100.0 if _all_arena_conditions_met(objective_status, unit_losses, victory_conditions, side) else 0.0
    objective_control = _arena_objective_control_score(objective_status, side)
    friendly_survival = _alive_ratio(unit_losses, side) * 100.0
    enemy_neutralization = (1.0 - _alive_ratio(unit_losses, opponent)) * 100.0
    time_efficiency = 0.0
    if mission_success > 0.0 and time_limit_ticks > 0:
        time_efficiency = max(0.0, (1.0 - (float(tick_count) / float(time_limit_ticks))) * 100.0)

    score_breakdown = {
        "mission_success": round(mission_success, 1),
        "objective_control": round(objective_control, 1),
        "friendly_survival": round(friendly_survival, 1),
        "enemy_neutralization": round(enemy_neutralization, 1),
        "time_efficiency": round(time_efficiency, 1),
        "command_discipline": 0.0,
        "doctrine_stability": 0.0,
    }

    weighted_sum = 0.0
    weight_total = 0.0
    for key, value in score_breakdown.items():
        weight = float(weights.get(key, 0.0))
        if weight <= 0.0:
            continue
        weighted_sum += float(value) * weight
        weight_total += weight
    score_total = round(weighted_sum / max(weight_total, 0.001), 1)

    outcome = "incomplete"
    if mission_success > 0.0:
        outcome = "success"
    elif _alive_ratio(unit_losses, side) <= 0.0:
        outcome = "failure"
    elif tick_count >= time_limit_ticks:
        outcome = "timeout"

    return {
        "score_total": score_total,
        "friendly_survival": round(friendly_survival, 1),
        "outcome": outcome,
        "score_breakdown": score_breakdown,
    }


def _all_arena_conditions_met(
    objective_status: Dict[str, Any],
    unit_losses: Dict[str, Any],
    victory_conditions: List[Dict[str, Any]],
    side: str,
) -> bool:
    if not victory_conditions:
        return False
    for condition in victory_conditions:
        if not _arena_condition_passed(objective_status, unit_losses, condition, side):
            return False
    return True


def _arena_condition_passed(
    objective_status: Dict[str, Any],
    unit_losses: Dict[str, Any],
    condition: Dict[str, Any],
    side: str,
) -> bool:
    condition_type = str(condition.get("type", ""))
    if condition_type == "objective_controller_is":
        anchor_id = str(condition.get("anchor_id", ""))
        controller = str(objective_status.get(anchor_id, {}).get("controller", "neutral"))
        return controller == _resolve_team_token(str(condition.get("team_id", "self")), side)
    if condition_type == "friendly_alive_ratio_at_least":
        required = float(condition.get("ratio", 0.5))
        return _alive_ratio(unit_losses, _resolve_team_token(str(condition.get("team_id", "self")), side)) >= required
    if condition_type == "enemy_loss_ratio_at_least":
        required = float(condition.get("ratio", 0.3))
        attacker = _resolve_team_token(str(condition.get("team_id", "self")), side)
        defender = "red" if attacker == "blue" else "blue"
        return (1.0 - _alive_ratio(unit_losses, defender)) >= required
    return False


def _arena_objective_control_score(objective_status: Dict[str, Any], side: str) -> float:
    if not objective_status:
        return 0.0
    total = 0.0
    for objective in objective_status.values():
        controller = str(objective.get("controller", "neutral"))
        if controller == side:
            total += 100.0
        elif controller == "neutral" or controller == "contested":
            total += _neutral_objective_progress_score(objective, side)
        else:
            total += 0.0
    return total / float(len(objective_status))


def _alive_ratio(unit_losses: Dict[str, Any], side: str) -> float:
    key = f"{side}_alive_ratio"
    return float(unit_losses.get(key, 0.0))


def _neutral_objective_progress_score(objective: Dict[str, Any], side: str) -> float:
    capture_team = str(objective.get("capture_team", ""))
    threshold = max(int(objective.get("capture_threshold_ticks", 0)), 1)
    remaining = int(objective.get("remaining_ticks", threshold))
    progress_ticks = max(threshold - remaining, 0)
    progress_ratio = float(progress_ticks) / float(threshold)

    side_inside = list(objective.get(f"{side}_inside_ids", []))
    enemy_side = "red" if side == "blue" else "blue"
    enemy_inside = list(objective.get(f"{enemy_side}_inside_ids", []))

    if capture_team == side:
        return round(progress_ratio * 100.0, 1)
    if capture_team == enemy_side:
        return 0.0
    if side_inside and not enemy_inside:
        return 25.0
    if side_inside and enemy_inside:
        return 10.0
    return 0.0


def _resolve_team_token(token: str, side: str) -> str:
    if token == "self":
        return side
    if token == "enemy":
        return "red" if side == "blue" else "blue"
    return token


def _init_candidate_stats(candidate: Dict[str, Any], side: str) -> Dict[str, Any]:
    return {
        "candidate_id": candidate["candidate_id"],
        "side": side,
        "matches_played": 0,
        "wins": 0,
        "draws": 0,
        "losses": 0,
        "score_total_sum": 0.0,
        "score_diff_sum": 0.0,
        "survival_sum": 0.0,
        "objective_control_sum": 0.0,
        "seed_games": 0,
        "representative_match_id": "",
        "representative_opponent_id": "",
        "representative_seed": 0,
    }


def _update_candidate_stats(blue_stats: Dict[str, Any], red_stats: Dict[str, Any], match_record: Dict[str, Any]) -> None:
    if not blue_stats["representative_match_id"] and match_record["seed_results"]:
        blue_stats["representative_match_id"] = match_record["match_id"]
        blue_stats["representative_opponent_id"] = match_record["red_candidate_id"]
        blue_stats["representative_seed"] = int(match_record["seed_results"][0]["seed"])
    if not red_stats["representative_match_id"] and match_record["seed_results"]:
        red_stats["representative_match_id"] = match_record["match_id"]
        red_stats["representative_opponent_id"] = match_record["blue_candidate_id"]
        red_stats["representative_seed"] = int(match_record["seed_results"][0]["seed"])

    for seed_result in match_record["seed_results"]:
        blue_stats["seed_games"] += 1
        blue_stats["matches_played"] += 1
        blue_stats["wins"] += 1 if seed_result["blue_win"] else 0
        blue_draw = (not seed_result["blue_win"]) and (not seed_result["red_win"])
        blue_stats["draws"] += 1 if blue_draw else 0
        blue_stats["losses"] += 0 if seed_result["blue_win"] or blue_draw else 1
        blue_stats["score_total_sum"] += float(seed_result["blue_score_total"])
        blue_stats["score_diff_sum"] += float(seed_result["blue_score_diff"])
        blue_stats["survival_sum"] += float(seed_result["blue_survival"])
        blue_stats["objective_control_sum"] += 1.0 if seed_result["objective_controller"] == "blue" else 0.0

        red_stats["seed_games"] += 1
        red_stats["matches_played"] += 1
        red_stats["wins"] += 1 if seed_result["red_win"] else 0
        red_draw = (not seed_result["blue_win"]) and (not seed_result["red_win"])
        red_stats["draws"] += 1 if red_draw else 0
        red_stats["losses"] += 0 if seed_result["red_win"] or red_draw else 1
        red_stats["score_total_sum"] += float(seed_result["red_score_total"])
        red_stats["score_diff_sum"] += float(seed_result["red_score_diff"])
        red_stats["survival_sum"] += float(seed_result["red_survival"])
        red_stats["objective_control_sum"] += 1.0 if seed_result["objective_controller"] == "red" else 0.0


def _build_leaderboard(stats_entries: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    summaries = [_candidate_summary(entry) for entry in stats_entries]
    ranked = sorted(
        summaries,
        key=lambda entry: (
            -float(entry["win_rate"]),
            -float(entry["mean_score_diff"]),
            -float(entry["mean_score_total"]),
            -float(entry["mean_friendly_survival"]),
            str(entry["candidate_id"]),
        ),
    )
    for rank, entry in enumerate(ranked, start=1):
        entry["rank"] = rank
    return ranked


def _candidate_summary(entry: Dict[str, Any]) -> Dict[str, Any]:
    seed_games = max(int(entry["seed_games"]), 1)
    return {
        "candidate_id": entry["candidate_id"],
        "side": entry["side"],
        "matches_played": int(entry["matches_played"]),
        "seed_games": int(entry["seed_games"]),
        "wins": int(entry["wins"]),
        "draws": int(entry["draws"]),
        "losses": int(entry["losses"]),
        "win_rate": round(float(entry["wins"]) / seed_games, 3),
        "mean_score_total": round(float(entry["score_total_sum"]) / seed_games, 3),
        "mean_score_diff": round(float(entry["score_diff_sum"]) / seed_games, 3),
        "mean_friendly_survival": round(float(entry["survival_sum"]) / seed_games, 3),
        "mean_objective_control": round(float(entry["objective_control_sum"]) / seed_games, 3),
        "representative_match_id": entry["representative_match_id"],
        "representative_opponent_id": entry["representative_opponent_id"],
        "representative_seed": int(entry["representative_seed"]),
    }


def _export_hall_of_fame(
    client: IronDoctrineClient,
    episode_path: str,
    output_dir: Path,
    hall_of_fame_size: int,
    blue_leaderboard: List[Dict[str, Any]],
    red_leaderboard: List[Dict[str, Any]],
    blue_pool: Dict[str, Dict[str, Any]],
    red_pool: Dict[str, Dict[str, Any]],
    run_id: str,
) -> None:
    hof_root = output_dir / "hall_of_fame"
    for side, leaderboard, own_pool, opponent_pool in (
        ("blue", blue_leaderboard, blue_pool, red_pool),
        ("red", red_leaderboard, red_pool, blue_pool),
    ):
        side_dir = hof_root / side
        side_dir.mkdir(parents=True, exist_ok=True)
        for rank, summary in enumerate(leaderboard[:hall_of_fame_size], start=1):
            candidate = own_pool[str(summary["candidate_id"])]
            rank_prefix = f"rank_{rank:02d}"
            _write_json(side_dir / f"{rank_prefix}_summary.json", summary)
            _write_json(side_dir / f"{rank_prefix}_assault_variant.json", candidate["assault_variant"])
            _write_json(side_dir / f"{rank_prefix}_recon_variant.json", candidate["recon_variant"])

            opponent_id = str(summary.get("representative_opponent_id", ""))
            if not opponent_id or opponent_id not in opponent_pool:
                continue
            opponent = opponent_pool[opponent_id]
            bundle_dir = side_dir / f"{rank_prefix}_bundle"
            bundle_export = _export_representative_bundle(
                client=client,
                episode_path=episode_path,
                blue_candidate=candidate if side == "blue" else opponent,
                red_candidate=opponent if side == "blue" else candidate,
                seed=int(summary.get("representative_seed", 0)),
                output_dir=bundle_dir,
                agent_id=f"{run_id}_{side}_{summary['candidate_id']}_hof",
            )
            bundle_summary = dict(summary)
            bundle_summary["bundle_dir"] = str(bundle_export.get("bundle_dir", ""))
            _write_json(side_dir / f"{rank_prefix}_bundle_summary.json", bundle_summary)


def _export_representative_bundle(
    client: IronDoctrineClient,
    episode_path: str,
    blue_candidate: Dict[str, Any],
    red_candidate: Dict[str, Any],
    seed: int,
    output_dir: Path,
    agent_id: str,
) -> Dict[str, Any]:
    episode = client.load_episode(episode_path, seed)
    if not episode:
        raise RuntimeError(f"Failed to load episode {episode_path!r} for hall-of-fame bundle export.")

    for unit_id, variant in blue_candidate["unit_doctrine_variants"].items():
        client.set_doctrine_variant(str(unit_id), dict(variant))
    for unit_id, variant in red_candidate["unit_doctrine_variants"].items():
        client.set_doctrine_variant(str(unit_id), dict(variant))

    time_limit_ticks = int(episode.get("time_limit_ticks", 0))
    if time_limit_ticks > 0:
        client.step_ticks(time_limit_ticks)

    client.evaluate_episode(agent_id=agent_id, track_type="doctrine")
    return client.export_result_bundle(output_dir=str(output_dir), agent_id=agent_id, track_type="doctrine")


def _write_json(path: Path, payload: Dict[str, Any] | List[Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True), encoding="utf-8")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # pragma: no cover - CLI scaffold
        print(f"Arena Track v0 failed: {exc}", file=sys.stderr)
        raise
