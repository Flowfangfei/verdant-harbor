class_name CitySimulation
extends RefCounted

signal changed
signal notification(message: String)

const WorldStateClass = preload("res://src/simulation/world_state.gd")
const ContentRegistryClass = preload("res://src/content/content_registry.gd")
const EventBusClass = preload("res://src/core/domain_event_bus.gd")
const CommandHistoryClass = preload("res://src/core/command_history.gd")
const EconomySystemClass = preload("res://src/simulation/economy/economy_system.gd")
const MunicipalSystemClass = preload("res://src/simulation/municipal/municipal_system.gd")
const TransportSystemClass = preload("res://src/simulation/transport/transport_system.gd")
const SaveServiceClass = preload("res://src/persistence/save_service.gd")

const TYPE_RESIDENTIAL := "residential"
const TYPE_COMMERCIAL := "commercial"
const TYPE_PARK := "park"
const TYPE_POWER := "power"
const TYPE_WATER := "water"
const TYPE_WASTE := "waste"
const ROAD_HALF_WIDTH := 2.6

var world = WorldStateClass.new()
var content = ContentRegistryClass.new()
var events = EventBusClass.new()
var command_history = CommandHistoryClass.new()
var economy = EconomySystemClass.new()
var municipal = MunicipalSystemClass.new()
var transport = TransportSystemClass.new()
var save_service = SaveServiceClass.new()

var roads: Array:
	get:
		return world.roads

var buildings: Array:
	get:
		return world.buildings

var treasury: float = 42000.0
var day: int = 1
var year: int = 2035
var population: int = 0
var jobs: int = 0
var employed: int = 0
var happiness: float = 70.0
var daily_income: float = 0.0
var daily_expense: float = 0.0
var total_road_length: float = 0.0
var next_id: int = 1


func _init() -> void:
	content.load_core()
	economy.setup(content)
	municipal.setup(content)


func new_city() -> void:
	world.clear()
	treasury = 42000.0
	day = 1
	year = 2035
	next_id = 1
	events.clear()
	command_history.clear()
	economy = EconomySystemClass.new()
	economy.setup(content)
	municipal = MunicipalSystemClass.new()
	municipal.setup(content)
	_seed_demo_town()
	transport.rebuild(roads)
	_recalculate(true)
	events.publish("world.city_created", {"year": year, "roads": roads.size(), "buildings": buildings.size()})
	emit_signal("changed")


func _seed_demo_town() -> void:
	_add_road_free([
		Vector2(-43.0, -15.0), Vector2(-31.0, -13.5), Vector2(-19.0, -9.0),
		Vector2(-7.0, -4.0), Vector2(6.0, 1.0), Vector2(20.0, 6.0), Vector2(42.0, 13.0),
	])
	_add_road_free([
		Vector2(0.0, -35.0), Vector2(0.5, -24.0), Vector2(2.0, -12.0),
		Vector2(6.0, 1.0), Vector2(5.0, 14.0), Vector2(10.0, 31.0),
	])
	_add_road_free([
		Vector2(-32.0, 15.0), Vector2(-20.0, 12.0), Vector2(-8.0, 11.5),
		Vector2(5.0, 14.0), Vector2(20.0, 19.0), Vector2(33.0, 25.0),
	])
	_add_road_free([Vector2(-23.0, -10.5), Vector2(-25.0, 1.0), Vector2(-20.0, 12.0)])

	_place_seed(Vector2(-34.0, -7.0), TYPE_RESIDENTIAL, 2, 22)
	_place_seed(Vector2(-25.0, -3.0), TYPE_RESIDENTIAL, 1, 11)
	_place_seed(Vector2(-15.0, -1.0), TYPE_RESIDENTIAL, 2, 20)
	_place_seed(Vector2(-6.0, 4.0), TYPE_COMMERCIAL, 2)
	_place_seed(Vector2(10.0, -5.0), TYPE_COMMERCIAL, 2)
	_place_seed(Vector2(18.0, 1.0), TYPE_RESIDENTIAL, 3, 34)
	_place_seed(Vector2(29.0, 5.0), TYPE_RESIDENTIAL, 2, 21)
	_place_seed(Vector2(-14.0, 18.0), TYPE_RESIDENTIAL, 2, 19)
	_place_seed(Vector2(-3.0, 18.0), TYPE_COMMERCIAL, 1)
	_place_seed(Vector2(15.0, 24.0), TYPE_RESIDENTIAL, 2, 20)
	_place_seed(Vector2(-29.0, 7.0), TYPE_PARK)
	_place_seed(Vector2(14.0, 10.0), TYPE_PARK)
	_place_seed(Vector2(-38.0, -22.0), TYPE_POWER)
	_place_seed(Vector2(35.0, 20.0), TYPE_WATER)
	_place_seed(Vector2(-7.0, -31.0), TYPE_WASTE)


