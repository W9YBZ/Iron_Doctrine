from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
SEQUENCE_DIR = ROOT / ".logs" / "capture" / "sequence"
MANIFEST_PATH = SEQUENCE_DIR / "sequence_manifest.json"
DEBUG_DIR = SEQUENCE_DIR / "storyboard_frames"
OUTPUT_SHEET = ROOT / ".logs" / "capture" / "iron_doctrine_storyboard_sheet.png"

PANEL_WIDTH = 560
PANEL_PADDING = 20
FRAME_MARGIN = 16
SHEET_COLUMNS = 3
SHEET_ROWS = 4
SHEET_SCALE = 0.44
RESAMPLING = getattr(Image, "Resampling", Image).LANCZOS

BG = "#0d1117"
PANEL_BG = "#10151c"
TEXT = "#f4f6f8"
MUTED = "#98a2b3"
BLUE = "#4da9eb"
RED = "#f26d62"
OBJECTIVE = "#e7c94c"
LEGEND_COLORS = {
    "move": "#d6dee6",
    "occupy": "#f2c94c",
    "withdraw": "#f2994a",
    "engage": "#eb5757",
    "hold": "#6fcf97",
    "none": "#6b7280",
}
EVENT_COLORS = {
    "enemy_spotted": "#ffd166",
    "unit_hit": "#ff6b6b",
    "suppression_high": "#f2994a",
    "unit_destroyed": "#ff4d6d",
}
EVENT_LABELS = {
    "enemy_spotted": "SPOT",
    "unit_hit": "HIT",
    "suppression_high": "SUP",
    "unit_destroyed": "KILL",
}


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for candidate in candidates:
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size=size)
    return ImageFont.load_default()


TITLE_FONT = load_font(24)
BODY_FONT = load_font(17)
SMALL_FONT = load_font(15)


def short_command_name(command: str) -> str:
    mapping = {
        "move": "MOVE",
        "occupy": "OCC",
        "withdraw": "WDR",
        "engage": "ATK",
        "hold": "HOLD",
        "none": "IDLE",
    }
    return mapping.get(command, command.upper())


def short_unit_name(name: str) -> str:
    replacements = {
        "Infantry ": "INF-",
        "Recon ": "REC-",
        "Tank ": "TNK-",
        "Militia ": "MIL-",
        "AT Team ": "AT-",
    }
    short = name
    for source, target in replacements.items():
        short = short.replace(source, target)
    return short


def get_text_size(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont) -> tuple[int, int]:
    box = draw.textbbox((0, 0), text, font=font)
    return box[2] - box[0], box[3] - box[1]


def draw_badge(
    draw: ImageDraw.ImageDraw,
    origin: tuple[int, int],
    text: str,
    fill: str,
    font: ImageFont.ImageFont,
    text_fill: str = TEXT,
) -> tuple[int, int]:
    width, height = get_text_size(draw, text, font)
    pad_x = 10
    pad_y = 6
    x0, y0 = origin
    x1 = x0 + width + pad_x * 2
    y1 = y0 + height + pad_y * 2
    draw.rounded_rectangle((x0, y0, x1, y1), radius=8, fill=fill)
    draw.text((x0 + pad_x, y0 + pad_y - 1), text, font=font, fill=text_fill)
    return x1, y1


def draw_outlined_text(
    draw: ImageDraw.ImageDraw,
    position: tuple[int, int],
    text: str,
    font: ImageFont.ImageFont,
    fill: str,
    stroke_fill: str = BG,
    stroke_width: int = 3,
) -> None:
    draw.text(position, text, font=font, fill=fill, stroke_fill=stroke_fill, stroke_width=stroke_width)


