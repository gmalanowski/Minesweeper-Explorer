extends Node3D
## Board scene: 3D tiles, input, HUD; core rules live in `BoardManager.gd`.

const TILE_SCENE := preload("res://scenes/Tile.tscn")
const CELL_SIZE := 0.36
const BOARD_CENTER := Vector3(0.0, 0.1, 0.0)
const PEDESTAL_TOP_Y := 0.08
const TILE_CENTER_Y := PEDESTAL_TOP_Y + 0.034

enum LevelUiState { PLAYING, PAUSED, WON, BLOCKED }

@export var board_camera_rotate_sensitivity: float = 0.008
@export var board_camera_zoom_step: float = 0.65
@export var board_camera_min_distance: float = 2.4
@export var board_camera_max_distance: float = 12.0
@export var board_camera_min_pitch: float = -1.22
@export var board_camera_max_pitch: float = -0.32

var _preset: Dictionary = {}
var _w: int = 8
var _h: int = 8
var _mine_total: int = 10
var _hints_left: int = 0
var _hints_total: int = 0

var _building_index: int = 0
var _cells: Array = []
var _rng := RandomNumberGenerator.new()
var _board: BoardManager

var _ui_state: LevelUiState = LevelUiState.PLAYING

var _reveal_dust: GPUParticles3D
var _board_camera_dragging: bool = false
var _board_camera_yaw: float = 0.0
var _board_camera_pitch: float = deg_to_rad(-48.0)
var _board_camera_distance: float = 6.0
var _board_camera_target := BOARD_CENTER

@onready var board_root: Node3D = $BoardRoot
@onready var _tutorial_ring: MeshInstance3D = $TutorialRing
@onready var player: CharacterBody3D = $Player
@onready var _camera: Camera3D = $Player/Camera3D
@onready var _normal_fov: float = _camera.fov
@onready var hud: Control = $CanvasLayerHUD/HUD
@onready var _room_floor_mesh: MeshInstance3D = $RoomFloor/MeshInstance3D
@onready var _room_shell: Node3D = $RoomShell
@onready var _board_frame: Node3D = $BoardFrame
@onready var _mine_explosion: GPUParticles3D = get_node_or_null("MineExplosion") as GPUParticles3D
@onready var _world_environment: WorldEnvironment = $WorldEnvironment
@onready var _mine_panel: Control = $CanvasLayerOverlay/OverlayRoot/MinePanel
@onready var _mine_continue_button: Button = $CanvasLayerOverlay/OverlayRoot/MinePanel/TopDock/Panel/Margin/VBox/ContinueBtn
@onready var _mine_top_dock: Control = $CanvasLayerOverlay/OverlayRoot/MinePanel/TopDock


func _ready() -> void:
	_rng.randomize()
	_building_index = GameManager.pending_building_index
	if not GameManager.pending_custom_level.is_empty():
		_preset = GameManager.pending_custom_level.duplicate()
		GameManager.pending_custom_level.clear()
	else:
		var tier := DifficultyPresets.tier_for_building_index(_building_index)
		_preset = DifficultyPresets.get_preset(tier)
	var bw := int(_preset.get("w", 8))
	var bh := int(_preset.get("h", 8))
	var tmines := int(_preset.get("mines", 10))
	var thints := int(_preset.get("hints", 0))
	_w = clampi(bw, 4, 48)
	_h = clampi(bh, 4, 48)
	var max_mines := _w * _h - 1
	_mine_total = clampi(tmines, 1, maxi(1, max_mines))
	_hints_left = clampi(thints, 0, 99)
	_hints_total = _hints_left
	GameManager.update_results_snapshot(_hints_left, _hints_total, _mine_total)
	_ui_state = LevelUiState.PLAYING
	if _building_index == 0 and not GameManager.tutorial_completed:
		_board = TutorialBoard.new()
	else:
		_board = BoardManager.new()
	_board.setup(_w, _h, _mine_total, _rng)
	_board.cell_changed.connect(_on_board_cell_changed)
	_board.board_refresh_requested.connect(_refresh_all_cells_visual)
	_board.level_solved.connect(_on_board_level_solved)
	_board.mine_detonated.connect(_on_mine_detonated)
	_board.many_safe_tiles_revealed.connect(_on_many_safe_tiles_revealed)
	_apply_board_visual_baseline()
	_spawn_board_shell()
	_rebuild_board_frame()
	if _board is TutorialBoard:
		var tutorial := _board as TutorialBoard
		tutorial.prompt_requested.connect(_show_tutorial_step)
		tutorial.begin_lesson()
	_refresh_all_cells_visual()
	_bind_hud()
	_bind_overlay_buttons()
	_setup_reveal_dust()
	_setup_board_camera()
	_refit_mine_panel()
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_mine_panel)
	GameManager.game_state_changed.connect(_on_game_manager_state_changed)


