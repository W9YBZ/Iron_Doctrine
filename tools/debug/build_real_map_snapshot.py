from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
BASE_IMAGE = ROOT / ".logs" / "capture" / "real_map_crossroads_snapshot_base.png"
META_PATH = ROOT / ".logs" / "capture" / "real_map_crossroads_snapshot.json"
OUTPUT_PATH = ROOT / ".logs" / "capture" / "real_map_crossroads_snapshot.png"

BG = "#0b1117"
PANEL = "#10171fe8"
TEXT = "#f4f6f8"
MUTED = "#9aa7b5"
BLUE = "#4da9eb"
RED = "#f26d62"
YELLOW = "#ffd166"
ROAD = "#b09f85"
BUILDING = "#7f625a"
HILL = "#6ac0c8"
OPEN = "#334333"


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


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Build an annotated preview around a base real-map snapshot.")
    parser.add_argument("--base-image", default=str(BASE_IMAGE))
    parser.add_argument("--meta", default=str(META_PATH))
    parser.add_argument("--output", default=str(OUTPUT_PATH))
    parser.add_argument("--title", default="Real Map Import View")
    parser.add_argument("--subtitle", default="Goal: imported roads + buildings + hill")
    return parser.parse_args()


def draw_panel(draw: ImageDraw.ImageDraw, rect: tuple[int, int, int, int], title: str) -> tuple[int, int]:
    draw.rounded_rectangle(rect, radius=16, fill=PANEL)
    x0, y0, _, _ = rect
    draw.text((x0 + 16, y0 + 14), title, font=TITLE_FONT, fill=TEXT)
    return x0 + 16, y0 + 52


def draw_swatch(draw: ImageDraw.ImageDraw, x: int, y: int, color: str, label: str, note: str) -> int:
    draw.rounded_rectangle((x, y, x + 26, y + 26), radius=6, fill=color)
    draw.text((x + 38, y + 1), label, font=BODY_FONT, fill=TEXT)
    draw.text((x + 38, y + 24), note, font=SMALL_FONT, fill=MUTED)
    return y + 54


def draw_unit_label(draw: ImageDraw.ImageDraw, unit: dict) -> None:
    x = int(unit["x"])
    y = int(unit["y"])
    fill = BLUE if unit["team_id"] == "blue" else RED
    label = f"{unit['unit_id']}  {unit['active_command'].upper()}"
    if unit.get("occupancy_state") == "garrisoned":
        label += "  GARRISON"
    if unit.get("path_reason"):
        label += f"  {unit['path_reason']}"
    box = draw.textbbox((0, 0), label, font=SMALL_FONT)
    width = box[2] - box[0]
    draw.rounded_rectangle((x + 18, y - 20, x + width + 34, y + 4), radius=7, fill="#0b1117cc")
    draw.text((x + 26, y - 17), label, font=SMALL_FONT, fill=fill)


def main() -> None:
    args = parse_args()
    base_image = Path(args.base_image)
    meta_path = Path(args.meta)
    output_path = Path(args.output)
    image = Image.open(base_image).convert("RGBA")
    meta = json.loads(meta_path.read_text(encoding="utf-8"))

    canvas = Image.new("RGBA", (image.width + 420, image.height), BG)
    canvas.paste(image, (0, 0))
    draw = ImageDraw.Draw(canvas)

    title_x, title_y = draw_panel(draw, (image.width + 18, 18, image.width + 402, 270), args.title)
    draw.text((title_x, title_y), f"Scenario: {meta['scenario_id']}", font=BODY_FONT, fill=TEXT)
    draw.text((title_x, title_y + 28), f"Map: {meta['map_id']}", font=BODY_FONT, fill=TEXT)
    draw.text((title_x, title_y + 56), f"Scale: {meta['meters_per_cell']:.0f}m / cell", font=BODY_FONT, fill=TEXT)
    draw.text((title_x, title_y + 84), args.subtitle, font=BODY_FONT, fill=TEXT)

    legend_x, legend_y = draw_panel(draw, (image.width + 18, 292, image.width + 402, 596), "Legend")
    legend_y = draw_swatch(draw, legend_x, legend_y, ROAD, "Road", "compiled from frozen drivable centerlines")
    legend_y = draw_swatch(draw, legend_x, legend_y, BUILDING, "Building", "compiled from frozen footprints")
    legend_y = draw_swatch(draw, legend_x, legend_y, HILL, "Hill", "compiled from frozen elevation grid")
    legend_y = draw_swatch(draw, legend_x, legend_y, OPEN, "Open", "default ground cell")
    legend_y = draw_swatch(draw, legend_x, legend_y, BLUE, "Blue NATO symbol", "friendly APP-6 unit marker")
    draw_swatch(draw, legend_x, legend_y, RED, "Red NATO symbol", "hostile APP-6 unit marker")

    units_x, units_y = draw_panel(draw, (image.width + 18, 618, image.width + 402, image.height - 18), "Unit Notes")
    objective_lines = []
    for objective in meta.get("objectives", []):
        controller = str(objective.get("controller", "neutral"))
        capture_team = str(objective.get("capture_team", ""))
        remaining = int(objective.get("remaining_ticks", 0))
        threshold = int(objective.get("capture_threshold_ticks", 0))
        progress = max(threshold - remaining, 0) if capture_team else 0
        line = f"{objective['id']}: {controller}"
        if capture_team:
            line += f" ({capture_team} {progress}/{threshold})"
        objective_lines.append(line)
    hill_units = [unit["unit_id"] for unit in meta.get("units", []) if unit.get("current_ground_type") == "hill"]
    road_units = [unit["unit_id"] for unit in meta.get("units", []) if unit.get("current_ground_type") == "road"]
    notes = [
        ("Objective state: " + " | ".join(objective_lines)) if objective_lines else "No objective state available in this snapshot.",
        ("Units on imported hill cells: " + ", ".join(hill_units)) if hill_units else "No unit currently sits on a hill cell in this snapshot.",
        ("Units on imported road cells: " + ", ".join(road_units)) if road_units else "No unit currently sits on a road cell in this snapshot.",
        "White lines show active move / occupy / withdraw targets.",
        "Yellow rings mark authored objectives.",
    ]
    for note in notes:
        draw.text((units_x, units_y), f"- {note}", font=BODY_FONT, fill=TEXT)
        units_y += 30

    map_draw = ImageDraw.Draw(canvas)
    for objective in meta.get("objectives", []):
        ox = int(objective["x"])
        oy = int(objective["y"])
        label = objective["id"]
        map_draw.rounded_rectangle((ox + 20, oy - 14, ox + 20 + len(label) * 9 + 14, oy + 10), radius=7, fill="#0b1117cc")
        map_draw.text((ox + 28, oy - 11), label, font=SMALL_FONT, fill=YELLOW)

    for unit in meta.get("units", []):
        draw_unit_label(map_draw, unit)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output_path)
    print(f"Annotated snapshot saved to {output_path}")


if __name__ == "__main__":
    main()
