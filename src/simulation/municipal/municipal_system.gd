class_name MunicipalSystem
extends RefCounted

var content_registry
var coverage: Dictionary = {"power": 1.0, "water": 1.0, "waste": 1.0}
var capacity: Dictionary = {"power": 0.0, "water": 0.0, "waste": 0.0}
var demand: Dictionary = {"power": 0.0, "water": 0.0, "waste": 0.0}
var service_quality: float = 1.0
var daily_cost: float = 0.0
var pollution: float = 0.0


func setup(registry) -> void:
	content_registry = registry


func evaluate(buildings: Array, population: int) -> void:
	var settings: Dictionary = content_registry.get_definition("settings", "core.settings.default")
	capacity = {
		"power": float(settings.get("external_power_capacity", 0.0)),
		"water": float(settings.get("external_water_capacity", 0.0)),
		"waste": float(settings.get("external_waste_capacity", 0.0)),
	}
	demand = {
		"power": float(population) * float(settings.get("power_demand_per_resident", 1.0)),
		"water": float(population) * float(settings.get("water_demand_per_resident", 0.82)),
		"waste": float(population) * float(settings.get("waste_demand_per_resident", 0.48)),
	}
	daily_cost = float(settings.get("external_service_daily_cost", 0.0))
	pollution = 0.0
	for building in buildings:
		var definition: Dictionary = content_registry.get_definition("buildings", str(building.get("type", "")))
		for service_name in definition.get("services", {}):
			capacity[service_name] = float(capacity.get(service_name, 0.0)) + float(definition["services"][service_name]) * float(building.get("level", 1))
		daily_cost += float(definition.get("daily_upkeep", 0.0))
		pollution += float(definition.get("pollution", 0.0)) * float(building.get("level", 1))
	coverage.clear()
	for service_name in ["power", "water", "waste"]:
		var service_demand: float = float(demand[service_name])
		coverage[service_name] = 1.0 if service_demand <= 0.0 else clampf(float(capacity[service_name]) / service_demand, 0.0, 1.0)
	service_quality = (float(coverage["power"]) + float(coverage["water"]) + float(coverage["waste"])) / 3.0


func to_data() -> Dictionary:
	return {
		"coverage": coverage.duplicate(true),
		"capacity": capacity.duplicate(true),
		"demand": demand.duplicate(true),
		"service_quality": service_quality,
		"daily_cost": daily_cost,
		"pollution": pollution,
	}


func load_data(data: Dictionary) -> void:
	coverage = data.get("coverage", coverage).duplicate(true)
	capacity = data.get("capacity", capacity).duplicate(true)
	demand = data.get("demand", demand).duplicate(true)
	service_quality = float(data.get("service_quality", 1.0))
	daily_cost = float(data.get("daily_cost", 0.0))
	pollution = float(data.get("pollution", 0.0))

