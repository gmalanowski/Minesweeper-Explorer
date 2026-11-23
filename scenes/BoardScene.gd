extends Node3D
## Board scene: 3D tiles, input, HUD; core rules live in `BoardManager.gd`.

const TILE_SCENE := preload("res://scenes/Tile.tscn")
const OFFICE_DESK := preload("res://scenes/office/OfficeDesk.tscn")
const RESEARCH_CONSOLE := preload("res://scenes/research/ResearchConsole.tscn")
const CELL_SIZE := 0.36
const PEDESTAL_TOP_Y := 0.08
const TILE_CENTER_Y := PEDESTAL_TOP_Y + 0.034
const BOARD_CENTER := Vector3(0.0, TILE_CENTER_Y + 0.03, 0.0)
const BOARD_FOV := 44.0
const HOME_PITCH := -PI * 0.37
const LESSON_HALF_SIZE := Vector2(0.98, 0.90)
const MIN_ZOOM := 0.65
const MAX_ZOOM := 1.30

enum LevelUiState { PLAYING, PAUSED, WON, BLOCKED }

@export var board_camera_rotate_sensitivity: float = 0.008
@export var board_camera_zoom_step: float = 0.13
@export var board_camera_min_pitch: float = -1.40
@export var board_camera_max_pitch: float = -0.78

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
var _board_camera_pitch := HOME_PITCH
var _board_camera_zoom := 1.0
var _lesson_center := BOARD_CENTER
var _lesson_focus := 0.0
var _cache_badge: Sprite3D
var _scan_cell := Vector2i(-1, -1)
@onready var _scan_marker: MeshInstance3D = $ScanMarker
var _guide_motion: Tween
@onready var _targets: Node3D = $TutorialTargets

@onready var board_root: Node3D = $BoardRoot
@onready var _tutorial_ring: MeshInstance3D = $TutorialRing
@onready var player: CharacterBody3D = $Player
@onready var _camera: Camera3D = $Player/Camera3D
@onready var hud: BoardHUD = $CanvasLayerHUD/HUD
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
	_board.booster_kind = GameManager.booster_for_building(_building_index)
	_board.booster_found.connect(_on_booster_found)
	_board.robot_moved.connect(_on_robot_moved)
	_board.shield_absorbed.connect(_on_shield_absorbed)
	_board.booster_save_failed.connect(_on_booster_save_failed)
	_board.setup(_w, _h, _mine_total, _rng)
	_board.cell_changed.connect(_on_board_cell_changed)
	_board.flag_limit_reached.connect(hud.show_flag_limit)
	_board.board_refresh_requested.connect(_refresh_all_cells_visual)
	_board.level_solved.connect(_on_board_level_solved)
	_board.mine_detonated.connect(_on_mine_detonated)
	_board.many_safe_tiles_revealed.connect(_on_many_safe_tiles_revealed)
	_apply_board_visual_baseline()
	_spawn_board_shell()
	if _building_index in [2, 4]:
		var workstation := RESEARCH_CONSOLE if _building_index == 4 else OFFICE_DESK
		var desk := workstation.instantiate() as OfficeDesk
		_board_frame.add_child(desk)
		desk.fit_to_grid(Vector2(_w, _h) * CELL_SIZE, PEDESTAL_TOP_Y)
	else:
		_build_board_pedestal()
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
	var targets: Array[Vector2i] = []
	var instruction: String
	match step:
		TutorialBoard.Step.REVEAL_CORNER:
			instruction = "1/3   Left-click the gold corner to reveal it.\nThis first tile is safe. Its number will tell you how many nearby tiles contain mines."
			if retry:
				instruction = "1/3   Use the left mouse button on the tile inside the gold ring.\nThe two pale tiles beside it are already open."
		TutorialBoard.Step.FLAG_MINE:
			targets.append(TutorialBoard.MINE)
			instruction = "2/3   The gold 1 touches exactly one mine. Two of its three neighbors are open.\nRight-click the bracketed diagonal tile to mark the only possible mine."
			if retry:
				instruction = "2/3   Right-click the covered tile marked by turquoise corners.\nDiagonals count. Placing a flag marks a suspected mine without opening it."
		TutorialBoard.Step.FIND_SAFE:
			clue = TutorialBoard.EDGE_CLUE
			targets.assign(TutorialBoard.SAFE_CHOICES)
			instruction = "3/3   The next gold 1 already touches the flagged mine.\nIts other neighbors are safe. Left-click either tile marked by turquoise corners."
			if retry:
				instruction = "3/3   Leave the flag in place. It accounts for the mine beside this 1.\nUse the left mouse button to open either bracketed tile."
		TutorialBoard.Step.FREE_PLAY:
			GameManager.tutorial_completed = true
			if _guide_motion:
				_guide_motion.kill()
			_tutorial_ring.hide()
			_targets.hide()
			if not _board.is_playing():
				return
			# The board moves under the pointer as the lesson zooms out.
			_ui_state = LevelUiState.BLOCKED
			var pan := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_board_camera_zoom = 1.0
			pan.tween_method(_set_lesson_focus, _lesson_focus, 0.0, 0.45)
			hud.set_tutorial_prompt("Lesson complete! Reveal every remaining safe tile to open the Map Workshop.")
			await pan.finished
			_ui_state = LevelUiState.PLAYING
			await get_tree().create_timer(3.0, false).timeout
			hud.set_tutorial_prompt("")
			return
	var tile := _cells[clue.x][clue.y] as Tile
	var destination := tile.global_position + Vector3.UP * 0.055
	if _guide_motion:
		_guide_motion.kill()
	_guide_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if not _tutorial_ring.visible:
		_tutorial_ring.global_position = destination
	_tutorial_ring.show()
	_guide_motion.tween_property(_tutorial_ring, "global_position", destination, 0.24)
	_guide_motion.tween_property(_tutorial_ring, "scale", Vector3.ONE, 0.32).from(Vector3.ONE * 1.18)
	for i in _targets.get_child_count():
		var marker := _targets.get_child(i) as MeshInstance3D
		marker.visible = i < targets.size()
		if marker.visible:
			var pos := targets[i]
			var target_tile := _cells[pos.x][pos.y] as Tile
			marker.global_position = target_tile.global_position + Vector3.UP * 0.047
			_guide_motion.tween_property(marker, "scale", Vector3.ONE, 0.36).from(Vector3.ONE * 0.68)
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
	hud.bind_level(self, Vector2i(_w, _h), _mine_total)
	hud.set_hints(_hints_left)
	hud.set_booster(_board.booster_kind)