def build_panel_lines(entry: dict) -> list[str]:
    lines: list[str] = []
    lines.append("Blue")
    for unit in entry["blue_units"]:
        manual = "M" if unit["manual_control"] else "D"
        lines.append(
            f"{short_unit_name(unit['display_name'])} {short_command_name(unit['active_command'])} "
            f"HP{unit['health']} SUP{unit['suppression']} VIS{unit['visible_contacts']} {manual}"
        )
    lines.append("")
    lines.append("Red")
    for unit in entry["red_units"]:
        lines.append(
            f"{short_unit_name(unit['display_name'])} {short_command_name(unit['active_command'])} "
            f"HP{unit['health']} SUP{unit['suppression']} VIS{unit['visible_contacts']}"
        )
    lines.append("")
    lines.append("Recent Events")
    event_lines = build_recent_event_lines(entry)
    if event_lines:
        lines.extend(event_lines)
    else:
        lines.append("none")
    return lines


def unit_index(entry: dict) -> dict[str, dict]:
    return {unit["unit_id"]: unit for unit in entry["blue_units"] + entry["red_units"]}


def build_recent_event_lines(entry: dict) -> list[str]:
    units = unit_index(entry)
    lines: list[str] = []
    for event in entry.get("recent_event_details", []):
        event_type = event.get("type", "event")
        payload = event.get("payload", {})
        time_text = f"{event.get('time', 0.0):.1f}s"
        if event_type == "enemy_spotted":
            spotter = short_unit_name(units.get(payload.get("spotter_id", ""), {}).get("display_name", payload.get("spotter_id", "?")))
            enemy = short_unit_name(units.get(payload.get("enemy_id", ""), {}).get("display_name", payload.get("enemy_id", "?")))
            lines.append(f"{time_text} SPOT {spotter} -> {enemy}")
        elif event_type == "unit_hit":
            attacker = short_unit_name(units.get(payload.get("attacker_id", ""), {}).get("display_name", payload.get("attacker_id", "?")))
            target = short_unit_name(units.get(payload.get("target_id", ""), {}).get("display_name", payload.get("target_id", "?")))
            damage = payload.get("damage", 0)
            lines.append(f"{time_text} HIT {attacker} -> {target} ({damage})")
        elif event_type == "suppression_high":
            unit_name = short_unit_name(units.get(payload.get("unit_id", ""), {}).get("display_name", payload.get("unit_id", "?")))
            suppression = payload.get("suppression", 0)
            lines.append(f"{time_text} SUP {unit_name} ({suppression})")
        elif event_type == "unit_destroyed":
            target = short_unit_name(units.get(payload.get("unit_id", ""), {}).get("display_name", payload.get("unit_id", "?")))
            attacker = short_unit_name(units.get(payload.get("by", ""), {}).get("display_name", payload.get("by", "?")))
            lines.append(f"{time_text} KILL {attacker} x {target}")
    return lines


def render_panel(draw: ImageDraw.ImageDraw, panel_rect: tuple[int, int, int, int], entry: dict) -> None:
    x0, y0, x1, y1 = panel_rect
    draw.rounded_rectangle(panel_rect, radius=16, fill=PANEL_BG)

    cursor_x = x0 + PANEL_PADDING
    cursor_y = y0 + PANEL_PADDING
    draw.text(
        (cursor_x, cursor_y),
        f"Frame {entry['frame_index']:02d}",
        font=TITLE_FONT,
        fill=TEXT,
    )
    cursor_y += 38
    draw.text((cursor_x, cursor_y), f"Sim Time {entry['sim_time']:.1f}s", font=BODY_FONT, fill=MUTED)
    cursor_y += 42

    draw.text((cursor_x, cursor_y), "Legend", font=BODY_FONT, fill=TEXT)
    cursor_y += 30
    for command in ["move", "occupy", "withdraw", "engage", "hold", "none"]:
        _, bottom = draw_badge(
            draw,
            (cursor_x, cursor_y),
            short_command_name(command),
            LEGEND_COLORS[command],
            SMALL_FONT,
        )
        cursor_y = bottom + 10

    cursor_y += 10
    for line in build_panel_lines(entry):
        font = BODY_FONT if line in {"Blue", "Red", "Recent Events"} else SMALL_FONT
        color = TEXT if line in {"Blue", "Red", "Recent Events"} else MUTED
        draw.text((cursor_x, cursor_y), line, font=font, fill=color)
        cursor_y += 28 if font is BODY_FONT else 22
        if cursor_y > y1 - PANEL_PADDING - 20:
            break


