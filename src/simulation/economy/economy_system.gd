class_name EconomySystem
extends RefCounted

var content_registry
var tax_rates: Dictionary = {"income": 0.08, "sales": 0.05, "property": 7.0}
var prices: Dictionary = {}
var inventories: Dictionary = {}
var imports_value: float = 0.0
var exports_value: float = 0.0
var household_consumption: float = 0.0
var business_output: float = 0.0
var tax_revenue: float = 0.0
var operating_expense: float = 0.0
var price_index: float = 1.0
var unemployment_rate: float = 0.0


func setup(registry) -> void:
	content_registry = registry
	var settings: Dictionary = registry.get_definition("settings", "core.settings.default")
	tax_rates = {
		"income": float(settings.get("income_tax_rate", 0.08)),
		"sales": float(settings.get("sales_tax_rate", 0.05)),
		"property": float(settings.get("property_tax_per_building", 7.0)),
	}
	if prices.is_empty():
		for good in registry.get_all("goods"):
			prices[str(good["id"])] = float(good.get("base_price", 1.0))
			inventories[str(good["id"])] = 0.0


func update_day(buildings: Array, population: int, jobs: int, employed: int, road_upkeep: float, municipal_cost: float) -> Dictionary:
	var commercial_levels: int = 0
	for building in buildings:
		if str(building.get("type", "")) == "commercial":
			commercial_levels += int(building.get("level", 1))
	imports_value = 0.0
	exports_value = 0.0
	household_consumption = 0.0
	business_output = 0.0
	var price_total: float = 0.0
	var good_count: int = 0
	for good in content_registry.get_all("goods"):
		var good_id: String = str(good["id"])
		var demand: float = float(population) * float(good.get("daily_need_per_resident", 0.0))
		var supply: float = float(commercial_levels) * float(good.get("local_supply_per_commercial_level", 0.0))
		var inventory: float = float(inventories.get(good_id, 0.0)) + supply
		var imported: float = maxf(0.0, demand - inventory)
		var sold: float = minf(demand, inventory + imported)
		inventory = maxf(0.0, inventory + imported - sold)
		var exported: float = maxf(0.0, inventory - demand * 3.0)
		inventory -= exported
		var shortage_ratio: float = 0.0 if demand <= 0.0 else imported / maxf(0.01, demand)
		var base_price: float = float(good.get("base_price", 1.0))
		var target_price: float = base_price * (1.0 + shortage_ratio * 0.28)
		prices[good_id] = lerpf(float(prices.get(good_id, base_price)), target_price, 0.08)
		inventories[good_id] = inventory
		imports_value += imported * float(prices[good_id])
		exports_value += exported * float(prices[good_id]) * 0.88
		household_consumption += sold * float(prices[good_id])
		business_output += supply * float(prices[good_id])
		price_total += float(prices[good_id]) / maxf(0.01, base_price)
		good_count += 1
	price_index = 1.0 if good_count == 0 else price_total / float(good_count)
	unemployment_rate = 0.0 if population <= 0 else 1.0 - float(employed) / float(population)
	var wages: float = float(employed) * 16.0
	var income_tax: float = wages * float(tax_rates["income"])
	var sales_tax: float = household_consumption * float(tax_rates["sales"])
	var property_tax: float = float(buildings.size()) * float(tax_rates["property"])
	tax_revenue = income_tax + sales_tax + property_tax + exports_value * 0.015
	operating_expense = road_upkeep + municipal_cost + imports_value * 0.012
	return {"income": tax_revenue, "expense": operating_expense}


func to_data() -> Dictionary:
	return {
		"tax_rates": tax_rates.duplicate(true),
		"prices": prices.duplicate(true),
		"inventories": inventories.duplicate(true),
		"imports_value": imports_value,
		"exports_value": exports_value,
		"household_consumption": household_consumption,
		"business_output": business_output,
		"tax_revenue": tax_revenue,
		"operating_expense": operating_expense,
		"price_index": price_index,
		"unemployment_rate": unemployment_rate,
	}


func load_data(data: Dictionary) -> void:
	tax_rates = data.get("tax_rates", tax_rates).duplicate(true)
	prices = data.get("prices", prices).duplicate(true)
	inventories = data.get("inventories", inventories).duplicate(true)
	imports_value = float(data.get("imports_value", 0.0))
	exports_value = float(data.get("exports_value", 0.0))
	household_consumption = float(data.get("household_consumption", 0.0))
	business_output = float(data.get("business_output", 0.0))
	tax_revenue = float(data.get("tax_revenue", 0.0))
	operating_expense = float(data.get("operating_expense", 0.0))
	price_index = float(data.get("price_index", 1.0))
	unemployment_rate = float(data.get("unemployment_rate", 0.0))

