extends Control
## Functional options: display, resolution (windowed), audio buses. See `GameSettings`.

signal back_requested

@onready var _chk_fullscreen: CheckButton = $Dim/Center/Panel/Margin/VBox/RowFullscreen/ChkFullscreen
@onready var _opt_resolution: OptionButton = $Dim/Center/Panel/Margin/VBox/RowResolution/OptResolution
@onready var _lbl_res_hint: Label = $Dim/Center/Panel/Margin/VBox/LblResHint
@onready var _slider_master: HSlider = $Dim/Center/Panel/Margin/VBox/RowMaster/SliderMaster
@onready var _slider_sfx: HSlider = $Dim/Center/Panel/Margin/VBox/RowSfx/SliderSfx
@onready var _slider_music: HSlider = $Dim/Center/Panel/Margin/VBox/RowMusic/SliderMusic
@onready var _lbl_master: Label = $Dim/Center/Panel/Margin/VBox/RowMaster/LblMaster
@onready var _lbl_sfx: Label = $Dim/Center/Panel/Margin/VBox/RowSfx/LblSfx
@onready var _lbl_music: Label = $Dim/Center/Panel/Margin/VBox/RowMusic/LblMusic
@onready var _lbl_music_note: Label = $Dim/Center/Panel/Margin/VBox/LblMusicNote
@onready var _btn_back: Button = $Dim/Center/Panel/Margin/VBox/BtnBack
@onready var _panel: PanelContainer = $Dim/Center/Panel


func _ready() -> void:
	_opt_resolution.clear()
	for i in GameSettings.RESOLUTION_PRESETS.size():
		var p: Vector2i = GameSettings.RESOLUTION_PRESETS[i]
		_opt_resolution.add_item("%d × %d" % [p.x, p.y], i)
	_chk_fullscreen.toggled.connect(_on_fullscreen_toggled)
	_opt_resolution.item_selected.connect(_on_resolution_selected)
	_slider_master.value_changed.connect(_on_master_changed)
	_slider_sfx.value_changed.connect(_on_sfx_changed)
	_slider_music.value_changed.connect(_on_music_changed)
	_btn_back.pressed.connect(_on_back_pressed)
	_lbl_music_note.text = "Music volume controls the ambient soundtrack."
	if is_instance_valid(GameSettings):
		GameSettings.settings_changed.connect(_on_settings_changed)
	refresh_from_settings()
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_options_panel)
	_refit_options_panel()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		refresh_from_settings()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		_on_back_pressed()
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()


func _refit_options_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var w: float = get_viewport().get_visible_rect().size.x
	_panel.custom_minimum_size.x = clampf(w * 0.42, 480.0, 640.0)


func refresh_from_settings() -> void:
	if not is_instance_valid(GameSettings):
		return
	GameSettings.sync_from_display()
	_chk_fullscreen.set_block_signals(true)
	_chk_fullscreen.button_pressed = GameSettings.fullscreen
	_chk_fullscreen.text = "On" if GameSettings.fullscreen else "Off"
	_chk_fullscreen.set_block_signals(false)
	_opt_resolution.select(GameSettings.resolution_preset_index())
	_slider_master.set_block_signals(true)
	_slider_master.value = GameSettings.master_linear
	_slider_master.set_block_signals(false)
	_slider_sfx.set_block_signals(true)
	_slider_sfx.value = GameSettings.sfx_linear
	_slider_sfx.set_block_signals(false)
	_slider_music.set_block_signals(true)
	_slider_music.value = GameSettings.music_linear
	_slider_music.set_block_signals(false)
	_update_volume_labels()
	_update_res_hint()
	_update_controls_state()


func _update_controls_state() -> void:
	var fs := GameSettings.fullscreen
	_opt_resolution.disabled = fs


func _update_volume_labels() -> void:
	_lbl_master.text = "Master volume — %d%%" % int(round(_slider_master.value * 100.0))
	_lbl_sfx.text = "SFX volume — %d%%" % int(round(_slider_sfx.value * 100.0))
	_lbl_music.text = "Music volume — %d%%" % int(round(_slider_music.value * 100.0))


func _update_res_hint() -> void:
	if GameSettings.fullscreen:
		var sz := DisplayServer.window_get_size()
		_lbl_res_hint.text = (
			"Fullscreen active (%d × %d). Resolution below applies when you turn it off."
			% [sz.x, sz.y]
		)
	else:
		_lbl_res_hint.text = "Current: %d × %d" % [GameSettings.window_width, GameSettings.window_height]


func _on_settings_changed() -> void:
	if visible:
		refresh_from_settings()


func _on_fullscreen_toggled(pressed: bool) -> void:
	_chk_fullscreen.text = "On" if pressed else "Off"
	GameSettings.set_fullscreen(pressed)
	_update_controls_state()
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()


func _on_resolution_selected(index: int) -> void:
	if index < 0 or index >= GameSettings.RESOLUTION_PRESETS.size():
		return
	var p: Vector2i = GameSettings.RESOLUTION_PRESETS[index]
	GameSettings.set_windowed_resolution(p.x, p.y)
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()


func _on_master_changed(v: float) -> void:
	GameSettings.set_master_linear(v)
	_update_volume_labels()


func _on_sfx_changed(v: float) -> void:
	GameSettings.set_sfx_linear(v)
	_update_volume_labels()
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()


func _on_music_changed(v: float) -> void:
	GameSettings.set_music_linear(v)
	_update_volume_labels()
	if is_instance_valid(PrototypeAudio) and not PrototypeAudio.is_music_playing():
		PrototypeAudio.restart_music()


func _on_back_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	back_requested.emit()
