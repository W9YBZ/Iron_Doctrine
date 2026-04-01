from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_SCHEMA_VERSION = "real_map_import_manifest/v1"
COMPILED_SCHEMA_VERSION = "iron_doctrine_compiled_map/v1"
ELEVATION_GRID_SCHEMA_VERSION = "real_map_elevation_grid/v1"
EARTH_RADIUS_METERS = 6_378_137.0
DRIVABLE_HIGHWAY_TYPES = {
    "motorway",
    "trunk",
    "primary",
    "secondary",
    "tertiary",
    "unclassified",
    "residential",
    "service",
    "living_street",
    "road",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Compile frozen real-map inputs into Iron Doctrine tactical grids.")
    parser.add_argument("--manifest", required=True, help="Import manifest JSON path")
    parser.add_argument("--compiled-output", help="Optional compiled JSON override path")
    parser.add_argument("--map-output", help="Optional MapDefinition .tres override path")
    parser.add_argument("--godot-bin", default=os.environ.get("GODOT_BIN", "godot4"))
    parser.add_argument("--skip-map-definition", action="store_true")
    return parser.parse_args()


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def resolve_repo_path(base_dir: Path, raw_path: str) -> Path:
    if raw_path.startswith("res://"):
        return PROJECT_ROOT / raw_path.removeprefix("res://")
    if raw_path.startswith("user://"):
        raise ValueError("user:// paths are not supported for frozen map imports")
    candidate = Path(raw_path)
    if candidate.is_absolute():
        return candidate
    return (base_dir / candidate).resolve()


def to_res_path(path: Path) -> str:
    return "res://" + str(path.resolve().relative_to(PROJECT_ROOT)).replace("\\", "/")


def project_point(coords: list[float], manifest: dict[str, Any]) -> tuple[float, float]:
    coordinate_space = manifest.get("coordinate_space", "local_meters")
    if coordinate_space == "local_meters":
        return float(coords[0]), float(coords[1])

    if coordinate_space != "lonlat":
        raise ValueError(f"Unsupported coordinate_space: {coordinate_space}")

    origin = manifest.get("projection_origin", {})
    lon0 = float(origin.get("lon", 0.0))
    lat0 = float(origin.get("lat", 0.0))
    lon = math.radians(float(coords[0]))
    lat = math.radians(float(coords[1]))
    lon_origin = math.radians(lon0)
    lat_origin = math.radians(lat0)
    x = EARTH_RADIUS_METERS * (lon - lon_origin) * math.cos(lat_origin)
    y = EARTH_RADIUS_METERS * (lat - lat_origin)
    return x, y


def normalized_feature_list(path: Path) -> list[dict[str, Any]]:
    if not path.exists():
        return []
    payload = load_json(path)
    features = payload.get("features", [])
    return [feature for feature in features if isinstance(feature, dict)]


def geometry_to_lines(geometry: dict[str, Any], manifest: dict[str, Any]) -> list[list[tuple[float, float]]]:
    geometry_type = geometry.get("type", "")
    coordinates = geometry.get("coordinates", [])
    if geometry_type == "LineString":
        return [[project_point(point, manifest) for point in coordinates]]
    if geometry_type == "MultiLineString":
        return [[project_point(point, manifest) for point in line] for line in coordinates]
    return []


def geometry_to_polygons(geometry: dict[str, Any], manifest: dict[str, Any]) -> list[list[tuple[float, float]]]:
    geometry_type = geometry.get("type", "")
    coordinates = geometry.get("coordinates", [])
    if geometry_type == "Polygon":
        return [[project_point(point, manifest) for point in coordinates[0]]] if coordinates else []
    if geometry_type == "MultiPolygon":
        polygons: list[list[tuple[float, float]]] = []
        for polygon in coordinates:
            if polygon:
                polygons.append([project_point(point, manifest) for point in polygon[0]])
        return polygons
    return []


def is_drivable_road(properties: dict[str, Any]) -> bool:
    highway = str(properties.get("highway", "")).strip().lower()
    if not highway:
        return True
    return highway in DRIVABLE_HIGHWAY_TYPES


def clamp_cell(cell: tuple[int, int], width: int, height: int) -> tuple[int, int] | None:
    x, y = cell
    if x < 0 or y < 0 or x >= width or y >= height:
        return None
    return cell


def meter_point_to_cell(point: tuple[float, float], bounds: dict[str, float], meters_per_cell: float, width: int, height: int) -> tuple[int, int] | None:
    x, y = point
    cell_x = int(math.floor((x - bounds["min_x"]) / meters_per_cell))
    cell_y = int(math.floor((y - bounds["min_y"]) / meters_per_cell))
    return clamp_cell((cell_x, cell_y), width, height)


def iter_sampled_points(start: tuple[float, float], end: tuple[float, float], sample_step: float) -> list[tuple[float, float]]:
    dx = end[0] - start[0]
    dy = end[1] - start[1]
    distance = math.hypot(dx, dy)
    steps = max(int(math.ceil(distance / sample_step)), 1)
    return [
        (start[0] + dx * (index / steps), start[1] + dy * (index / steps))
        for index in range(steps + 1)
    ]


def point_in_polygon(point: tuple[float, float], polygon: list[tuple[float, float]]) -> bool:
    x, y = point
    inside = False
    if len(polygon) < 3:
        return False
    j = len(polygon) - 1
    for i in range(len(polygon)):
        xi, yi = polygon[i]
        xj, yj = polygon[j]
        intersects = ((yi > y) != (yj > y)) and (
            x < (xj - xi) * (y - yi) / max(yj - yi, 1e-9) + xi
        )
        if intersects:
            inside = not inside
        j = i
    return inside


def point_in_rect(point: tuple[float, float], rect: tuple[float, float, float, float]) -> bool:
    x, y = point
    min_x, min_y, max_x, max_y = rect
    return min_x <= x <= max_x and min_y <= y <= max_y


def ccw(a: tuple[float, float], b: tuple[float, float], c: tuple[float, float]) -> bool:
    return (c[1] - a[1]) * (b[0] - a[0]) > (b[1] - a[1]) * (c[0] - a[0])


def segments_intersect(a: tuple[float, float], b: tuple[float, float], c: tuple[float, float], d: tuple[float, float]) -> bool:
    return ccw(a, c, d) != ccw(b, c, d) and ccw(a, b, c) != ccw(a, b, d)


def polygon_overlaps_rect(polygon: list[tuple[float, float]], rect: tuple[float, float, float, float]) -> bool:
    min_x, min_y, max_x, max_y = rect
    rect_corners = [
        (min_x, min_y),
        (max_x, min_y),
        (max_x, max_y),
        (min_x, max_y),
    ]

    if any(point_in_rect(point, rect) for point in polygon):
        return True
    if any(point_in_polygon(corner, polygon) for corner in rect_corners):
        return True

    rect_edges = [
        (rect_corners[0], rect_corners[1]),
        (rect_corners[1], rect_corners[2]),
        (rect_corners[2], rect_corners[3]),
        (rect_corners[3], rect_corners[0]),
    ]
    for index in range(len(polygon)):
        edge_start = polygon[index]
        edge_end = polygon[(index + 1) % len(polygon)]
        for rect_edge_start, rect_edge_end in rect_edges:
            if segments_intersect(edge_start, edge_end, rect_edge_start, rect_edge_end):
                return True
    return False


def polygon_centroid(polygon: list[tuple[float, float]]) -> tuple[float, float]:
    if not polygon:
        return 0.0, 0.0
    x_total = sum(point[0] for point in polygon)
    y_total = sum(point[1] for point in polygon)
    return x_total / len(polygon), y_total / len(polygon)


def cell_rect(cell_x: int, cell_y: int, bounds: dict[str, float], meters_per_cell: float) -> tuple[float, float, float, float]:
    return (
        bounds["min_x"] + cell_x * meters_per_cell,
        bounds["min_y"] + cell_y * meters_per_cell,
        bounds["min_x"] + (cell_x + 1) * meters_per_cell,
        bounds["min_y"] + (cell_y + 1) * meters_per_cell,
    )


def cell_center(cell_x: int, cell_y: int, bounds: dict[str, float], meters_per_cell: float) -> tuple[float, float]:
    return (
        bounds["min_x"] + (cell_x + 0.5) * meters_per_cell,
        bounds["min_y"] + (cell_y + 0.5) * meters_per_cell,
    )


def cell_to_world(cell: tuple[int, int], render_cell_size: int) -> dict[str, float]:
    x, y = cell
    return {
        "x": (x + 0.5) * render_cell_size,
        "y": (y + 0.5) * render_cell_size,
    }


def cell_key(cell: tuple[int, int]) -> str:
    return f"{cell[0]}:{cell[1]}"


def normalize_feature_label(properties: dict[str, Any], fallback: str) -> str:
    for key in ("name", "ref", "id"):
        value = str(properties.get(key, "")).strip()
        if value:
            return value
    return fallback


def building_matches_cell(
    polygon: list[tuple[float, float]],
    cell_x: int,
    cell_y: int,
    bounds: dict[str, float],
    meters_per_cell: float,
    fill_mode: str,
) -> bool:
    if fill_mode == "center_point":
        return point_in_polygon(cell_center(cell_x, cell_y, bounds, meters_per_cell), polygon)
    return polygon_overlaps_rect(polygon, cell_rect(cell_x, cell_y, bounds, meters_per_cell))


def apply_building_separation(
    building_cells_by_source: dict[str, set[tuple[int, int]]],
    separate_adjacent_buildings: bool,
) -> dict[str, set[tuple[int, int]]]:
    if not separate_adjacent_buildings:
        return building_cells_by_source

    owner_by_cell: dict[tuple[int, int], str] = {}
    for source_id, cells in building_cells_by_source.items():
        for cell in cells:
            owner_by_cell[cell] = source_id

    removals: dict[str, set[tuple[int, int]]] = {}
    for source_id, cells in building_cells_by_source.items():
        for cell in sorted(cells):
            for neighbor in (
                (cell[0] - 1, cell[1]),
                (cell[0] + 1, cell[1]),
                (cell[0], cell[1] - 1),
                (cell[0], cell[1] + 1),
            ):
                other_source = owner_by_cell.get(neighbor)
                if other_source is None or other_source == source_id:
                    continue
                preferred_loser = max(source_id, other_source)
                candidate_sources = [preferred_loser, min(source_id, other_source)]
                for candidate_source in candidate_sources:
                    source_cells = building_cells_by_source.get(candidate_source, set())
                    already_marked = removals.get(candidate_source, set())
                    if len(source_cells) - len(already_marked) <= 1:
                        continue
                    if candidate_source == source_id:
                        removals.setdefault(source_id, set()).add(cell)
                    else:
                        removals.setdefault(other_source, set()).add(neighbor)
                    break

    separated: dict[str, set[tuple[int, int]]] = {}
    for source_id, cells in building_cells_by_source.items():
        remaining = set(cells)
        remaining.difference_update(removals.get(source_id, set()))
        if not remaining and cells:
            remaining.add(sorted(cells)[0])
        separated[source_id] = remaining
    return separated


def build_elevation_overlay(
    manifest: dict[str, Any],
    elevation_path: Path | None,
    bounds: dict[str, float],
    meters_per_cell: float,
    width: int,
    height: int,
) -> tuple[set[tuple[int, int]], dict[str, Any]]:
    if elevation_path is None or not elevation_path.exists():
        return set(), {}

    payload = load_json(elevation_path)
    if payload.get("schema_version", ELEVATION_GRID_SCHEMA_VERSION) != ELEVATION_GRID_SCHEMA_VERSION:
        raise ValueError("Unsupported elevation grid schema version")

    rows = payload.get("rows", [])
    if not isinstance(rows, list) or not rows:
        return set(), {}

    origin = payload.get("origin_meters", {})
    origin_x = float(origin.get("x", bounds["min_x"]))
    origin_y = float(origin.get("y", bounds["min_y"]))
    elevation_cell_size = float(payload.get("cell_size_meters", meters_per_cell))
    hill_threshold = float(manifest.get("elevation_rules", {}).get("hill_threshold_meters", 8.0))

    hill_cells: set[tuple[int, int]] = set()
    values_used: list[float] = []
    for cell_y in range(height):
        for cell_x in range(width):
            sample_x = bounds["min_x"] + (cell_x + 0.5) * meters_per_cell
            sample_y = bounds["min_y"] + (cell_y + 0.5) * meters_per_cell
            grid_x = int(math.floor((sample_x - origin_x) / elevation_cell_size))
            grid_y = int(math.floor((sample_y - origin_y) / elevation_cell_size))
            if grid_y < 0 or grid_y >= len(rows):
                continue
            row = rows[grid_y]
            if not isinstance(row, list) or grid_x < 0 or grid_x >= len(row):
                continue
            try:
                value = float(row[grid_x])
            except (TypeError, ValueError):
                continue
            values_used.append(value)
            if value >= hill_threshold:
                hill_cells.add((cell_x, cell_y))

    stats: dict[str, Any] = {
        "schema_version": payload.get("schema_version", ELEVATION_GRID_SCHEMA_VERSION),
        "hill_threshold_meters": hill_threshold,
        "cell_size_meters": elevation_cell_size,
        "sample_count": len(values_used),
        "hill_cell_count": len(hill_cells),
    }
    if values_used:
        stats["min_elevation_meters"] = round(min(values_used), 3)
        stats["max_elevation_meters"] = round(max(values_used), 3)
    return hill_cells, stats


def build_compiled_map(
    manifest: dict[str, Any],
    roads_path: Path,
    buildings_path: Path,
    elevation_path: Path | None = None,
) -> dict[str, Any]:
    bounds = {key: float(value) for key, value in manifest["bounds_meters"].items()}
    meters_per_cell = float(manifest.get("meters_per_cell", 20.0))
    render_cell_size = int(manifest.get("render_cell_size", 64))
    width = int(math.ceil((bounds["max_x"] - bounds["min_x"]) / meters_per_cell))
    height = int(math.ceil((bounds["max_y"] - bounds["min_y"]) / meters_per_cell))

    ground_grid = [["." for _ in range(width)] for _ in range(height)]
    feature_grid = [["." for _ in range(width)] for _ in range(height)]
    feature_metadata: dict[str, dict[str, Any]] = {}
    building_anchors: list[tuple[str, tuple[int, int], dict[str, Any]]] = []
    building_rules = manifest.get("building_rules", {}) or {}
    building_fill_mode = str(building_rules.get("fill_mode", "overlap"))
    separate_adjacent_buildings = bool(building_rules.get("separate_adjacent_buildings", False))
    hill_cells, elevation_stats = build_elevation_overlay(
        manifest,
        elevation_path,
        bounds,
        meters_per_cell,
        width,
        height,
    )
    for hill_cell in sorted(hill_cells):
        ground_grid[hill_cell[1]][hill_cell[0]] = "h"

    road_features = normalized_feature_list(roads_path)
    road_cells: set[tuple[int, int]] = set()
    for feature in road_features:
        properties = feature.get("properties", {}) or {}
        if not is_drivable_road(properties):
            continue
        for line in geometry_to_lines(feature.get("geometry", {}) or {}, manifest):
            for start, end in zip(line, line[1:]):
                for point in iter_sampled_points(start, end, meters_per_cell * 0.25):
                    cell = meter_point_to_cell(point, bounds, meters_per_cell, width, height)
                    if cell is None:
                        continue
                    road_cells.add(cell)
                    ground_grid[cell[1]][cell[0]] = "r"

    building_features = normalized_feature_list(buildings_path)
    building_cells_by_source: dict[str, set[tuple[int, int]]] = {}
    building_payloads: dict[str, dict[str, Any]] = {}
    for building_index, feature in enumerate(building_features, start=1):
        properties = feature.get("properties", {}) or {}
        polygons = geometry_to_polygons(feature.get("geometry", {}) or {}, manifest)
        if not polygons:
            continue
        source_id = normalize_feature_label(properties, f"building_{building_index:02d}")
        label = normalize_feature_label(properties, f"Building {building_index:02d}")
        building_kind = str(properties.get("building", "yes"))
        polygon_cells: set[tuple[int, int]] = set()
        for polygon in polygons:
            xs = [point[0] for point in polygon]
            ys = [point[1] for point in polygon]
            min_cell = meter_point_to_cell((min(xs), min(ys)), bounds, meters_per_cell, width, height)
            max_cell = meter_point_to_cell((max(xs), max(ys)), bounds, meters_per_cell, width, height)
            if min_cell is None or max_cell is None:
                continue
            for cell_y in range(min_cell[1], max_cell[1] + 1):
                for cell_x in range(min_cell[0], max_cell[0] + 1):
                    if building_matches_cell(polygon, cell_x, cell_y, bounds, meters_per_cell, building_fill_mode):
                        polygon_cells.add((cell_x, cell_y))

        if not polygon_cells:
            continue

        centroid = polygon_centroid(polygons[0])
        centroid_cell = meter_point_to_cell(centroid, bounds, meters_per_cell, width, height) or next(iter(sorted(polygon_cells)))
        building_anchors.append((source_id, centroid_cell, {"label": label, "building": building_kind}))
        building_cells_by_source[source_id] = set(polygon_cells)
        building_payloads[source_id] = {
            "label": label,
            "building": building_kind,
            "centroid": centroid,
        }

    building_cells_by_source = apply_building_separation(building_cells_by_source, separate_adjacent_buildings)

    for source_id, polygon_cells in sorted(building_cells_by_source.items()):
        payload = building_payloads[source_id]
        centroid = payload["centroid"]
        for cell in sorted(polygon_cells):
            feature_grid[cell[1]][cell[0]] = "b"
            if ground_grid[cell[1]][cell[0]] == "r":
                ground_grid[cell[1]][cell[0]] = "."
            feature_metadata[cell_key(cell)] = {
                "source_id": source_id,
                "label": payload["label"],
                "building": payload["building"],
                "center_x_meters": round(centroid[0], 3),
                "center_y_meters": round(centroid[1], 3),
            }

    named_anchors: dict[str, dict[str, float]] = {}
    anchor_metadata: dict[str, dict[str, Any]] = {}
    anchor_rules = manifest.get("anchor_rules", {})
    if anchor_rules.get("road_intersections", True):
        road_intersections: list[tuple[int, int]] = []
        for cell in sorted(road_cells):
            x, y = cell
            horizontal = ((x - 1, y) in road_cells) or ((x + 1, y) in road_cells)
            vertical = ((x, y - 1) in road_cells) or ((x, y + 1) in road_cells)
            neighbors = sum(1 for neighbor in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)) if neighbor in road_cells)
            if neighbors >= 3 or (horizontal and vertical):
                road_intersections.append(cell)
        for index, cell in enumerate(road_intersections, start=1):
            key = "road_junction_%02d" % index
            named_anchors[key] = cell_to_world(cell, render_cell_size)
            anchor_metadata[key] = {"kind": "road_intersection", "cell": {"x": cell[0], "y": cell[1]}}

    if anchor_rules.get("buildings", True):
        for source_id, anchor_cell, meta in sorted(building_anchors, key=lambda item: (item[1][1], item[1][0], item[0])):
            key = "building_%s" % source_id.lower().replace(" ", "_")
            named_anchors[key] = cell_to_world(anchor_cell, render_cell_size)
            anchor_metadata[key] = {
                "kind": "building_center",
                "cell": {"x": anchor_cell[0], "y": anchor_cell[1]},
                "label": meta["label"],
                "building": meta["building"],
            }

    if anchor_rules.get("map_center", True):
        center_cell = (width // 2, height // 2)
        named_anchors["map_center"] = cell_to_world(center_cell, render_cell_size)
        anchor_metadata["map_center"] = {"kind": "map_center", "cell": {"x": center_cell[0], "y": center_cell[1]}}

    source_metadata = {
        "source_kind": "frozen_real_map_import",
        "manifest_schema_version": manifest.get("schema_version", MANIFEST_SCHEMA_VERSION),
        "coordinate_space": manifest.get("coordinate_space", "local_meters"),
        "roads_input": str(roads_path.relative_to(PROJECT_ROOT)),
        "buildings_input": str(buildings_path.relative_to(PROJECT_ROOT)),
        "bounds_meters": bounds,
        "anchor_metadata": anchor_metadata,
    }
    if elevation_path is not None and elevation_path.exists():
        source_metadata["elevation_input"] = str(elevation_path.relative_to(PROJECT_ROOT))
        source_metadata["elevation"] = elevation_stats

    return {
        "schema_version": COMPILED_SCHEMA_VERSION,
        "map_id": manifest["map_id"],
        "display_name": manifest["display_name"],
        "meters_per_cell": meters_per_cell,
        "cell_size": render_cell_size,
        "map_size": {"x": width, "y": height},
        "ground_rows": ["".join(row) for row in ground_grid],
        "feature_rows": ["".join(row) for row in feature_grid],
        "named_anchors": named_anchors,
        "feature_metadata": feature_metadata,
        "source_metadata": source_metadata,
    }


def write_compiled_map(output_path: Path, payload: dict[str, Any]) -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def build_map_definition(compiled_res_path: str, output_res_path: str, godot_bin: str) -> None:
    command = [
        godot_bin,
        "--headless",
        "--path",
        str(PROJECT_ROOT),
        "--script",
        "res://tools/import/import_compiled_map.gd",
        "--",
        "--compiled-json",
        compiled_res_path,
        "--output-map",
        output_res_path,
    ]
    subprocess.run(command, cwd=PROJECT_ROOT, check=True)


def main() -> None:
    args = parse_args()
    manifest_path = resolve_repo_path(PROJECT_ROOT, args.manifest)
    manifest = load_json(manifest_path)
    if manifest.get("schema_version", MANIFEST_SCHEMA_VERSION) != MANIFEST_SCHEMA_VERSION:
        raise ValueError("Unsupported import manifest schema version")

    manifest_dir = manifest_path.parent
    roads_path = resolve_repo_path(manifest_dir, manifest["input_paths"]["roads"])
    buildings_path = resolve_repo_path(manifest_dir, manifest["input_paths"]["buildings"])
    variant_elevation_path = manifest.get("input_paths", {}).get("elevation")
    elevation_path = resolve_repo_path(manifest_dir, variant_elevation_path) if variant_elevation_path else None
    compiled_output_path = resolve_repo_path(
        manifest_dir,
        args.compiled_output or manifest.get("compiled_output_path", ""),
    )
    if not str(compiled_output_path):
        raise ValueError("Manifest must define compiled_output_path or pass --compiled-output")

    compiled_payload = build_compiled_map(manifest, roads_path, buildings_path, elevation_path)
    write_compiled_map(compiled_output_path, compiled_payload)

    if args.skip_map_definition:
        return

    map_output_path_raw = args.map_output or manifest.get("map_output_path", "")
    if not map_output_path_raw:
        raise ValueError("Manifest must define map_output_path or pass --map-output")
    map_output_path = resolve_repo_path(manifest_dir, map_output_path_raw)
    build_map_definition(to_res_path(compiled_output_path), to_res_path(map_output_path), args.godot_bin)


if __name__ == "__main__":
    main()
