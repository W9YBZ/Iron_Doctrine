from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
SEQUENCE_DIR = ROOT / ".logs" / "capture" / "sequence"
MANIFEST_PATH = SEQUENCE_DIR / "sequence_manifest.json"
OUTPUT_PATH = ROOT / ".logs" / "capture" / "iron_doctrine_ingame_ui_snapshot.png"

BG = "#0d1117"
PANEL = "#10151cee"
TEXT = "#f4f6f8"
MUTED = "#98a2b3"
BLUE = "#4da9eb"
RED = "#f26d62"
YELLOW = "#ffd166"
ORANGE = "#f2994a"
PINK = "#ff4d6d"
TEAL = "#8bd3dd"
LILAC = "#cdb4db"


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size=size)
    return ImageFont.load_default()


TITLE_FONT = load_font(24)
BODY_FONT = load_font(18)
SMALL_FONT = load_font(15)


def short_unit_name(name: str) -> str:
    replacements = {
        "Infantry ": "INF-",
        "Scout ": "SCT-",
        "Tank ": "TNK-",
        "Light ": "LT-",
    }
    short = name
    for source, target in replacements.items():
        short = short.replace(source, target)
    return short


def command_label(command: str) -> str:
    mapping = {
        "move": "MOVE",
        "occupy": "OCCUPY",
        "withdraw": "WITHDRAW",
        "engage": "ATTACK",
        "hold": "HOLD",
        "none": "IDLE",
    }
    return mapping.get(command, command.upper())


def event_color(event_type: str) -> str:
    return {
        "enemy_spotted": YELLOW,
        "unit_hit": "#ff6b6b",
        "suppression_high": ORANGE,
        "unit_destroyed": PINK,
        "unit_garrisoned": TEAL,
        "unit_ungarrisoned": LILAC,
        "path_planned": "#a8dadc",
        "contact_lost": "#f7b267",
    }.get(event_type, MUTED)


def event_marker(event_type: str) -> str:
    return {
        "enemy_spotted": "SPOT",
        "unit_hit": "HIT",
        "suppression_high": "SUP",
        "unit_destroyed": "KILL",
        "unit_garrisoned": "BLDG",
        "unit_ungarrisoned": "EXIT",
        "path_planned": "PATH",
        "contact_lost": "LOST",
    }.get(event_type, event_type.upper())


def visibility_reason_text(reason: str) -> str:
    return {
        "visible": "contact in sight",
        "out_of_range": "target beyond effective range",
        "soft_concealed": "soft concealment from woods or hedge",
        "occluded": "hard blocked by wall or building",
        "unknown": "no recent sighting reason",
        "": "no recent sighting reason",
    }.get(reason, reason.replace("_", " "))


def path_reason_text(reason: str) -> str:
    return {
        "road_priority": "using road priority for wheeled speed",
        "road_assist": "using roads where tracked movement benefits",
        "mixed_route": "mixing road and cross-country movement",
        "same_cell": "already at the destination cell",
        "goal_blocked": "target cell is blocked",
        "no_path": "no valid route to target",
        "out_of_bounds": "target lies outside the map",
        "direct": "taking the most direct route",
        "": "taking the most direct route",
    }.get(reason, reason.replace("_", " "))


def text_size(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont) -> tuple[int, int]:
    box = draw.textbbox((0, 0), text, font=font)
    return box[2] - box[0], box[3] - box[1]


def draw_panel(draw: ImageDraw.ImageDraw, rect: tuple[int, int, int, int], title: str) -> tuple[int, int]:
    draw.rounded_rectangle(rect, radius=16, fill=PANEL)
    x0, y0, _, _ = rect
    draw.text((x0 + 16, y0 + 14), title, font=TITLE_FONT, fill=TEXT)
    return x0 + 16, y0 + 52


def draw_badge(draw: ImageDraw.ImageDraw, pos: tuple[int, int], text: str, fill: str, font: ImageFont.ImageFont = SMALL_FONT) -> None:
    width, height = text_size(draw, text, font)
    x, y = pos
    draw.rounded_rectangle((x, y, x + width + 20, y + height + 12), radius=8, fill=fill)
    draw.text((x + 10, y + 5), text, font=font, fill=BG)


def unit_map(entry: dict) -> dict[str, dict]:
    return {unit["unit_id"]: unit for unit in entry["blue_units"] + entry["red_units"]}


def interesting_events(entry: dict) -> list[dict]:
    return [
        event
        for event in entry.get("recent_event_details", [])
        if event.get("type") in {"enemy_spotted", "unit_hit", "suppression_high", "unit_destroyed", "unit_garrisoned", "path_planned", "contact_lost"}
    ]


