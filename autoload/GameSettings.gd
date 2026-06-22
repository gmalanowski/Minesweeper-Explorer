extends Node
## Display + audio options. Persisted in `user://explorer_settings.cfg`.

signal settings_changed

const CFG_PATH := "user://explorer_settings.cfg"

const RESOLUTION_PRESETS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]

var fullscreen: bool = false
var window_width: int = 1280
var window_height: int = 720

var master_linear: float = 1.0
var sfx_linear: float = 1.0
var music_linear: float = 0.7


func _ready() -> void:
	load_settings()
	apply_all()


func apply_all() -> void:
	apply_display()
	apply_audio()


func apply_display() -> void:
	if fullscreen:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, true)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
		var sz := _clamp_resolution(window_width, window_height)
		window_width = sz.x
		window_height = sz.y
		DisplayServer.window_set_size(sz)
		call_deferred("_center_windowed")
	settings_changed.emit()


func sync_from_display() -> void:
	var mode := DisplayServer.window_get_mode()
	fullscreen = (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if not fullscreen:
		var sz := DisplayServer.window_get_size()
		if sz.x > 0 and sz.y > 0:
			window_width = sz.x
			window_height = sz.y


func _center_windowed() -> void:
	if fullscreen:
		return
	var sz := DisplayServer.window_get_size()
	var screen_idx := DisplayServer.window_get_current_screen()
	var screen_pos := DisplayServer.screen_get_position(screen_idx)
	var screen_sz := DisplayServer.screen_get_size(screen_idx)
	var center := screen_pos + screen_sz / 2
	DisplayServer.window_set_position(center - sz / 2)


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	apply_display()
	save_settings()


func set_windowed_resolution(w: int, h: int) -> void:
	var sz := _clamp_resolution(w, h)
	window_width = sz.x
	window_height = sz.y
	if not fullscreen:
		DisplayServer.window_set_size(sz)
		call_deferred("_center_windowed")
	save_settings()
	settings_changed.emit()


func resolution_preset_index() -> int:
	var target := Vector2i(window_width, window_height)
	var best_idx := 0
	var best_dist := 1_000_000
	for i in RESOLUTION_PRESETS.size():
		var p: Vector2i = RESOLUTION_PRESETS[i]
		var d: int = absi(p.x - target.x) + absi(p.y - target.y)
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func apply_audio() -> void:
	_set_bus_volume_linear(&"Master", master_linear)
	_set_bus_volume_linear(&"SFX", sfx_linear)
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.apply_music_volume()


func set_master_linear(v: float) -> void:
	master_linear = clampf(v, 0.0, 1.0)
	_set_bus_volume_linear(&"Master", master_linear)
	save_settings()
	settings_changed.emit()


func set_sfx_linear(v: float) -> void:
	sfx_linear = clampf(v, 0.0, 1.0)
	_set_bus_volume_linear(&"SFX", sfx_linear)
	save_settings()
	settings_changed.emit()


func set_music_linear(v: float) -> void:
	music_linear = clampf(v, 0.0, 1.0)
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.apply_music_volume()
	save_settings()
	settings_changed.emit()


func _set_bus_volume_linear(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		push_warning("GameSettings: audio bus not found: %s" % bus_name)
		return
	var v := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v < 0.0001)
	if v < 0.0001:
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_volume_db(idx, linear_to_db(v))


func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(CFG_PATH) != OK:
		return
	fullscreen = bool(c.get_value("display", "fullscreen", false))
	window_width = int(c.get_value("display", "width", 1280))
	window_height = int(c.get_value("display", "height", 720))
	master_linear = float(c.get_value("audio", "master", 1.0))
	sfx_linear = float(c.get_value("audio", "sfx", 1.0))
	music_linear = float(c.get_value("audio", "music", 0.7))
	var sz := _clamp_resolution(window_width, window_height)
	window_width = sz.x
	window_height = sz.y


func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("display", "fullscreen", fullscreen)
	c.set_value("display", "width", window_width)
	c.set_value("display", "height", window_height)
	c.set_value("audio", "master", master_linear)
	c.set_value("audio", "sfx", sfx_linear)
	c.set_value("audio", "music", music_linear)
	c.save(CFG_PATH)


func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)


func get_window_size() -> Vector2i:
	return DisplayServer.window_get_size()


func _clamp_resolution(w: int, h: int) -> Vector2i:
	var screen_idx := DisplayServer.window_get_current_screen()
	var screen_sz := DisplayServer.screen_get_size(screen_idx)
	var cw := clampi(w, 640, maxi(640, screen_sz.x))
	var ch := clampi(h, 480, maxi(480, screen_sz.y))
	return Vector2i(cw, ch)