def label_anchor(unit: dict, map_width: int, map_height: int) -> tuple[int, int]:
    x = int(unit["position"]["x"])
    y = int(unit["position"]["y"])
    if unit["team_id"] == "blue":
        anchor_x = min(x + 24, map_width - 200)
        anchor_y = max(y - 34, 8)
    else:
        anchor_x = max(x - 180, 8)
        anchor_y = min(y + 18, map_height - 30)
    return anchor_x, anchor_y


def unit_position(unit: dict) -> tuple[int, int]:
    return int(unit["position"]["x"]), int(unit["position"]["y"])


def draw_ring(draw: ImageDraw.ImageDraw, center: tuple[int, int], radius: int, color: str, width: int = 4) -> None:
    x, y = center
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), outline=color, width=width)


def draw_cross(draw: ImageDraw.ImageDraw, center: tuple[int, int], size: int, color: str, width: int = 4) -> None:
    x, y = center
    draw.line((x - size, y - size, x + size, y + size), fill=color, width=width)
    draw.line((x - size, y + size, x + size, y - size), fill=color, width=width)


def render_event_highlights(draw: ImageDraw.ImageDraw, entry: dict, units: dict[str, dict]) -> None:
    for index, event in enumerate(entry.get("recent_event_details", [])):
        event_type = event.get("type", "")
        if event_type not in EVENT_COLORS:
            continue

        color = EVENT_COLORS[event_type]
        label = EVENT_LABELS[event_type]
        payload = event.get("payload", {})
        offset_y = index * 18

        if event_type == "enemy_spotted":
            spotter = units.get(payload.get("spotter_id", ""))
            enemy = units.get(payload.get("enemy_id", ""))
            if spotter and enemy:
                sx, sy = unit_position(spotter)
                ex, ey = unit_position(enemy)
                draw.line((sx, sy, ex, ey), fill=color, width=3)
                draw_ring(draw, (sx, sy), 28, color)
                draw_ring(draw, (ex, ey), 28, color)
                draw_badge(draw, ((sx + ex) // 2 - 24, max(20, (sy + ey) // 2 - 16 - offset_y)), label, color, SMALL_FONT, text_fill=BG)
        elif event_type == "unit_hit":
            attacker = units.get(payload.get("attacker_id", ""))
            target = units.get(payload.get("target_id", ""))
            if attacker and target:
                ax, ay = unit_position(attacker)
                tx, ty = unit_position(target)
                draw.line((ax, ay, tx, ty), fill=color, width=4)
                draw_ring(draw, (tx, ty), 34, color, width=5)
                draw_badge(draw, ((ax + tx) // 2 - 18, max(20, (ay + ty) // 2 - 20 - offset_y)), label, color, SMALL_FONT, text_fill=BG)
        elif event_type == "suppression_high":
            unit = units.get(payload.get("unit_id", ""))
            if unit:
                ux, uy = unit_position(unit)
                draw_ring(draw, (ux, uy), 42, color, width=6)
                draw_badge(draw, (ux + 26, max(12, uy - 52 - offset_y)), label, color, SMALL_FONT, text_fill=BG)
        elif event_type == "unit_destroyed":
            unit = units.get(payload.get("unit_id", ""))
            if unit:
                ux, uy = unit_position(unit)
                draw_ring(draw, (ux, uy), 46, color, width=6)
                draw_cross(draw, (ux, uy), 26, color, width=6)
                draw_badge(draw, (ux + 30, max(12, uy - 18 - offset_y)), label, color, SMALL_FONT, text_fill=BG)


def render_map_overlay(base: Image.Image, entry: dict) -> Image.Image:
    image = base.convert("RGBA")
    draw = ImageDraw.Draw(image)
    map_width, map_height = image.size
    units = unit_index(entry)

    draw.rounded_rectangle((16, 16, 252, 62), radius=12, fill="#121822cc")
    draw.text((30, 26), f"T+{entry['sim_time']:.1f}s", font=BODY_FONT, fill=TEXT)

    for objective in entry.get("objectives", []):
        ox = int(objective["position"]["x"])
        oy = int(objective["position"]["y"])
        label = objective["objective_id"].replace("_", " ").upper()
        draw_outlined_text(draw, (ox + 18, oy - 28), label, SMALL_FONT, OBJECTIVE)

    render_event_highlights(draw, entry, units)

    for unit in entry["blue_units"] + entry["red_units"]:
        x = int(unit["position"]["x"])
        y = int(unit["position"]["y"])
        team_color = BLUE if unit["team_id"] == "blue" else RED
        badge_color = LEGEND_COLORS.get(unit["active_command"], LEGEND_COLORS["none"])
        manual_flag = "M" if unit["manual_control"] else "D"
        label = f"{short_unit_name(unit['display_name'])} {short_command_name(unit['active_command'])} {manual_flag}"

        anchor_x, anchor_y = label_anchor(unit, map_width, map_height)
        draw.line((x, y, anchor_x, anchor_y + 12), fill=team_color, width=2)
        draw_badge(draw, (anchor_x, anchor_y), label, team_color, SMALL_FONT, text_fill=BG)
        draw_badge(draw, (anchor_x, anchor_y + 30), f"HP {unit['health']}  SUP {unit['suppression']}", badge_color, SMALL_FONT, text_fill=BG)

    return image


def render_storyboard_frame(entry: dict, frame_path: Path, output_path: Path) -> None:
    map_image = render_map_overlay(Image.open(frame_path), entry)
    canvas = Image.new("RGBA", (map_image.width + PANEL_WIDTH + FRAME_MARGIN * 3, map_image.height + FRAME_MARGIN * 2), BG)
    canvas.paste(map_image, (FRAME_MARGIN, FRAME_MARGIN))

    panel_rect = (
        map_image.width + FRAME_MARGIN * 2,
        FRAME_MARGIN,
        canvas.width - FRAME_MARGIN,
        canvas.height - FRAME_MARGIN,
    )
    panel = ImageDraw.Draw(canvas)
    render_panel(panel, panel_rect, entry)
    canvas.save(output_path)


def build_sheet(frame_paths: list[Path]) -> None:
    if not frame_paths:
        raise RuntimeError("No storyboard frames were generated")

    rendered = [Image.open(path).convert("RGBA") for path in frame_paths]
    scaled = []
    for image in rendered:
        new_size = (int(image.width * SHEET_SCALE), int(image.height * SHEET_SCALE))
        scaled.append(image.resize(new_size, RESAMPLING))

    cell_width = max(image.width for image in scaled)
    cell_height = max(image.height for image in scaled)
    sheet_width = FRAME_MARGIN + SHEET_COLUMNS * (cell_width + FRAME_MARGIN)
    sheet_height = FRAME_MARGIN + SHEET_ROWS * (cell_height + FRAME_MARGIN)
    sheet = Image.new("RGBA", (sheet_width, sheet_height), BG)

    for index, image in enumerate(scaled):
        col = index % SHEET_COLUMNS
        row = index // SHEET_COLUMNS
        x = FRAME_MARGIN + col * (cell_width + FRAME_MARGIN)
        y = FRAME_MARGIN + row * (cell_height + FRAME_MARGIN)
        sheet.paste(image, (x, y))

    sheet.save(OUTPUT_SHEET)


def main() -> None:
    DEBUG_DIR.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))

    frame_outputs: list[Path] = []
    for entry in manifest:
        frame_name = f"frame_{entry['frame_index']:02d}.png"
        frame_path = SEQUENCE_DIR / frame_name
        output_path = DEBUG_DIR / frame_name
        text_path = DEBUG_DIR / f"frame_{entry['frame_index']:02d}.txt"
        text_path.write_text("\n".join(build_panel_lines(entry)), encoding="utf-8")
        render_storyboard_frame(entry, frame_path, output_path)
        frame_outputs.append(output_path)

    build_sheet(frame_outputs)


if __name__ == "__main__":
    main()
