class_name CityWorldState
extends RefCounted

const EntityStoreClass = preload("res://src/core/entity_store.gd")

var roads: Array = []
var buildings: Array = []
var entities = EntityStoreClass.new()


func clear() -> void:
	roads.clear()
	buildings.clear()
	entities.clear()


func add_road(road: Dictionary) -> void:
	roads.append(road)
	entities.put(int(road["id"]), {"road": road})


func add_building(building: Dictionary) -> void:
	buildings.append(building)
	entities.put(int(building["id"]), {"building": building})


func remove_road_at(index: int) -> Dictionary:
	if index < 0 or index >= roads.size():
		return {}
	var removed: Dictionary = roads[index]
	roads.remove_at(index)
	entities.erase(int(removed["id"]))
	return removed


func remove_building_at(index: int) -> Dictionary:
	if index < 0 or index >= buildings.size():
		return {}
	var removed: Dictionary = buildings[index]
	buildings.remove_at(index)
	entities.erase(int(removed["id"]))
	return removed


func rebuild_entity_index() -> void:
	entities.clear()
	for road in roads:
		entities.put(int(road["id"]), {"road": road})
	for building in buildings:
		entities.put(int(building["id"]), {"building": building})


func snapshot() -> Dictionary:
	return {"roads": _serialize_roads(), "buildings": buildings.duplicate(true)}


func restore(data: Dictionary) -> void:
	roads.clear()
	for saved_road in data.get("roads", []):
		var points: Array = []
		for point in saved_road.get("points", []):
			if point is Vector2:
				points.append(point)
			else:
				points.append(Vector2(float(point.get("x", 0.0)), float(point.get("z", point.get("y", 0.0)))))
		if points.size() >= 2:
			roads.append({
				"id": int(saved_road.get("id", 0)),
				"type_id": str(saved_road.get("type_id", "core.road.local_street")),
				"points": points,
			})
	buildings = data.get("buildings", []).duplicate(true)
	rebuild_entity_index()


func _serialize_roads() -> Array:
	var result: Array = []
	for road in roads:
		var points: Array = []
		for point in road["points"]:
			points.append({"x": point.x, "z": point.y})
		result.append({
			"id": int(road["id"]),
			"type_id": str(road.get("type_id", "core.road.local_street")),
			"points": points,
		})
	return result

