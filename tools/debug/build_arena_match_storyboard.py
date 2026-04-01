from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


BG = "#0d1117"
PANEL_BG = "#10151c"
TEXT = "#f4f6f8"
MUTED = "#98a2b3"
BLUE = "#4da9eb"
RED = "#f26d62"
YELLOW = "#ffd166"
RESAMPLING = getattr(Image, "Resampling", Image).LANCZOS
ADAPTIVE_PALETTE = getattr(Image, "ADAPTIVE", 1)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Build a storyboard sheet and GIF from an exported arena match sequence.")
    parser.add_argument("--sequence-dir", required=True, help="Directory containing frame_XX.png and arena_match_manifest.json.")
    parser.add_argument("--sheet-output", default="", help="Optional storyboard PNG output path.")
    parser.add_argument("--gif-output", default="", help="Optional GIF output path.")
    parser.add_argument("--columns", type=int, default=3, help="Storyboard column count.")
    parser.add_argument("--scale", type=float, default=0.5, help="Per-frame scale in the storyboard.")
    parser.add_argument("--gif-ms", type=int, default=380, help="GIF frame duration in milliseconds.")
    return parser.parse_args()


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size=size)
    return ImageFont.load_default()


TITLE_FONT = load_font(22)
BODY_FONT = load_font(16)
SMALL_FONT = load_font(14)


def get_text_size(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont) -> tuple[int, int]:
    box = draw.textbbox((0, 0), text, font=font)
    return box[2] - box[0], box[3] - box[1]


def load_manifest(sequence_dir: Path) -> dict:
    manifest_path = sequence_dir / "arena_match_manifest.json"
    return json.loads(manifest_path.read_text(encoding="utf-8"))


def load_frames(sequence_dir: Path, manifest: dict) -> list[Image.Image]:
    frames: list[Image.Image] = []
    for frame_entry in manifest.get("frames", []):
        frame_path = sequence_dir / f"frame_{int(frame_entry['frame_index']):02d}.png"
        frames.append(Image.open(frame_path).convert("RGBA"))
    return frames


def render_sheet(sequence_dir: Path, manifest: dict, frames: list[Image.Image], columns: int, scale: float, output_path: Path) -> None:
    if not frames:
        raise RuntimeError("No frames found for storyboard render.")

    margin = 18
    panel_height = 76
    scaled_w = max(int(round(frames[0].width * scale)), 1)
    scaled_h = max(int(round(frames[0].height * scale)), 1)
    rows = int(math.ceil(len(frames) / float(columns)))
    sheet_w = columns * scaled_w + (columns + 1) * margin
    header_h = 96
    sheet_h = header_h + rows * (scaled_h + panel_height) + (rows + 1) * margin

    canvas = Image.new("RGBA", (sheet_w, sheet_h), BG)
    draw = ImageDraw.Draw(canvas)

    title = f"Arena Match {manifest.get('match_id', '')}"
    subtitle = (
        f"{manifest.get('blue_candidate_id', 'blue')} vs {manifest.get('red_candidate_id', 'red')}  "
        f"seed {manifest.get('seed', 0)}  "
        f"ticks/frame {manifest.get('ticks_per_frame', 0)}"
    )
    draw.text((margin, 18), title, font=TITLE_FONT, fill=TEXT)
    draw.text((margin, 50), subtitle, font=BODY_FONT, fill=MUTED)

    for index, frame in enumerate(frames):
        row = index // columns
        col = index % columns
        x0 = margin + col * (scaled_w + margin)
        y0 = header_h + margin + row * (scaled_h + panel_height)
        thumb = frame.resize((scaled_w, scaled_h), RESAMPLING)
        canvas.alpha_composite(thumb, (x0, y0))

        frame_info = manifest["frames"][index]
        panel_y0 = y0 + scaled_h
        panel_rect = (x0, panel_y0, x0 + scaled_w, panel_y0 + panel_height - 8)
        draw.rounded_rectangle(panel_rect, radius=10, fill=PANEL_BG)
        label = f"Frame {index:02d}  {float(frame_info.get('sim_time', 0.0)):.1f}s"
        draw.text((x0 + 12, panel_y0 + 8), label, font=BODY_FONT, fill=TEXT)

        objectives = frame_info.get("objectives", [])
        if objectives:
            objective = objectives[0]
            controller = str(objective.get("controller", "neutral")).upper()
            capture_team = str(objective.get("capture_team", ""))
            remaining = int(objective.get("remaining_ticks", 0))
            threshold = int(objective.get("capture_threshold_ticks", 0))
            progress = max(threshold - remaining, 0) if capture_team else 0
            objective_line = f"{objective.get('objective_id', 'objective')} {controller}"
            if capture_team:
                objective_line += f"  {capture_team} {progress}/{threshold}"
            draw.text((x0 + 12, panel_y0 + 28), objective_line, font=SMALL_FONT, fill=YELLOW)

        event_lines = frame_info.get("recent_events", [])[-2:]
        if event_lines:
            cursor_y = panel_y0 + 44
            for line in event_lines:
                draw.text((x0 + 12, cursor_y), str(line), font=SMALL_FONT, fill=YELLOW if "enemy_spotted" in line else MUTED)
                cursor_y += 16

    output_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output_path)


def render_gif(sequence_dir: Path, frames: list[Image.Image], output_path: Path, duration_ms: int) -> None:
    if not frames:
        raise RuntimeError("No frames found for GIF render.")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    first, *rest = [frame.convert("P", palette=ADAPTIVE_PALETTE) for frame in frames]
    first.save(
        output_path,
        save_all=True,
        append_images=rest,
        duration=duration_ms,
        loop=0,
        disposal=2,
    )


def main() -> None:
    args = parse_args()
    sequence_dir = Path(args.sequence_dir)
    manifest = load_manifest(sequence_dir)
    frames = load_frames(sequence_dir, manifest)

    sheet_output = Path(args.sheet_output) if args.sheet_output else sequence_dir / "arena_match_storyboard.png"
    gif_output = Path(args.gif_output) if args.gif_output else sequence_dir / "arena_match.gif"

    render_sheet(sequence_dir, manifest, frames, args.columns, args.scale, sheet_output)
    render_gif(sequence_dir, frames, gif_output, args.gif_ms)

    print(f"Storyboard saved to {sheet_output}")
    print(f"GIF saved to {gif_output}")


if __name__ == "__main__":
    main()
