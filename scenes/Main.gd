extends Control
## Main menu: Play / Options / Quit, cinematic layout, skyline decor scales with window width.

var _pulse_t: float = 0.0
var _twinkle_lights: Array[ColorRect] = []
var _stars: Array[ColorRect] = []
var _star_phases: PackedFloat32Array = PackedFloat32Array()

const TITLE_GROUP := "CanvasLayerUI/MenuStack/TitleGroup"
const STAR_COUNT := 72

@onready var _options_layer: CanvasLayer = $CanvasLayerOptions
@onready var _options_menu: Control = $CanvasLayerOptions/OptionsMenu
@onready var _menu_stack: VBoxContainer = $CanvasLayerUI/MenuStack
@onready var _menu_dock: PanelContainer = $CanvasLayerUI/MenuStack/MenuDock
@onready var _moon_glow: ColorRect = $MoonGlow
@onready var _title_divider: HBoxContainer = $CanvasLayerUI/MenuStack/TitleGroup/TitleDivider


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var saved := GameManager.has_checkpoint()
	%BtnPlay.text = "CONTINUE CAMPAIGN" if saved else "SINGLE PLAYER"
	%BtnNew.visible = saved
	_build_background_silhouette()
	_build_sky_stars()
	_refit_main_layout()
	_fade_in_menu()
	if is_instance_valid(_options_menu) and _options_menu.has_signal(&"back_requested"):
		_options_menu.back_requested.connect(_on_options_closed)
	if is_instance_valid(_options_layer):
		_options_layer.hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_build_sky_stars()
		_refit_main_layout()


func _refit_main_layout() -> void:
	var vw: float = get_viewport().get_visible_rect().size.x
	var vh: float = get_viewport().get_visible_rect().size.y
	var s := clampf(minf(vw / 1280.0, vh / 720.0), 0.72, 1.18)
	if is_instance_valid(_menu_stack):
		_menu_stack.add_theme_constant_override(&"separation", int(round(24.0 + 6.0 * s)))
	var title := get_node_or_null("%s/TitleLabel" % TITLE_GROUP) as Label
	var explorer := get_node_or_null("%s/ExplorerLabel" % TITLE_GROUP) as Label
	var sub := get_node_or_null("%s/SubLabel" % TITLE_GROUP) as Label
	if title:
		title.add_theme_font_size_override(&"font_size", int(round(64.0 * s)))
	if explorer:
		explorer.add_theme_font_size_override(&"font_size", int(round(48.0 * s)))
	if sub:
		sub.add_theme_font_size_override(&"font_size", int(round(20.0 * s)))
	if is_instance_valid(_menu_dock):
		var w := clampf(420.0 + 120.0 * s, 440.0, 580.0)
		_menu_dock.custom_minimum_size = Vector2(w, 0)
	if is_instance_valid(_title_divider):
		var line_w := int(round(72.0 + 28.0 * s))
		for n in ["LineLeft", "LineRight"]:
			var line := _title_divider.get_node_or_null(n) as ColorRect
			if line:
				line.custom_minimum_size.x = line_w
	_center_menu_stack(vh)
	call_deferred(&"_center_menu_stack", vh)


func _center_menu_stack(vh: float) -> void:
	if not is_instance_valid(_menu_stack):
		return
	var sz := _menu_stack.get_combined_minimum_size()
	var half_w := sz.x * 0.5
	var half_h := sz.y * 0.5
	var nudge := vh * 0.04
	_menu_stack.set_anchors_preset(Control.PRESET_CENTER)
	_menu_stack.offset_left = -half_w
	_menu_stack.offset_right = half_w
	_menu_stack.offset_top = -half_h - nudge
	_menu_stack.offset_bottom = _menu_stack.offset_top + sz.y


func _process(delta: float) -> void:
	_pulse_t += delta
	var explorer := get_node_or_null("%s/ExplorerLabel" % TITLE_GROUP) as Label
	if explorer:
		var a := 0.9 + 0.1 * sin(_pulse_t * 1.55)
		explorer.modulate = Color(1.0, 0.72, 0.16, a)
	if is_instance_valid(_moon_glow):
		_moon_glow.color.a = 0.055 + 0.02 * sin(_pulse_t * 0.65)
	_animate_twinkle_lights()
	_animate_stars()
	if is_instance_valid(_title_divider):
		var gem := _title_divider.get_node_or_null("Gem") as ColorRect
		if gem:
			gem.modulate.a = 0.72 + 0.28 * sin(_pulse_t * 2.1)


func _animate_twinkle_lights() -> void:
	for i in _twinkle_lights.size():
		var lit := _twinkle_lights[i]
		if not is_instance_valid(lit):
			continue
		var phase: float = float(lit.get_meta(&"twinkle_phase", 0.0))
		var base_a: float = float(lit.get_meta(&"twinkle_base", 0.45))
		var c := lit.color
		c.a = base_a + 0.22 * sin(_pulse_t * 2.3 + phase)
		lit.color = c