def choose_frame(manifest: list[dict]) -> dict:
    best = None
    best_score = -1
    for entry in manifest:
        score = 0.0
        for event in interesting_events(entry):
            score += {
                "unit_garrisoned": 4.0,
                "unit_hit": 3.0,
                "enemy_spotted": 2.5,
                "suppression_high": 2.0,
                "path_planned": 1.0,
                "contact_lost": 0.4,
            }.get(event.get("type", ""), 0.5)
        score += sum(1 for unit in entry["blue_units"] if unit.get("path_reason") in {"road_priority", "road_assist"})
        score += sum(1 for unit in entry["blue_units"] if unit.get("occupancy_state") == "garrisoned")
        if any(unit.get("occupancy_state") == "garrisoned" for unit in entry["blue_units"]) and any(unit.get("path_reason") in {"road_priority", "road_assist"} for unit in entry["blue_units"]):
            score += 6.0
        if score > best_score:
            best = entry
            best_score = score
    return best or manifest[0]


def choose_focus_unit(entry: dict) -> dict:
    blue_units = entry["blue_units"]
    path_units = [unit for unit in blue_units if unit.get("path_reason") in {"road_priority", "road_assist"}]
    if path_units:
        return path_units[0]
    garrisoned = [unit for unit in blue_units if unit.get("occupancy_state") == "garrisoned"]
    if garrisoned:
        return garrisoned[0]
    visible = [unit for unit in blue_units if unit["visible_contacts"] > 0]
    if visible:
        return max(visible, key=lambda unit: unit["visible_contacts"])
    manual = [unit for unit in blue_units if unit["manual_control"]]
    if manual:
        return manual[0]
    return blue_units[0]


def event_line(event: dict, units: dict[str, dict]) -> str:
    event_type = event.get("type", "event")
    payload = event.get("payload", {})
    time_text = f"[{event.get('time', 0.0):.1f}]"
    if event_type == "enemy_spotted":
        return f"{time_text} {short_unit_name(units[payload['spotter_id']]['display_name'])} spotted {short_unit_name(units[payload['enemy_id']]['display_name'])}"
    if event_type == "unit_hit":
        return f"{time_text} {short_unit_name(units[payload['attacker_id']]['display_name'])} hit {short_unit_name(units[payload['target_id']]['display_name'])} for {payload.get('damage', 0)}"
    if event_type == "suppression_high":
        return f"{time_text} {short_unit_name(units[payload['unit_id']]['display_name'])} suppressed"
    if event_type == "unit_destroyed":
        return f"{time_text} {short_unit_name(units[payload['by']]['display_name'])} destroyed {short_unit_name(units[payload['unit_id']]['display_name'])}"
    if event_type == "unit_garrisoned":
        return f"{time_text} {short_unit_name(units[payload['unit_id']]['display_name'])} entered building"
    if event_type == "path_planned":
        return f"{time_text} {short_unit_name(units[payload['unit_id']]['display_name'])} planned {path_reason_text(str(payload.get('reason', 'direct')))}"
    if event_type == "contact_lost":
        return f"{time_text} {short_unit_name(units[payload['unit_id']]['display_name'])} lost contact: {visibility_reason_text(str(payload.get('reason', 'unknown')))}"
    return f"{time_text} {event_type}"


def unit_position(unit: dict) -> tuple[int, int]:
    return int(unit["position"]["x"]), int(unit["position"]["y"])


