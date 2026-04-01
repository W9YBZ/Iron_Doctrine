class_name UnitSymbolCatalog
extends RefCounted

const INDEX_PATH := "res://assets/generated/nato_symbols/symbol_index.json"

static var _index_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}


static func entry_for_unit(blueprint_id: String, team_id: String) -> Dictionary:
	var symbols: Dictionary = _load_index().get("symbols", {})
	return symbols.get("%s:%s" % [blueprint_id, team_id], {})


static func symbol_path_for_unit(blueprint_id: String, team_id: String) -> String:
	var entry := entry_for_unit(blueprint_id, team_id)
	return str(entry.get("svg_path", ""))


static func texture_for_unit(blueprint_id: String, team_id: String) -> Texture2D:
	var symbol_path := symbol_path_for_unit(blueprint_id, team_id)
	if symbol_path.is_empty():
		return null
	if _texture_cache.has(symbol_path):
		return _texture_cache[symbol_path]

	if not FileAccess.file_exists(symbol_path):
		return null
	var svg_source := FileAccess.get_file_as_string(symbol_path)
	if svg_source.is_empty():
		return null

	var image := Image.new()
	var load_result := image.load_svg_from_string(svg_source)
	if load_result != OK:
		return null

	var texture := ImageTexture.create_from_image(image)
	_texture_cache[symbol_path] = texture
	return texture


static func anchor_offset_norm_y_for_unit(blueprint_id: String, team_id: String) -> float:
	var entry := entry_for_unit(blueprint_id, team_id)
	return float(entry.get("anchor_offset_norm_y", 0.0))


static func _load_index() -> Dictionary:
	if not _index_cache.is_empty():
		return _index_cache
	if not FileAccess.file_exists(INDEX_PATH):
		return {}
	var raw := FileAccess.get_file_as_string(INDEX_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		_index_cache = parsed
	return _index_cache