func _show_tutorial_step(step: TutorialBoard.Step, retry: bool) -> void:
	var clue := TutorialBoard.CORNER
	var instruction: String
	match step:
		TutorialBoard.Step.REVEAL_CORNER:
			instruction = "1/3   Open a tile\nLeft-click the covered corner inside the gold ring."
			if retry:
				instruction = "1/3   Open a tile\nUse the left mouse button on the ringed corner tile."
		TutorialBoard.Step.FLAG_MINE:
			instruction = "2/3   Read the 1\nOne neighbor is a mine. Right-click the only covered tile touching the ringed 1."
			if retry:
				instruction = "2/3   Read the 1\nDiagonals count too. Right-click the covered neighbor of the ringed 1."
		TutorialBoard.Step.FIND_SAFE:
			clue = TutorialBoard.EDGE_CLUE
			instruction = "3/3   Use the flag\nThe ringed 1 already touches a flag. Left-click either of its other covered neighbors."
			if retry:
				instruction = "3/3   Use the flag\nThe flag accounts for this 1. Left-click a covered neighbor without a flag."
		TutorialBoard.Step.FREE_PLAY:
			GameManager.tutorial_completed = true
			_tutorial_ring.hide()
			# The board moves under the pointer as the lesson zooms out.
			_ui_state = LevelUiState.BLOCKED
			var pan := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			pan.tween_method(_set_board_camera_target, _board_camera_target, BOARD_CENTER, 0.45)
			pan.tween_property(_camera, "fov", _normal_fov, 0.45)
			hud.set_tutorial_prompt("Lesson complete! Reveal the remaining safe tiles to clear Tutorial Hall.")
			await pan.finished
			_ui_state = LevelUiState.PLAYING
			await get_tree().create_timer(3.0, false).timeout
			hud.set_tutorial_prompt("")
			return
	var tile := _cells[clue.x][clue.y] as Tile
	_tutorial_ring.global_position = tile.global_position + Vector3.UP * 0.055
	_tutorial_ring.show()
	hud.set_tutorial_prompt(instruction)


func _on_game_manager_state_changed(state: GameManager.GameState) -> void:
	match state:
		GameManager.GameState.PAUSED:
			_board_camera_dragging = false
			if _ui_state != LevelUiState.WON:
				_ui_state = LevelUiState.PAUSED
		GameManager.GameState.BOARD:
			if _ui_state == LevelUiState.PAUSED:
				_ui_state = LevelUiState.PLAYING


func _bind_hud() -> void:
	if not is_instance_valid(hud):
		return
	if hud.has_method("bind_level"):
		hud.bind_level(self)
	if hud.has_method("set_flags_display"):
		hud.set_flags_display(_board.get_mine_total() - _board.get_flags_placed())
	if hud.has_method("set_hints"):
		hud.set_hints(_hints_left)
	GameManager.set_flags_remaining(_board.get_mine_total() - _board.get_flags_placed())


func _bind_overlay_buttons() -> void:
	if is_instance_valid(_mine_continue_button) and not _mine_continue_button.pressed.is_connected(_on_mine_continue_pressed):
		_mine_continue_button.pressed.connect(_on_mine_continue_pressed)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _ui_state == LevelUiState.PLAYING and _board.is_playing():
		GameManager.update_timer(delta)
		if is_instance_valid(hud) and hud.has_method("set_board_time"):
			hud.set_board_time(GameManager.timer)
		_update_board_camera_keyboard(delta)


