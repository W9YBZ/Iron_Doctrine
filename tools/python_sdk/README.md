# Python SDK Scaffold

The SDK now includes a small local headless transport that replays an operation history through a Godot bridge script and understands benchmark episodes.

Current surface:

- `get_episode_catalog()`
- `get_current_episode()`
- `load_episode(spec_or_id, seed=None)`
- `get_observation(team_id: str)`
- `issue_command(CommandRequest(...))`
- `step_ticks(tick_count: int)`
- `get_recent_events(limit: int = 10)`
- `get_recent_decisions(limit: int = 10)`
- `get_replay()`
- `get_state_summary()`
- `run_baseline(track_type="command")`
- `run_episode(agent_or_operation_log, agent_id=..., track_type=...)`
- `evaluate_episode(...)`
- `export_result_bundle(...)`
- `load_latest_result_bundle()`
- `set_doctrine(unit_id: str, doctrine_path: str)`
- `release_manual_control(unit_id: str)`

Quick example:

```python
from tools.python_sdk import CommandRequest, IronDoctrineClient

client = IronDoctrineClient.local_headless(project_root="/home/yuhui/Games/Iron_Doctrine")
client.load_episode("tier1_road_dash_01")
result = client.run_baseline(track_type="command", agent_id="baseline_command")
print(result["score_total"], result["outcome"])
print(client.export_result_bundle())
```

The transport is deterministic because it rebuilds the same episode/scenario state from the same operation list on each request.

Example bot:

```bash
cd /home/yuhui/Games/Iron_Doctrine/tools/python_sdk/examples
python3 probe_and_push.py
```

Or from the repo root:

```bash
make python-sdk-demo
make python-sdk-benchmark-demo
```

`probe_and_push.py` keeps the old sandbox-style demo flow.

`run_curriculum_suite.py` runs the current curriculum episode baselines and prints their scores. In the current repo state, that suite is expected to resolve to reproducible `success` outcomes across all shipped episodes, so it doubles as a quick benchmark sanity check.

For the demo script only, the headless bridge also exposes a small `debug_set_unit_position(...)` helper so the example can stage a reliable contact vignette without modifying the main scenario resource.
