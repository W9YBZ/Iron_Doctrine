from __future__ import annotations

from pathlib import Path

from client import CommandRequest, IronDoctrineClient


PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")


def main() -> None:
    client = IronDoctrineClient.local_headless(project_root=PROJECT_ROOT)
    catalog = client.get_episode_catalog()
    if not catalog:
        raise RuntimeError("Expected benchmark episodes in the episode catalog")

    current_episode = client.load_episode("tier1_road_dash_01")
    if current_episode.get("episode_id") != "tier1_road_dash_01":
        raise RuntimeError("Expected to load the road-dash benchmark episode")

    initial_observation = client.get_observation("blue")
    if not initial_observation.get("visible_friendly_units"):
        raise RuntimeError("Expected friendly units in the initial observation")

    result = client.run_baseline(track_type="command", agent_id="baseline_command")
    if "score_total" not in result:
        raise RuntimeError("Expected evaluate/run_baseline to return a score-bearing result")

    replay = client.get_replay()
    if not replay:
        raise RuntimeError("Expected replay frames after stepping the simulation")

    export_result = client.export_result_bundle(agent_id="baseline_command", track_type="command")
    if not export_result.get("bundle_dir"):
        raise RuntimeError("Expected benchmark bundle export metadata")

    latest_bundle = client.load_latest_result_bundle()
    if not latest_bundle.get("result"):
        raise RuntimeError("Expected to load the latest benchmark bundle")

    print("Python SDK smoke test passed.")


if __name__ == "__main__":
    main()
