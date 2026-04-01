# Real Map Import

`tools/import/import_real_map.py` compiles frozen local road/building inputs into:

- a deterministic compiled JSON artifact
- a generated `MapDefinition` resource

Current v1 defaults:

- `roads + buildings` only
- `20m/格`
- local frozen inputs only
- no online fetching

Current Milestone 18 slice:

- optional frozen elevation grid input
- elevation values at or above the manifest threshold compile to `hill` ground cells
- road cells still win if a road and hill overlap in the same compiled ground cell

Example:

```bash
python3 tools/import/import_real_map.py \
  --manifest data/import_manifests/real_map_crossroads_01.json
```

The Python stage writes the compiled JSON, then calls the Godot headless importer:

- `tools/import/import_compiled_map.gd`

This keeps `MapDefinition` as the only runtime authority while letting external preprocessing stay outside the engine.
