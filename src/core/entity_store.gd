class_name EntityStore
extends RefCounted

var _entities: Dictionary = {}


func put(entity_id: int, components: Dictionary) -> void:
	_entities[entity_id] = components.duplicate(true)


func erase(entity_id: int) -> void:
	_entities.erase(entity_id)


func has(entity_id: int) -> bool:
	return _entities.has(entity_id)


func get_components(entity_id: int) -> Dictionary:
	if not _entities.has(entity_id):
		return {}
	return _entities[entity_id]


func query(component_name: String) -> Array:
	var result: Array = []
	for entity_id in _entities:
		var components: Dictionary = _entities[entity_id]
		if components.has(component_name):
			result.append({"id": entity_id, "components": components})
	return result


func clear() -> void:
	_entities.clear()


func size() -> int:
	return _entities.size()


func to_data() -> Dictionary:
	var result: Dictionary = {}
	for entity_id in _entities:
		result[str(entity_id)] = _entities[entity_id].duplicate(true)
	return result

