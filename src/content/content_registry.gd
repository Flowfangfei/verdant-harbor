class_name ContentRegistry
extends RefCounted

const CORE_FILES := [
	"res://content/core/buildings.json",
	"res://content/core/roads.json",
	"res://content/core/goods.json",
	"res://content/core/simulation.json",
]

var _categories: Dictionary = {}
var _aliases: Dictionary = {}
var errors: Array = []


func load_core() -> bool:
	_categories.clear()
	_aliases.clear()
	errors.clear()
	for path in CORE_FILES:
		_load_file(path)
	return errors.is_empty()


func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		errors.append("缺少内容文件：%s" % path)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("无法读取内容文件：%s" % path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		errors.append("内容文件格式无效：%s" % path)
		return
	var category: String = str(parsed.get("category", ""))
	if category.is_empty():
		errors.append("内容文件缺少 category：%s" % path)
		return
	if not _categories.has(category):
		_categories[category] = {}
	for value in parsed.get("definitions", []):
		if not value is Dictionary or not value.has("id"):
			continue
		var definition: Dictionary = value
		var id: String = str(definition["id"])
		_categories[category][id] = definition.duplicate(true)
		_aliases[id] = id
		for alias in definition.get("aliases", []):
			_aliases[str(alias)] = id


func resolve_id(id_or_alias: String) -> String:
	return str(_aliases.get(id_or_alias, id_or_alias))


func get_definition(category: String, id_or_alias: String) -> Dictionary:
	var id: String = resolve_id(id_or_alias)
	if not _categories.has(category):
		return {}
	return _categories[category].get(id, {})


func get_all(category: String) -> Array:
	if not _categories.has(category):
		return []
	return _categories[category].values()


func has_definition(category: String, id_or_alias: String) -> bool:
	return not get_definition(category, id_or_alias).is_empty()


func manifest() -> Dictionary:
	var counts: Dictionary = {}
	for category in _categories:
		counts[category] = _categories[category].size()
	return {"schema": 1, "packages": ["core"], "counts": counts}
