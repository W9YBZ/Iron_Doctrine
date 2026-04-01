from __future__ import annotations

import sys
from pathlib import Path


PROJECT_ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
SDK_ROOT = PROJECT_ROOT / "tools" / "python_sdk"
if str(SDK_ROOT) not in sys.path:
    sys.path.insert(0, str(SDK_ROOT))

from client import CommandRequest, IronDoctrineClient


def main() -> None:
    client = IronDoctrineClient.local_headless(project_root=PROJECT_ROOT)
    stage_contact_demo(client)

    observation = client.get_observation("blue")
    friendlies = observation.get("visible_friendly_units", [])
    if not friendlies:
        raise RuntimeError("No blue units found in the initial observation")

    print("Initial friendly units:")
    for unit in friendlies:
        print(f"  - {unit['unit_id']}: {unit['display_name']} @ {unit['position']}")

    print()
    print("Staged contact demo:")
    print("  - recon starts near ridge contact")
    print("  - armor is pushed into support range")
    print("  - infantry advances on the village objective")

    client.issue_command(
        CommandRequest(
            unit_id="blue_recon_1",
            command_type="move",
            target_position=(928.0, 544.0),
            priority=96,
            issuer="python_demo",
        )
    )
    client.issue_command(
        CommandRequest(
            unit_id="blue_inf_1",
            command_type="occupy",
            priority=90,
            issuer="python_demo",
        )
    )
    client.issue_command(
        CommandRequest(
            unit_id="blue_tank_1",
            command_type="move",
            target_position=(848.0, 736.0),
            priority=92,
            issuer="python_demo",
        )
    )
    client.step_ticks(12)

    updated_observation = client.get_observation("blue")
    visible_enemies = updated_observation.get("visible_enemy_units", [])
    if visible_enemies:
        first_enemy = visible_enemies[0]
        print(f"Enemy contact detected: {first_enemy['unit_id']} {first_enemy['display_name']}")
        client.issue_command(
            CommandRequest(
                unit_id="blue_tank_1",
                command_type="engage",
                target_unit_id=first_enemy["unit_id"],
                priority=99,
                issuer="python_demo",
            )
        )
        client.issue_command(
            CommandRequest(
                unit_id="blue_recon_1",
                command_type="engage",
                target_unit_id=first_enemy["unit_id"],
                priority=98,
                issuer="python_demo",
            )
        )
        client.step_ticks(18)
    else:
        print("No visible enemies after the staged push.")

    summary = client.get_state_summary()
    events = client.get_recent_events(10)

    print()
    print("State summary:")
    print(f"  Scenario: {summary['scenario_id']}")
    print(f"  Time: {summary['sim_time']:.1f}s")
    print(f"  Tick: {summary['tick_count']}")
    print(f"  Events logged: {summary['events']}")
    print(f"  Decisions logged: {summary['decisions']}")

    print()
    print("Blue unit snapshot:")
    for unit in summary.get("units", []):
        if unit["team_id"] != "blue":
            continue
        print(
            "  - {unit_id}: task={current_task} cmd={active_command} hp={health} pos=({x:.1f}, {y:.1f})".format(
                unit_id=unit["unit_id"],
                current_task=unit["current_task"],
                active_command=unit["active_command"],
                health=unit["health"],
                x=unit["position"]["x"],
                y=unit["position"]["y"],
            )
        )

    print()
    print("Recent events:")
    for event in events:
        print(f"  - [{event.get('time', 0.0):.1f}] {event.get('type', 'event')} {event.get('payload', {})}")


def stage_contact_demo(client: IronDoctrineClient) -> None:
    client.debug_set_unit_position("blue_tank_1", (760.0, 760.0))
    client.debug_set_unit_position("blue_recon_1", (860.0, 560.0))


if __name__ == "__main__":
    main()
