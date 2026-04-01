from __future__ import annotations

import subprocess
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = PROJECT_ROOT / "data" / "import_manifests" / "real_map_crossroads_01.json"
EXPECTED_COMPILED = PROJECT_ROOT / "data" / "compiled_maps" / "real_map_crossroads_01.compiled.json"
OUTPUT_ROOT = PROJECT_ROOT / ".logs" / "import_check"
COMPILED_OUTPUT = OUTPUT_ROOT / "real_map_crossroads_01.compiled.json"
MAP_OUTPUT = OUTPUT_ROOT / "real_map_crossroads_01.tres"


def main() -> None:
    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)
    command = [
        "python3",
        str(PROJECT_ROOT / "tools" / "import" / "import_real_map.py"),
        "--manifest",
        str(MANIFEST_PATH),
        "--compiled-output",
        str(COMPILED_OUTPUT),
        "--map-output",
        str(MAP_OUTPUT),
    ]
    subprocess.run(command, cwd=PROJECT_ROOT, check=True)

    expected_text = EXPECTED_COMPILED.read_text(encoding="utf-8")
    actual_text = COMPILED_OUTPUT.read_text(encoding="utf-8")
    if actual_text != expected_text:
        raise SystemExit("Compiled real-map JSON differed from the committed deterministic artifact")

    map_text = MAP_OUTPUT.read_text(encoding="utf-8")
    if "script_class=\"MapDefinition\"" not in map_text:
        raise SystemExit("Generated MapDefinition resource did not look valid")

    print("Real map import check passed.")


if __name__ == "__main__":
    main()
