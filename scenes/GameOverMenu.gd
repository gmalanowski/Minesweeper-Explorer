extends Control
## Post-board results: game over, level cleared, or full run victory.

@onready var _panel: PanelContainer = $Center/Panel
@onready var _color_rect: ColorRect = $ColorRect
@onready var _title_frame: PanelContainer = $Center/Panel/Margin/VBox/TitleFrame
@onready var _badge_label: Label = %BadgeLabel

var _button_tweens: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	var screen: GameManager.ResultsScreen = GameManager.last_results_screen
	var accent := _accent_for_screen(screen)
	_apply_visual_style(accent, screen)
	_fill_copy(screen)
	_fill_stats(screen)
	_configure_buttons(screen)
	_wire_button_motion()
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_panel)
	_refit_panel()
	_animate_in()


func _refit_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var w: float = get_viewport().get_visible_rect().size.x
	_panel.custom_minimum_size.x = clampf(w * 0.38, 420.0, 600.0)


func _stat_line(label: String, value: String) -> String:
	return "%s:  %s" % [label, value]


func _fill_copy(screen: GameManager.ResultsScreen) -> void:
	match screen:
		GameManager.ResultsScreen.LEVEL_COMPLETE:
			_badge_label.text = "OK"
			%LblTitle.text = "Level Cleared"
			%LblSubtitle.text = "You cleared this building. Continue when you are ready."
		GameManager.ResultsScreen.RUN_VICTORY:
			_badge_label.text = "WIN"
			%LblTitle.text = "Victory"
			%LblSubtitle.text = "You cleared every building in the city."
		_:
			_badge_label.text = "!"
			%LblTitle.text = "Game Over"
			var reason := GameManager.last_run_summary_reason.strip_edges()
			if reason != "":
				%LblSubtitle.text = reason
			elif GameManager.lives <= 0:
				%LblSubtitle.text = "No lives remaining."
			else:
				%LblSubtitle.text = "A mine was triggered."
	%LblSubtitle.visible = true


func _fill_stats(screen: GameManager.ResultsScreen) -> void:
	var t := GameManager.last_summary_display_time
	var m := int(t) / 60
	var s := int(t) % 60
	var time_str := "%02d:%02d" % [m, s]

	%LblGameScore.visible = screen != GameManager.ResultsScreen.RUN_VICTORY

	match screen:
		GameManager.ResultsScreen.LEVEL_COMPLETE:
			%LblTime.text = _stat_line("Time", time_str)
			%LblScore.text = _stat_line("Building", GameManager.last_summary_building_name)
			%LblFlagsHints.text = _stat_line("Lives", str(GameManager.lives))
			%LblProgress.text = _stat_line("Flags left", str(GameManager.last_summary_flags_remaining))
			%LblExtra.text = _stat_line("Hints left", str(GameManager.last_summary_hints_left))
			%LblGameScore.text = _stat_line("Score", str(GameManager.score))
			%LblFlagsHints.visible = true
			%LblProgress.visible = true
			%LblExtra.visible = true
		GameManager.ResultsScreen.RUN_VICTORY:
			%LblTime.text = _stat_line("Total time", time_str)
			%LblScore.text = _stat_line(
				"Buildings cleared",
				"%d / %d" % [GameManager.buildings_cleared_count(), GameManager.BUILDING_COUNT]
			)
			%LblFlagsHints.text = _stat_line("Score", str(GameManager.score))
			%LblFlagsHints.visible = true
			%LblProgress.visible = false
			%LblExtra.visible = false
		_:
			%LblTime.text = _stat_line("Time", time_str)
			%LblScore.text = _stat_line("Building", GameManager.last_summary_building_name)
			%LblFlagsHints.text = _stat_line("Lives", str(GameManager.lives))
			%LblProgress.text = _stat_line("Flags left", str(GameManager.last_summary_flags_remaining))
			%LblExtra.text = _stat_line("Hints left", str(GameManager.last_summary_hints_left))
			%LblGameScore.text = _stat_line("Score", str(GameManager.score))
			%LblFlagsHints.visible = true
			%LblProgress.visible = true
			%LblExtra.visible = true


