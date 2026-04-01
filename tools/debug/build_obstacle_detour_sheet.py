from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
DET_DIR = ROOT / ".logs" / "capture" / "obstacle_detour"
MANIFEST_PATH = DET_DIR / "detour_manifest.json"
OUTPUT_PATH = ROOT / ".logs" / "capture" / "obstacle_detour_sheet.png"

PANEL_HEIGHT = 150
FRAME_GAP = 18
MARGIN = 20
TEXT = "#f4f6f8"
MUTED = "#98a2b3"
BG = "#0d1117"
PANEL_BG = "#10151c"
DIRECT = "#ff6b8a"
PATH = "#74ecf2"
GOAL = "#ffd166"


def load_font(size: int):
    for candidate in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size=size)
    return ImageFont.load_default()


TITLE_FONT = load_font(28)
BODY_FONT = load_font(18)
SMALL_FONT = load_font(16)


def text_size(draw: ImageDraw.ImageDraw, text: str, font) -> tuple[int, int]:
    box = draw.textbbox((0, 0), text, font=font)
    return box[2] - box[0], box[3] - box[1]


def caption_for(entry: dict) -> str:
    tick = entry["requested_tick"]
    cell = entry["current_cell"]
    path = entry["path_summary"]
    return (
        f"t+{entry['sim_time']:.1f}s  cell ({cell['x']},{cell['y']})  "
        f"path {path.get('path_length', 0)} cells  "
        f"road {path.get('road_cells_used', 0)}  "
        f"detour {path.get('detour_ratio', 0.0)}x"
    )


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    frames = [Image.open(DET_DIR / f"detour_frame_{entry['frame_index']:02d}.png").convert("RGBA") for entry in manifest]
    frame_width, frame_height = frames[0].size
    sheet_width = MARGIN * 2 + frame_width * 2 + FRAME_GAP
    rows = (len(frames) + 1) // 2
    row_height = frame_height + PANEL_HEIGHT
    sheet_height = MARGIN * 2 + rows * row_height + FRAME_GAP * (rows - 1)

    sheet = Image.new("RGBA", (sheet_width, sheet_height), BG)
    draw = ImageDraw.Draw(sheet)

    title = "Obstacle Detour Demo"
    subtitle = "Pink = direct blocked line | Cyan = actual planned path around the building block"
    draw.text((MARGIN, 10), title, font=TITLE_FONT, fill=TEXT)
    draw.text((MARGIN, 48), subtitle, font=BODY_FONT, fill=MUTED)

    start_y = 86
    for index, (entry, frame) in enumerate(zip(manifest, frames)):
        row = index // 2
        col = index % 2
        x = MARGIN + col * (frame_width + FRAME_GAP)
        y = start_y + row * (row_height + FRAME_GAP)
        sheet.alpha_composite(frame, (x, y))

        panel_rect = (x, y + frame_height, x + frame_width, y + frame_height + PANEL_HEIGHT)
        draw.rounded_rectangle(panel_rect, radius=14, fill=PANEL_BG)
        draw.text((x + 14, y + frame_height + 12), f"Frame {entry['frame_index']:02d}", font=BODY_FONT, fill=TEXT)
        draw.text((x + 14, y + frame_height + 42), caption_for(entry), font=SMALL_FONT, fill=MUTED)
        draw.text(
            (x + 14, y + frame_height + 70),
            f"Reason: {entry.get('path_reason', 'direct')}  Start: ({entry['start_cell']['x']},{entry['start_cell']['y']})  Goal: ({entry['goal_cell']['x']},{entry['goal_cell']['y']})",
            font=SMALL_FONT,
            fill=MUTED,
        )
        draw.text(
            (x + 14, y + frame_height + 98),
            "Interpretation: the straight line cuts through the building, so the tank routes around it on the grid path.",
            font=SMALL_FONT,
            fill=TEXT,
        )

    sheet.save(OUTPUT_PATH)


if __name__ == "__main__":
    main()