func _bind_overlay_buttons() -> void:
	if is_instance_valid(_mine_continue_button) and not _mine_continue_button.pressed.is_connected(_on_mine_continue_pressed):
		_mine_continue_button.pressed.connect(_on_mine_continue_pressed)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _ui_state == LevelUiState.PLAYING and _board.is_playing():
		GameManager.update_timer(delta)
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
	if _ui_state != LevelUiState.PLAYING or not _board.is_playing():
		return
	if event.is_action_pressed(&"board_fit"):
		_reset_board_view()
		_mark_input_handled()
	elif event.is_action_pressed(&"warehouse_scan") and _building_index == 3:
		_scan_warehouse()
		_mark_input_handled()
	elif event.is_action_pressed(&"deploy_robot") and _building_index == 3:
		_deploy_robot()
		_mark_input_handled()
	elif event.is_action_pressed(&"hint_request"):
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
	_camera.fov = BOARD_FOV
	if _tutorial_ring.visible:
		var corner_neighbor := _cells[TutorialBoard.MINE.x][TutorialBoard.MINE.y] as Tile
		_lesson_center = Vector3(corner_neighbor.position.x, BOARD_CENTER.y, corner_neighbor.position.z)
		_lesson_focus = 1.0
	hud.play_area_changed.connect(_apply_board_camera_transform)
	_reset_board_view()


func _reset_board_view() -> void:
	_board_camera_yaw = 0.0
	_board_camera_pitch = HOME_PITCH
	_board_camera_zoom = 1.0
	_apply_board_camera_transform()


func _rotate_board_camera(relative: Vector2) -> void:
	_board_camera_yaw -= relative.x * board_camera_rotate_sensitivity
	_board_camera_pitch = clampf(
		_board_camera_pitch - relative.y * board_camera_rotate_sensitivity,
		board_camera_min_pitch,
		board_camera_max_pitch
	)
	_apply_board_camera_transform()


