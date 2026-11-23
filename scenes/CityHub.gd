extends Node3D
## City plaza, five building entrances, interaction prompts and pause handling.

@onready var buildings_root: Node3D = $Buildings
@onready var prompt_panel: PanelContainer = $CanvasLayerHints/CenterBottom/PromptPanel
@onready var interaction_prompt: Label = $CanvasLayerHints/CenterBottom/PromptPanel/PromptMargin/InteractionPrompt
@onready var top_hint_panel: PanelContainer = $CanvasLayerHints/TopCenter/TopHintPanel
@onready var top_hint_label: Label = $CanvasLayerHints/TopCenter/TopHintPanel/Margin/TopHintLabel
@onready var floor_mesh: MeshInstance3D = $Floor/MeshInstance3D
@onready var world_environment: WorldEnvironment = $WorldEnvironment

const MAP_BOUND_HALF := 38.0
const MAP_WALL_HEIGHT := 5.0
const SQUARE := preload("res://scenes/city/CitySquare.tscn")
const LANTERN := preload("res://scenes/city/RouteLantern.tscn")
const LAMPS_PER_BLOCK := 3

var _doors: Array[BuildingEntrance] = []
var _route: Array[RouteLantern] = []

var hub_decor: Node3D = null

var _hover_building_index: int = -1

var _entrance_stack: Array[BuildingEntrance] = []


func _ready() -> void:
	hub_decor = get_node_or_null("HubDecor") as Node3D
	interaction_prompt.text = ""
	prompt_panel.visible = false
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_hub_prompt)
	_refit_hub_prompt()
	if world_environment:
		world_environment.environment = VisualTheme.make_city_environment()
	if floor_mesh:
		floor_mesh.material_override = VisualTheme.with_smooth_filter(VisualTheme.grass())
	var sun := $DirectionalLight3D as DirectionalLight3D
	if sun:
		sun.light_energy = 0.84
		sun.light_color = Color("#ffcfad")
		sun.light_indirect_energy = 0.26
		sun.light_specular = 0.48
		sun.shadow_enabled = true
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 110.0
		sun.shadow_opacity = 0.78
		sun.light_angular_distance = 0.55
	var fill := get_node_or_null("FillLight") as OmniLight3D
	if fill:
		fill.light_energy = 0.32
		fill.light_color = Color(0.78, 0.88, 1, 1)
	for child in buildings_root.get_children():
		if child is BuildingEntrance:
			_doors.append(child)
	_doors.sort_custom(func(a: BuildingEntrance, b: BuildingEntrance) -> bool: return a.building_index < b.building_index)
	_build_street_kit()
	_build_map_boundaries()
	_setup_player_spawn()
	GameManager.unlock_changed.connect(_on_unlock)
	_on_unlock(GameManager.highest_unlocked_building_index)
	var restored := GameManager.pending_city_restoration
	GameManager.pending_city_restoration = -1
	if restored >= 0:
		_celebrate(restored)


func _setup_player_spawn() -> void:
	var target := GameManager.highest_unlocked_building_index
	var next_door := _doors[target]
	var plaza_x := next_door.position.x + 2.1
	if target > 0:
		plaza_x = (next_door.position.x + _doors[target - 1].position.x) * 0.5
	var player := $Player as PlayerController
	player.position = Vector3(plaza_x, 0.2, 6.65)
	player.hub_fall_respawn = player.position
	player.rotation.y = atan2(plaza_x - next_door.position.x, player.position.z - next_door.position.z) * 0.35
	var camera := player.get_node("Camera3D") as Camera3D
	camera.rotation.x = 0.046


func _refit_hub_prompt() -> void:
	if not is_instance_valid(prompt_panel):
		return
	var w: float = get_viewport().get_visible_rect().size.x
	var half := clampf(w * 0.26, 260.0, 420.0)
	prompt_panel.offset_left = -half
	prompt_panel.offset_right = half
	if is_instance_valid(top_hint_panel):
		var top_half := clampf(w * 0.34, 300.0, 500.0)
		top_hint_panel.offset_left = -top_half
		top_hint_panel.offset_right = top_half


func set_hub_building_hover(building_index: int) -> void:
	if building_index == _hover_building_index:
		return
	for c in buildings_root.get_children():
		if c is BuildingEntrance:
			(c as BuildingEntrance).set_hover_highlight(false)
	_hover_building_index = building_index
	if building_index < 0:
		return
	for c in buildings_root.get_children():
		if c is BuildingEntrance and (c as BuildingEntrance).building_index == building_index:
			(c as BuildingEntrance).set_hover_highlight(true)


func _build_street_kit() -> void:
	hub_decor.add_child(SQUARE.instantiate())
	_spawn_trees_scattered()
	# One welcoming lamp at the hall and three lights along each subsequent block.
	_add_route_lamp(_doors[0].position.x - 1.75)
	for i in range(1, _doors.size()):
		var from_x := _doors[i - 1].position.x
		var to_x := _doors[i].position.x
		for j in LAMPS_PER_BLOCK:
			var fraction := (j + 0.6) / LAMPS_PER_BLOCK
			_add_route_lamp(lerpf(from_x, to_x, fraction))


