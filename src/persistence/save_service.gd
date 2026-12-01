class_name CitySaveService
extends RefCounted

const CURRENT_VERSION := 3
const FORMAT_ID := "verdant-harbor-save"


func wrap(world: Dictionary, economy: Dictionary, municipal: Dictionary, meta: Dictionary) -> Dictionary:
	return {
		"format": FORMAT_ID,
		"version": CURRENT_VERSION,
		"meta": meta.duplicate(true),
		"world": world.duplicate(true),
		"systems": {
			"economy": economy.duplicate(true),
			"municipal": municipal.duplicate(true),
		},
	}


func normalize(data: Dictionary) -> Dictionary:
	var version: int = int(data.get("version", 0))
	if version == CURRENT_VERSION and str(data.get("format", "")) == FORMAT_ID:
		return {"ok": true, "data": data, "migrated": false}
	if version == 2:
		var migrated: Dictionary = self.wrap(
			{"roads": data.get("roads", []), "buildings": data.get("buildings", [])},
			{},
			{},
			{
				"treasury": float(data.get("treasury", 42000.0)),
				"day": int(data.get("day", 1)),
				"year": int(data.get("year", 2035)),
				"next_id": int(data.get("next_id", 1)),
				"event_sequence": 0,
				"migrated_from": 2,
			}
		)
		return {"ok": true, "data": migrated, "migrated": true}
	return {"ok": false, "message": "不支持的存档版本：%d" % version}


func write_file(path: String, data: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "message": "无法写入存档"}
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return {"ok": true}


func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "message": "尚未找到存档"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "message": "无法读取存档"}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return {"ok": false, "message": "存档格式无效"}
	return normalize(parsed)