func _zoom_board_camera(amount: float) -> void:
	_board_camera_zoom = clampf(_board_camera_zoom * exp(amount), MIN_ZOOM, MAX_ZOOM)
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
	_zoom_board_camera(-zoom_axis * delta)


func _set_lesson_focus(weight: float) -> void:
	_lesson_focus = weight
	_apply_board_camera_transform()


func _apply_board_camera_transform() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return
	var area := hud.get_play_area()
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT if viewport_size.x >= viewport_size.y else Camera3D.KEEP_WIDTH
	var focal_px := 0.5 * minf(viewport_size.x, viewport_size.y) / tan(deg_to_rad(_camera.fov) * 0.5)
	var offset := (area.get_center() - viewport_size * 0.5) / focal_px
	offset.y = -offset.y  # Screen Y points down; camera Y points up.
	var half_view := area.size * (0.5 / focal_px)
	var orbit := Basis(Vector3.UP, _board_camera_yaw) * Basis(Vector3.RIGHT, _board_camera_pitch)
	var half_board := Vector2(_w, _h) * (CELL_SIZE * 0.5) + Vector2(0.16, 0.16)
	var half_size := half_board.lerp(LESSON_HALF_SIZE, _lesson_focus)
	var focus := BOARD_CENTER.lerp(_lesson_center, _lesson_focus)

	# Each corner must fit both screen axes. The nearer corners need more distance
	# in perspective. Account for the off-centre target before choosing the largest bound.
	var fit_distance := 0.0
	for x in [-half_size.x, half_size.x]:
		for z in [-half_size.y, half_size.y]:
			var corner := orbit.transposed() * Vector3(x, 0.0, z)
			var reach := (Vector2(corner.x, corner.y) + offset * corner.z).abs() / half_view
			fit_distance = maxf(fit_distance, corner.z + maxf(reach.x, reach.y))
	var distance := fit_distance * _board_camera_zoom
	var eye := focus + orbit * (Vector3(-offset.x, -offset.y, 1.0) * distance)
	_camera.global_transform = Transform3D(orbit, eye)


func _mark_input_handled() -> void:
	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()


func _on_board_cell_changed(x: int, y: int) -> void:
	if _scan_cell == Vector2i(x, y) and _board.get_cell(x, y).revealed:
		_scan_marker.hide()
		_scan_cell = Vector2i(-1, -1)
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
	var wall_height := room_half
	const WALL_T := 0.38
	var wall_mat := VisualTheme.board_room_wall(_building_index)
	var ceil_mat := VisualTheme.board_room_ceiling(_building_index)
	var strip_mat := VisualTheme.board_accent_strip(_building_index)
	var span := room_half * 2.0 + WALL_T * 2.0
	_add_room_slab(_room_shell, Vector3(0.0, wall_height * 0.5, -room_half), Vector3(span, wall_height, WALL_T), wall_mat)
	_add_room_slab(_room_shell, Vector3(0.0, wall_height * 0.5, room_half), Vector3(span, wall_height, WALL_T), wall_mat)
	_add_room_slab(_room_shell, Vector3(-room_half, wall_height * 0.5, 0.0), Vector3(WALL_T, wall_height, span), wall_mat)
	_add_room_slab(_room_shell, Vector3(room_half, wall_height * 0.5, 0.0), Vector3(WALL_T, wall_height, span), wall_mat)
	_add_room_slab(_room_shell, Vector3(0.0, wall_height + 0.12, 0.0), Vector3(span, 0.24, span), ceil_mat)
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
		cm.height = wall_height
		cm.top_radius = 0.22
		cm.bottom_radius = 0.28
		cm.radial_segments = 8
		pillar.mesh = cm
		pillar.position = Vector3(corner.x * (room_half - 0.55), wall_height * 0.5, corner.y * (room_half - 0.55))
		pillar.material_override = wall_mat.duplicate()
		_room_shell.add_child(pillar)


func _room_half_extent() -> float:
	# Leave clearance for the overview, including an orbit across the board diagonal.
	return maxf(7.5, Vector2(_w, _h).length() * CELL_SIZE * 2.4 + 1.0)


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


