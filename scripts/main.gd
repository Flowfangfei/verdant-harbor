extends Node3D

const SimulationClass = preload("res://scripts/city_simulation.gd")
const CameraControllerClass = preload("res://scripts/camera_controller.gd")
const FixedClockClass = preload("res://src/core/fixed_simulation_clock.gd")
const MAP_X := 54.0
const MAP_Z := 42.0
const SAVE_PATH := "user://verdant_harbor_save_v3.json"
const LEGACY_SAVE_PATH := "user://verdant_harbor_save_v2.json"

var simulation = SimulationClass.new()
var camera_controller = CameraControllerClass.new()
var simulation_clock = FixedClockClass.new(1.25)
var city_camera: Camera3D
var sun: DirectionalLight3D
var sky_material: ProceduralSkyMaterial
var road_root: Node3D
var building_root: Node3D
var traffic_root: Node3D
var preview_root: Node3D
var scenery_root: Node3D
var hover_disc: MeshInstance3D

var stat_label: Label
var date_label: Label
var tool_label: Label
var message_label: Label
var speed_button: Button
var tool_buttons: Dictionary = {}

var materials: Dictionary = {}
var selected_tool := "road"
var simulation_speed := 1
var time_of_day := 8.4
var is_drawing_road := false
var drawn_points: Array = []
var rotating_camera := false
var panning_camera := false
var cars: Array = []
var rng := RandomNumberGenerator.new()
var capture_requested := false
var building_visual_signature := ""


func _ready() -> void:
	rng.seed = 741903
	_create_scene_roots()
	_create_environment()
	_create_landscape()
	_create_camera()
	_create_interface()
	simulation.changed.connect(_refresh_interface)
	simulation.notification.connect(_show_message)
	simulation.new_city()
	_rebuild_city()
	_select_tool("road")
	_show_message("按住鼠标左键在地面自由拖绘道路")
	if "--capture" in OS.get_cmdline_user_args():
		capture_requested = true
		_capture_preview.call_deferred()


func _create_scene_roots() -> void:
	scenery_root = Node3D.new()
	scenery_root.name = "Scenery"
	add_child(scenery_root)
	road_root = Node3D.new()
	road_root.name = "FreeformRoads"
	add_child(road_root)
	building_root = Node3D.new()
	building_root.name = "RoadsideBuildings"
	add_child(building_root)
	traffic_root = Node3D.new()
	traffic_root.name = "Traffic"
	add_child(traffic_root)
	preview_root = Node3D.new()
	preview_root.name = "ConstructionPreview"
	add_child(preview_root)


func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	world_environment.name = "Atmosphere"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#5c9dcc")
	sky_material.sky_horizon_color = Color("#d8ebed")
	sky_material.ground_bottom_color = Color("#40625c")
	sky_material.ground_horizon_color = Color("#d7ddd1")
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.08
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.82
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("#b9d4d1")
	environment.fog_light_energy = 0.62
	environment.fog_density = 0.0028
	environment.fog_height = 3.0
	environment.fog_height_density = 0.035
	world_environment.environment = environment
	add_child(world_environment)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_color = Color("#fff1d2")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)


func _create_landscape() -> void:
	var ground_material := _material("ground", Color("#6c966a"), 0.96)
	_add_box(scenery_root, Vector3(MAP_X * 2.0, 0.8, MAP_Z * 2.0), Vector3(0.0, -0.4, 0.0), ground_material)

	var shore_material := _material("shore", Color("#c8b88a"), 0.9)
	_add_box(scenery_root, Vector3(MAP_X * 2.0, 0.34, 6.0), Vector3(0.0, -0.05, MAP_Z + 2.4), shore_material)

	var water_material := _material("water", Color(0.08, 0.43, 0.56, 0.82), 0.18, 0.25, true)
	var water := MeshInstance3D.new()
	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(MAP_X * 2.5, 70.0)
	water_mesh.subdivide_width = 30
	water_mesh.subdivide_depth = 20
	water.mesh = water_mesh
	water.material_override = water_material
	water.position = Vector3(0.0, 0.12, MAP_Z + 35.0)
	scenery_root.add_child(water)

	# Low, soft hills frame the playable area without imposing a grid.
	var hill_material := _material("hills", Color("#547b5c"), 1.0)
	for index in range(18):
		var hill := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 8.0 + rng.randf_range(0.0, 7.0)
		mesh.height = mesh.radius * 1.55
		mesh.radial_segments = 20
		mesh.rings = 10
		hill.mesh = mesh
		hill.material_override = hill_material
		var side := -1.0 if index % 2 == 0 else 1.0
		hill.position = Vector3(side * (MAP_X + rng.randf_range(3.0, 15.0)), rng.randf_range(-2.0, 1.0), rng.randf_range(-36.0, 32.0))
		hill.scale = Vector3(1.0, rng.randf_range(0.35, 0.7), 1.0)
		scenery_root.add_child(hill)

	for index in range(48):
		var x := rng.randf_range(-50.0, 50.0)
		var z := rng.randf_range(-39.0, 39.0)
		if abs(x) < 42.0 and abs(z) < 31.0:
			continue
		_add_tree(scenery_root, Vector3(x, 0.0, z), rng.randf_range(0.75, 1.4))