func _input(event: InputEvent) -> void:
	if get_tree().paused or _ui_state != LevelUiState.PLAYING:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_MIDDLE:
				_board_camera_dragging = mb.pressed
				_mark_input_handled()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_board_camera(-board_camera_zoom_step)
					_mark_input_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_board_camera(board_camera_zoom_step)
					_mark_input_handled()
	elif event is InputEventMouseMotion and _board_camera_dragging:
		var motion := event as InputEventMouseMotion
		_rotate_board_camera(motion.relative)
		_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _ui_state == LevelUiState.PLAYING and _board.is_playing() and event.is_action_pressed(&"hint_request"):
		_try_use_hint()


func player_can_pause() -> bool:
	return _ui_state != LevelUiState.BLOCKED


func resume_from_pause() -> void:
	if _ui_state == LevelUiState.PAUSED:
		_ui_state = LevelUiState.PLAYING
	_board_camera_dragging = false
	var pl := $Player as PlayerController
	if pl and not pl.mouse_look_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setup_board_camera() -> void:
	var pl := player as PlayerController
	if pl:
		pl.move_speed = 0.0
		pl.jump_enabled = false
		pl.camera_bob_enabled = false
		pl.mouse_look_enabled = false
		pl.velocity = Vector3.ZERO
		pl.set_physics_process(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_board_camera_yaw = 0.0
	_board_camera_pitch = deg_to_rad(-48.0)
	var board_span := maxf(float(_w) * CELL_SIZE, float(_h) * CELL_SIZE)
	_board_camera_distance = clampf(
		board_span * 1.35,
		board_camera_min_distance,
		_board_camera_max_distance_effective()
	)
	if _tutorial_ring.visible:
		var corner_neighbor := _cells[TutorialBoard.MINE.x][TutorialBoard.MINE.y] as Tile
		_board_camera_target = Vector3(corner_neighbor.position.x, BOARD_CENTER.y, corner_neighbor.position.z)
		_board_camera_distance = board_camera_min_distance
		_board_camera_pitch = deg_to_rad(-59.0)
		_camera.fov = 38.0
	_apply_board_camera_transform()


func _board_camera_max_distance_effective() -> float:
	var room_half := _room_half_extent()
	var board_span := maxf(float(_w) * CELL_SIZE, float(_h) * CELL_SIZE)
	var by_room := room_half - 1.15
	var by_board := board_span * 1.38 + 2.1
	return clampf(
		minf(minf(by_room, by_board), board_camera_max_distance),
		board_camera_min_distance + 0.25,
		by_room
	)


func _clamp_board_camera_distance() -> void:
	_board_camera_distance = clampf(
		_board_camera_distance,
		board_camera_min_distance,
		_board_camera_max_distance_effective()
	)


func _rotate_board_camera(relative: Vector2) -> void:
	_board_camera_yaw -= relative.x * board_camera_rotate_sensitivity
	_board_camera_pitch = clampf(
		_board_camera_pitch - relative.y * board_camera_rotate_sensitivity,
		board_camera_min_pitch,
		board_camera_max_pitch
	)
	_apply_board_camera_transform()


func _zoom_board_camera(amount: float) -> void:
	_board_camera_distance += amount
	_clamp_board_camera_distance()
	_apply_board_camera_transform()


func _update_board_camera_keyboard(delta: float) -> void:
	var yaw_axis := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
	var pitch_axis := float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN))
	var zoom_axis := 0.0
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		zoom_axis += 1.0
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		zoom_axis -= 1.0
	if is_zero_approx(yaw_axis) and is_zero_approx(pitch_axis) and is_zero_approx(zoom_axis):
		return
	_board_camera_yaw += yaw_axis * delta * 1.35
	_board_camera_pitch = clampf(
		_board_camera_pitch - pitch_axis * delta * 1.05,
		board_camera_min_pitch,
		board_camera_max_pitch
	)
	_board_camera_distance -= zoom_axis * delta * 4.0
	_clamp_board_camera_distance()
	_apply_board_camera_transform()


