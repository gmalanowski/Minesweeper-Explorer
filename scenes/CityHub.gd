extends Node3D
## City plaza, four building entrances, interaction prompts and pause handling.

@onready var buildings_root: Node3D = $Buildings
@onready var prompt_panel: PanelContainer = $CanvasLayerHints/CenterBottom/PromptPanel
@onready var interaction_prompt: Label = $CanvasLayerHints/CenterBottom/PromptPanel/PromptMargin/InteractionPrompt
@onready var top_hint_panel: PanelContainer = $CanvasLayerHints/TopCenter/TopHintPanel
@onready var top_hint_label: Label = $CanvasLayerHints/TopCenter/TopHintPanel/Margin/TopHintLabel
@onready var floor_mesh: MeshInstance3D = $Floor/MeshInstance3D
@onready var world_environment: WorldEnvironment = $WorldEnvironment

const MAP_BOUND_HALF := 38.0
const MAP_WALL_HEIGHT := 5.0
const HUB_SPAWN := Vector3(0.0, 0.2, 15.0)
const HUB_LOOK_PITCH := -0.07

var _paving_material := ShaderMaterial.new()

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
		sun.light_energy = 1.48
		sun.light_color = Color(1, 0.94, 0.82)
		sun.light_indirect_energy = 0.26
		sun.light_specular = 0.48
		sun.shadow_enabled = true
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 110.0
		sun.shadow_opacity = 0.78
		sun.light_angular_distance = 0.55
	var fill := get_node_or_null("FillLight") as OmniLight3D
	if fill:
		fill.light_energy = 0.62
		fill.light_color = Color(0.78, 0.88, 1, 1)
	_build_street_kit()
	_build_map_boundaries()
	_setup_player_spawn()
	_style_hub_hint()
	GameManager.unlock_changed.connect(_on_unlock)
	_on_unlock(GameManager.highest_unlocked_building_index)


func _setup_player_spawn() -> void:
	var pl := $Player as CharacterBody3D
	if pl == null:
		return
	pl.global_position = HUB_SPAWN
	pl.rotation = Vector3.ZERO
	var cam := pl.get_node_or_null("Camera3D") as Camera3D
	if cam:
		cam.rotation.x = HUB_LOOK_PITCH


func _style_hub_hint() -> void:
	if is_instance_valid(top_hint_label):
		top_hint_label.text = "City hub — E: Enter building · Esc: Pause"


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
	if not is_instance_valid(hub_decor):
		return
	while hub_decor.get_child_count() > 0:
		var c: Node = hub_decor.get_child(0)
		hub_decor.remove_child(c)
		c.free()
	_paving_material.shader = preload("res://scenes/plaza_paving.gdshader")
	_add_road_strip(Vector3(0, 0.022, 0), Vector2(7, 56), 0.0)
	_add_road_strip(Vector3(0, 0.017, -5), Vector2(56, 7), 0.0)
	_add_sidewalk_pair()
	_add_road_markings()
	_add_building_plaza()
	_add_center_fountain()
	_spawn_props_along_road()
	_spawn_trees_scattered()
	_spawn_grass_tufts()
	_add_plaza_bollards()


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


func _add_road_strip(center: Vector3, size_xz: Vector2, y_rot_deg: float) -> void:
	var road := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size_xz.x, 0.08, size_xz.y)
	road.mesh = bm
	road.material_override = VisualTheme.with_smooth_filter(VisualTheme.asphalt())
	road.position = center
	road.rotation_degrees = Vector3(0, y_rot_deg, 0)
	hub_decor.add_child(road)


func _add_sidewalk_pair() -> void:
	var w := 1.2
	var len := 58.0
	var off := 4.6
	for side in [-1.0, 1.0]:
		var sw := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, 0.1, len)
		sw.mesh = bm
		sw.material_override = _paving_material
		sw.position = Vector3(side * off, 0.03, -5)
		hub_decor.add_child(sw)


func _add_road_markings() -> void:
	var mark := VisualTheme.hub_road_marking()
	for z in range(-24, 24, 4):
		var dash := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.02, 2.2)
		dash.mesh = bm
		dash.material_override = mark
		dash.position = Vector3(0, 0.05, float(z))
		hub_decor.add_child(dash)
	for side in [-1.0, 1.0]:
		for i in range(5):
			var stripe := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.55, 0.02, 0.16)
			stripe.mesh = bm
			stripe.material_override = mark
			stripe.position = Vector3(side * 2.1, 0.048, -8.4 + i * 0.42)
			hub_decor.add_child(stripe)


func _add_building_plaza() -> void:
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(58, 0.06, 10)
	slab.mesh = bm
	slab.material_override = _paving_material
	slab.position = Vector3(0, 0.04, -5)
	hub_decor.add_child(slab)
	for x in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.22, 0.1, 10.2)
		curb.mesh = cm
		curb.material_override = VisualTheme.lamp_metal().duplicate()
		curb.position = Vector3(x, 0.06, -5)
		hub_decor.add_child(curb)