func _on_booster_found(at: Vector2i) -> void:
	var scanner := _board.booster_kind == GameManager.Booster.SCANNER
	_cache_badge = Sprite3D.new()
	_cache_badge.texture = preload("res://scenes/boosters/scanner.svg") if scanner else preload("res://scenes/boosters/shield.svg")
	_cache_badge.axis = Vector3.AXIS_Y
	_cache_badge.pixel_size = 0.0041
	_cache_badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cells[at.x][at.y].add_child(_cache_badge)
	_cache_badge.position.y = 0.050
	var pop := _cache_badge.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_cache_badge, "scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.35)
	hud.set_booster(_board.booster_kind)
	hud.show_message("Supply kit found! G scans a tile. B deploys your sapper robot for 3 reveals." if scanner else "Shield found! Your next mine hit is protected.", 3.0)
	PrototypeAudio.play_enter_building()


func _on_shield_absorbed(_at: Vector2i) -> void:
	hud.set_booster(_board.booster_kind)
	hud.show_message("Shield absorbed the blast. Keep exploring this board.", 3.2)
	ScreenFade.flash_color(Color("#72dacc"), 0.23, 0.02, 0.18)


func _on_booster_save_failed() -> void:
	hud.show_message("Could not save this action. Check disk space and retry.", 3.5)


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
	_scan_marker.hide()
	_scan_cell = Vector2i(-1, -1)
	if is_instance_valid(_cache_badge):
		_cache_badge.queue_free()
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


func _deploy_robot() -> void:
	if GameManager.scans_left == GameManager.KIT_HIDDEN:
		hud.show_message("Look for a supply kit near your first reveal.", 2.4)
	elif GameManager.robot_moves > 0:
		hud.show_message("Robot already deployed. Choose a covered tile.", 2.4)
	elif GameManager.robot_moves == 0:
		hud.show_message("Robot unavailable for the rest of this campaign.", 2.4)
	elif GameManager.deploy_robot():
		hud.set_booster(_board.booster_kind)
		hud.show_message("Robot deployed. Your next 3 manual reveals are protected.", 3.0)
	else:
		_on_booster_save_failed()


func _on_robot_moved(hit_mine: bool) -> void:
	hud.set_booster(_board.booster_kind)
	if hit_mine:
		hud.show_message("Robot destroyed. You kept your life and this board.", 3.0)
		ScreenFade.flash_color(Color("#ecac60"), 0.23, 0.02, 0.18)
	elif GameManager.robot_moves == 0:
		hud.show_message("Robot battery empty. Your next reveal is unprotected.", 3.0)


func _scan_warehouse() -> void:
	if GameManager.scanner_state == GameManager.Charge.HIDDEN:
		hud.show_message("Look for the scanner on an empty tile.", 2.4)
		return
	if GameManager.scanner_state == GameManager.Charge.SPENT:
		hud.show_message("No scan charges left.", 2.0)
		return
	if not _board.mines_are_planted():
		hud.show_message("Reveal your first tile before scanning.", 2.0)
		return
	if _scan_cell.x >= 0:
		hud.show_message("Reveal the marked safe tile before scanning again.", 2.6)
		return
	var cell := _board.random_hidden_safe_cell()
	if cell.x < 0:
		hud.show_message("No covered, unflagged safe tile to scan.", 2.0)
		return
	if not GameManager.advance_booster(GameManager.Booster.SCANNER, GameManager.Charge.READY):
		hud.show_message("Could not save scanner use. Try again.", 2.5)
		return
	_scan_cell = cell
	var tile := _cells[cell.x][cell.y] as Tile
	_scan_marker.global_position = tile.global_position + Vector3.UP * 0.047
	_scan_marker.show()
	hud.set_booster(_board.booster_kind)
	hud.show_message("Scan complete. Left-click the bracketed safe tile.", 3.0)


func _try_use_hint() -> void:
	if _hints_left <= 0 or not _board.mines_are_planted():
		return
	if _board.reveal_random_safe_unrevealed():
		_hints_left -= 1
		GameManager.update_results_snapshot(_hints_left, _hints_total, _mine_total)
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


func get_difficulty_label() -> String:
	return str(_preset.get("id", "?"))
