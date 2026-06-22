extends Node
## Procedural SFX + file-based ambient music (`res://audio/music/`).

const MIX_RATE := 22050

enum MusicTrack { NONE, MENU, CITY, BOARD, GAME_OVER }

const MUSIC_PATHS := {
	MusicTrack.MENU: "res://audio/music/menu_ambient.wav",
	MusicTrack.CITY: "res://audio/music/city_ambient.wav",
	MusicTrack.BOARD: "res://audio/music/board_ambient.wav",
	MusicTrack.GAME_OVER: "res://audio/music/game_over_ambient.wav",
}

var _players: Array[AudioStreamPlayer] = []
var _pp: int = 0

var _stream_click: AudioStreamWAV
var _stream_mine: AudioStreamWAV
var _stream_reveal: AudioStreamWAV
var _stream_win: AudioStreamWAV
var _stream_flag_place: AudioStreamWAV
var _stream_flag_remove: AudioStreamWAV
var _stream_enter_building: AudioStreamWAV
var _stream_level_cleared: AudioStreamWAV

var _music_player: AudioStreamPlayer
var _music_streams: Dictionary = {}
var _music_base_db: Dictionary = {}
var _current_track: MusicTrack = MusicTrack.NONE
var _music_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stream_click = _make_tone_stream(880.0, 0.045, 0.35)
	_stream_mine = _make_tone_stream(120.0, 0.22, 0.55)
	_stream_reveal = _make_tone_stream(520.0, 0.06, 0.22)
	_stream_win = _make_chime_stream()
	_stream_flag_place = _make_tone_stream(420.0, 0.05, 0.28)
	_stream_flag_remove = _make_tone_stream(280.0, 0.055, 0.22)
	_stream_enter_building = _make_tone_stream(660.0, 0.12, 0.32)
	_stream_level_cleared = _make_chime_stream()
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)
	_load_music_files()
	_setup_music_player()
	if is_instance_valid(GameSettings):
		GameSettings.settings_changed.connect(_on_settings_changed)
	call_deferred("_begin_music")


func _load_music_files() -> void:
	_music_base_db[MusicTrack.MENU] = -2.0
	_music_base_db[MusicTrack.CITY] = -3.0
	_music_base_db[MusicTrack.BOARD] = -5.0
	_music_base_db[MusicTrack.GAME_OVER] = -4.0
	for track in MUSIC_PATHS.keys():
		var path: String = MUSIC_PATHS[track]
		var loaded := load(path)
		if loaded is AudioStreamWAV:
			_music_streams[track] = loaded
		else:
			push_error("PrototypeAudio: failed to load music: %s" % path)


func _begin_music() -> void:
	set_music_track(MusicTrack.MENU, true)


func apply_music_volume() -> void:
	if not is_instance_valid(_music_player) or _current_track == MusicTrack.NONE:
		return
	var linear := 1.0
	if is_instance_valid(GameSettings):
		linear = GameSettings.music_linear
	var base_db: float = float(_music_base_db.get(_current_track, -6.0))
	if linear <= 0.001:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = base_db + linear_to_db(linear)


func _on_settings_changed() -> void:
	apply_music_volume()
	if _current_track != MusicTrack.NONE and is_instance_valid(_music_player):
		if not _music_player.playing and _music_player.stream != null:
			_music_player.play()


func _setup_music_player() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = &"Master"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)


func _on_music_finished() -> void:
	if _current_track == MusicTrack.NONE or not is_instance_valid(_music_player):
		return
	if _music_player.stream != null:
		_music_player.play()


func is_music_playing() -> bool:
	return is_instance_valid(_music_player) and _music_player.playing


func restart_music() -> void:
	if _current_track == MusicTrack.NONE:
		set_music_track(MusicTrack.MENU, true)
	else:
		set_music_track(_current_track, true)