func _add_center_fountain() -> void:
	var root := Node3D.new()
	root.position = Vector3(0, 0, 1.5)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.height = 0.28
	base_mesh.top_radius = 1.45
	base_mesh.bottom_radius = 1.65
	base_mesh.radial_segments = 16
	base.mesh = base_mesh
	base.position = Vector3(0, 0.14, 0)
	base.material_override = VisualTheme.hub_plaza_stone()
	var bowl := MeshInstance3D.new()
	var bowl_mesh := CylinderMesh.new()
	bowl_mesh.height = 0.18
	bowl_mesh.top_radius = 1.05
	bowl_mesh.bottom_radius = 1.2
	bowl_mesh.radial_segments = 16
	bowl.mesh = bowl_mesh
	bowl.position = Vector3(0, 0.34, 0)
	bowl.material_override = VisualTheme.hub_fountain_water()
	var spout := MeshInstance3D.new()
	var spout_mesh := CylinderMesh.new()
	spout_mesh.height = 0.55
	spout_mesh.top_radius = 0.08
	spout_mesh.bottom_radius = 0.14
	spout_mesh.radial_segments = 8
	spout.mesh = spout_mesh
	spout.position = Vector3(0, 0.58, 0)
	spout.material_override = VisualTheme.lamp_metal()
	root.add_child(base)
	root.add_child(bowl)
	root.add_child(spout)
	hub_decor.add_child(root)


func _spawn_grass_tufts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 44291
	var mat := VisualTheme.hub_grass_tuft()
	for _i in range(42):
		var x := rng.randf_range(-34.0, 34.0)
		var z := rng.randf_range(-30.0, 34.0)
		if absf(x) < 5.2 and z > -30.0:
			continue
		var tuft := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		var scale := rng.randf_range(0.35, 0.72)
		cone.height = 0.22 * scale
		cone.top_radius = 0.01
		cone.bottom_radius = 0.24 * scale
		cone.radial_segments = 5
		tuft.mesh = cone
		tuft.material_override = mat
		tuft.position = Vector3(x, 0.08, z)
		tuft.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		hub_decor.add_child(tuft)


func _spawn_props_along_road() -> void:
	var lamp_z := [-18.0, -9.0, 12.0, 28.0]
	for z in lamp_z:
		_add_lamp(Vector3(-3.2, 0, z))
		_add_lamp(Vector3(3.2, 0, z))
	for x in [-18.0, 0.0, 18.0]:
		_add_bench_marker(Vector3(x, 0, 2.5))


func _add_lamp(base: Vector3) -> void:
	var root := Node3D.new()
	root.position = base + Vector3(0, 0.05, 0)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.height = 2.6
	pm.top_radius = 0.06
	pm.bottom_radius = 0.08
	pm.radial_segments = 8
	pole.mesh = pm
	pole.position = Vector3(0, 1.3, 0)
	pole.material_override = VisualTheme.lamp_metal()
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.9, 0.06, 0.06)
	arm.mesh = am
	arm.position = Vector3(0.42, 2.42, 0)
	arm.material_override = VisualTheme.lamp_metal()
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 10
	bulb.mesh = sm
	bulb.position = Vector3(0.82, 2.42, 0)
	bulb.material_override = VisualTheme.lamp_glass()
	root.add_child(pole)
	root.add_child(arm)
	root.add_child(bulb)
	hub_decor.add_child(root)


func _add_bench_marker(pos: Vector3) -> void:
	var seat := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 0.12, 0.45)
	seat.mesh = bm
	seat.material_override = VisualTheme.board_frame_wood().duplicate()
	seat.position = pos + Vector3(0, 0.12, 0)
	hub_decor.add_child(seat)


func _add_plaza_bollards() -> void:
	## Small metal cylinders — cheap silhouettes for screenshots (no new assets).
	var spots := [
		Vector3(-18, 0, 6), Vector3(18, 0, 6), Vector3(-18, 0, -16), Vector3(18, 0, -16),
		Vector3(0, 0, -14), Vector3(-10, 0, 12), Vector3(10, 0, 12),
	]
	for p in spots:
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.height = 0.52
		cm.top_radius = 0.13
		cm.bottom_radius = 0.15
		cm.radial_segments = 8
		m.mesh = cm
		m.position = p + Vector3(0, 0.26, 0)
		m.material_override = VisualTheme.lamp_metal().duplicate()
		hub_decor.add_child(m)


func _spawn_trees_scattered() -> void:
	var spots := [
		Vector3(-22, 0, 8), Vector3(20, 0, 10), Vector3(-14, 0, 18),
		Vector3(16, 0, -18), Vector3(-26, 0, -12), Vector3(24, 0, -8),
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
	for c in buildings_root.get_children():
		if c is BuildingEntrance:
			(c as BuildingEntrance).refresh_lock(highest)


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
