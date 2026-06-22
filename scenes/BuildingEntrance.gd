class_name BuildingEntrance
extends Node3D
## Hub building: cube, interactable pick collider, Area3D trigger, 3D labels, and level data for `GameManager.start_level()`.

@export var building_index: int = 0
@export var grid_width: int = 8
@export var grid_height: int = 8
@export var mine_count: int = 10
@export var difficulty_name: String = "Easy"
@export var hints_per_level: int = 2

@onready var _trigger: Area3D = $EntranceArea
@onready var _name_label: Label3D = $NameLabel
@onready var _pick: StaticBody3D = $Pick
@onready var _mesh: MeshInstance3D = $Pick/MeshInstance3D

## Optional decor meshes (present on `CityHub.tscn` instances).
var _roof: MeshInstance3D = null
var _accent: MeshInstance3D = null
var _difficulty_label: Label3D = null
var _status_label: Label3D = null
var _sign_board: MeshInstance3D = null
var _sign_trim: MeshInstance3D = null
var _door_glow: MeshInstance3D = null
var _identity_nodes: Array[MeshInstance3D] = []
var _window_mats: Array[StandardMaterial3D] = []
var _window_phases: PackedFloat32Array = PackedFloat32Array()

var _hover_highlight: bool = false
var _player_inside: bool = false


func _ready() -> void:
	_roof = get_node_or_null("RoofMesh") as MeshInstance3D
	_accent = get_node_or_null("AccentMesh") as MeshInstance3D
	_ensure_label_stack()
	_ensure_visual_identity()
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	_pick.set_meta(&"building_index", building_index)
	_pick.add_to_group(&"hub_building_pick")
	refresh_lock(GameManager.highest_unlocked_building_index)


func _process(_delta: float) -> void:
	if _window_mats.is_empty():
		return
	var open := can_enter()
	var t := Time.get_ticks_msec() * 0.001
	for i in _window_mats.size():
		var mat := _window_mats[i]
		if not is_instance_valid(mat):
			continue
		var phase := _window_phases[i] if i < _window_phases.size() else 0.0
		var pulse := 0.55 + 0.45 * sin(t * 1.8 + phase)
		if open:
			mat.emission_energy_multiplier = 0.42 + 0.58 * pulse
		else:
			mat.emission_energy_multiplier = 0.04 + 0.03 * pulse


func refresh_lock(highest_unlocked: int) -> void:
	var open := building_index <= highest_unlocked
	var accent_color := VisualTheme.accent_for_building_index(building_index)

	var wall := VisualTheme.building_wall_base().duplicate() as StandardMaterial3D
	wall.albedo_color = VisualTheme.building_facade_albedo_tint(building_index)
	if open:
		wall.albedo_color = wall.albedo_color.lerp(accent_color.lightened(0.55), 0.22)
	else:
		wall.albedo_color = wall.albedo_color.lerp(Color(0.36, 0.38, 0.4), 0.58)
	_mesh.material_override = wall

	var roof := VisualTheme.building_roof().duplicate() as StandardMaterial3D
	if open:
		roof.albedo_color = roof.albedo_color.lerp(accent_color.darkened(0.18), 0.32)
	else:
		roof.albedo_color = roof.albedo_color.darkened(0.28)
	if is_instance_valid(_roof):
		_roof.material_override = roof

	var band := VisualTheme.building_accent_mat(building_index).duplicate() as StandardMaterial3D
	if not open:
		band.albedo_color = band.albedo_color.darkened(0.45)
		band.emission_energy_multiplier = 0.05
	if is_instance_valid(_accent):
		_accent.material_override = band

	if is_instance_valid(_sign_board):
		_sign_board.material_override = _make_panel_material(accent_color, open)
	if is_instance_valid(_sign_trim):
		_sign_trim.material_override = _make_accent_material(accent_color, open, 0.75)
	if is_instance_valid(_door_glow):
		_door_glow.material_override = _make_accent_material(accent_color, open, 1.35)
	for node in _identity_nodes:
		if is_instance_valid(node):
			if str(node.name).begins_with("IdentityDecorWindow"):
				continue
			node.material_override = _make_identity_material(accent_color, open)

	_name_label.text = difficulty_name.to_upper()
	_name_label.modulate = Color.WHITE if open else Color(0.85, 0.85, 0.88)
	_name_label.outline_modulate = Color(0, 0, 0, 0.84)
	_name_label.outline_size = 10
	_name_label.pixel_size = 0.019

	if is_instance_valid(_difficulty_label):
		_difficulty_label.text = "%s: %dx%d / %d mines" % [
			VisualTheme.hub_difficulty_short(building_index),
			grid_width,
			grid_height,
			mine_count,
		]
		_difficulty_label.modulate = accent_color.lightened(0.25) if open else Color(0.62, 0.62, 0.66)
		_difficulty_label.outline_modulate = Color(0, 0, 0, 0.9)
		_difficulty_label.outline_size = 8
		_difficulty_label.pixel_size = 0.0145

	if is_instance_valid(_status_label):
		_status_label.text = "Press E to enter" if open else "Locked"
		_status_label.modulate = Color(0.9, 1.0, 0.92) if open else Color(0.86, 0.78, 0.72)
		_status_label.outline_modulate = Color(0, 0, 0, 0.9)
		_status_label.outline_size = 7
		_status_label.pixel_size = 0.0125
		_apply_hover_rim()
	_refresh_window_lights(open)