func _set_board_camera_target(target: Vector3) -> void:
	_board_camera_target = target
	_apply_board_camera_transform()


func _apply_board_camera_transform() -> void:
	if not is_instance_valid(player) or not is_instance_valid(_camera):
		return
	_clamp_board_camera_distance()
	var horizontal_offset := Vector3(sin(_board_camera_yaw), 0.0, cos(_board_camera_yaw)) * _board_camera_distance
	var camera_height := clampf(tan(-_board_camera_pitch) * _board_camera_distance, 1.6, 4.15)
	player.global_position = _board_camera_target + horizontal_offset + Vector3(0.0, camera_height - _camera.position.y, 0.0)
	player.rotation = Vector3(0.0, _board_camera_yaw, 0.0)
	_camera.rotation = Vector3(_board_camera_pitch, 0.0, 0.0)
	var room_half := _room_half_extent() - 1.05
	var pos := player.global_position
	pos.x = clampf(pos.x, -room_half, room_half)
	pos.z = clampf(pos.z, -room_half, room_half)
	pos.y = clampf(pos.y, 1.25, 4.1)
	player.global_position = pos


func _mark_input_handled() -> void:
	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()


func _on_board_cell_changed(x: int, y: int) -> void:
	_refresh_cell_visual(x, y)


func _apply_board_visual_baseline() -> void:
	if _world_environment:
		_world_environment.environment = VisualTheme.make_board_environment(_building_index)
	if _room_floor_mesh:
		_room_floor_mesh.material_override = VisualTheme.board_room_floor(_building_index)
	_build_room_shell()
	_setup_board_lights()
	_configure_mine_explosion()


func _build_room_shell() -> void:
	if not is_instance_valid(_room_shell):
		return
	while _room_shell.get_child_count() > 0:
		var c: Node = _room_shell.get_child(0)
		_room_shell.remove_child(c)
		c.free()
	var room_half := _room_half_extent()
	const WALL_H := 4.85
	const WALL_T := 0.38
	var wall_mat := VisualTheme.board_room_wall(_building_index)
	var ceil_mat := VisualTheme.board_room_ceiling(_building_index)
	var strip_mat := VisualTheme.board_accent_strip(_building_index)
	var span := room_half * 2.0 + WALL_T * 2.0
	_add_room_slab(_room_shell, Vector3(0.0, WALL_H * 0.5, -room_half), Vector3(span, WALL_H, WALL_T), wall_mat)
	_add_room_slab(_room_shell, Vector3(0.0, WALL_H * 0.5, room_half), Vector3(span, WALL_H, WALL_T), wall_mat)
	_add_room_slab(_room_shell, Vector3(-room_half, WALL_H * 0.5, 0.0), Vector3(WALL_T, WALL_H, span), wall_mat)
	_add_room_slab(_room_shell, Vector3(room_half, WALL_H * 0.5, 0.0), Vector3(WALL_T, WALL_H, span), wall_mat)
	_add_room_slab(_room_shell, Vector3(0.0, WALL_H + 0.12, 0.0), Vector3(span, 0.24, span), ceil_mat)
	for side in [-1.0, 1.0]:
		_add_room_slab(
			_room_shell,
			Vector3(side * (room_half - WALL_T * 0.65), 2.35, 0.0),
			Vector3(0.12, 0.18, span - 1.4),
			strip_mat
		)
		_add_room_slab(
			_room_shell,
			Vector3(0.0, 2.35, side * (room_half - WALL_T * 0.65)),
			Vector3(span - 1.4, 0.18, 0.12),
			strip_mat
		)
	for corner in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.height = WALL_H
		cm.top_radius = 0.22
		cm.bottom_radius = 0.28
		cm.radial_segments = 8
		pillar.mesh = cm
		pillar.position = Vector3(corner.x * (room_half - 0.55), WALL_H * 0.5, corner.y * (room_half - 0.55))
		pillar.material_override = wall_mat.duplicate()
		_room_shell.add_child(pillar)
	_build_board_pedestal()