func set_music_for_scene_path(path: String) -> void:
	match path:
		"res://scenes/Main.tscn":
			set_music_track(MusicTrack.MENU)
		"res://scenes/CityHub.tscn":
			set_music_track(MusicTrack.CITY)
		"res://scenes/BoardScene.tscn":
			set_music_track(MusicTrack.BOARD)
		"res://scenes/GameOverMenu.tscn":
			set_music_track(MusicTrack.GAME_OVER)
		_:
			pass


func set_music_track(track: MusicTrack, force: bool = false) -> void:
	if not force and track == _current_track:
		return
	if not is_instance_valid(_music_player):
		return
	_current_track = track
	if track == MusicTrack.NONE:
		_fade_music_out()
		return
	var stream: AudioStream = _music_streams.get(track)
	if stream == null:
		push_warning("PrototypeAudio: no music file for track %d" % int(track))
		return
	_crossfade_to_stream(stream)


func _crossfade_to_stream(stream: AudioStream) -> void:
	if is_instance_valid(_music_tween):
		_music_tween.kill()
	if not _music_player.playing:
		_music_player.stream = stream
		apply_music_volume()
		_music_player.play()
		return
	var fade_db: float = _music_player.volume_db
	_music_tween = create_tween()
	_music_tween.set_trans(Tween.TRANS_SINE)
	_music_tween.set_ease(Tween.EASE_IN_OUT)
	_music_tween.tween_property(_music_player, "volume_db", fade_db - 14.0, 0.35)
	_music_tween.tween_callback(func() -> void:
		_music_player.stream = stream
		_music_player.play()
		apply_music_volume()
	)


func _fade_music_out() -> void:
	if not is_instance_valid(_music_player):
		return
	if is_instance_valid(_music_tween):
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music_player, "volume_db", -42.0, 0.8)
	_music_tween.tween_callback(func() -> void:
		_music_player.stop()
	)


func play_ui_click() -> void:
	_play_stream(_stream_click, -6.0)


func play_mine_hit() -> void:
	_play_stream(_stream_mine, -2.0)


func play_reveal_chime() -> void:
	_play_stream(_stream_reveal, -10.0)


func play_building_win() -> void:
	play_level_cleared()


func play_level_cleared() -> void:
	_play_stream(_stream_level_cleared, -5.0)


func play_flag_place() -> void:
	_play_stream(_stream_flag_place, -8.0)


func play_flag_remove() -> void:
	_play_stream(_stream_flag_remove, -9.0)


func play_enter_building() -> void:
	_play_stream(_stream_enter_building, -7.0)


func _play_stream(stream: AudioStream, vol_db: float) -> void:
	if _players.is_empty() or stream == null:
		return
	var p := _players[_pp] as AudioStreamPlayer
	_pp = (_pp + 1) % _players.size()
	p.stream = stream
	p.volume_db = vol_db
	p.play()


static func _put_i16_le(buf: PackedByteArray, offset: int, sample: int) -> void:
	var v := clampi(sample, -32768, 32767)
	buf.encode_u8(offset, v & 0xFF)
	buf.encode_u8(offset + 1, (v >> 8) & 0xFF)


static func _make_tone_stream(freq_hz: float, duration_sec: float, gain: float) -> AudioStreamWAV:
	var n_samples := maxi(1, int(MIX_RATE * duration_sec))
	var buf := PackedByteArray()
	buf.resize(n_samples * 2)
	for i in range(n_samples):
		var t := float(i) / float(MIX_RATE)
		var s := sin(TAU * freq_hz * t) * gain
		_put_i16_le(buf, i * 2, int(round(s * 32767.0)))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = MIX_RATE
	st.stereo = false
	st.data = buf
	return st


static func _make_chime_stream() -> AudioStreamWAV:
	var dur := 0.28
	var n_samples := int(MIX_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n_samples * 2)
	for i in range(n_samples):
		var t := float(i) / float(MIX_RATE)
		var e := exp(-t * 5.0)
		var s := (sin(TAU * 523.25 * t) * 0.55 + sin(TAU * 659.25 * t) * 0.45) * e * 0.4
		_put_i16_le(buf, i * 2, int(round(s * 32767.0)))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = MIX_RATE
	st.stereo = false
	st.data = buf
	return st