func _create_camera() -> void:
	city_camera = Camera3D.new()
	city_camera.name = "CityCamera"
	city_camera.fov = 46.0
	city_camera.near = 0.2
	city_camera.far = 450.0
	add_child(city_camera)
	camera_controller.setup(city_camera)


func _create_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(18.0, 16.0)
	top_panel.size = Vector2(1244.0, 76.0)
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_right = -18.0
	top_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.075, 0.09, 0.94), 16))
	root.add_child(top_panel)
	var top_margin := MarginContainer.new()
	top_margin.add_theme_constant_override("margin_left", 18)
	top_margin.add_theme_constant_override("margin_right", 18)
	top_margin.add_theme_constant_override("margin_top", 10)
	top_margin.add_theme_constant_override("margin_bottom", 10)
	top_panel.add_child(top_margin)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	top_margin.add_child(top_row)
	var title := Label.new()
	title.text = "翠湾新城"
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Color("#e9f7ef"))
	title.custom_minimum_size.x = 155.0
	top_row.add_child(title)
	date_label = Label.new()
	date_label.add_theme_font_size_override("font_size", 15)
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(date_label)
	stat_label = Label.new()
	stat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stat_label.add_theme_font_size_override("font_size", 16)
	top_row.add_child(stat_label)
	speed_button = _small_button("速度 1×")
	speed_button.pressed.connect(_cycle_speed)
	top_row.add_child(speed_button)
	var save_button := _small_button("保存")
	save_button.pressed.connect(_save_game)
	top_row.add_child(save_button)
	var load_button := _small_button("读取")
	load_button.pressed.connect(_load_game)
	top_row.add_child(load_button)

	var tool_panel := PanelContainer.new()
	tool_panel.position = Vector2(18.0, 108.0)
	tool_panel.size = Vector2(224.0, 522.0)
	tool_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.085, 0.1, 0.95), 16))
	root.add_child(tool_panel)
	var tool_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		tool_margin.add_theme_constant_override(side, 15)
	tool_panel.add_child(tool_margin)
	var tools := VBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	tool_margin.add_child(tools)
	tool_label = Label.new()
	tool_label.text = "建设工具"
	tool_label.add_theme_font_size_override("font_size", 21)
	tool_label.add_theme_color_override("font_color", Color("#d9eee3"))
	tools.add_child(tool_label)
	var note := Label.new()
	note.text = "自由道路 · 临街生长"
	note.add_theme_color_override("font_color", Color("#90b9ae"))
	tools.add_child(note)
	tools.add_child(HSeparator.new())
	_add_tool_button(tools, "road", "1  自由道路", "按住左键拖绘，¥28/米")
	_add_tool_button(tools, "residential", "2  住宅", "点击道路一侧，¥520")
	_add_tool_button(tools, "commercial", "3  商业", "点击道路一侧，¥760")
	_add_tool_button(tools, "park", "4  公园", "沿道路布置，¥980")
	_add_tool_button(tools, "power", "5  变电站", "提供电力，¥4,800")
	_add_tool_button(tools, "water", "6  供水站", "提供供水，¥3,900")
	_add_tool_button(tools, "waste", "7  环卫站", "处理垃圾，¥3,300")
	_add_tool_button(tools, "bulldoze", "8  拆除", "点击建筑或道路")
	var history_row := HBoxContainer.new()
	history_row.add_theme_constant_override("separation", 8)
	tools.add_child(history_row)
	var undo_button := _small_button("撤销")
	undo_button.pressed.connect(_undo_command)
	history_row.add_child(undo_button)
	var redo_button := _small_button("重做")
	redo_button.pressed.connect(_redo_command)
	history_row.add_child(redo_button)
	tools.add_child(HSeparator.new())
	var camera_help := Label.new()
	camera_help.text = "右键旋转 · 中键平移\n滚轮缩放 · WASD移动\nCtrl+Z / Ctrl+Y 撤销重做"
	camera_help.add_theme_font_size_override("font_size", 13)
	camera_help.add_theme_color_override("font_color", Color("#b7cbc5"))
	camera_help.add_theme_constant_override("line_spacing", 4)
	tools.add_child(camera_help)

	var hint_panel := PanelContainer.new()
	hint_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint_panel.offset_left = 270.0
	hint_panel.offset_right = -24.0
	hint_panel.offset_top = -74.0
	hint_panel.offset_bottom = -20.0
	hint_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.075, 0.09, 0.9), 14))
	root.add_child(hint_panel)
	var hint_margin := MarginContainer.new()
	hint_margin.add_theme_constant_override("margin_left", 18)
	hint_margin.add_theme_constant_override("margin_right", 18)
	hint_margin.add_theme_constant_override("margin_top", 8)
	hint_margin.add_theme_constant_override("margin_bottom", 8)
	hint_panel.add_child(hint_margin)
	message_label = Label.new()
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.add_theme_font_size_override("font_size", 16)
	message_label.add_theme_color_override("font_color", Color("#daf0e7"))
	hint_margin.add_child(message_label)