func _room_half_extent() -> float:
	var board_half := maxf(float(_w) * CELL_SIZE, float(_h) * CELL_SIZE) * 0.5
	return clampf(board_half + 4.8, 7.5, 14.0)


func _add_room_slab(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat.duplicate()
	mi.position = pos
	parent.add_child(mi)


func _build_board_pedestal() -> void:
	if not is_instance_valid(_room_shell):
		return
	var half_w := _w * CELL_SIZE * 0.5 + 0.52
	var half_h := _h * CELL_SIZE * 0.5 + 0.52
	var pedestal := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(half_w * 2.0, PEDESTAL_TOP_Y, half_h * 2.0)
	pedestal.mesh = bm
	pedestal.position = Vector3(0.0, PEDESTAL_TOP_Y * 0.5, 0.0)
	pedestal.material_override = VisualTheme.board_pedestal(_building_index)
	_room_shell.add_child(pedestal)
	var rim := MeshInstance3D.new()
	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(half_w * 2.0 + 0.14, 0.05, half_h * 2.0 + 0.14)
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, PEDESTAL_TOP_Y + 0.025, 0.0)
	rim.material_override = VisualTheme.board_accent_strip(_building_index)
	_room_shell.add_child(rim)


func _setup_board_lights() -> void:
	var accent := VisualTheme.accent_for_building_index(_building_index)
	var sun := $DirectionalLight3D as DirectionalLight3D
	if sun:
		sun.light_energy = 1.35
		sun.light_color = Color(1.0, 0.97, 0.9).lerp(accent.lightened(0.15), 0.12)
		sun.shadow_enabled = true
		sun.light_indirect_energy = 0.24
		sun.light_specular = 0.42
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 95.0
		sun.shadow_opacity = 0.82
		sun.light_angular_distance = 0.45
	var fill := get_node_or_null("BoardFillLight") as OmniLight3D
	if fill == null:
		fill = OmniLight3D.new()
		fill.name = "BoardFillLight"
		add_child(fill)
	fill.global_position = Vector3(0.0, 3.4, 2.5)
	fill.light_color = accent.lightened(0.25)
	fill.light_energy = 0.42
	fill.omni_range = 16.0
	fill.shadow_enabled = false
	var ceiling := get_node_or_null("BoardCeilingLight") as OmniLight3D
	if ceiling == null:
		ceiling = OmniLight3D.new()
		ceiling.name = "BoardCeilingLight"
		add_child(ceiling)
	ceiling.global_position = Vector3(0.0, 4.35, 0.0)
	ceiling.light_color = Color(1.0, 0.98, 0.94)
	ceiling.light_energy = 0.72
	ceiling.omni_range = 20.0
	ceiling.shadow_enabled = false


func _configure_mine_explosion() -> void:
	if not is_instance_valid(_mine_explosion):
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 175.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.8
	pm.gravity = Vector3(0, -10, 0)
	pm.scale_min = 0.08
	pm.scale_max = 0.28
	pm.color = Color(1, 0.45, 0.08)
	_mine_explosion.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.055
	sm.height = 0.11
	sm.radial_segments = 6
	sm.rings = 3
	_mine_explosion.draw_pass_1 = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 0.55, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.35, 0.05)
	mat.emission_energy_multiplier = 1.8
	_mine_explosion.material_override = mat
	_mine_explosion.amount = 52
	_mine_explosion.one_shot = true
	_mine_explosion.explosiveness = 0.95
	_mine_explosion.lifetime = 0.72
	_mine_explosion.emitting = false


func _setup_reveal_dust() -> void:
	_reveal_dust = GPUParticles3D.new()
	_reveal_dust.amount = 22
	_reveal_dust.one_shot = true
	_reveal_dust.explosiveness = 0.88
	_reveal_dust.lifetime = 0.32
	_reveal_dust.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 140.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, -4, 0)
	pm.scale_min = 0.04
	pm.scale_max = 0.12
	pm.color = Color(0.95, 0.95, 1.0)
	_reveal_dust.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.03
	sm.height = 0.06
	sm.radial_segments = 5
	sm.rings = 2
	_reveal_dust.draw_pass_1 = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.9, 0.92, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.65, 1.0)
	mat.emission_energy_multiplier = 0.9
	_reveal_dust.material_override = mat
	add_child(_reveal_dust)


