extends Control
## Pause overlay (ESC): Resume, Back to City, Quit. Uses `GameManager` for pause state.

var _button_tweens: Dictionary = {}
var _was_visible: bool = false

@onready var _panel: PanelContainer = $Center/Panel


func _ready() -> void:
	_wire_button_motion()
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_pause_panel)
	_refit_pause_panel()


func _refit_pause_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var w: float = get_viewport().get_visible_rect().size.x
	_panel.custom_minimum_size.x = clampf(w * 0.36, 380.0, 540.0)


func _process(_delta: float) -> void:
	if visible and not _was_visible:
		_fade_in()
	_was_visible = visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		_on_resume_pressed()
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()


func _on_resume_pressed() -> void:
	GameManager.resume_game()
	var root := get_tree().current_scene
	if root and root.has_method(&"resume_from_pause"):
		root.resume_from_pause()


func _on_return_city_pressed() -> void:
	get_tree().paused = false
	await GameManager.return_to_city()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _fade_in() -> void:
	var panel := get_node_or_null("Center/Panel") as Control
	if panel == null:
		return
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.98
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.16)
	tween.parallel().tween_property(panel, "scale", Vector2.ONE, 0.16)


func _wire_button_motion() -> void:
	for b in find_children("*", "Button", true, false):
		var button := b as Button
		if button == null:
			continue
		button.mouse_entered.connect(_animate_button.bind(button, 1.025))
		button.mouse_exited.connect(_animate_button.bind(button, 1.0))
		button.button_down.connect(_animate_button.bind(button, 0.985))
		button.button_up.connect(_animate_button.bind(button, 1.025 if button.is_hovered() else 1.0))


func _animate_button(button: Button, target_scale: float) -> void:
	button.pivot_offset = button.size * 0.5
	if _button_tweens.has(button) and is_instance_valid(_button_tweens[button]):
		(_button_tweens[button] as Tween).kill()
	var tween := create_tween()
	_button_tweens[button] = tween
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", Vector2.ONE * target_scale, 0.1)
