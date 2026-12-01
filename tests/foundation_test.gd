extends SceneTree


func _init() -> void:
	_test_content_registry()
	_test_fixed_clock()
	_test_road_graph()
	_test_simulation_commands_and_save()
	print("FOUNDATION_TEST_OK")
	quit(0)


func _test_content_registry() -> void:
	var registry_script = load("res://src/content/content_registry.gd")
	var registry = registry_script.new()
	assert(registry.load_core(), "Core content should load without errors")
	assert(registry.get_all("buildings").size() == 6, "Six building definitions should be registered")
	assert(registry.resolve_id("power") == "core.utility.power_substation", "Aliases should resolve to namespaced IDs")
	assert(float(registry.get_definition("roads", "road")["cost_per_meter"]) == 28.0, "Road cost should come from content data")


func _test_fixed_clock() -> void:
	var clock_script = load("res://src/core/fixed_simulation_clock.gd")
	var clock = clock_script.new(1.0)
	assert(clock.advance(0.4, 1) == 0, "Partial clock time should accumulate")
	assert(clock.advance(0.6, 1) == 1, "One complete fixed tick should be emitted")
	assert(clock.advance(1.0, 3) == 3, "Speed should scale deterministic tick count")
	assert(clock.tick_index == 4, "Clock index should track all emitted ticks")


func _test_road_graph() -> void:
	var graph_script = load("res://src/geometry/road_graph.gd")
	var graph = graph_script.new()
	graph.rebuild([
		{"id": 1, "points": [Vector2(-10.0, 0.0), Vector2(10.0, 0.0)]},
		{"id": 2, "points": [Vector2(0.0, -10.0), Vector2(0.0, 10.0)]},
	])
	var summary: Dictionary = graph.summary()
	assert(int(summary["nodes"]) == 5, "Crossing roads should share one intersection node")
	assert(int(summary["edges"]) == 4, "Crossing roads should split into four graph edges")
	assert(int(summary["intersections"]) == 1, "One topological intersection should be detected")
	var route: Dictionary = graph.shortest_path(Vector2(-10.0, 0.0), Vector2(0.0, 10.0))
	assert(route["ok"], "A route should pass through the generated intersection")
	assert(absf(float(route["length"]) - 20.0) < 0.01, "Route length should match the two connected segments")


func _test_simulation_commands_and_save() -> void:
	var simulation_script = load("res://scripts/city_simulation.gd")
	var sim = simulation_script.new()
	sim.new_city()
	var initial_roads: int = sim.roads.size()
	var build_result: Dictionary = sim.add_road([Vector3(-40.0, 0.0, 31.0), Vector3(-32.0, 0.0, 35.0)])
	assert(build_result["ok"], "Road command should execute")
	assert(sim.roads.size() == initial_roads + 1, "Road command should mutate world state")
	assert(sim.undo_last_command()["ok"], "Executed construction should be undoable")
	assert(sim.roads.size() == initial_roads, "Undo should restore the prior world snapshot")
	assert(sim.redo_last_command()["ok"], "Undone construction should be redoable")
	assert(sim.roads.size() == initial_roads + 1, "Redo should restore the constructed road")
	var save_data: Dictionary = sim.to_save_data()
	assert(int(save_data["version"]) == 3, "New saves should use schema version 3")
	assert(save_data.has("world") and save_data.has("systems"), "Save data should be split by domain")
	var restored = simulation_script.new()
	assert(restored.load_save_data(save_data), "Version 3 save should reload")
	assert(restored.roads.size() == sim.roads.size(), "Reloaded topology sources should match")
	var legacy: Dictionary = {
		"version": 2,
		"treasury": 12345.0,
		"day": 20,
		"year": 2036,
		"next_id": 3,
		"roads": [{"id": 1, "points": [{"x": 0.0, "z": 0.0}, {"x": 10.0, "z": 0.0}]}],
		"buildings": [],
	}
	assert(restored.load_save_data(legacy), "Version 2 save should migrate")
	assert(restored.treasury == 12345.0 and restored.roads.size() == 1, "Migrated legacy state should be preserved")