func _add_road_free(points: Array) -> void:
	world.add_road({
		"id": next_id,
		"type_id": "core.road.local_street",
		"points": points.duplicate(),
	})
	next_id += 1


func execute_command(command: Dictionary) -> Dictionary:
	var before: Dictionary = _command_snapshot()
	var type: String = str(command.get("type", ""))
	var result: Dictionary
	match type:
		"build_road":
			result = _apply_add_road(command.get("points", []), str(command.get("road_type", "road")))
		"build_building":
			result = _apply_add_building(command.get("position", Vector2.ZERO), str(command.get("building_type", "")))
		"bulldoze":
			result = _apply_bulldoze(command.get("position", Vector2.ZERO))
		_:
			return {"ok": false, "message": "未知命令：%s" % type}
	if result.get("ok", false):
		var after: Dictionary = _command_snapshot()
		command_history.record(command, before, after)
		events.publish("command.%s" % type, result)
	return result


func add_road(world_points: Array) -> Dictionary:
	return execute_command({"type": "build_road", "road_type": "road", "points": world_points})


func _apply_add_road(world_points: Array, road_type: String) -> Dictionary:
	var points: Array = []
	for value in world_points:
		var point: Vector2 = Vector2(value.x, value.z) if value is Vector3 else Vector2(value.x, value.y)
		if points.is_empty() or point.distance_to(points[-1]) >= 1.1:
			points.append(point)
	if points.size() < 2:
		return {"ok": false, "message": "道路长度太短"}
	var length: float = polyline_length(points)
	if length < 3.0:
		return {"ok": false, "message": "道路长度太短"}
	var road_definition: Dictionary = content.get_definition("roads", road_type)
	if road_definition.is_empty():
		return {"ok": false, "message": "未知道路类型"}
	var cost: float = length * float(road_definition.get("cost_per_meter", 28.0))
	if treasury < cost:
		return {"ok": false, "message": "资金不足，需要 ¥%d" % int(cost)}
	treasury -= cost
	var road_id: int = next_id
	world.add_road({"id": road_id, "type_id": str(road_definition["id"]), "points": points})
	next_id += 1
	transport.rebuild(roads)
	_recalculate(false)
	emit_signal("changed")
	return {
		"ok": true,
		"message": "道路建成 %.0f 米，支出 ¥%d" % [length, int(cost)],
		"road_index": roads.size() - 1,
		"road_id": road_id,
		"length": length,
		"cost": cost,
	}


func preview_building(click_position: Vector2, type: String) -> Dictionary:
	var definition: Dictionary = content.get_definition("buildings", type)
	if definition.is_empty():
		return {"ok": false, "message": "未知建筑类型"}
	var nearest: Dictionary = find_nearest_road(click_position)
	if not nearest.get("ok", false) or float(nearest["distance"]) > 12.0:
		return {"ok": false, "message": "请在道路附近建设"}
	var road_point: Vector2 = nearest["point"]
	var tangent: Vector2 = nearest["tangent"]
	var normal: Vector2 = Vector2(-tangent.y, tangent.x)
	var side: float = sign((click_position - road_point).dot(normal))
	if side == 0.0:
		side = 1.0
	var setback: float = float(definition.get("setback", 6.3))
	var minimum_spacing: float = float(definition.get("minimum_spacing", 5.8))
	var position: Vector2 = road_point + normal * side * setback
	var rotation: float = atan2(tangent.x, tangent.y)
	for building in buildings:
		var existing: Vector2 = Vector2(float(building["x"]), float(building["z"]))
		if existing.distance_to(position) < minimum_spacing:
			return {"ok": false, "message": "建筑间距不足"}
	return {
		"ok": true,
		"position": position,
		"rotation": rotation,
		"road_id": int(nearest["road_id"]),
		"distance": float(nearest["distance"]),
		"content_id": str(definition["id"]),
	}


