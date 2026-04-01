from __future__ import annotations

import argparse
import json
import subprocess
import tempfile
from pathlib import Path
from typing import Any, Dict


PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
EXPORT_GD = PROJECT_ROOT / "tools" / "debug" / "export_arena_match_sequence.gd"
BUILD_STORYBOARD = PROJECT_ROOT / "tools" / "debug" / "build_arena_match_storyboard.py"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Export storyboard/GIF media for a recorded arena match.")
    parser.add_argument("--run-dir", required=True, help="Arena run directory under .logs/training.")
    parser.add_argument("--match-id", required=True, help="Arena match id, e.g. match_001.")
    parser.add_argument("--output-dir", default="", help="Optional output directory for media artifacts.")
    parser.add_argument("--godot-bin", default="godot4", help="Godot binary for headless export.")
    parser.add_argument("--frame-count", type=int, default=12, help="Number of frames to export.")
    parser.add_argument("--ticks-per-frame", type=int, default=18, help="Ticks to advance between frames.")
    parser.add_argument("--gif-ms", type=int, default=380, help="GIF frame duration.")
    parser.add_argument("--seed", type=int, default=-1, help="Optional specific seed override.")
    return parser.parse_args()


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def load_jsonl(path: Path) -> list[dict]:
    rows: list[dict] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            rows.append(json.loads(line))
    return rows


def pick_match(matches: list[dict], match_id: str) -> dict:
    for match in matches:
        if str(match.get("match_id", "")) == match_id:
            return match
    raise RuntimeError(f"Unable to find match_id {match_id!r} in arena_matches.jsonl.")


def pool_index(pool: list[dict]) -> Dict[str, dict]:
    return {str(entry["candidate_id"]): entry for entry in pool}


def resolve_episode_path(spec_or_id: str) -> str:
    if spec_or_id.startswith("res://") or spec_or_id.startswith("/"):
        return spec_or_id
    if not spec_or_id:
        raise RuntimeError("Arena manifest episode_path is empty.")
    return f"res://data/episodes/{spec_or_id}.tres"


def main() -> None:
    args = parse_args()
    run_dir = Path(args.run_dir)
    manifest = load_json(run_dir / "arena_manifest.json")
    blue_pool = pool_index(load_json(run_dir / "blue_pool.json"))
    red_pool = pool_index(load_json(run_dir / "red_pool.json"))
    matches = load_jsonl(run_dir / "arena_matches.jsonl")
    match = pick_match(matches, args.match_id)

    blue_candidate_id = str(match["blue_candidate_id"])
    red_candidate_id = str(match["red_candidate_id"])
    blue_candidate = blue_pool[blue_candidate_id]
    red_candidate = red_pool[red_candidate_id]

    seed = args.seed if args.seed >= 0 else int(match["seed_results"][0]["seed"])
    output_dir = Path(args.output_dir) if args.output_dir else run_dir / "media" / args.match_id
    output_dir.mkdir(parents=True, exist_ok=True)

    request = {
        "run_id": str(manifest.get("run_id", "")),
        "match_id": args.match_id,
        "blue_candidate_id": blue_candidate_id,
        "red_candidate_id": red_candidate_id,
        "episode_path": resolve_episode_path(str(manifest["episode_path"])),
        "seed": seed,
        "frame_count": int(args.frame_count),
        "ticks_per_frame": int(args.ticks_per_frame),
        "output_dir": str(output_dir),
        "blue_variant": {"unit_doctrine_variants": blue_candidate["unit_doctrine_variants"]},
        "red_variant": {"unit_doctrine_variants": red_candidate["unit_doctrine_variants"]},
    }

    with tempfile.TemporaryDirectory(prefix="iron_doctrine_arena_media_") as temp_dir_name:
        request_path = Path(temp_dir_name) / "arena_match_request.json"
        request_path.write_text(json.dumps(request, indent=2, sort_keys=True), encoding="utf-8")

        godot_cmd = [
            args.godot_bin,
            "--headless",
            "--path",
            str(PROJECT_ROOT),
            "--script",
            str(EXPORT_GD),
            "--",
            "--request-file",
            str(request_path),
        ]
        subprocess.run(godot_cmd, check=True, cwd=str(PROJECT_ROOT))

    subprocess.run(
        [
            "python3",
            str(BUILD_STORYBOARD),
            "--sequence-dir",
            str(output_dir),
            "--gif-ms",
            str(args.gif_ms),
        ],
        check=True,
        cwd=str(PROJECT_ROOT),
    )

    print(f"Arena media exported to {output_dir}")
    print(f"  storyboard: {output_dir / 'arena_match_storyboard.png'}")
    print(f"  gif: {output_dir / 'arena_match.gif'}")


if __name__ == "__main__":
    main()