func _configure_buttons(screen: GameManager.ResultsScreen) -> void:
	var can_restart := not GameManager.last_level_start_data.is_empty()
	%RestartBtn.visible = true
	%RestartBtn.disabled = not can_restart and screen != GameManager.ResultsScreen.LEVEL_COMPLETE
	%RestartBtn.text = "Next Level" if screen == GameManager.ResultsScreen.LEVEL_COMPLETE else "Retry"

	if screen == GameManager.ResultsScreen.RUN_VICTORY:
		%RestartBtn.disabled = false
		%RestartBtn.text = "Visit restored city"

	%ReturnCityBtn.visible = true
	%ReturnCityBtn.text = "Main Menu" if screen == GameManager.ResultsScreen.RUN_VICTORY else "Back to City"

	%QuitBtn.text = "Quit Game" if screen == GameManager.ResultsScreen.RUN_VICTORY else "Quit to Menu"


func _apply_visual_style(accent: Color, screen: GameManager.ResultsScreen) -> void:
	_color_rect.color = Color(0.01, 0.012, 0.016, 0.88)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.015, 0.017, 0.02, 0.92)
	panel_style.border_width_left = 2
	panel_style.border_width_top = 2
	panel_style.border_width_right = 2
	panel_style.border_width_bottom = 2
	panel_style.border_color = accent
	panel_style.corner_radius_top_left = 10
	panel_style.corner_radius_top_right = 10
	panel_style.corner_radius_bottom_right = 10
	panel_style.corner_radius_bottom_left = 10
	panel_style.shadow_color = accent.darkened(0.65)
	panel_style.shadow_size = 14
	_panel.add_theme_stylebox_override("panel", panel_style)

	var title_style := StyleBoxFlat.new()
	title_style.bg_color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.88)
	title_style.border_width_left = 1
	title_style.border_width_top = 1
	title_style.border_width_right = 1
	title_style.border_width_bottom = 1
	title_style.border_color = accent.lightened(0.18)
	title_style.corner_radius_top_left = 8
	title_style.corner_radius_top_right = 8
	title_style.corner_radius_bottom_right = 8
	title_style.corner_radius_bottom_left = 8
	_title_frame.add_theme_stylebox_override("panel", title_style)

	%LblTitle.add_theme_color_override("font_color", Color.WHITE)
	%LblTitle.add_theme_color_override("font_outline_color", accent.darkened(0.72))
	%LblTitle.add_theme_constant_override("outline_size", 5)
	_badge_label.add_theme_color_override("font_color", accent.lightened(0.2))
	_badge_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	%LblSubtitle.add_theme_color_override("font_color", Color(0.9, 0.92, 0.96))

	_style_button(%RestartBtn, accent, screen == GameManager.ResultsScreen.LEVEL_COMPLETE)
	_style_button(%ReturnCityBtn, Color(0.22, 0.24, 0.28), false)
	_style_button(%QuitBtn, Color(0.22, 0.24, 0.28), false)


func _animate_in() -> void:
	_color_rect.modulate.a = 0.0
	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.92
	_panel.pivot_offset = _panel.size * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_color_rect, "modulate:a", 1.0, 0.24)
	tween.parallel().tween_property(_panel, "modulate:a", 1.0, 0.28)
	tween.parallel().tween_property(_panel, "scale", Vector2.ONE, 0.32)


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


func _style_button(button: Button, color: Color, primary: bool) -> void:
	var normal := _button_style(color, 0.9 if primary else 0.72)
	var hover := _button_style(color.lightened(0.12), 0.95)
	var pressed := _button_style(color.darkened(0.16), 0.95)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", _button_style(Color(0.12, 0.12, 0.13), 0.45))
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.55, 0.58))


func _button_style(color: Color, alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, alpha)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = color.lightened(0.26)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	return style


func _accent_for_screen(screen: GameManager.ResultsScreen) -> Color:
	match screen:
		GameManager.ResultsScreen.LEVEL_COMPLETE:
			return Color(0.14, 0.78, 0.22)
		GameManager.ResultsScreen.RUN_VICTORY:
			return Color(1.0, 0.72, 0.16)
		_:
			return Color(0.92, 0.12, 0.1)


func _on_return_city_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if GameManager.last_results_screen == GameManager.ResultsScreen.RUN_VICTORY:
		await GameManager.go_to_main_menu()
	else:
		await GameManager.return_to_city()


func _on_restart_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if GameManager.last_results_screen == GameManager.ResultsScreen.RUN_VICTORY:
		await GameManager.return_to_city()
	elif GameManager.last_results_screen == GameManager.ResultsScreen.LEVEL_COMPLETE:
		await GameManager.start_next_level()
	else:
		await GameManager.restart_current_level()


func _on_quit_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if GameManager.last_results_screen == GameManager.ResultsScreen.RUN_VICTORY:
		get_tree().quit()
	else:
		await GameManager.go_to_main_menu()