func add_building(click_position: Vector2, type: String) -> Dictionary:
	return execute_command({"type": "build_building", "building_type": type, "position": click_position})


func _apply_add_building(click_position: Vector2, type: String) -> Dictionary:
	var placement: Dictionary = preview_building(click_position, type)
	if not placement.get("ok", false):
		return placement
	var definition: Dictionary = content.get_definition("buildings", type)
	var cost: float = float(definition.get("cost", 0.0))
	if treasury < cost:
		return {"ok": false, "message": "资金不足，需要 ¥%d" % int(cost)}
	treasury -= cost
	var position: Vector2 = placement["position"]
	var building_id: int = next_id
	world.add_building({
		"id": building_id,
		"content_id": str(placement["content_id"]),
		"type": type,
		"x": position.x,
		"z": position.y,
		"rotation": float(placement["rotation"]),
		"road_id": int(placement["road_id"]),
		"level": 1,
		"occupants": 0,
		"age": 0,
		"condition": 1.0,
	})
	next_id += 1
	_recalculate(false)
	emit_signal("changed")
	return {"ok": true, "message": "%s已落成" % str(definition.get("name_zh", "临街建筑")), "building_id": building_id, "cost": cost}


func _place_seed(click_position: Vector2, type: String, level: int = 1, occupants: int = 0) -> void:
	var placement: Dictionary = preview_building(click_position, type)
	if not placement.get("ok", false):
		return
	var position: Vector2 = placement["position"]
	world.add_building({
		"id": next_id,
		"content_id": str(placement["content_id"]),
		"type": type,
		"x": position.x,
		"z": position.y,
		"rotation": float(placement["rotation"]),
		"road_id": int(placement["road_id"]),
		"level": level,
		"occupants": occupants,
		"age": 0,
		"condition": 1.0,
	})
	next_id += 1


func bulldoze_at(world_position: Vector2) -> Dictionary:
	return execute_command({"type": "bulldoze", "position": world_position})


func _apply_bulldoze(world_position: Vector2) -> Dictionary:
	var building_index: int = -1
	var building_distance: float = INF
	for index in range(buildings.size()):
		var building: Dictionary = buildings[index]
		var distance: float = world_position.distance_to(Vector2(float(building["x"]), float(building["z"])))
		if distance < building_distance:
			building_distance = distance
			building_index = index
	if building_index >= 0 and building_distance < 5.0:
		var removed: Dictionary = buildings[building_index]
		var definition: Dictionary = content.get_definition("buildings", str(removed.get("type", "")))
		var refund: float = float(definition.get("cost", 0.0)) * 0.2
		world.remove_building_at(building_index)
		treasury += refund
		_recalculate(false)
		emit_signal("changed")
		return {"ok": true, "message": "建筑已拆除，回收 ¥%d" % int(refund), "kind": "building", "id": int(removed["id"])}
	var nearest: Dictionary = find_nearest_road(world_position)
	if nearest.get("ok", false) and float(nearest["distance"]) < ROAD_HALF_WIDTH + 0.8:
		var road_index: int = int(nearest["road_index"])
		var removed_road: Dictionary = roads[road_index]
		var road_definition: Dictionary = content.get_definition("roads", str(removed_road.get("type_id", "road")))
		var refund: float = polyline_length(removed_road["points"]) * float(road_definition.get("cost_per_meter", 28.0)) * 0.12
		world.remove_road_at(road_index)
		treasury += refund
		transport.rebuild(roads)
		_recalculate(false)
		emit_signal("changed")
		return {"ok": true, "message": "道路已拆除，沿线建筑暂时失去连接", "kind": "road", "id": int(removed_road["id"])}
	return {"ok": false, "message": "附近没有可拆除对象"}


func undo_last_command() -> Dictionary:
	var result: Dictionary = command_history.undo()
	if not result.get("ok", false):
		return result
	_restore_command_snapshot(result["state"])
	events.publish("command.undo", result.get("command", {}))
	emit_signal("changed")
	return {"ok": true, "message": "已撤销上一次建设操作"}


