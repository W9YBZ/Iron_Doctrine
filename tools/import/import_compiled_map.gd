extends SceneTree

const MapDefinition = preload("res://src/sim/data/map_definition.gd")


func _init() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	var compiled_json_path := str(args.get("compiled-json", ""))
	var output_map_path := str(args.get("output-map", ""))
	if compiled_json_path.is_empty() or output_map_path.is_empty():
		printerr("Usage: --compiled-json <res://...json> --output-map <res://...tres>")
		quit(1)
		return

	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(compiled_json_path))
	if payload == null or not payload is Dictionary:
		printerr("Failed to parse compiled map JSON: %s" % compiled_json_path)
		quit(1)
		return

	var resource := _build_map_definition(payload as Dictionary)
	var save_result := ResourceSaver.save(resource, output_map_path)
	if save_result != OK:
		printerr("Failed to save MapDefinition to %s" % output_map_path)
		quit(1)
		return

	print("Imported compiled map to %s" % output_map_path)
	quit()


func _parse_args(argv: PackedStringArray) -> Dictionary:
	var parsed := {}
	var index := 0
	while index < argv.size():
		var token := argv[index]
		if token.begins_with("--") and index + 1 < argv.size():
			parsed[token.trim_prefix("--")] = argv[index + 1]
			index += 2
		else:
			index += 1
	return parsed


func _build_map_definition(payload: Dictionary) -> MapDefinition:
	var map_definition := MapDefinition.new()
	map_definition.map_id = str(payload.get("map_id", "compiled_map"))
	map_definition.display_name = str(payload.get("display_name", map_definition.map_id))
	var map_size_payload: Dictionary = payload.get("map_size", {})
	map_definition.map_size = Vector2i(
		int(map_size_payload.get("x", 1)),
		int(map_size_payload.get("y", 1))
	)
	map_definition.cell_size = int(payload.get("cell_size", 64))
	map_definition.meters_per_cell = float(payload.get("meters_per_cell", 20.0))
	map_definition.ground_rows = PackedStringArray(payload.get("ground_rows", []))
	map_definition.feature_rows = PackedStringArray(payload.get("feature_rows", []))
	map_definition.named_anchors = _build_named_anchors(payload.get("named_anchors", {}))
	map_definition.feature_metadata = (payload.get("feature_metadata", {}) as Dictionary).duplicate(true)
	map_definition.source_metadata = (payload.get("source_metadata", {}) as Dictionary).duplicate(true)
	map_definition.source_metadata["compiled_schema_version"] = str(payload.get("schema_version", "unknown"))
	return map_definition


func _build_named_anchors(payload: Dictionary) -> Dictionary:
	var anchors := {}
	for key_value in payload.keys():
		var key := str(key_value)
		var anchor_payload: Dictionary = payload.get(key, {})
		anchors[key] = Vector2(
			float(anchor_payload.get("x", 0.0)),
			float(anchor_payload.get("y", 0.0))
		)
	return anchors
