from __future__ import annotations

import sys
from pathlib import Path


PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
SDK_ROOT = PROJECT_ROOT / "tools" / "python_sdk"
if str(SDK_ROOT) not in sys.path:
    sys.path.insert(0, str(SDK_ROOT))

from client import IronDoctrineClient


def main() -> None:
    client = IronDoctrineClient.local_headless(project_root=PROJECT_ROOT)
    catalog = client.get_episode_catalog()
    if not catalog:
        raise RuntimeError("No benchmark episodes were found.")

    print("Iron Doctrine curriculum suite:")
    for entry in catalog:
        episode_id = entry["episode_id"]
        client.load_episode(episode_id)
        result = client.run_baseline(track_type="command", agent_id="baseline_command")
        print(
            "  - {episode_id}: score={score:.1f} outcome={outcome} tags={tags}".format(
                episode_id=episode_id,
                score=float(result.get("score_total", 0.0)),
                outcome=result.get("outcome", "unknown"),
                tags=",".join(entry.get("task_tags", [])),
            )
        )


if __name__ == "__main__":
    main()
