"""Lightweight local SDK scaffold for Iron Doctrine."""

from __future__ import annotations

import json
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


DEFAULT_PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
DEFAULT_BRIDGE_SCRIPT = DEFAULT_PROJECT_ROOT / "tools" / "debug" / "headless_api_bridge.gd"
DEFAULT_EPISODE_PATH = "res://data/episodes/tier3_showcase_village_assault_01.tres"


@dataclass
class CommandRequest:
    unit_id: str
    command_type: str
    target_position: Tuple[float, float] = (0.0, 0.0)
    target_unit_id: str = ""
    priority: int = 50
    issuer: str = "api"


class HeadlessGodotTransport:
    """Replayable local transport that shells into a headless Godot bridge."""

    def __init__(
        self,
        project_root: Path | str = DEFAULT_PROJECT_ROOT,
        godot_bin: str = "godot4",
        bridge_script: Path | str = DEFAULT_BRIDGE_SCRIPT,
        scenario_path: str = "res://data/scenarios/village_assault_01.tres",
        episode_path: str = "",
    ) -> None:
        self.project_root = Path(project_root)
        self.godot_bin = godot_bin
        self.bridge_script = Path(bridge_script)
        self.scenario_path = scenario_path
        self.episode_path = episode_path
        self.seed_override: Optional[int] = None
        self.operations: List[Dict[str, Any]] = []

    def reset(self) -> None:
        self.operations = []

    def load_episode(self, spec_or_id: str, seed: Optional[int] = None) -> Dict[str, Any]:
        self.episode_path = self._resolve_episode_path(spec_or_id)
        self.seed_override = seed
        self.reset()
        return self.get_current_episode()

    def issue_command(
        self,
        unit_id: str,
        command_type: str,
        target_position: Tuple[float, float] = (0.0, 0.0),
        target_unit_id: str = "",
        priority: int = 50,
        issuer: str = "api",
    ) -> Dict[str, Any]:
        operation = {
            "op": "issue_command",
            "unit_id": unit_id,
            "command_type": command_type,
            "target_position": self._position_payload(target_position),
            "target_unit_id": target_unit_id,
            "priority": priority,
            "issuer": issuer,
        }
        self.operations.append(operation)
        return {"ok": True, "queued_operation_count": len(self.operations)}

    def set_doctrine(self, unit_id: str, doctrine_path: str) -> bool:
        self.operations.append(
            {
                "op": "set_doctrine",
                "unit_id": unit_id,
                "doctrine_path": doctrine_path,
            }
        )
        return True

    def set_doctrine_variant(self, unit_id: str, variant: Dict[str, Any]) -> bool:
        self.operations.append(
            {
                "op": "set_doctrine_variant",
                "unit_id": unit_id,
                "variant": json.loads(json.dumps(variant)),
            }
        )
        return True

    def release_manual_control(self, unit_id: str) -> bool:
        self.operations.append({"op": "release_manual_control", "unit_id": unit_id})
        return True

    def debug_set_unit_position(self, unit_id: str, position: Tuple[float, float]) -> None:
        self.operations.append(
            {
                "op": "debug_set_unit_position",
                "unit_id": unit_id,
                "position": self._position_payload(position),
            }
        )

    def step_ticks(self, tick_count: int) -> None:
        self.operations.append({"op": "step_ticks", "tick_count": tick_count})

    def step_seconds(self, delta_seconds: float) -> None:
        self.operations.append({"op": "step_seconds", "delta_seconds": delta_seconds})

    def get_observation(self, team_id: str) -> Dict[str, Any]:
        return self._invoke({"op": "get_observation", "team_id": team_id})

    def get_recent_events(self, limit: int = 10) -> List[Dict[str, Any]]:
        return self._invoke({"op": "get_recent_events", "limit": limit})

    def get_recent_decisions(self, limit: int = 10) -> List[Dict[str, Any]]:
        return self._invoke({"op": "get_recent_decisions", "limit": limit})

    def get_replay(self) -> List[Dict[str, Any]]:
        return self._invoke({"op": "get_replay"})

    def get_state_summary(self) -> Dict[str, Any]:
        return self._invoke({"op": "get_state_summary"})

    def get_episode_catalog(self) -> List[Dict[str, Any]]:
        return self._invoke({"op": "get_episode_catalog"})

    def get_current_episode(self) -> Dict[str, Any]:
        return self._invoke({"op": "get_current_episode"})

    def evaluate_episode(self, agent_id: str = "api_agent", track_type: str = "command") -> Dict[str, Any]:
        return self._invoke({"op": "evaluate_episode", "agent_id": agent_id, "track_type": track_type})

    def export_result_bundle(
        self,
        output_dir: str = "",
        agent_id: str = "api_agent",
        track_type: str = "command",
    ) -> Dict[str, Any]:
        return self._invoke(
            {
                "op": "export_result_bundle",
                "output_dir": output_dir,
                "agent_id": agent_id,
                "track_type": track_type,
            }
        )

    def load_latest_result_bundle(self) -> Dict[str, Any]:
        return self._invoke({"op": "load_latest_result_bundle"})

    def run_baseline(self, track_type: str = "command", agent_id: str = "baseline") -> Dict[str, Any]:
        self.operations.append({"op": "run_baseline", "track_type": track_type, "agent_id": agent_id})
        summary = self.get_state_summary()
        return summary.get("last_episode_result", {})

    def run_episode(
        self,
        agent_or_operation_log: Any,
        agent_id: str = "api_agent",
        track_type: str = "command",
    ) -> Dict[str, Any]:
        if hasattr(agent_or_operation_log, "run_episode"):
            agent_or_operation_log.run_episode(self)
        elif callable(agent_or_operation_log):
            agent_or_operation_log(self)
        elif isinstance(agent_or_operation_log, list):
            for operation in agent_or_operation_log:
                self.operations.append(dict(operation))
        else:
            raise RuntimeError("Unsupported agent_or_operation_log type for run_episode().")

        episode = self.get_current_episode()
        if episode:
            time_limit_ticks = int(episode.get("time_limit_ticks", 0))
            summary = self.get_state_summary()
            tick_count = int(summary.get("tick_count", 0))
            if tick_count < time_limit_ticks:
                self.step_ticks(time_limit_ticks - tick_count)
        return self.evaluate_episode(agent_id=agent_id, track_type=track_type)

    def _invoke(self, request: Dict[str, Any]) -> Any:
        payload = {
            "scenario_path": self.scenario_path,
            "episode_path": self.episode_path,
            "seed_override": self.seed_override if self.seed_override is not None else -1,
            "operations": self.operations,
            "request": request,
        }
        response = self._run_bridge(payload)
        if not bool(response.get("ok", False)):
            raise RuntimeError(response.get("error", "Bridge request failed"))
        return response.get("result")

    def _run_bridge(self, payload: Dict[str, Any]) -> Dict[str, Any]:
        with tempfile.TemporaryDirectory(prefix="iron_doctrine_bridge_") as temp_dir_name:
            temp_dir = Path(temp_dir_name)
            request_path = temp_dir / "request.json"
            response_path = temp_dir / "response.json"
            request_path.write_text(json.dumps(payload), encoding="utf-8")

            cmd = [
                self.godot_bin,
                "--headless",
                "--path",
                str(self.project_root),
                "--script",
                str(self.bridge_script),
                "--",
                "--request-file",
                str(request_path),
                "--response-file",
                str(response_path),
            ]
            completed = subprocess.run(cmd, check=False, capture_output=True, text=True)
            if response_path.exists():
                response = json.loads(response_path.read_text(encoding="utf-8"))
                if completed.returncode != 0 and not bool(response.get("ok", False)):
                    return response
                return response
            if completed.returncode != 0:
                raise RuntimeError(
                    "Headless bridge failed with code %s\nstdout:\n%s\nstderr:\n%s"
                    % (completed.returncode, completed.stdout, completed.stderr)
                )
            raise RuntimeError("Headless bridge returned no response payload")

    @staticmethod
    def _position_payload(target_position: Tuple[float, float]) -> Dict[str, float]:
        return {
            "x": float(target_position[0]),
            "y": float(target_position[1]),
        }

    @staticmethod
    def _resolve_episode_path(spec_or_id: str) -> str:
        if spec_or_id.startswith("res://") or spec_or_id.startswith("/"):
            return spec_or_id
        if not spec_or_id:
            return DEFAULT_EPISODE_PATH
        return f"res://data/episodes/{spec_or_id}.tres"