func _add_tool_button(parent: VBoxContainer, id: String, text: String, tooltip: String) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(190.0, 34.0)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(_select_tool.bind(id))
	parent.add_child(button)
	tool_buttons[id] = button


func _small_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(70.0, 38.0)
	button.add_theme_font_size_override("font_size", 14)
	return button


func _panel_style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.3, 0.63, 0.57, 0.32)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.25)
	style.shadow_size = 8
	return style


func _process(delta: float) -> void:
	camera_controller.keyboard_move(delta)
	_update_hover()
	_update_traffic(delta)
	_update_daylight(delta)
	var elapsed_ticks: int = simulation_clock.advance(delta, simulation_speed)
	if elapsed_ticks > 0:
		simulation.step(elapsed_ticks)
		var signature: String = _calculate_building_signature()
		if signature != building_visual_signature:
			_rebuild_buildings()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_8:
			var choices := ["road", "residential", "commercial", "park", "power", "water", "waste", "bulldoze"]
			_select_tool(choices[event.keycode - KEY_1])
		elif event.keycode == KEY_SPACE:
			_cycle_speed()
		elif event.keycode == KEY_ESCAPE:
			_cancel_road()
		elif event.keycode == KEY_S and event.ctrl_pressed:
			_save_game()
		elif event.keycode == KEY_Z and event.ctrl_pressed:
			_undo_command()
		elif event.keycode == KEY_Y and event.ctrl_pressed:
			_redo_command()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			camera_controller.zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			camera_controller.zoom(1.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			rotating_camera = event.pressed
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning_camera = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_handle_primary_action(event.pressed)
	elif event is InputEventMouseMotion:
		if rotating_camera:
			camera_controller.orbit(event.relative)
		elif panning_camera:
			camera_controller.pan(event.relative)
		elif is_drawing_road:
			var point: Variant = _mouse_ground_position()
			if point != null and (drawn_points.is_empty() or drawn_points[-1].distance_to(point) > 2.0):
				drawn_points.append(point)
				_rebuild_road_preview()


func _handle_primary_action(pressed: bool) -> void:
	var world_position = _mouse_ground_position()
	if selected_tool == "road":
		if pressed and world_position != null:
			is_drawing_road = true
			drawn_points = [world_position]
			_rebuild_road_preview()
		elif not pressed and is_drawing_road:
			if world_position != null and drawn_points[-1].distance_to(world_position) > 0.5:
				drawn_points.append(world_position)
			_finalize_road()
		return
	if not pressed or world_position == null:
		return
	var point_2d := Vector2(world_position.x, world_position.z)
	var result: Dictionary
	if selected_tool == "bulldoze":
		result = simulation.bulldoze_at(point_2d)
	else:
		result = simulation.add_building(point_2d, selected_tool)
	_show_message(str(result.get("message", "")), bool(result.get("ok", false)))
	if result.get("ok", false):
		_rebuild_city()


func _finalize_road() -> void:
	if drawn_points.size() >= 2:
		var smoothed := _smooth_path(drawn_points)
		var result: Dictionary = simulation.add_road(smoothed)
		_show_message(str(result.get("message", "")), bool(result.get("ok", false)))
		if result.get("ok", false):
			_rebuild_city()
	_cancel_road()


func _cancel_road() -> void:
	is_drawing_road = false
	drawn_points.clear()
	_clear_children(preview_root)


func _smooth_path(points: Array) -> Array:
	if points.size() < 3:
		return points.duplicate()
	var current := points.duplicate()
	for pass_index in range(2):
		pass_index = pass_index
		var next: Array = [current[0]]
		for index in range(1, current.size() - 1):
			next.append(current[index - 1] * 0.2 + current[index] * 0.6 + current[index + 1] * 0.2)
		next.append(current[-1])
		current = next
	return current


func _mouse_ground_position():
	if city_camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var origin := city_camera.project_ray_origin(mouse)
	var direction := city_camera.project_ray_normal(mouse)
	if abs(direction.y) < 0.0001:
		return null
	var amount := (0.04 - origin.y) / direction.y
	if amount <= 0.0:
		return null
	var position := origin + direction * amount
	if abs(position.x) > MAP_X or abs(position.z) > MAP_Z:
		return null
	return position


func _update_hover() -> void:
	if is_drawing_road:
		return
	if hover_disc != null and is_instance_valid(hover_disc):
		hover_disc.queue_free()
		hover_disc = null
	var world_position = _mouse_ground_position()
	if world_position == null:
		return
	var indicator_position: Vector3 = world_position
	var valid := true
	var radius := 1.15
	if selected_tool in ["residential", "commercial", "park"]:
		var placement: Dictionary = simulation.preview_building(Vector2(world_position.x, world_position.z), selected_tool)
		valid = bool(placement.get("ok", false))
		if valid:
			var place: Vector2 = placement["position"]
			indicator_position = Vector3(place.x, 0.18, place.y)
			radius = 2.5 if selected_tool != "park" else 3.2
	elif selected_tool == "bulldoze":
		radius = 2.2
	var color := Color(0.27, 0.95, 0.65, 0.52) if valid else Color(0.95, 0.25, 0.22, 0.5)
	if selected_tool == "bulldoze": color = Color(1.0, 0.32, 0.25, 0.52)
	var material := _temporary_material(color)
	hover_disc = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.08
	mesh.radial_segments = 32
	hover_disc.mesh = mesh
	hover_disc.material_override = material
	hover_disc.position = indicator_position
	preview_root.add_child(hover_disc)


func _rebuild_city() -> void:
	_rebuild_roads()
	_rebuild_buildings()
	_rebuild_traffic()
	_refresh_interface()


func _rebuild_roads() -> void:
	_clear_children(road_root)
	for road in simulation.roads:
		_create_road_visual(road["points"], road_root, false)


func _rebuild_road_preview() -> void:
	_clear_children(preview_root)
	hover_disc = null
	if drawn_points.size() >= 2:
		_create_road_visual(_smooth_path(drawn_points), preview_root, true)


func _create_road_visual(points: Array, parent: Node3D, preview: bool) -> void:
	if points.size() < 2:
		return
	var container := Node3D.new()
	parent.add_child(container)
	var road_material := _temporary_material(Color(0.19, 0.67, 0.48, 0.64)) if preview else _material("asphalt", Color("#343c40"), 0.91)
	var sidewalk_material := _material("sidewalk", Color("#aeb3aa"), 0.86)
	var marking_material := _material("markings", Color("#eee7c5"), 0.55)
	for index in range(points.size() - 1):
		var a := _to_world(points[index], 0.15)
		var b := _to_world(points[index + 1], 0.15)
		var delta := b - a
		var length := Vector2(delta.x, delta.z).length()
		if length < 0.15:
			continue
		var midpoint := (a + b) * 0.5
		var rotation := atan2(delta.x, delta.z)
		_add_box(container, Vector3(5.2, 0.22, length + 0.3), midpoint, road_material, rotation)
		if not preview:
			var normal := Vector3(-delta.z, 0.0, delta.x).normalized()
			_add_box(container, Vector3(0.72, 0.28, length + 0.2), midpoint + normal * 2.92 + Vector3.UP * 0.08, sidewalk_material, rotation)
			_add_box(container, Vector3(0.72, 0.28, length + 0.2), midpoint - normal * 2.92 + Vector3.UP * 0.08, sidewalk_material, rotation)
			var dash_count := int(length / 3.8)
			for dash in range(dash_count):
				var amount: float = (float(dash) + 0.5) / max(1.0, float(dash_count))
				var dash_position := a.lerp(b, amount) + Vector3.UP * 0.16
				_add_box(container, Vector3(0.13, 0.035, min(1.8, length / max(1.0, float(dash_count)) * 0.55)), dash_position, marking_material, rotation)
	if not preview:
		for point in points:
			var joint := MeshInstance3D.new()
			var joint_mesh := CylinderMesh.new()
			joint_mesh.top_radius = 2.6
			joint_mesh.bottom_radius = 2.6
			joint_mesh.height = 0.22
			joint_mesh.radial_segments = 24
			joint.mesh = joint_mesh
			joint.material_override = road_material
			joint.position = _to_world(point, 0.15)
			container.add_child(joint)


func _rebuild_buildings() -> void:
	_clear_children(building_root)
	for building in simulation.buildings:
		_create_building_visual(building)
	building_visual_signature = _calculate_building_signature()


func _calculate_building_signature() -> String:
	var parts: PackedStringArray = []
	for building in simulation.buildings:
		parts.append("%d:%d:%.3f" % [int(building["id"]), int(building.get("level", 1)), float(building.get("condition", 1.0))])
	return "|".join(parts)


func _create_building_visual(building: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Building_%d" % int(building["id"])
	root.position = Vector3(float(building["x"]), 0.0, float(building["z"]))
	root.rotation.y = float(building["rotation"])
	building_root.add_child(root)
	var type: String = building["type"]
	var level := int(building.get("level", 1))
	var id := int(building["id"])
	var slab_material := _material("slab", Color("#b8b9ad"), 0.88)
	_add_box(root, Vector3(5.8, 0.25, 5.0), Vector3(0.0, 0.12, 0.0), slab_material)
	if type == SimulationClass.TYPE_RESIDENTIAL:
		var palette := [Color("#e1d1b8"), Color("#d6b9a4"), Color("#cad7cf"), Color("#d3c6df")]
		var wall := _material("res_%d" % (id % 4), palette[id % 4], 0.82)
		var roof := _material("roof", Color("#6f5145"), 0.88)
		var height := 3.1 + level * 2.25
		_add_box(root, Vector3(4.7, height, 4.1), Vector3(0.0, 0.3 + height * 0.5, 0.0), wall)
		_add_box(root, Vector3(5.0, 0.35, 4.4), Vector3(0.0, 0.35 + height, 0.0), roof)
		_add_windows(root, level + 1, height, Color("#ffd98d"))
		_add_box(root, Vector3(1.0, 1.9, 0.12), Vector3(0.0, 1.05, -2.12), _material("door", Color("#4d625b"), 0.7))
	elif type == SimulationClass.TYPE_COMMERCIAL:
		var body := _material("commercial", Color("#667d83"), 0.35, 0.22)
		var glass := _material("glass", Color(0.18, 0.55, 0.68, 0.82), 0.16, 0.55, true)
		var accent := _material("accent", Color("#e8bd5d"), 0.5)
		var height := 3.5 + level * 2.65
		_add_box(root, Vector3(5.5, height, 4.8), Vector3(0.0, 0.3 + height * 0.5, 0.0), body)
		_add_box(root, Vector3(4.9, height - 0.9, 0.14), Vector3(0.0, 0.45 + height * 0.5, -2.46), glass)
		_add_box(root, Vector3(3.4, 0.42, 0.32), Vector3(0.0, 2.35, -2.64), accent)
		_add_box(root, Vector3(5.75, 0.25, 5.05), Vector3(0.0, height + 0.36, 0.0), accent)
	elif type == SimulationClass.TYPE_PARK:
		var lawn := _material("park_lawn", Color("#4f9a62"), 0.98)
		_add_box(root, Vector3(7.2, 0.18, 6.3), Vector3(0.0, 0.2, 0.0), lawn)
		var path := _material("park_path", Color("#d7c99f"), 0.95)
		_add_box(root, Vector3(1.15, 0.07, 6.0), Vector3(0.0, 0.33, 0.0), path)
		_add_box(root, Vector3(6.7, 0.07, 1.0), Vector3(0.0, 0.34, 0.0), path)
		for tree_position in [Vector3(-2.2, 0.3, -1.8), Vector3(2.25, 0.3, 1.8), Vector3(-2.35, 0.3, 2.0), Vector3(2.3, 0.3, -1.9)]:
			_add_tree(root, tree_position, 0.85 + float((id + int(tree_position.x * 10.0)) % 3) * 0.08)
		_add_bench(root, Vector3(1.15, 0.45, 0.8), 0.0)
	elif type == SimulationClass.TYPE_POWER:
		var utility_ground := _material("utility_ground", Color("#8c948c"), 0.92)
		var power_body := _material("power_body", Color("#52656b"), 0.55, 0.18)
		var copper := _material("power_copper", Color("#c88745"), 0.4, 0.55)
		_add_box(root, Vector3(7.2, 0.2, 6.2), Vector3(0.0, 0.22, 0.0), utility_ground)
		_add_box(root, Vector3(3.2, 2.5, 3.4), Vector3(-0.8, 1.55, 0.0), power_body)
		_add_box(root, Vector3(0.22, 4.4, 0.22), Vector3(2.1, 2.35, 0.0), copper)
		_add_box(root, Vector3(2.5, 0.18, 0.18), Vector3(2.1, 4.35, 0.0), copper)
		for coil_x in [-1.65, -0.75, 0.15]:
			var coil := MeshInstance3D.new()
			var coil_mesh := CylinderMesh.new()
			coil_mesh.top_radius = 0.32
			coil_mesh.bottom_radius = 0.32
			coil_mesh.height = 0.9
			coil_mesh.radial_segments = 12
			coil.mesh = coil_mesh
			coil.material_override = copper
			coil.position = Vector3(coil_x, 3.25, 0.0)
			root.add_child(coil)
	elif type == SimulationClass.TYPE_WATER:
		var water_blue := _material("utility_water", Color("#5794a9"), 0.3, 0.32)
		var concrete := _material("utility_concrete", Color("#a7aea9"), 0.88)
		_add_box(root, Vector3(7.0, 0.2, 6.2), Vector3(0.0, 0.22, 0.0), concrete)
		var tank := MeshInstance3D.new()
		var tank_mesh := CylinderMesh.new()
		tank_mesh.top_radius = 2.0
		tank_mesh.bottom_radius = 2.0
		tank_mesh.height = 3.6
		tank_mesh.radial_segments = 24
		tank.mesh = tank_mesh
		tank.material_override = water_blue
		tank.position = Vector3(0.0, 2.1, 0.3)
		root.add_child(tank)
		_add_box(root, Vector3(3.0, 1.7, 1.7), Vector3(1.8, 1.05, -1.7), concrete)
	else:
		var depot := _material("waste_depot", Color("#68755f"), 0.78)
		var container_material := _material("waste_container", Color("#d79a45"), 0.58, 0.12)
		_add_box(root, Vector3(7.5, 0.2, 6.5), Vector3(0.0, 0.22, 0.0), _material("waste_ground", Color("#777d75"), 0.94))
		_add_box(root, Vector3(4.2, 2.8, 3.2), Vector3(-1.1, 1.7, 0.5), depot)
		for container_z in [-1.9, 0.0, 1.9]:
			_add_box(root, Vector3(2.1, 1.1, 1.25), Vector3(2.3, 0.82, container_z), container_material)


func _add_windows(root: Node3D, floors: int, height: float, color: Color) -> void:
	var window_material := _material("window_warm", color, 0.25, 0.15)
	for floor_index in range(floors):
		var y: float = min(height - 0.75, 1.5 + floor_index * 2.05)
		for x in [-1.35, 0.0, 1.35]:
			_add_box(root, Vector3(0.72, 0.78, 0.09), Vector3(x, y, -2.1), window_material)
			_add_box(root, Vector3(0.72, 0.78, 0.09), Vector3(x, y, 2.1), window_material)


func _add_tree(parent: Node3D, position: Vector3, scale_value: float) -> void:
	var root := Node3D.new()
	root.position = position
	root.scale = Vector3.ONE * scale_value
	parent.add_child(root)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.23
	trunk_mesh.height = 1.8
	trunk_mesh.radial_segments = 8
	trunk.mesh = trunk_mesh
	trunk.material_override = _material("trunk", Color("#66503c"), 1.0)
	trunk.position.y = 0.9
	root.add_child(trunk)
	for crown_data in [[Vector3(0.0, 2.35, 0.0), 1.15], [Vector3(-0.55, 2.15, 0.1), 0.82], [Vector3(0.5, 2.2, -0.18), 0.86]]:
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = crown_data[1]
		crown_mesh.height = crown_data[1] * 1.85
		crown_mesh.radial_segments = 12
		crown_mesh.rings = 7
		crown.mesh = crown_mesh
		crown.material_override = _material("leaves", Color("#3f7f50"), 0.98)
		crown.position = crown_data[0]
		root.add_child(crown)


func _add_bench(parent: Node3D, position: Vector3, rotation: float) -> void:
	var root := Node3D.new()
	root.position = position
	root.rotation.y = rotation
	parent.add_child(root)
	var wood := _material("bench", Color("#9a6e45"), 0.82)
	_add_box(root, Vector3(1.35, 0.12, 0.38), Vector3(0.0, 0.0, 0.0), wood)
	_add_box(root, Vector3(1.35, 0.58, 0.1), Vector3(0.0, 0.28, 0.17), wood)


func _rebuild_traffic() -> void:
	_clear_children(traffic_root)
	cars.clear()
	var graph = simulation.transport.graph
	var node_ids: Array = graph.nodes.keys()
	if node_ids.size() < 2 or graph.edges.is_empty():
		return
	var car_count: int = clampi(int(simulation.population / 8) + 4, 4, 18)
	for index in range(car_count):
		var start_id: int = int(node_ids[index % node_ids.size()])
		var end_id: int = int(node_ids[(index * 7 + node_ids.size() / 2 + 1) % node_ids.size()])
		if start_id == end_id:
			end_id = int(node_ids[(index + 1) % node_ids.size()])
		var start_position: Vector2 = graph.nodes[start_id]["position"]
		var end_position: Vector2 = graph.nodes[end_id]["position"]
		var route: Dictionary = graph.shortest_path(start_position, end_position)
		if not route.get("ok", false) or route["edges"].is_empty():
			continue
		var car_root := Node3D.new()
		traffic_root.add_child(car_root)
		var colors := [Color("#d95a4e"), Color("#e3b446"), Color("#e8ece8"), Color("#4f7cb9"), Color("#5fa879")]
		_add_box(car_root, Vector3(0.92, 0.42, 1.65), Vector3(0.0, 0.42, 0.0), _material("car_%d" % (index % colors.size()), colors[index % colors.size()], 0.42, 0.25))
		_add_box(car_root, Vector3(0.76, 0.34, 0.78), Vector3(0.0, 0.73, 0.08), _material("car_glass", Color("#253f4a"), 0.18, 0.5))
		cars.append({
			"node": car_root,
			"nodes": route["nodes"].duplicate(),
			"edges": route["edges"].duplicate(),
			"path_cursor": 0,
			"amount": rng.randf() * 0.75,
			"speed": rng.randf_range(4.0, 7.5),
			"lane": 0.72,
		})


func _update_traffic(delta: float) -> void:
	var graph = simulation.transport.graph
	for car in cars:
		if not is_instance_valid(car["node"]):
			continue
		var node_path: Array = car["nodes"]
		var edge_path: Array = car["edges"]
		var cursor: int = int(car["path_cursor"])
		if cursor < 0 or cursor >= edge_path.size() or cursor + 1 >= node_path.size():
			continue
		var from_node: int = int(node_path[cursor])
		var to_node: int = int(node_path[cursor + 1])
		if not graph.nodes.has(from_node) or not graph.nodes.has(to_node):
			continue
		var a: Vector2 = graph.nodes[from_node]["position"]
		var b: Vector2 = graph.nodes[to_node]["position"]
		var segment_length: float = max(0.2, a.distance_to(b))
		car["amount"] = float(car["amount"]) + delta * float(car["speed"]) / segment_length
		if float(car["amount"]) > 1.0:
			if cursor >= edge_path.size() - 1:
				var reversed_nodes: Array = node_path.duplicate()
				var reversed_edges: Array = edge_path.duplicate()
				reversed_nodes.reverse()
				reversed_edges.reverse()
				car["nodes"] = reversed_nodes
				car["edges"] = reversed_edges
				car["path_cursor"] = 0
				car["amount"] = 0.0
				node_path = reversed_nodes
				edge_path = reversed_edges
				cursor = 0
				from_node = int(node_path[0])
				to_node = int(node_path[1])
				a = graph.nodes[from_node]["position"]
				b = graph.nodes[to_node]["position"]
			else:
				car["amount"] = float(car["amount"]) - 1.0
				car["path_cursor"] = cursor + 1
				cursor += 1
				from_node = int(node_path[cursor])
				to_node = int(node_path[cursor + 1])
				a = graph.nodes[from_node]["position"]
				b = graph.nodes[to_node]["position"]
		var tangent := (b - a).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var point := a.lerp(b, clamp(float(car["amount"]), 0.0, 1.0)) + normal * float(car["lane"])
		var node: Node3D = car["node"]
		node.position = Vector3(point.x, 0.22, point.y)
		node.rotation.y = atan2(tangent.x, tangent.y)


func _update_daylight(delta: float) -> void:
	if simulation_speed > 0:
		time_of_day = fmod(time_of_day + delta * float(simulation_speed) * 0.16, 24.0)
	var elevation := sin((time_of_day - 6.0) / 24.0 * TAU)
	var daylight: float = clamp(elevation * 1.4 + 0.12, 0.08, 1.0)
	sun.rotation_degrees = Vector3(-12.0 - max(0.0, elevation) * 58.0, time_of_day * 15.0 - 125.0, 0.0)
	sun.light_energy = 0.12 + daylight * 1.2
	sun.light_color = Color("#ffb56e").lerp(Color("#fff4db"), daylight)
	if sky_material != null:
		sky_material.sky_top_color = Color("#10213e").lerp(Color("#5c9dcc"), daylight)
		sky_material.sky_horizon_color = Color("#d88969").lerp(Color("#d8ebed"), daylight)


func _refresh_interface() -> void:
	if stat_label == null:
		return
	date_label.text = "%d 年 · 第 %d 天  %02d:00" % [simulation.year, simulation.day, int(time_of_day)]
	stat_label.text = "资金 ¥%s    人口 %d    就业 %d/%d    幸福 %.0f%%    日结余 %s¥%d" % [
		_format_money(simulation.treasury), simulation.population, simulation.employed, simulation.jobs,
		simulation.happiness, "+" if simulation.daily_income >= simulation.daily_expense else "−",
		abs(int(simulation.daily_income - simulation.daily_expense)),
	]
	var services: Dictionary = simulation.municipal.coverage
	var network: Dictionary = simulation.network_summary()
	stat_label.text += "\n电 %.0f%%  水 %.0f%%  环卫 %.0f%%    路网 %d节点/%d边/%d路口    物价 %.2f" % [
		float(services.get("power", 0.0)) * 100.0,
		float(services.get("water", 0.0)) * 100.0,
		float(services.get("waste", 0.0)) * 100.0,
		int(network.get("nodes", 0)), int(network.get("edges", 0)), int(network.get("intersections", 0)),
		float(simulation.economy.price_index),
	]


func _select_tool(tool: String) -> void:
	selected_tool = tool
	_cancel_road()
	var names := {"road": "自由道路", "residential": "住宅", "commercial": "商业", "park": "公园", "power": "变电站", "water": "供水站", "waste": "环卫站", "bulldoze": "拆除"}
	for id in tool_buttons:
		var button: Button = tool_buttons[id]
		button.modulate = Color("#8ff0c2") if id == tool else Color.WHITE
	tool_label.text = "建设工具 · %s" % names.get(tool, tool)
	var instructions := {
		"road": "按住左键自由拖绘道路；缓慢移动可画出更平滑的弯道",
		"residential": "点击道路任意一侧，住宅会沿道路自动朝向",
		"commercial": "把商业布置在道路旁，为居民提供就业与收入",
		"park": "沿街建设公园，提升全城幸福度与住宅升级速度",
		"power": "沿道路建设变电站，提高城市电力容量",
		"water": "沿道路建设供水站，提高城市供水容量",
		"waste": "沿道路建设环卫站，提高垃圾处理容量",
		"bulldoze": "点击建筑或道路进行拆除",
	}
	_show_message(instructions[tool])


func _cycle_speed() -> void:
	var speeds := [0, 1, 3]
	var current := speeds.find(simulation_speed)
	simulation_speed = speeds[(current + 1) % speeds.size()]
	speed_button.text = "已暂停" if simulation_speed == 0 else "速度 %d×" % simulation_speed


func _save_game() -> void:
	var result: Dictionary = simulation.save_to_path(SAVE_PATH)
	_show_message("城市已保存（格式版本 3）" if result.get("ok", false) else str(result.get("message", "保存失败")), result.get("ok", false))


func _load_game() -> void:
	var path: String = SAVE_PATH if FileAccess.file_exists(SAVE_PATH) else LEGACY_SAVE_PATH
	var result: Dictionary = simulation.load_from_path(path)
	if result.get("ok", false):
		_rebuild_city()
		_show_message("旧版存档已迁移并读取" if result.get("migrated", false) else "城市已读取", true)
	else:
		_show_message(str(result.get("message", "存档格式无效")), false)


func _undo_command() -> void:
	var result: Dictionary = simulation.undo_last_command()
	_show_message(str(result.get("message", "")), result.get("ok", false))
	if result.get("ok", false):
		_rebuild_city()


func _redo_command() -> void:
	var result: Dictionary = simulation.redo_last_command()
	_show_message(str(result.get("message", "")), result.get("ok", false))
	if result.get("ok", false):
		_rebuild_city()


func _show_message(message: String, success := true) -> void:
	if message_label == null:
		return
	message_label.text = message
	message_label.add_theme_color_override("font_color", Color("#daf0e7") if success else Color("#ffb1a5"))


func _format_money(value: float) -> String:
	var amount := int(round(value))
	var raw := str(abs(amount))
	var formatted := ""
	while raw.length() > 3:
		formatted = "," + raw.right(3) + formatted
		raw = raw.left(raw.length() - 3)
	formatted = raw + formatted
	return ("-" if amount < 0 else "") + formatted


func _material(key: String, color: Color, roughness := 0.8, metallic := 0.0, transparent := false) -> StandardMaterial3D:
	if materials.has(key):
		return materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.cull_mode = BaseMaterial3D.CULL_BACK
	materials[key] = material
	return material


func _temporary_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	return material


func _add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material, rotation_y := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation.y = rotation_y
	parent.add_child(instance)
	return instance


func _to_world(value, y := 0.0) -> Vector3:
	if value is Vector2:
		return Vector3(value.x, y, value.y)
	return Vector3(value.x, y, value.z)


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _capture_preview() -> void:
	await get_tree().create_timer(2.5).timeout
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png("res://artifacts/preview.png")
	print("CAPTURE_RESULT ", error)
	get_tree().quit(0 if error == OK else 1)