func _on_many_safe_tiles_revealed(count: int, origin: Vector2i) -> void:
	if count < 6:
		return
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_reveal_chime()
	if not is_instance_valid(_reveal_dust):
		return
	if origin.x < 0 or origin.y < 0 or origin.x >= _cells.size():
		return
	var col: Array = _cells[origin.x]
	if origin.y >= col.size():
		return
	var n := col[origin.y] as Node3D
	if n == null:
		return
	_reveal_dust.global_position = n.global_position + Vector3(0, 0.12, 0)
	_reveal_dust.restart()
	_reveal_dust.emitting = true


func _on_mine_detonated(at: Vector2i) -> void:
	_ui_state = LevelUiState.BLOCKED
	GameManager.update_results_snapshot(_hints_left, _hints_total, _mine_total)
	if not is_instance_valid(_mine_explosion):
		pass
	elif at.x >= 0 and at.y >= 0 and at.x < _cells.size():
		var col: Array = _cells[at.x]
		if at.y < col.size():
			var n := col[at.y] as Node3D
			if n:
				_mine_explosion.global_position = n.global_position + Vector3(0, 0.18, 0)
				_mine_explosion.restart()
				_mine_explosion.emitting = true
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_mine_hit()
	if is_instance_valid(ScreenFade):
		ScreenFade.flash_color(Color(1.0, 0.88, 0.72), 0.38, 0.02, 0.16)
	if GameManager.lives > 0:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_mine_panel_after_blast()


func _show_mine_panel_after_blast() -> void:
	await get_tree().create_timer(0.6, true).timeout
	if not is_inside_tree() or not is_instance_valid(_mine_panel):
		return
	if _ui_state != LevelUiState.BLOCKED or GameManager.lives <= 0:
		return
	_mine_panel.visible = true


func _refit_mine_panel() -> void:
	if not is_instance_valid(_mine_top_dock):
		return
	var w: float = get_viewport().get_visible_rect().size.x
	var half := clampf(w * 0.34, 300.0, 460.0)
	_mine_top_dock.offset_left = -half
	_mine_top_dock.offset_right = half


func _on_mine_continue_pressed() -> void:
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_ui_click()
	if is_instance_valid(_mine_panel):
		_mine_panel.visible = false
	GameManager.reset_level_timer()
	_board.reset_for_new_board_same_size()
	_refresh_all_cells_visual()
	_ui_state = LevelUiState.PLAYING


func _rebuild_board_frame() -> void:
	if not is_instance_valid(_board_frame):
		return
	while _board_frame.get_child_count() > 0:
		var c: Node = _board_frame.get_child(0)
		_board_frame.remove_child(c)
		c.free()
	var half_w := _w * CELL_SIZE * 0.5
	var half_h := _h * CELL_SIZE * 0.5
	var margin := 0.22
	var thick := 0.11
	var depth := 0.12
	var y := PEDESTAL_TOP_Y + 0.01
	var mat := VisualTheme.board_frame_wood(_building_index)
	var span_x := 2.0 * half_w + 2.0 * margin + thick * 2.0
	var span_z := 2.0 * half_h + 2.0 * margin + thick * 2.0
	_add_frame_slab(_board_frame, Vector3(0, y, half_h + margin + thick * 0.5), Vector3(span_x, depth, thick), mat)
	_add_frame_slab(_board_frame, Vector3(0, y, -half_h - margin - thick * 0.5), Vector3(span_x, depth, thick), mat)
	_add_frame_slab(_board_frame, Vector3(-half_w - margin - thick * 0.5, y, 0), Vector3(thick, depth, span_z), mat)
	_add_frame_slab(_board_frame, Vector3(half_w + margin + thick * 0.5, y, 0), Vector3(thick, depth, span_z), mat)


