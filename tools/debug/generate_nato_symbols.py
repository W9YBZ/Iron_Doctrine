from __future__ import annotations

import json
import sys
from pathlib import Path


ROOT = Path("/home/yuhui/Games/Iron_Doctrine")
VENDOR_PATH = ROOT / "tools" / "vendor" / "military_symbol_1_2_3"
OUTPUT_DIR = ROOT / "assets" / "generated" / "nato_symbols"
INDEX_PATH = OUTPUT_DIR / "symbol_index.json"
PACKAGE_VERSION = "1.2.3"
STYLE = "medium"
PADDING = 2
USE_VARIANTS = True
USE_BACKGROUND = False

UNIT_SYMBOL_NAMES: dict[str, dict[str, str]] = {
    "infantry_squad": {
        "blue": "friendly infantry squad",
        "red": "hostile infantry squad",
    },
    "at_team": {
        "blue": "friendly antiarmor",
        "red": "hostile antiarmor",
    },
    "tank_section": {
        "blue": "friendly armor section",
        "red": "hostile armor section",
    },
    "light_armor": {
        "blue": "friendly armored cavalry",
        "red": "hostile armored cavalry",
    },
    "scout_car": {
        "blue": "friendly reconnaissance",
        "red": "hostile reconnaissance",
    },
}

UNIT_SYMBOL_LAYOUT: dict[str, dict[str, float]] = {
    "infantry_squad": {"anchor_offset_norm_y": -0.12},
    "at_team": {"anchor_offset_norm_y": 0.0},
    "tank_section": {"anchor_offset_norm_y": -0.12},
    "light_armor": {"anchor_offset_norm_y": 0.0},
    "scout_car": {"anchor_offset_norm_y": 0.0},
}


def main() -> None:
    sys.path.insert(0, str(VENDOR_PATH))
    import military_symbol

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    index: dict[str, object] = {
        "generator": "military-symbol",
        "package_version": PACKAGE_VERSION,
        "style": STYLE,
        "padding": PADDING,
        "use_variants": USE_VARIANTS,
        "use_background": USE_BACKGROUND,
        "symbols": {},
    }

    for blueprint_id, teams in UNIT_SYMBOL_NAMES.items():
        for team_id, symbol_name in teams.items():
            svg = military_symbol.get_symbol_svg_string_from_name(
                symbol_name,
                bounding_padding=PADDING,
                use_variants=USE_VARIANTS,
                style=STYLE,
                use_background=USE_BACKGROUND,
            )
            filename = f"{team_id}_{blueprint_id}.svg"
            output_path = OUTPUT_DIR / filename
            output_path.write_text(svg, encoding="utf-8")
            index["symbols"][f"{blueprint_id}:{team_id}"] = {
                "blueprint_id": blueprint_id,
                "team_id": team_id,
                "symbol_name": symbol_name,
                "svg_path": f"res://assets/generated/nato_symbols/{filename}",
                "anchor_offset_norm_y": float(UNIT_SYMBOL_LAYOUT.get(blueprint_id, {}).get("anchor_offset_norm_y", 0.0)),
            }

    INDEX_PATH.write_text(json.dumps(index, indent=2), encoding="utf-8")
    print(f"Generated NATO symbol catalog at {INDEX_PATH}")


if __name__ == "__main__":
    main()
