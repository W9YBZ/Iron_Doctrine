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


DEFAULT_CONFIG_PATH = PROJECT_ROOT / "tools" / "python_sdk" / "training" / "configs" / "fair_crossroads_doctrine_search_01.json"


def main() -> None:
    args = _parse_args()
    config = _load_config(Path(args.config))
    _apply_cli_overrides(config, args)

    run_id = str(config["run_id"])
    output_dir = PROJECT_ROOT / ".logs" / "training" / run_id
    if output_dir.exists():
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    trainer_seed = int(config["trainer_seed"])
    eval_seeds = [int(seed) for seed in config["eval_seeds"]]
    candidate_count = int(config["candidate_count"])
    top_k = int(config["top_k"])
    episode_path = str(config["episode_path"])

    rng = random.Random(trainer_seed)
    search_space = _resolved_search_space(config["search_space"])

    client = IronDoctrineClient.local_headless(project_root=PROJECT_ROOT, godot_bin=args.godot_bin)

    trials: List[Dict[str, Any]] = []
    trial_log_path = output_dir / "trials.jsonl"
    for candidate_index in range(candidate_count):
        candidate_id = f"cand_{candidate_index:03d}"
        candidate = _sample_candidate(config, search_space, rng, candidate_id)
        aggregate = client.run_training_candidate(
            candidate,
            episode_path=episode_path,
            eval_seeds=eval_seeds,
            agent_id=f"{run_id}_{candidate_id}",
        )
        trial_record = {
            "candidate_id": candidate_id,
            "assault_variant": candidate["assault_variant"],
            "recon_variant": candidate["recon_variant"],
            "mean_score_total": aggregate["mean_score_total"],
            "success_rate": aggregate["success_rate"],
            "mean_friendly_survival": aggregate["mean_friendly_survival"],
            "seed_results": aggregate["seed_results"],
        }
        trials.append(trial_record)
        with trial_log_path.open("a", encoding="utf-8") as handle:
            handle.write(json.dumps(trial_record, sort_keys=True) + "\n")

    leaderboard = sorted(trials, key=_leaderboard_sort_key)
    _write_json(output_dir / "leaderboard.json", [_summary_entry(entry, rank=index + 1) for index, entry in enumerate(leaderboard)])

    top_dir = output_dir / "top_k"
    top_dir.mkdir(parents=True, exist_ok=True)
    for rank, entry in enumerate(leaderboard[:top_k], start=1):
        rank_prefix = f"rank_{rank:02d}"
        _write_json(top_dir / f"{rank_prefix}_summary.json", _summary_entry(entry, rank=rank))
        _write_json(top_dir / f"{rank_prefix}_assault_variant.json", entry["assault_variant"])
        _write_json(top_dir / f"{rank_prefix}_recon_variant.json", entry["recon_variant"])

    best_entry = leaderboard[0]
    best_bundle_dir = output_dir / "best_bundle"
    representative_seed = eval_seeds[0]
    bundle_export = _export_best_bundle(
        client=client,
        episode_path=episode_path,
        candidate_entry=best_entry,
        seed=representative_seed,
        output_dir=best_bundle_dir,
        run_id=run_id,
    )

    run_manifest = {
        "run_id": run_id,
        "episode_path": episode_path,
        "trainer_seed": trainer_seed,
        "eval_seeds": eval_seeds,
        "candidate_count": candidate_count,
        "top_k": top_k,
        "team_id": str(config.get("team_id", "blue")),
        "track_type": str(config.get("track_type", "doctrine")),
        "opponent_mode": str(config.get("opponent_mode", "fixed_baseline")),
        "best_candidate_id": best_entry["candidate_id"],
        "representative_seed": representative_seed,
        "best_bundle_dir": str(bundle_export.get("bundle_dir", "")),
        "search_space": config["search_space"],
    }
    _write_json(output_dir / "run_manifest.json", run_manifest)

    print("Doctrine random search complete.")
    print(f"Run id: {run_id}")
    for rank, entry in enumerate(leaderboard[:top_k], start=1):
        print(
            "  #{rank} {candidate_id}: mean_score={score:.1f} success_rate={success:.2f} friendly_survival={survival:.1f}".format(
                rank=rank,
                candidate_id=entry["candidate_id"],
                score=float(entry["mean_score_total"]),
                success=float(entry["success_rate"]),
                survival=float(entry["mean_friendly_survival"]),
            )
        )


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Run a deterministic doctrine random-search experiment.")
    parser.add_argument("--config", default=str(DEFAULT_CONFIG_PATH), help="Path to the training config JSON.")
    parser.add_argument("--run-id", default="", help="Optional run id override.")
    parser.add_argument("--candidate-count", type=int, default=0, help="Optional candidate-count override.")
    parser.add_argument("--top-k", type=int, default=0, help="Optional top-k override.")
    parser.add_argument("--eval-seeds", default="", help="Comma-separated evaluation seeds override.")
    parser.add_argument("--episode-path", default="", help="Optional episode id or path override.")
    parser.add_argument("--godot-bin", default="godot4", help="Godot binary to use for headless bridge calls.")
    return parser.parse_args()