func redo_last_command() -> Dictionary:
	var result: Dictionary = command_history.redo()
	if not result.get("ok", false):
		return result
	_restore_command_snapshot(result["state"])
	events.publish("command.redo", result.get("command", {}))
	emit_signal("changed")
	return {"ok": true, "message": "已重做建设操作"}


func _command_snapshot() -> Dictionary:
	return {
		"world": world.snapshot(),
		"treasury": treasury,
		"day": day,
		"year": year,
		"next_id": next_id,
		"economy": economy.to_data(),
		"municipal": municipal.to_data(),
	}


func _restore_command_snapshot(data: Dictionary) -> void:
	world.restore(data.get("world", {}))
	treasury = float(data.get("treasury", treasury))
	day = int(data.get("day", day))
	year = int(data.get("year", year))
	next_id = int(data.get("next_id", next_id))
	economy.load_data(data.get("economy", {}))
	municipal.load_data(data.get("municipal", {}))
	transport.rebuild(roads)
	_recalculate(false)


func step(days_to_advance: int = 1) -> void:
	for _day_index in range(days_to_advance):
		day += 1
		if day > 360:
			day = 1
			year += 1
		_update_growth()
		_update_condition()
		_recalculate(true)
		treasury += daily_income - daily_expense
		events.publish("clock.day_advanced", {"day": day, "year": year, "treasury": treasury})
	emit_signal("changed")


func _update_growth() -> void:
	var park_count: int = count_buildings(TYPE_PARK)
	var capacity: int = _job_capacity()
	var residents: int = _resident_count()
	for index in range(buildings.size()):
		var building: Dictionary = buildings[index]
		building["age"] = int(building.get("age", 0)) + 1
		var connected: bool = road_exists(int(building.get("road_id", -1)))
		if building["type"] == TYPE_RESIDENTIAL and connected:
			var definition: Dictionary = content.get_definition("buildings", TYPE_RESIDENTIAL)
			var resident_capacity: int = int(building["level"]) * int(definition.get("residents_per_level", 16))
			if municipal.service_quality >= 0.7 and int(building["occupants"]) < resident_capacity and capacity + 30 > residents:
				building["occupants"] = mini(resident_capacity, int(building["occupants"]) + maxi(1, int(building["level"])))
			if int(building["age"]) % 20 == 0 and int(building["level"]) < 4 and happiness > 58.0 and park_count > 0 and municipal.service_quality > 0.82:
				building["level"] = int(building["level"]) + 1
				emit_signal("notification", "住宅升级：公共服务和就业吸引了新居民")
		elif building["type"] == TYPE_COMMERCIAL and connected:
			if int(building["age"]) % 24 == 0 and int(building["level"]) < 4 and residents > capacity * 0.65 and municipal.service_quality > 0.76:
				building["level"] = int(building["level"]) + 1
				emit_signal("notification", "商业升级：临街客流正在增长")
		buildings[index] = building
	world.rebuild_entity_index()


func _update_condition() -> void:
	for index in range(buildings.size()):
		var building: Dictionary = buildings[index]
		var condition: float = float(building.get("condition", 1.0))
		condition = maxf(0.55, condition - 0.00008)
		building["condition"] = condition
		buildings[index] = building


func _recalculate(update_market: bool) -> void:
	population = _resident_count()
	jobs = _job_capacity()
	employed = mini(population, jobs)
	total_road_length = 0.0
	var road_upkeep: float = 0.0
	for road in roads:
		var length: float = polyline_length(road["points"])
		total_road_length += length
		var definition: Dictionary = content.get_definition("roads", str(road.get("type_id", "road")))
		road_upkeep += length * float(definition.get("daily_upkeep_per_meter", 0.095))
	municipal.evaluate(buildings, population)
	var park_quality: float = 0.0
	var disconnected: int = 0
	for building in buildings:
		var definition: Dictionary = content.get_definition("buildings", str(building.get("type", "")))
		park_quality += float(definition.get("park_quality", 0.0))
		if building["type"] not in [TYPE_PARK, TYPE_POWER, TYPE_WATER, TYPE_WASTE] and not road_exists(int(building.get("road_id", -1))):
			disconnected += 1
	var employment_ratio: float = 1.0 if population == 0 else float(employed) / float(population)
	happiness = clampf(
		46.0 + employment_ratio * 22.0 + minf(13.0, park_quality * 0.55) + municipal.service_quality * 18.0
		- float(disconnected) * 4.5 - municipal.pollution * 0.12,
		18.0, 97.0
	)
	if update_market:
		var finance: Dictionary = economy.update_day(buildings, population, jobs, employed, road_upkeep, municipal.daily_cost)
		daily_income = float(finance["income"])
		daily_expense = float(finance["expense"])
	else:
		daily_income = economy.tax_revenue
		daily_expense = economy.operating_expense


