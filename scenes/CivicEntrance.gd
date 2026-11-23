extends BuildingEntrance

@onready var _glazing: ShaderMaterial = $Windows.material_override
@onready var _entry_light: StandardMaterial3D = $EntranceLight.material_override


var _original_color: Dictionary[StandardMaterial3D, Color] = {}


func _ensure_visual_identity() -> void:
	_door_glow = $EntranceLight
	_pick.set_collision_layer_value(1, true)
	var copies: Dictionary[StandardMaterial3D, StandardMaterial3D] = {}
	for node in find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var original := part.material_override as StandardMaterial3D
		if original == null or part == _door_glow:
			continue
		if not copies.has(original):
			var local := original.duplicate() as StandardMaterial3D
			copies[original] = local
			_original_color[local] = original.albedo_color
		part.material_override = copies[original]
	set_process(false)


func _ensure_label_stack() -> void:
	super()
	_name_label.position = Vector3(0, 1.96, 2.07)
	_name_label.font_size = 54
	_name_label.pixel_size = 0.0044
	_name_label.modulate = Color("#f0dfb4")
	_difficulty_label.position = Vector3(0, 1.73, 2.07)
	_difficulty_label.font_size = 34
	_difficulty_label.pixel_size = 0.0040
	_difficulty_label.modulate = Color("#c6dcd7")
	_status_label.position = Vector3(0, 1.15, 1.73)
	_status_label.font_size = 32
	_status_label.pixel_size = 0.0037
	for label: Label3D in [_name_label, _difficulty_label, _status_label]:
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.outline_size = 2


func refresh_lock(highest_unlocked: int) -> void:
	var open := building_index <= highest_unlocked
	var cleared := GameManager.is_building_cleared(building_index)
	_glazing.set_shader_parameter(&"occupied", 0.58 if open else 0.0)
	_set_restoration(1.0 if cleared else 0.0)
	_entry_light.albedo_color = Color("#e4bb73") if open else Color("#55666a")
	_entry_light.emission_enabled = open
	_name_label.text = difficulty_name.to_upper()
	_difficulty_label.text = "%s   ·   %d × %d   ·   %d mines" % [
		VisualTheme.hub_difficulty_short(building_index), grid_width, grid_height, mine_count]
	_status_label.text = "Press E to enter" if open else "Locked"
	if cleared:
		_status_label.text = "Restored · E to replay"
	_status_label.modulate = Color("#f4e2af") if open else Color("#bdc6c8")
	_apply_hover_rim()


func _set_restoration(amount: float) -> void:
	_glazing.set_shader_parameter(&"restored", amount)
	for material in _original_color:
		var paint := _original_color[material]
		var gray := paint.get_luminance() * 0.73
		var weathered := paint.lerp(Color(gray, gray, gray, paint.a), 0.74)
		material.albedo_color = weathered.lerp(paint, amount)


func celebrate_restoration() -> void:
	_set_restoration(0.0)
	var lights := create_tween().set_trans(Tween.TRANS_SINE)
	lights.tween_interval(0.48)
	lights.tween_method(_set_restoration, 0.0, 1.0, 0.85)


func _apply_hover_rim() -> void:
	_entry_light.emission_energy_multiplier = 1.8 if _hover_highlight and can_enter() else 0.6