class IronDoctrineClient:
    """Small local client matching the in-engine bridge shape."""

    def __init__(self, transport: Optional[Any] = None) -> None:
        self.transport = transport

    @classmethod
    def local_headless(
        cls,
        project_root: Path | str = DEFAULT_PROJECT_ROOT,
        godot_bin: str = "godot4",
        bridge_script: Path | str = DEFAULT_BRIDGE_SCRIPT,
        scenario_path: str = "res://data/scenarios/village_assault_01.tres",
        episode_path: str = "",
    ) -> "IronDoctrineClient":
        return cls(
            HeadlessGodotTransport(
                project_root=project_root,
                godot_bin=godot_bin,
                bridge_script=bridge_script,
                scenario_path=scenario_path,
                episode_path=episode_path,
            )
        )

    def reset(self) -> None:
        self._require_transport()
        if hasattr(self.transport, "reset"):
            self.transport.reset()

    def get_observation(self, team_id: str) -> Dict[str, Any]:
        self._require_transport()
        return self.transport.get_observation(team_id)

    def get_recent_events(self, limit: int = 10) -> List[Dict[str, Any]]:
        self._require_transport()
        if not hasattr(self.transport, "get_recent_events"):
            raise RuntimeError("Configured transport does not support get_recent_events().")
        return self.transport.get_recent_events(limit)

    def get_recent_decisions(self, limit: int = 10) -> List[Dict[str, Any]]:
        self._require_transport()
        if not hasattr(self.transport, "get_recent_decisions"):
            raise RuntimeError("Configured transport does not support get_recent_decisions().")
        return self.transport.get_recent_decisions(limit)

    def get_replay(self) -> List[Dict[str, Any]]:
        self._require_transport()
        if not hasattr(self.transport, "get_replay"):
            raise RuntimeError("Configured transport does not support get_replay().")
        return self.transport.get_replay()

    def get_state_summary(self) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "get_state_summary"):
            raise RuntimeError("Configured transport does not support get_state_summary().")
        return self.transport.get_state_summary()

    def get_episode_catalog(self) -> List[Dict[str, Any]]:
        self._require_transport()
        if not hasattr(self.transport, "get_episode_catalog"):
            raise RuntimeError("Configured transport does not support get_episode_catalog().")
        return self.transport.get_episode_catalog()

    def get_current_episode(self) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "get_current_episode"):
            raise RuntimeError("Configured transport does not support get_current_episode().")
        return self.transport.get_current_episode()

    def load_episode(self, spec_or_id: str, seed: Optional[int] = None) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "load_episode"):
            raise RuntimeError("Configured transport does not support load_episode().")
        return self.transport.load_episode(spec_or_id, seed)

    def evaluate_episode(self, agent_id: str = "api_agent", track_type: str = "command") -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "evaluate_episode"):
            raise RuntimeError("Configured transport does not support evaluate_episode().")
        return self.transport.evaluate_episode(agent_id=agent_id, track_type=track_type)

    def export_result_bundle(
        self,
        output_dir: str = "",
        agent_id: str = "api_agent",
        track_type: str = "command",
    ) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "export_result_bundle"):
            raise RuntimeError("Configured transport does not support export_result_bundle().")
        return self.transport.export_result_bundle(output_dir=output_dir, agent_id=agent_id, track_type=track_type)

    def load_latest_result_bundle(self) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "load_latest_result_bundle"):
            raise RuntimeError("Configured transport does not support load_latest_result_bundle().")
        return self.transport.load_latest_result_bundle()

    def run_baseline(self, track_type: str = "command", agent_id: str = "baseline") -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "run_baseline"):
            raise RuntimeError("Configured transport does not support run_baseline().")
        return self.transport.run_baseline(track_type=track_type, agent_id=agent_id)

    def run_episode(
        self,
        agent_or_operation_log: Any,
        agent_id: str = "api_agent",
        track_type: str = "command",
    ) -> Dict[str, Any]:
        self._require_transport()
        if not hasattr(self.transport, "run_episode"):
            raise RuntimeError("Configured transport does not support run_episode().")
        return self.transport.run_episode(agent_or_operation_log, agent_id=agent_id, track_type=track_type)

    def issue_command(self, request: CommandRequest) -> None:
        self._require_transport()
        self.transport.issue_command(
            unit_id=request.unit_id,
            command_type=request.command_type,
            target_position=request.target_position,
            target_unit_id=request.target_unit_id,
            priority=request.priority,
            issuer=request.issuer,
        )

    def step_ticks(self, tick_count: int) -> None:
        self._require_transport()
        if not hasattr(self.transport, "step_ticks"):
            raise RuntimeError("Configured transport does not support step_ticks().")
        self.transport.step_ticks(tick_count)

    def step_seconds(self, delta_seconds: float) -> None:
        self._require_transport()
        if not hasattr(self.transport, "step_seconds"):
            raise RuntimeError("Configured transport does not support step_seconds().")
        self.transport.step_seconds(delta_seconds)

    def release_manual_control(self, unit_id: str) -> bool:
        self._require_transport()
        if not hasattr(self.transport, "release_manual_control"):
            raise RuntimeError("Configured transport does not support release_manual_control().")
        return bool(self.transport.release_manual_control(unit_id))

    def debug_set_unit_position(self, unit_id: str, position: Tuple[float, float]) -> None:
        self._require_transport()
        if not hasattr(self.transport, "debug_set_unit_position"):
            raise RuntimeError("Configured transport does not support debug_set_unit_position().")
        self.transport.debug_set_unit_position(unit_id, position)

    def set_doctrine(self, unit_id: str, doctrine_path: str) -> bool:
        self._require_transport()
        return bool(self.transport.set_doctrine(unit_id, doctrine_path))

    def set_doctrine_variant(self, unit_id: str, variant: Dict[str, Any]) -> bool:
        self._require_transport()
        if not hasattr(self.transport, "set_doctrine_variant"):
            raise RuntimeError("Configured transport does not support set_doctrine_variant().")
        return bool(self.transport.set_doctrine_variant(unit_id, variant))

    def run_training_candidate(
        self,
        candidate_dict: Dict[str, Any],
        episode_path: str,
        eval_seeds: List[int],
        agent_id: str = "training_candidate",
    ) -> Dict[str, Any]:
        self._require_transport()

        unit_variants: Dict[str, Any] = candidate_dict.get("unit_doctrine_variants", {})
        if not unit_variants:
            raise RuntimeError("run_training_candidate() requires unit_doctrine_variants.")

        per_seed_results: List[Dict[str, Any]] = []
        for seed in eval_seeds:
            episode = self.load_episode(episode_path, seed)
            if not episode:
                raise RuntimeError(f"Failed to load episode {episode_path!r} for seed {seed}.")

            for unit_id, variant in unit_variants.items():
                self.set_doctrine_variant(str(unit_id), dict(variant))

            time_limit_ticks = int(episode.get("time_limit_ticks", 0))
            if time_limit_ticks > 0:
                self.step_ticks(time_limit_ticks)

            result = self.evaluate_episode(agent_id=f"{agent_id}_seed_{seed}", track_type="doctrine")
            per_seed_results.append(
                {
                    "seed": seed,
                    "result": result,
                    "score_total": float(result.get("score_total", 0.0)),
                    "outcome": str(result.get("outcome", "unknown")),
                    "friendly_survival": float(result.get("score_breakdown", {}).get("friendly_survival", 0.0)),
                }
            )

        if not per_seed_results:
            raise RuntimeError("run_training_candidate() expected at least one evaluation seed.")

        mean_score_total = round(
            sum(entry["score_total"] for entry in per_seed_results) / float(len(per_seed_results)),
            3,
        )
        success_rate = round(
            sum(1 for entry in per_seed_results if entry["outcome"] == "success") / float(len(per_seed_results)),
            3,
        )
        mean_friendly_survival = round(
            sum(entry["friendly_survival"] for entry in per_seed_results) / float(len(per_seed_results)),
            3,
        )
        return {
            "candidate_id": candidate_dict.get("candidate_id", ""),
            "episode_path": episode_path,
            "track_type": "doctrine",
            "eval_seeds": list(eval_seeds),
            "mean_score_total": mean_score_total,
            "success_rate": success_rate,
            "mean_friendly_survival": mean_friendly_survival,
            "seed_results": per_seed_results,
        }

    @staticmethod
    def compare_runs(first_result: Dict[str, Any], second_result: Dict[str, Any]) -> Dict[str, Any]:
        first_score = float(first_result.get("score_total", 0.0))
        second_score = float(second_result.get("score_total", 0.0))
        return {
            "first_agent_id": first_result.get("agent_id", ""),
            "second_agent_id": second_result.get("agent_id", ""),
            "first_outcome": first_result.get("outcome", ""),
            "second_outcome": second_result.get("outcome", ""),
            "score_delta": round(second_score - first_score, 1),
            "first_score": first_score,
            "second_score": second_score,
        }

    def _require_transport(self) -> None:
        if self.transport is None:
            raise RuntimeError("No transport configured.")