def _load_config(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _apply_cli_overrides(config: Dict[str, Any], args: argparse.Namespace) -> None:
    if args.run_id:
        config["run_id"] = args.run_id
    if args.candidate_count > 0:
        config["candidate_count"] = args.candidate_count
    if args.top_k > 0:
        config["top_k"] = args.top_k
    if args.eval_seeds:
        config["eval_seeds"] = [int(token.strip()) for token in args.eval_seeds.split(",") if token.strip()]
    if args.episode_path:
        config["episode_path"] = args.episode_path


def _resolved_search_space(search_space: Dict[str, Any]) -> Dict[str, Dict[str, List[Any]]]:
    resolved: Dict[str, Dict[str, List[Any]]] = {}
    for doctrine_name, parameters in search_space.items():
        doctrine_space: Dict[str, List[Any]] = {}
        for key, spec in parameters.items():
            doctrine_space[str(key)] = _discrete_values(spec)
        resolved[str(doctrine_name)] = doctrine_space
    return resolved


def _discrete_values(spec: Dict[str, Any]) -> List[Any]:
    minimum = float(spec["min"])
    maximum = float(spec["max"])
    step = float(spec["step"])
    values: List[Any] = []
    current = minimum
    while current <= maximum + 1e-6:
        values.append(_normalized_number(current))
        current += step
    return values


def _normalized_number(value: float) -> Any:
    rounded = round(value, 4)
    if abs(rounded - round(rounded)) < 1e-6:
        return int(round(rounded))
    return rounded


def _sample_candidate(
    config: Dict[str, Any],
    search_space: Dict[str, Dict[str, List[Any]]],
    rng: random.Random,
    candidate_id: str,
) -> Dict[str, Any]:
    sampled_blocks = _sample_candidate_blocks(config, search_space, rng)
    assault_values = sampled_blocks["assault"]
    recon_values = sampled_blocks["recon"]

    assault_variant = _build_variant_dict(
        base_doctrine_path=str(config["doctrine_templates"]["assault"]),
        doctrine_id=f"{candidate_id}_assault",
        display_name=f"Search Assault {candidate_id}",
        flat_values=assault_values,
    )
    recon_variant = _build_variant_dict(
        base_doctrine_path=str(config["doctrine_templates"]["recon"]),
        doctrine_id=f"{candidate_id}_recon",
        display_name=f"Search Recon {candidate_id}",
        flat_values=recon_values,
    )

    unit_doctrine_variants: Dict[str, Any] = {}
    for unit_id in config["unit_groups"]["assault"]:
        unit_doctrine_variants[str(unit_id)] = assault_variant
    for unit_id in config["unit_groups"]["recon"]:
        unit_doctrine_variants[str(unit_id)] = recon_variant

    return {
        "candidate_id": candidate_id,
        "assault_values": assault_values,
        "recon_values": recon_values,
        "assault_variant": assault_variant,
        "recon_variant": recon_variant,
        "unit_doctrine_variants": unit_doctrine_variants,
    }


def _sample_candidate_blocks(
    config: Dict[str, Any],
    search_space: Dict[str, Dict[str, List[Any]]],
    rng: random.Random,
) -> Dict[str, Dict[str, Any]]:
    constraints = config.get("constraints", [])
    max_attempts = int(config.get("constraint_max_attempts", 1000))
    for _ in range(max_attempts):
        sampled_blocks = {
            "assault": _sample_param_block(search_space["assault"], rng),
            "recon": _sample_param_block(search_space["recon"], rng),
        }
        if _satisfies_constraints(sampled_blocks, constraints):
            return sampled_blocks
    raise RuntimeError("Unable to sample a doctrine candidate satisfying the configured constraints.")


def _sample_param_block(space: Dict[str, List[Any]], rng: random.Random) -> Dict[str, Any]:
    sampled: Dict[str, Any] = {}
    for parameter_name in sorted(space.keys()):
        sampled[parameter_name] = rng.choice(space[parameter_name])
    return sampled


def _satisfies_constraints(sampled_blocks: Dict[str, Dict[str, Any]], constraints: Iterable[Dict[str, Any]]) -> bool:
    for constraint in constraints:
        constraint_type = str(constraint.get("type", "comparison"))
        if constraint_type != "comparison":
            raise RuntimeError(f"Unsupported training constraint type: {constraint_type}")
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
            raise RuntimeError(f"Unsupported training constraint operator: {operator}")
        if not passed:
            return False
    return True


def _resolve_constraint_operand(sampled_blocks: Dict[str, Dict[str, Any]], operand: str) -> Any:
    block_name, _, parameter_name = operand.partition(".")
    if not block_name or not parameter_name:
        raise RuntimeError(f"Invalid training constraint operand: {operand}")
    if block_name not in sampled_blocks:
        raise RuntimeError(f"Unknown training constraint block: {block_name}")
    block = sampled_blocks[block_name]
    if parameter_name not in block:
        raise RuntimeError(f"Unknown training constraint parameter: {operand}")
    return block[parameter_name]


def _build_variant_dict(
    base_doctrine_path: str,
    doctrine_id: str,
    display_name: str,
    flat_values: Dict[str, Any],
) -> Dict[str, Any]:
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


def _leaderboard_sort_key(entry: Dict[str, Any]) -> Tuple[float, float, float, str]:
    return (
        -float(entry["mean_score_total"]),
        -float(entry["success_rate"]),
        -float(entry["mean_friendly_survival"]),
        str(entry["candidate_id"]),
    )


def _summary_entry(entry: Dict[str, Any], rank: int) -> Dict[str, Any]:
    return {
        "rank": rank,
        "candidate_id": entry["candidate_id"],
        "mean_score_total": entry["mean_score_total"],
        "success_rate": entry["success_rate"],
        "mean_friendly_survival": entry["mean_friendly_survival"],
        "seed_scores": [seed_result["score_total"] for seed_result in entry["seed_results"]],
        "seed_outcomes": [seed_result["outcome"] for seed_result in entry["seed_results"]],
    }


def _export_best_bundle(
    client: IronDoctrineClient,
    episode_path: str,
    candidate_entry: Dict[str, Any],
    seed: int,
    output_dir: Path,
    run_id: str,
) -> Dict[str, Any]:
    client.load_episode(episode_path, seed)
    for unit_id, variant in _candidate_unit_variants(candidate_entry).items():
        client.set_doctrine_variant(unit_id, variant)

    episode = client.get_current_episode()
    time_limit_ticks = int(episode.get("time_limit_ticks", 0))
    if time_limit_ticks > 0:
        client.step_ticks(time_limit_ticks)

    agent_id = f"{run_id}_{candidate_entry['candidate_id']}_best"
    client.evaluate_episode(agent_id=agent_id, track_type="doctrine")
    return client.export_result_bundle(output_dir=str(output_dir), agent_id=agent_id, track_type="doctrine")


def _candidate_unit_variants(candidate_entry: Dict[str, Any]) -> Dict[str, Any]:
    unit_variants = candidate_entry.get("unit_doctrine_variants")
    if unit_variants:
        return unit_variants

    inferred: Dict[str, Any] = {
        "blue_inf_1": candidate_entry["assault_variant"],
        "blue_at_1": candidate_entry["assault_variant"],
        "blue_tank_1": candidate_entry["assault_variant"],
        "blue_recon_1": candidate_entry["recon_variant"],
    }
    return inferred


def _write_json(path: Path, payload: Dict[str, Any] | List[Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True), encoding="utf-8")


if __name__ == "__main__":
    main()