func _add_route_lamp(x: float) -> void:
	var lamp := LANTERN.instantiate() as RouteLantern
	lamp.scale = Vector3.ONE * 0.68
	lamp.position = Vector3(x, 0.09, -0.46)
	hub_decor.add_child(lamp)
	_route.append(lamp)


func _celebrate(index: int) -> void:
	_doors[index].celebrate_restoration()
	var sequence := create_tween()
	sequence.tween_interval(0.58)
	sequence.tween_callback(PrototypeAudio.play_level_cleared)
	if index >= _doors.size() - 1:
		return
	for j in LAMPS_PER_BLOCK:
		var lamp := _route[1 + index * LAMPS_PER_BLOCK + j]
		lamp.set_power(0.0)
		sequence.tween_interval(0.28)
		sequence.tween_callback(lamp.ignite)


func _build_map_boundaries() -> void:
	if get_node_or_null("MapBounds") != null:
		return
	var bounds := Node3D.new()
	bounds.name = "MapBounds"
	add_child(bounds)
	var half := MAP_BOUND_HALF
	var h := MAP_WALL_HEIGHT
	var thick := 0.6
	var span := half * 2.0 + thick
	_add_boundary_wall(bounds, Vector3(0.0, h * 0.5, -half), Vector3(span, h, thick))
	_add_boundary_wall(bounds, Vector3(0.0, h * 0.5, half), Vector3(span, h, thick))
	_add_boundary_wall(bounds, Vector3(-half, h * 0.5, 0.0), Vector3(thick, h, span))
	_add_boundary_wall(bounds, Vector3(half, h * 0.5, 0.0), Vector3(thick, h, span))


func _add_boundary_wall(parent: Node, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.position = pos
	body.add_child(col)
	parent.add_child(body)


func _spawn_trees_scattered() -> void:
	var spots := [
		Vector3(-22, 0, 8), Vector3(20, 0, 10), Vector3(-14, 0, 18),
		Vector3(16, 0, -18), Vector3(-26, 0, -12), Vector3(24, 0, -8),
		Vector3(-22, 0, -11), Vector3(-12, 0, -15), Vector3(1, 0, -12),
		Vector3(20, 0, -12), Vector3(-29, 0, 1), Vector3(22, 0, 3),
	]
	for p in spots:
		_add_low_poly_tree(p)


func _add_low_poly_tree(base: Vector3) -> void:
	var root := Node3D.new()
	root.position = base
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base.x * 17.0 + base.z * 31.0)
	var yaw := rng.randf_range(0.0, 360.0)
	root.rotation_degrees.y = yaw
	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.height = 1.15
	cm.top_radius = 0.11
	cm.bottom_radius = 0.17
	cm.radial_segments = 6
	trunk.mesh = cm
	trunk.position = Vector3(0, 0.58, 0)
	trunk.material_override = VisualTheme.trunk_bark()
	root.add_child(trunk)
	for layer in range(3):
		var foliage := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		var s := 1.0 - layer * 0.22
		cone.height = 0.95 * s
		cone.top_radius = 0.02
		cone.bottom_radius = 0.82 * s
		cone.radial_segments = 7
		foliage.mesh = cone
		foliage.position = Vector3(0, 1.35 + layer * 0.55, 0)
		var leaf := VisualTheme.foliage_lowpoly().duplicate() as StandardMaterial3D
		leaf.albedo_color = Color(0.92 + layer * 0.02, 1.0, 0.94 + layer * 0.02)
		leaf.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		foliage.material_override = leaf
		root.add_child(foliage)
	hub_decor.add_child(root)


func _on_unlock(highest: int) -> void:
	for door in _doors:
		door.refresh_lock(highest)
	for i in _route.size():
		var powered := i == 0 or GameManager.is_building_cleared(floori((i - 1) / float(LAMPS_PER_BLOCK)))
		_route[i].set_power(1.0 if powered else 0.0)
	var destination := "City restored" if GameManager.all_buildings_cleared() else "Next: " + _doors[highest].difficulty_name
	top_hint_label.text = "%d/%d restored   ·   %s   ·   E: Enter   ·   Esc: Pause" % [
			GameManager.buildings_cleared_count(), _doors.size(), destination]
	_refresh_prompt()


func building_entrance_overlap(which: BuildingEntrance, inside: bool) -> void:
	if inside:
		if not _entrance_stack.has(which):
			_entrance_stack.append(which)
	else:
		_entrance_stack.erase(which)
	_refresh_prompt()


func _active_entrance() -> BuildingEntrance:
	if _entrance_stack.is_empty():
		return null
	return _entrance_stack[_entrance_stack.size() - 1] as BuildingEntrance


func _refresh_prompt() -> void:
	var e := _active_entrance()
	if e == null:
		prompt_panel.visible = false
		return
	prompt_panel.visible = true
	if e.can_enter():
		interaction_prompt.text = "Press E — Enter %s" % e.get_display_name()
	else:
		interaction_prompt.text = "Locked — clear the previous building first."


func hub_try_interact() -> bool:
	var e := _active_entrance()
	if e == null or not e.can_enter():
		return false
	if e.has_method(&"play_entry_pulse"):
		e.play_entry_pulse()
	interaction_prompt.text = "Entering…"
	prompt_panel.visible = true
	GameManager.start_level(e.get_start_level_payload())
	return true


func player_can_pause() -> bool:
	return true


func resume_from_pause() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