func _animate_stars() -> void:
	for i in _stars.size():
		var star := _stars[i]
		if not is_instance_valid(star):
			continue
		var phase := _star_phases[i] if i < _star_phases.size() else 0.0
		var base_a: float = float(star.get_meta(&"base_alpha", 0.35))
		var c := star.color
		c.a = base_a + 0.18 * sin(_pulse_t * 1.4 + phase)
		star.color = c


func _on_play_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if GameManager.has_checkpoint():
		await GameManager.resume_campaign()
	else:
		await _start_new_campaign()


func _start_new_campaign() -> void:
	if GameManager.start_new_campaign():
		await GameManager.return_to_city()
	else:
		$SaveError.popup_centered()



func _on_local_pressed() -> void:
	PrototypeAudio.play_ui_click()
	await ScreenFade.change_scene_to_file("res://scenes/duel/Tournament.tscn")


func _on_options_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if is_instance_valid(_options_layer) and is_instance_valid(_options_menu):
		_options_layer.show()
		_options_menu.visible = true
		if _options_menu.has_method(&"refresh_from_settings"):
			_options_menu.refresh_from_settings()


func _on_options_closed() -> void:
	if is_instance_valid(_options_menu):
		_options_menu.visible = false
	if is_instance_valid(_options_layer):
		_options_layer.hide()


func _on_quit_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	get_tree().quit()


func _fade_in_menu() -> void:
	var stack := _menu_stack
	if stack == null:
		return
	stack.modulate.a = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(stack, "modulate:a", 1.0, 0.45)


func _build_sky_stars() -> void:
	var old := get_node_or_null("StarField")
	if old:
		old.queue_free()
	_stars.clear()
	_star_phases.clear()
	var layer := Control.new()
	layer.name = "StarField"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	var sky := get_node_or_null("SkyGlow")
	var insert_idx := sky.get_index() + 1 if sky else 1
	move_child(layer, insert_idx)

	var vw: float = maxf(get_viewport().get_visible_rect().size.x, 640.0)
	var vh: float = maxf(get_viewport().get_visible_rect().size.y, 360.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273
	for i in STAR_COUNT:
		var star := ColorRect.new()
		var big := rng.randf() > 0.82
		var sz := 2.0 if big else 1.0
		star.custom_minimum_size = Vector2(sz, sz)
		star.size = Vector2(sz, sz)
		star.position = Vector2(rng.randf() * vw, rng.randf() * vh * 0.52)
		var base_a := rng.randf_range(0.18, 0.52)
		var warmth := rng.randf()
		star.color = Color(1.0, 0.94 + warmth * 0.05, 0.86 + warmth * 0.1, base_a)
		star.set_meta(&"base_alpha", base_a)
		layer.add_child(star)
		_stars.append(star)
		_star_phases.append(rng.randf() * TAU)


func _build_background_silhouette() -> void:
	var base := get_node_or_null("ColorRect") as ColorRect
	if base == null:
		return
	var old := get_node_or_null("BackgroundDecor")
	if old:
		old.queue_free()
	_twinkle_lights.clear()
	var decor := Control.new()
	decor.name = "BackgroundDecor"
	decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	decor.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(decor)
	move_child(decor, base.get_index() + 1)

	var vw: float = maxf(get_viewport().get_visible_rect().size.x, 640.0)
	var sx := vw / 1280.0

	var skyline_color := Color(0.03, 0.045, 0.075, 0.88)
	var glow_color := Color(1.0, 0.64, 0.16, 0.5)
	var xs := [24, 86, 152, 236, 330, 430, 920, 1010, 1092, 1180, 1260]
	var heights := [170, 238, 202, 146, 224, 164, 210, 260, 185, 232, 176]
	var phase := 0.0
	for i in range(xs.size()):
		var x: float = float(xs[i]) * sx
		var tower := ColorRect.new()
		tower.color = skyline_color
		tower.anchor_top = 1.0
		tower.anchor_bottom = 1.0
		tower.offset_left = x
		tower.offset_right = x + 54.0 * sx
		tower.offset_top = -heights[i] * clampf(sx, 0.85, 1.15)
		tower.offset_bottom = 0
		decor.add_child(tower)
		for w in range(3):
			var lit := ColorRect.new()
			var base_a := 0.32 + float(w % 2) * 0.14
			lit.color = Color(glow_color.r, glow_color.g, glow_color.b, base_a)
			lit.anchor_top = 1.0
			lit.anchor_bottom = 1.0
			lit.offset_left = x + 10.0 * sx + w * 15.0 * sx
			lit.offset_right = lit.offset_left + 5.0 * sx
			lit.offset_top = tower.offset_top + 28.0 + (w % 2) * 36.0
			lit.offset_bottom = lit.offset_top + 12.0
			lit.set_meta(&"twinkle_phase", phase)
			lit.set_meta(&"twinkle_base", base_a)
			phase += 1.17
			decor.add_child(lit)
			_twinkle_lights.append(lit)

	var reflection := ColorRect.new()
	reflection.color = Color(0.04, 0.08, 0.14, 0.35)
	reflection.anchor_top = 1.0
	reflection.anchor_bottom = 1.0
	reflection.offset_top = -28.0
	reflection.offset_bottom = 0.0
	reflection.offset_left = 0.0
	reflection.offset_right = 0.0
	decor.add_child(reflection)