func _add_frame_slab(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat.duplicate()
	mi.position = pos
	parent.add_child(mi)


func _on_board_level_solved() -> void:
	if _ui_state != LevelUiState.PLAYING:
		return
	_ui_state = LevelUiState.WON
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameManager.update_results_snapshot(_hints_left, _hints_total, _mine_total)
	GameManager.notify_building_cleared(_building_index)
	if GameManager.all_buildings_cleared():
		GameManager.game_over("All buildings cleared.", true)
	else:
		if is_instance_valid(hud) and hud.has_method(&"show_message"):
			hud.show_message("Building cleared. Opening summary…", 2.45)
		if is_instance_valid(PrototypeAudio):
			PrototypeAudio.play_level_cleared()
		await get_tree().create_timer(2.35, true).timeout
		if not is_inside_tree():
			return
		if is_instance_valid(hud) and hud.has_method(&"hide_message"):
			hud.hide_message()
		GameManager.present_level_complete_summary()


func _spawn_board_shell() -> void:
	while board_root.get_child_count() > 0:
		var ch := board_root.get_child(0)
		board_root.remove_child(ch)
		ch.free()
	_cells.clear()
	for x in range(_w):
		var ncol: Array = []
		for y in range(_h):
			var inst := TILE_SCENE.instantiate() as Node3D
			board_root.add_child(inst)
			var ox := (x - _w * 0.5 + 0.5) * CELL_SIZE
			var oz := (y - _h * 0.5 + 0.5) * CELL_SIZE
			inst.position = Vector3(ox, TILE_CENTER_Y, oz)
			if inst.has_method("bind_coords"):
				inst.bind_coords(x, y)
			if inst is Tile:
				var t := inst as Tile
				t.reveal_requested.connect(_on_tile_reveal_requested)
				t.flag_requested.connect(_on_tile_flag_requested)
			ncol.append(inst)
		_cells.append(ncol)


func _try_use_hint() -> void:
	if _hints_left <= 0 or not _board.mines_are_planted():
		return
	if _board.reveal_random_safe_unrevealed():
		_hints_left -= 1
		GameManager.update_results_snapshot(_hints_left, _hints_total, _mine_total)
		if is_instance_valid(hud) and hud.has_method("set_hints"):
			hud.set_hints(_hints_left)


func _on_tile_reveal_requested(tile: Tile) -> void:
	if _ui_state != LevelUiState.PLAYING or not _board.is_playing():
		return
	if GameManager.game_state == GameManager.GameState.PAUSED:
		return
	_board.reveal_cell(tile.grid_position.x, tile.grid_position.y)


func _on_tile_flag_requested(tile: Tile) -> void:
	if _ui_state != LevelUiState.PLAYING or not _board.is_playing():
		return
	if GameManager.game_state == GameManager.GameState.PAUSED:
		return
	var fp_before := _board.get_flags_placed()
	_board.toggle_flag(tile.grid_position.x, tile.grid_position.y)
	var fp_after := _board.get_flags_placed()
	if is_instance_valid(PrototypeAudio):
		if fp_after > fp_before:
			PrototypeAudio.play_flag_place()
		elif fp_after < fp_before:
			PrototypeAudio.play_flag_remove()
	if is_instance_valid(hud) and hud.has_method("set_flags_display"):
		hud.set_flags_display(_board.get_mine_total() - _board.get_flags_placed())


func _refresh_cell_visual(x: int, y: int) -> void:
	if x < 0 or y < 0 or x >= _w or y >= _h:
		return
	if x >= _cells.size():
		return
	var col: Array = _cells[x]
	if y >= col.size():
		return
	var c: Dictionary = _board.get_cell(x, y)
	var node = col[y]
	if node and node.has_method("apply_visual"):
		var adj := 0
		if not c["mine"]:
			adj = int(c["adj"])
		node.apply_visual(c["mine"], c["revealed"], c["flagged"], adj)


func _refresh_all_cells_visual() -> void:
	for x in range(_w):
		for y in range(_h):
			_refresh_cell_visual(x, y)
	if is_instance_valid(hud) and hud.has_method("set_flags_display"):
		hud.set_flags_display(_board.get_mine_total() - _board.get_flags_placed())


func get_difficulty_label() -> String:
	return str(_preset.get("id", "?"))