func _refresh_window_lights(open: bool) -> void:
	if _window_mats.is_empty():
		return
	var accent := VisualTheme.accent_for_building_index(building_index)
	var idx := 0
	for row in range(2):
		for col in range(3):
			if idx >= _window_mats.size():
				return
			var lit := open and ((row + col + building_index) % 2 == 0)
			var mat := VisualTheme.hub_window_glass(accent, lit)
			_window_mats[idx] = mat
			var node := get_node_or_null("IdentityDecorWindow%d%d" % [row, col]) as MeshInstance3D
			if node:
				node.material_override = mat
			idx += 1


func can_enter() -> bool:
	return GameManager.is_building_enterable(building_index)


func set_hover_highlight(enabled: bool) -> void:
	_hover_highlight = enabled
	_apply_hover_rim()


func get_display_name() -> String:
	return difficulty_name


func _ensure_label_stack() -> void:
	_name_label.position = Vector3(0, 4.78, 1.86)
	_name_label.billboard = 1
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_difficulty_label = get_node_or_null("DifficultyLabel") as Label3D
	if _difficulty_label == null:
		_difficulty_label = Label3D.new()
		_difficulty_label.name = "DifficultyLabel"
		add_child(_difficulty_label)
	_difficulty_label.position = Vector3(0, 4.36, 1.86)
	_difficulty_label.billboard = 1
	_difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_status_label = get_node_or_null("StatusLabel") as Label3D
	if _status_label == null:
		_status_label = Label3D.new()
		_status_label.name = "StatusLabel"
		add_child(_status_label)
	_status_label.position = Vector3(0, 0.95, 1.72)
	_status_label.billboard = 1
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _ensure_visual_identity() -> void:
	_sign_board = _get_or_make_mesh("SignBoard", Vector3(3.95, 1.05, 0.08), Vector3(0, 4.54, 1.71))
	_sign_trim = _get_or_make_mesh("SignTrim", Vector3(4.18, 1.22, 0.06), Vector3(0, 4.54, 1.68))
	_door_glow = _get_or_make_mesh("DoorGlow", Vector3(1.3, 1.2, 0.08), Vector3(0, 0.92, 1.73))

	for child in get_children():
		if str(child.name).begins_with("IdentityDecor"):
			child.queue_free()
	_identity_nodes.clear()

	_add_front_windows()
	match building_index:
		0:
			_add_identity_box("IdentityDecorClockBase", Vector3(0.9, 0.9, 0.08), Vector3(0, 3.28, 1.72))
			_add_identity_box("IdentityDecorClockHands", Vector3(0.12, 0.58, 0.1), Vector3(0, 3.28, 1.78))
		1:
			_add_identity_box("IdentityDecorOfficeAntenna", Vector3(0.12, 0.95, 0.12), Vector3(0.8, 4.72, 0.0))
			_add_identity_box("IdentityDecorOfficeCanopy", Vector3(2.3, 0.18, 0.65), Vector3(0, 1.42, 1.76))
		2:
			_add_identity_box("IdentityDecorCrateL", Vector3(0.7, 0.7, 0.7), Vector3(-1.45, 0.38, 1.86))
			_add_identity_box("IdentityDecorCrateR", Vector3(0.62, 0.62, 0.62), Vector3(1.45, 0.34, 1.86))
			_add_identity_box("IdentityDecorBayDoor", Vector3(1.9, 1.7, 0.1), Vector3(0, 1.16, 1.78))
		3:
			_add_identity_box("IdentityDecorDome", Vector3(2.25, 0.6, 2.25), Vector3(0, 4.56, 0))
			_add_identity_box("IdentityDecorColumnL", Vector3(0.22, 2.0, 0.22), Vector3(-1.24, 1.32, 1.8))
			_add_identity_box("IdentityDecorColumnR", Vector3(0.22, 2.0, 0.22), Vector3(1.24, 1.32, 1.8))