func _resident_count() -> int:
	var count: int = 0
	for building in buildings:
		if building["type"] == TYPE_RESIDENTIAL:
			count += int(building.get("occupants", 0))
	return count


func _job_capacity() -> int:
	var count: int = 0
	for building in buildings:
		var definition: Dictionary = content.get_definition("buildings", str(building.get("type", "")))
		count += int(definition.get("jobs_per_level", 0)) * int(building.get("level", 1))
	return count


func find_nearest_road(position: Vector2) -> Dictionary:
	var best_distance: float = INF
	var best: Dictionary = {"ok": false}
	for road_index in range(roads.size()):
		var road: Dictionary = roads[road_index]
		var points: Array = road["points"]
		for segment_index in range(points.size() - 1):
			var a: Vector2 = points[segment_index]
			var b: Vector2 = points[segment_index + 1]
			var delta: Vector2 = b - a
			var length_squared: float = delta.length_squared()
			if length_squared < 0.001:
				continue
			var amount: float = clampf((position - a).dot(delta) / length_squared, 0.0, 1.0)
			var point: Vector2 = a + delta * amount
			var distance: float = position.distance_to(point)
			if distance < best_distance:
				best_distance = distance
				best = {
					"ok": true,
					"distance": distance,
					"point": point,
					"tangent": delta.normalized(),
					"road_index": road_index,
					"road_id": int(road["id"]),
					"segment_index": segment_index,
					"amount": amount,
				}
	return best


func road_exists(road_id: int) -> bool:
	for road in roads:
		if int(road["id"]) == road_id:
			return true
	return false


func count_buildings(type: String) -> int:
	var count: int = 0
	for building in buildings:
		if building["type"] == type:
			count += 1
	return count


func polyline_length(points: Array) -> float:
	var result: float = 0.0
	for index in range(points.size() - 1):
		result += Vector2(points[index]).distance_to(Vector2(points[index + 1]))
	return result


func network_summary() -> Dictionary:
	return transport.metrics.duplicate(true)


func to_save_data() -> Dictionary:
	return save_service.wrap(
		world.snapshot(),
		economy.to_data(),
		municipal.to_data(),
		{
			"treasury": treasury,
			"day": day,
			"year": year,
			"next_id": next_id,
			"event_sequence": events.get_sequence(),
			"content": content.manifest(),
		}
	)


func load_save_data(input_data: Dictionary) -> bool:
	var normalized: Dictionary = save_service.normalize(input_data)
	if not normalized.get("ok", false):
		return false
	var data: Dictionary = normalized["data"]
	var meta: Dictionary = data.get("meta", {})
	world.restore(data.get("world", {}))
	treasury = float(meta.get("treasury", 42000.0))
	day = int(meta.get("day", 1))
	year = int(meta.get("year", 2035))
	next_id = int(meta.get("next_id", 1))
	events.load_sequence(int(meta.get("event_sequence", 0)))
	var systems: Dictionary = data.get("systems", {})
	economy.load_data(systems.get("economy", {}))
	municipal.load_data(systems.get("municipal", {}))
	transport.rebuild(roads)
	command_history.clear()
	_recalculate(false)
	if normalized.get("migrated", false):
		emit_signal("notification", "旧版存档已迁移到版本 3")
	emit_signal("changed")
	return true


func save_to_path(path: String) -> Dictionary:
	return save_service.write_file(path, to_save_data())


func load_from_path(path: String) -> Dictionary:
	var loaded: Dictionary = save_service.read_file(path)
	if not loaded.get("ok", false):
		return loaded
	if not load_save_data(loaded["data"]):
		return {"ok": false, "message": "存档内容无效"}
	return {"ok": true, "message": "城市已读取", "migrated": loaded.get("migrated", false)}