def draw_event_highlights(draw: ImageDraw.ImageDraw, entry: dict, units: dict[str, dict]) -> None:
    for index, event in enumerate(interesting_events(entry)):
        event_type = event["type"]
        payload = event["payload"]
        color = event_color(event_type)
        label = event_marker(event_type)
        y_offset = index * 14

        if event_type in {"enemy_spotted", "unit_hit"}:
            if event_type == "enemy_spotted":
                from_unit = units.get(payload.get("spotter_id", ""))
                to_unit = units.get(payload.get("enemy_id", ""))
            else:
                from_unit = units.get(payload.get("attacker_id", ""))
                to_unit = units.get(payload.get("target_id", ""))
            if not from_unit or not to_unit:
                continue
            fx, fy = unit_position(from_unit)
            tx, ty = unit_position(to_unit)
            draw.line((fx, fy, tx, ty), fill=color, width=4)
            draw.ellipse((fx - 26, fy - 26, fx + 26, fy + 26), outline=color, width=4)
            draw.ellipse((tx - 30, ty - 30, tx + 30, ty + 30), outline=color, width=5)
            draw_badge(draw, ((fx + tx) // 2 - 24, max(24, (fy + ty) // 2 - 20 - y_offset)), label, color)
        elif event_type in {"suppression_high", "unit_destroyed", "unit_garrisoned", "path_planned", "contact_lost"}:
            target_unit_id = payload.get("unit_id", "")
            if event_type == "path_planned":
                target_unit_id = payload.get("unit_id", "")
            target = units.get(payload.get("unit_id", ""))
            if not target:
                continue
            tx, ty = unit_position(target)
            draw.ellipse((tx - 42, ty - 42, tx + 42, ty + 42), outline=color, width=6)
            if event_type == "unit_destroyed":
                draw.line((tx - 18, ty - 18, tx + 18, ty + 18), fill=color, width=6)
                draw.line((tx - 18, ty + 18, tx + 18, ty - 18), fill=color, width=6)
            draw_badge(draw, (tx + 28, max(24, ty - 24 - y_offset)), label, color)


def draw_unit_labels(draw: ImageDraw.ImageDraw, entry: dict) -> None:
    for unit in entry["blue_units"] + entry["red_units"]:
        x, y = unit_position(unit)
        fill = BLUE if unit["team_id"] == "blue" else RED
        label = f"{short_unit_name(unit['display_name'])} {command_label(unit['active_command'])}"
        if unit.get("occupancy_state") == "garrisoned":
            label += " GARRISON"
        draw_badge(draw, (x + 20, y - 34 if unit["team_id"] == "blue" else y + 12), label, fill)


def render_snapshot(entry: dict, frame_path: Path) -> Image.Image:
    image = Image.open(frame_path).convert("RGBA")
    draw = ImageDraw.Draw(image)
    units = unit_map(entry)
    focus = choose_focus_unit(entry)

    draw_event_highlights(draw, entry, units)
    draw_unit_labels(draw, entry)

    hud_rect = (18, 18, 690, 250)
    hx, hy = draw_panel(draw, hud_rect, "Iron Doctrine")
    draw.text((hx, hy), f"Time {entry['sim_time']:.1f}s", font=BODY_FONT, fill=MUTED)
    hy += 28
    draw.text((hx, hy), f"Selection: {short_unit_name(focus['display_name'])} | Task: {focus['task']}", font=BODY_FONT, fill=TEXT)
    hy += 28
    draw.text((hx, hy), f"Command: {command_label(focus['active_command'])} | Mode: {'manual' if focus['manual_control'] else 'doctrine'}", font=BODY_FONT, fill=TEXT)
    hy += 28
    draw.text((hx, hy), f"HP {focus['health']} | Supp {focus['suppression']} | Visible contacts {focus['visible_contacts']}", font=BODY_FONT, fill=TEXT)
    hy += 28
    draw.text((hx, hy), f"Posture {focus.get('occupancy_state', 'field')} | Terrain {focus.get('current_ground_type', 'open')} / {focus.get('current_feature_type', 'none')}", font=BODY_FONT, fill=TEXT)
    hy += 28
    draw.text((hx, hy), f"Route: {path_reason_text(str(focus.get('path_reason', 'direct')))}", font=SMALL_FONT, fill=TEXT)
    hy += 22
    draw.text((hx, hy), f"Sight: {visibility_reason_text(str(focus.get('last_visibility_reason', 'unknown')))}", font=SMALL_FONT, fill=TEXT)

    replay_rect = (image.width - 470, 18, image.width - 18, 224)
    rx, ry = draw_panel(draw, replay_rect, "Replay / Debug")
    draw.text((rx, ry), f"Frame {entry['frame_index']:02d}", font=BODY_FONT, fill=TEXT)
    ry += 28
    draw.text((rx, ry), f"Blue units {len(entry['blue_units'])} | Red units {len(entry['red_units'])}", font=BODY_FONT, fill=MUTED)
    ry += 28
    draw.text((rx, ry), f"Key events {len(interesting_events(entry))}", font=BODY_FONT, fill=TEXT)
    ry += 28
    draw.text((rx, ry), "Legend: SPOT / HIT / BLDG / PATH / LOST", font=BODY_FONT, fill=MUTED)
    ry += 28
    draw.text((rx, ry), f"Vision {focus.get('vision_range', 0)} -> {focus.get('effective_vision_range', 0)}", font=BODY_FONT, fill=TEXT)

    event_rect = (image.width - 420, image.height - 300, image.width - 18, image.height - 18)
    ex, ey = draw_panel(draw, event_rect, "Recent Events")
    lines = interesting_events(entry)
    if not lines:
        draw.text((ex, ey), "No combat events in this frame.", font=BODY_FONT, fill=MUTED)
    else:
        for event in lines[:6]:
            line = event_line(event, units)
            draw.text((ex, ey), line, font=SMALL_FONT, fill=TEXT)
            ey += 24

    return image


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    entry = choose_frame(manifest)
    frame_path = SEQUENCE_DIR / f"frame_{entry['frame_index']:02d}.png"
    image = render_snapshot(entry, frame_path)
    image.save(OUTPUT_PATH)


if __name__ == "__main__":
    main()