func _add_front_windows() -> void:
	_window_mats.clear()
	_window_phases.clear()
	var accent := VisualTheme.accent_for_building_index(building_index)
	var open := can_enter()
	for row in range(2):
		for col in range(3):
			var x := -0.9 + col * 0.9
			var y := 2.35 + row * 0.62
			var node := _get_or_make_mesh("IdentityDecorWindow%d%d" % [row, col], Vector3(0.48, 0.3, 0.08), Vector3(x, y, 1.72))
			var lit := open and ((row + col + building_index) % 2 == 0)
			var mat := VisualTheme.hub_window_glass(accent, lit)
			node.material_override = mat
			_identity_nodes.append(node)
			_window_mats.append(mat)
			_window_phases.append(float(row * 1.7 + col * 2.3 + building_index))


func _add_identity_box(node_name: String, size: Vector3, position: Vector3) -> void:
	var node := _get_or_make_mesh(node_name, size, position)
	_identity_nodes.append(node)


func _get_or_make_mesh(node_name: String, size: Vector3, position: Vector3) -> MeshInstance3D:
	var node := get_node_or_null(node_name) as MeshInstance3D
	if node == null:
		node = MeshInstance3D.new()
		node.name = node_name
		add_child(node)
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = position
	return node


func _make_panel_material(accent_color: Color, open: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.022, 0.026, 0.88) if open else Color(0.04, 0.04, 0.045, 0.74)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.72
	mat.metallic = 0.18
	mat.emission_enabled = open
	mat.emission = accent_color * 0.16
	mat.emission_energy_multiplier = 0.45
	return mat


func _make_accent_material(accent_color: Color, open: bool, energy: float) -> StandardMaterial3D:
	var color := accent_color if open else Color(0.35, 0.35, 0.38)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.78 if open else 0.36)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.48
	mat.metallic = 0.28
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy if open else 0.05
	return mat


func _make_identity_material(accent_color: Color, open: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var color := accent_color.lightened(0.18) if open else Color(0.25, 0.26, 0.28)
	mat.albedo_color = Color(color.r, color.g, color.b, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.55
	mat.metallic = 0.22
	mat.emission_enabled = open
	mat.emission = accent_color * 0.18
	mat.emission_energy_multiplier = 0.55
	return mat


func _apply_hover_rim() -> void:
	var mat := _mesh.material_override as StandardMaterial3D
	if mat == null:
		return
	if _hover_highlight and can_enter():
		mat.next_pass = VisualTheme.interaction_outline_rim()
	else:
		mat.next_pass = null


## Dictionary keys match `GameManager.start_level()` optional custom grid fields.
func get_start_level_payload() -> Dictionary:
	return {
		"building_index": building_index,
		"grid_width": grid_width,
		"grid_height": grid_height,
		"mine_count": mine_count,
		"difficulty_name": difficulty_name,
		"hints": hints_per_level,
	}


## Brief door glow before scene change (presentation polish).
func play_entry_pulse() -> void:
	if not is_inside_tree() or not is_instance_valid(_door_glow):
		return
	var mat_obj := _door_glow.material_override
	if mat_obj == null or not (mat_obj is StandardMaterial3D):
		return
	var sm := mat_obj as StandardMaterial3D
	var base_energy: float = sm.emission_energy_multiplier
	var peak_energy: float = maxf(base_energy * 2.4, 0.85)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(sm, "emission_energy_multiplier", peak_energy, 0.08).from(base_energy)
	tw.tween_property(sm, "emission_energy_multiplier", base_energy, 0.2)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group(&"player"):
		return
	if _player_inside:
		return
	_player_inside = true
	_notify_hub(true)


func _on_body_exited(body: Node) -> void:
	if not body.is_in_group(&"player"):
		return
	if not _player_inside:
		return
	_player_inside = false
	_notify_hub(false)


func _notify_hub(inside: bool) -> void:
	var root := get_tree().current_scene
	if root and root.has_method(&"building_entrance_overlap"):
		root.building_entrance_overlap(self, inside)
