extends CanvasLayer
## Full-screen fade + optional flash overlay (Godot 4.2). Autoload before `GameManager`.

var _fade: ColorRect
var _flash: ColorRect
var _busy: bool = false


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade = _make_full_rect(Color(0.02, 0.02, 0.04, 1.0))
	_fade.modulate = Color(1, 1, 1, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_flash = _make_full_rect(Color(1.0, 0.92, 0.82, 1.0))
	_flash.modulate = Color(1, 1, 1, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)


func _make_full_rect(col: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	rect.grow_horizontal = Control.GROW_DIRECTION_BOTH
	rect.grow_vertical = Control.GROW_DIRECTION_BOTH
	rect.color = col
	return rect


func change_scene_to_file(path: String) -> void:
	if not is_inside_tree():
		return
	if _busy:
		return
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(_fade, "modulate:a", 1.0, 0.32)
	await tw.finished
	if not is_inside_tree():
		_busy = false
		return
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_warning("ScreenFade: failed to load %s (%s)" % [path, str(err)])
	_fade.modulate.a = 1.0
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw2.tween_property(_fade, "modulate:a", 0.0, 0.38)
	await tw2.finished
	if is_instance_valid(_fade):
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


func flash_color(col: Color, peak_alpha: float, hold_sec: float, fade_sec: float) -> void:
	if not is_instance_valid(_flash):
		return
	_flash.color = col
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(_flash, "modulate:a", peak_alpha, 0.04)
	if hold_sec > 0.0:
		tw.tween_interval(hold_sec)
	tw.tween_property(_flash, "modulate:a", 0.0, fade_sec)
	await tw.finished
