extends SceneTree


func _init() -> void:
	var simulation_script = load("res://scripts/city_simulation.gd")
	var sim = simulation_script.new()
	sim.new_city()
	assert(sim.population > 0, "Demo city should have residents")
	assert(sim.roads.size() >= 3, "Demo city should contain freeform roads")
	var before: float = sim.treasury
	var road_result: Dictionary = sim.add_road([Vector3(-40.0, 0.0, 30.0), Vector3(-33.0, 0.0, 35.0), Vector3(-22.0, 0.0, 37.0)])
	assert(road_result["ok"], "Freeform road construction should succeed")
	assert(sim.treasury < before, "Road construction should cost money")
	var building_result: Dictionary = sim.add_building(Vector2(-31.0, 40.0), "residential")
	assert(building_result["ok"], "Roadside building placement should succeed")
	var far_result: Dictionary = sim.add_building(Vector2(200.0, 200.0), "commercial")
	assert(not far_result["ok"], "Buildings far from roads should be rejected")
	var saved: Dictionary = sim.to_save_data()
	assert(int(saved["version"]) == 3, "Current save schema should be version 3")
	var restored = simulation_script.new()
	assert(restored.load_save_data(saved), "Save data should reload")
	assert(restored.roads.size() == sim.roads.size(), "Reloaded road count should match")
	restored.step(5)
	assert(restored.day == 6, "Simulation clock should advance")
	assert(restored.municipal.service_quality > 0.0, "Municipal service model should be active")
	assert(restored.economy.price_index > 0.0, "Economy market model should be active")
	print("SMOKE_TEST_OK population=%d roads=%d buildings=%d treasury=%.2f schema=3" % [restored.population, restored.roads.size(), restored.buildings.size(), restored.treasury])
	quit(0)
