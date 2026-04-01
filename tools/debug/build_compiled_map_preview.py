from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")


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
    parser = argparse.ArgumentParser(description="Render a simple preview from a compiled map JSON.")
    parser.add_argument("--compiled-map", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--title", default="Compiled Map Preview")
    parser.add_argument("--subtitle", default="")
    return parser.parse_args()


def draw_swatch(draw: ImageDraw.ImageDraw, x: int, y: int, color: str, label: str, note: str) -> int:
    draw.rounded_rectangle((x, y, x + 26, y + 26), radius=6, fill=color)
    draw.text((x + 38, y + 1), label, font=BODY_FONT, fill="#f4f6f8")
    draw.text((x + 38, y + 24), note, font=SMALL_FONT, fill="#9aa7b5")
    return y + 54


def main() -> None:
    args = parse_args()
    compiled_path = Path(args.compiled_map)
    output_path = Path(args.output)
    data = json.loads(compiled_path.read_text(encoding="utf-8"))
    rows_g = data["ground_rows"]
    rows_f = data["feature_rows"]
    cell = int(data.get("cell_size", 32))
    width = len(rows_g[0]) * cell
    height = len(rows_g) * cell
    panel_w = 420

    image = Image.new("RGBA", (width + panel_w, height), "#0b1117")
    draw = ImageDraw.Draw(image)
    colors_ground = {".": "#334333", "r": "#b09f85", "h": "#6ac0c8", "u": "#5a5241", "f": "#285338"}
    colors_feature = {".": None, "b": "#7f625a", "w": "#888888", "e": "#5c8a57", "f": "#1e4024"}
    road_mark = "#efe6cc"

    for y, (ground_row, feature_row) in enumerate(zip(rows_g, rows_f)):
        for x, (ground_symbol, feature_symbol) in enumerate(zip(ground_row, feature_row)):
            x0 = x * cell
            y0 = y * cell
            draw.rectangle((x0, y0, x0 + cell, y0 + cell), fill=colors_ground.get(ground_symbol, "#334333"))
            if ground_symbol == "r":
                cx = x0 + cell // 2
                cy = y0 + cell // 2
                lane = max(cell // 6, 3)
                margin = max(cell // 5, 4)
                draw.rectangle((x0 + margin, cy - lane, x0 + cell - margin, cy + lane), fill="#bca98a")
                draw.line((x0 + margin + 4, cy, x0 + cell - margin - 4, cy), fill=road_mark, width=1 if cell < 24 else 2)
                draw.rectangle((cx - lane, y0 + margin, cx + lane, y0 + cell - margin), fill="#bca98a")
                draw.line((cx, y0 + margin + 4, cx, y0 + cell - margin - 4), fill=road_mark, width=1 if cell < 24 else 2)
            if ground_symbol == "h":
                inset = max(cell // 8, 2)
                draw.rectangle((x0 + inset, y0 + inset, x0 + cell - inset, y0 + cell - inset), outline="#9be3e7", width=2)
            if feature_symbol != ".":
                inset = max(cell // 10, 2)
                draw.rectangle((x0 + inset, y0 + inset, x0 + cell - inset, y0 + cell - inset), fill=colors_feature.get(feature_symbol, "#7f625a"), outline="#e8cfaa", width=1 if cell < 24 else 2)
            draw.rectangle((x0, y0, x0 + cell, y0 + cell), outline=(0, 0, 0, 40))

    px = width + 20
    py = 20
    draw.rounded_rectangle((px, py, width + panel_w - 20, height - 20), radius=16, fill="#10171fe8")
    draw.text((px + 16, py + 14), args.title, font=TITLE_FONT, fill="#f4f6f8")
    py += 60
    meta_lines = [
        f"Map: {data['map_id']}",
        f"Display: {data['display_name']}",
        f"Scale: {float(data['meters_per_cell']):.0f}m / cell",
        f"Grid: {data['map_size']['x']} x {data['map_size']['y']}",
        f"Coverage: {int(data['map_size']['x'] * float(data['meters_per_cell']))}m x {int(data['map_size']['y'] * float(data['meters_per_cell']))}m",
    ]
    if args.subtitle:
        meta_lines.append(args.subtitle)
    for line in meta_lines:
        draw.text((px + 16, py), line, font=SMALL_FONT if line == args.subtitle else BODY_FONT, fill="#f4f6f8")
        py += 24 if line == args.subtitle else 28

    py += 10
    py = draw_swatch(draw, px + 16, py, "#b09f85", "Road", "compiled from OSM highways")
    py = draw_swatch(draw, px + 16, py, "#7f625a", "Building", "compiled from OSM building footprints")
    py = draw_swatch(draw, px + 16, py, "#6ac0c8", "Hill", "present only if elevation was compiled")
    py = draw_swatch(draw, px + 16, py, "#334333", "Open", "default ground cell")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path)
    print(output_path)


if __name__ == "__main__":
    main()
