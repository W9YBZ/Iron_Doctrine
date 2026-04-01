from __future__ import annotations

import argparse
import json
import urllib.request
from pathlib import Path
from typing import Any


OVERPASS_URL = "https://overpass-api.de/api/interpreter"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Fetch frozen OSM roads/buildings and save them as GeoJSON.")
    parser.add_argument("--south", required=True, type=float)
    parser.add_argument("--west", required=True, type=float)
    parser.add_argument("--north", required=True, type=float)
    parser.add_argument("--east", required=True, type=float)
    parser.add_argument("--output-dir", required=True)
    return parser.parse_args()


def overpass_query(south: float, west: float, north: float, east: float) -> str:
    bbox = f"({south},{west},{north},{east})"
    return f"""[out:json][timeout:25];
(
  way["highway"]{bbox};
  way["building"]{bbox};
);
out geom;
"""


def fetch_overpass_json(query: str) -> dict[str, Any]:
    request = urllib.request.Request(
        OVERPASS_URL,
        data=query.encode("utf-8"),
        headers={"Content-Type": "text/plain"},
    )
    with urllib.request.urlopen(request, timeout=90) as response:
        return json.load(response)


def feature_from_way(element: dict[str, Any]) -> dict[str, Any] | None:
    geometry = element.get("geometry", [])
    if not geometry:
        return None
    tags = dict(element.get("tags", {}) or {})
    coords = [[float(node["lon"]), float(node["lat"])] for node in geometry]
    if tags.get("building"):
        if coords[0] != coords[-1]:
            coords.append(coords[0])
        geom = {"type": "Polygon", "coordinates": [coords]}
    elif tags.get("highway"):
        geom = {"type": "LineString", "coordinates": coords}
    else:
        return None
    return {
        "type": "Feature",
        "properties": {
            "osm_id": element.get("id"),
            "osm_type": element.get("type", "way"),
            **tags,
        },
        "geometry": geom,
    }


def write_geojson(path: Path, features: list[dict[str, Any]]) -> None:
    payload = {
        "type": "FeatureCollection",
        "features": features,
    }
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def main() -> None:
    args = parse_args()
    output_dir = Path(args.output_dir).resolve()
    output_dir.mkdir(parents=True, exist_ok=True)

    query = overpass_query(args.south, args.west, args.north, args.east)
    payload = fetch_overpass_json(query)
    elements = payload.get("elements", [])

    road_features: list[dict[str, Any]] = []
    building_features: list[dict[str, Any]] = []
    for element in elements:
        feature = feature_from_way(element)
        if feature is None:
            continue
        properties = feature["properties"]
        if properties.get("highway"):
            road_features.append(feature)
        if properties.get("building"):
            building_features.append(feature)

    write_geojson(output_dir / "roads.geojson", road_features)
    write_geojson(output_dir / "buildings.geojson", building_features)

    metadata = {
        "source": "openstreetmap_overpass",
        "bbox": {
            "south": args.south,
            "west": args.west,
            "north": args.north,
            "east": args.east,
        },
        "road_feature_count": len(road_features),
        "building_feature_count": len(building_features),
        "overpass_url": OVERPASS_URL,
    }
    (output_dir / "fetch_metadata.json").write_text(
        json.dumps(metadata, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    print(f"Fetched {len(road_features)} roads and {len(building_features)} buildings into {output_dir}")


if __name__ == "__main__":
    main()
