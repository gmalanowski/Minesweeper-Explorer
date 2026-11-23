extends Node
## Autoload singleton: central game state and scene flow (Godot 4).
## Add as Autoload: Project → Project Settings → Autoload → Path: res://autoload/GameManager.gd
## → Node Name: GameManager → Enable “Singleton” → Add.

# ---------------------------------------------------------------------------
# High-level mode (where the player is and what UI rules apply)
# ---------------------------------------------------------------------------

enum GameState {
	CITY, ## Exploring CityHub; board logic inactive.
	BOARD, ## Minesweeper board scene; level timer runs.
	PAUSED, ## Tree paused (ESC); previous state stored for resume.
	GAME_OVER, ## Terminal loss; summary scene follows.
	LEVEL_COMPLETE, ## Current board cleared; may still be in BoardScene until return.
}

enum ResultsScreen { NONE, GAME_OVER, LEVEL_COMPLETE, RUN_VICTORY }

# ---------------------------------------------------------------------------
# Signals — emit whenever the matching value changes (for HUD, menus, etc.)
# ---------------------------------------------------------------------------

signal score_changed(new_score: int)
signal lives_changed(new_lives: int)
signal flags_remaining_changed(new_value: int)
signal timer_changed(new_seconds: float)
signal game_state_changed(new_state: GameState)
## Emitted when the run-wide clock changes (used by Game Over summary).
signal run_time_changed(new_seconds: float)
## Building unlock progression (hub labels / which doors open).
signal unlock_changed(highest_unlocked_building: int)

const STARTING_LIVES: int = 3
const BUILDING_COUNT: int = 5

const CAMPAIGN_PATH := "user://campaign.save"
var _checkpoint: Dictionary = {}

## Autoload name used in code: GameManager.score, GameManager.lives, etc.
var score: int = 0
var lives: int = STARTING_LIVES
## Index of the building / difficulty tier last started (see start_level).
var current_level: int = 0
## Mines left to flag (or UI convention: mines minus flags placed); synced from BoardScene.
var flags_remaining: int = 0
## Per-level timer (seconds), advanced while on BOARD and not paused.
var timer: float = 0.0
var game_state: GameState = GameState.CITY

## Total run time (seconds), incremented in CITY and BOARD when not paused.
var run_elapsed_sec: float = 0.0

## Which building the player is entering when BoardScene loads.
var pending_building_index: int = 0
## If set by `start_level` (grid_width / grid_height / mine_count), BoardScene uses this instead of DifficultyPresets. Cleared after BoardScene reads it.
var pending_custom_level: Dictionary = {}
## Bit i = 1 once building i has been cleared at least once this run.
var buildings_cleared_mask: int = 0
## First clear to celebrate on the next city visit. Resuming a save shows the settled city.
var pending_city_restoration := -1
enum Booster { NONE, SCANNER, SHIELD }
enum Charge { HIDDEN, READY, SPENT }
const SCAN_CAPACITY := 3
const ROBOT_RANGE := 3
const KIT_HIDDEN := -1
const ROBOT_PACKED := -1
# Scans: -1 until the kit is found. Robot: -1 packed, 0 used, 1..3 active.
var scans_left := KIT_HIDDEN
var robot_moves := ROBOT_PACKED
var scanner_state: Charge:
	get:
		if scans_left == KIT_HIDDEN:
			return Charge.HIDDEN
		return Charge.READY if scans_left > 0 else Charge.SPENT
var shield_state := Charge.HIDDEN
var tutorial_completed: bool = false
## Highest building index the player may enter (0 .. BUILDING_COUNT-1).
var highest_unlocked_building_index: int = 0
## True after any life loss this run (used for streak scoring).
var run_life_lost: bool = false

## Passed to GameOverMenu for copy.
var last_run_summary_reason: String = ""
var last_run_summary_victory: bool = false
## Which summary UI to show on `GameOverMenu.tscn`.
var last_results_screen: ResultsScreen = ResultsScreen.NONE
## Snapshot for results UI (level timer at loss/win, or run time for run victory).
var last_summary_display_time: float = 0.0
var last_summary_hints_left: int = 0
var last_summary_hints_total: int = 0
var last_summary_flags_remaining: int = 0
var last_summary_flags_total: int = 0
var last_summary_building_name: String = ""
## Last `start_level` payload for Restart Level.
var last_level_start_data: Dictionary = {}

## Remember CITY vs BOARD when opening pause.
var _state_before_pause: GameState = GameState.CITY


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_checkpoint = _read_checkpoint()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if game_state == GameState.CITY or game_state == GameState.BOARD:
		run_elapsed_sec += delta
		run_time_changed.emit(run_elapsed_sec)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Full new run: scores, lives, masks, timers, state → CITY. Does not change scene.
func reset_game() -> void:
	pending_city_restoration = -1
	score = 0
	lives = STARTING_LIVES
	current_level = 0
	flags_remaining = 0
	timer = 0.0
	run_elapsed_sec = 0.0
	pending_building_index = 0
	pending_custom_level.clear()
	scans_left = KIT_HIDDEN
	robot_moves = ROBOT_PACKED
	shield_state = Charge.HIDDEN
	buildings_cleared_mask = 0
	tutorial_completed = false
	highest_unlocked_building_index = 0
	run_life_lost = false
	last_run_summary_reason = ""
	last_run_summary_victory = false
	last_results_screen = ResultsScreen.NONE
	last_summary_display_time = 0.0
	last_summary_hints_left = 0
	last_summary_hints_total = 0
	last_summary_flags_remaining = 0
	last_summary_flags_total = 0
	last_summary_building_name = ""
	last_level_start_data.clear()
	get_tree().paused = false
	_emit_all_stats()
	_set_state(GameState.CITY)
	unlock_changed.emit(highest_unlocked_building_index)


func has_checkpoint() -> bool:
	return not _checkpoint.is_empty()


func start_new_campaign() -> bool:
	# Commit the new slot before discarding an existing run.
	var initial := _campaign_data(0, STARTING_LIVES, 0, false, false, 0.0)
	if not _write_checkpoint(initial):
		return false
	reset_game()
	return true


func resume_campaign() -> void:
	if not has_checkpoint():
		return
	reset_game()
	score = _checkpoint.score
	lives = _checkpoint.lives
	buildings_cleared_mask = _checkpoint.cleared
	highest_unlocked_building_index = mini(buildings_cleared_count(), BUILDING_COUNT - 1)
	tutorial_completed = _checkpoint.tutorial
	scans_left = _checkpoint.scans
	robot_moves = _checkpoint.robot
	shield_state = _checkpoint.shield
	run_life_lost = _checkpoint.life_lost
	run_elapsed_sec = _checkpoint.elapsed
	_emit_all_stats()
	unlock_changed.emit(highest_unlocked_building_index)
	await return_to_city()


func booster_for_building(index: int) -> Booster:
	match index:
		3: return Booster.SCANNER
		4: return Booster.SHIELD
		_: return Booster.NONE


func booster_state(kind: Booster) -> Charge:
	return scanner_state if kind == Booster.SCANNER else shield_state


func advance_booster(kind: Booster, expected: Charge) -> bool:
	if kind == Booster.NONE or expected == Charge.SPENT or booster_state(kind) != expected:
		return false
	if kind == Booster.SCANNER:
		var charges := SCAN_CAPACITY if expected == Charge.HIDDEN else scans_left - 1
		return _save_equipment(charges, robot_moves, shield_state)
	var next := Charge.READY if expected == Charge.HIDDEN else Charge.SPENT
	return _save_equipment(scans_left, robot_moves, next)


func deploy_robot() -> bool:
	if scans_left == KIT_HIDDEN or robot_moves != ROBOT_PACKED:
		return false
	return _save_equipment(scans_left, ROBOT_RANGE, shield_state)


func use_robot_move(hit_mine: bool) -> bool:
	if robot_moves <= 0:
		return false
	return _save_equipment(scans_left, 0 if hit_mine else robot_moves - 1, shield_state)


func _save_equipment(scans: int, moves: int, shield: Charge) -> bool:
	if has_checkpoint():
		# Inventory changes immediately. Other stats stay at the last building checkpoint.
		var updated := _checkpoint.duplicate()
		updated.scans = scans
		updated.robot = moves
		updated.shield = shield
		if not _write_checkpoint(updated):
			return false
	scans_left = scans
	robot_moves = moves
	shield_state = shield
	return true


func _campaign_data(points: int, hearts: int, cleared: int, tutorial: bool,
		life_lost: bool, elapsed: float) -> Dictionary:
	return {"version": 3, "score": points, "lives": hearts, "cleared": cleared,
			"tutorial": tutorial, "scans": KIT_HIDDEN, "robot": ROBOT_PACKED, "shield": Charge.HIDDEN,
			"life_lost": life_lost, "elapsed": elapsed}


func _write_checkpoint(data: Dictionary) -> bool:
	var temp := CAMPAIGN_PATH + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null or not file.store_var(data):
		push_warning("Could not write campaign checkpoint.")
		return false
	file.flush()
	var err := file.get_error()
	file.close()
	if err == OK:
		err = DirAccess.rename_absolute(temp, CAMPAIGN_PATH)
	if err != OK:
		push_warning("Could not replace campaign checkpoint: " + error_string(err))
		return false
	_checkpoint = data
	return true


func _read_checkpoint() -> Dictionary:
	var file := FileAccess.open(CAMPAIGN_PATH, FileAccess.READ)
	if file == null or file.get_length() < 8 or file.get_length() > 4096:
		return {}
	var data: Variant = file.get_var(false)
	if not data is Dictionary or data.get("version") not in [1, 2, 3]:
		return {}
	for key in ["score", "lives", "cleared"]:
		if not data.get(key) is int:
			return {}
	for key in ["tutorial", "life_lost"]:
		if not data.get(key) is bool:
			return {}
	if not data.get("elapsed") is float or not is_finite(data.elapsed) or data.elapsed < 0.0:
		return {}
	var cleared: int = data.cleared
	if cleared < 0 or cleared >= (1 << BUILDING_COUNT) or (cleared & (cleared + 1)) != 0:
		return {}
	if data.lives < 1 or data.lives > STARTING_LIVES:
		return {}
	if data.version == 1:
		if not data.get("scanner") is bool or (data.scanner and (cleared & 4) == 0):
			return {}
		# An office reward was issued exactly once under the original rules.
		var legacy_state := Charge.SPENT if (cleared & 4) != 0 else Charge.HIDDEN
		data.scanner = Charge.READY if data.scanner else legacy_state
		data.shield = Charge.HIDDEN
		data.version = 2
	if data.version == 2:
		if not data.get("scanner") is int or data.scanner not in [Charge.HIDDEN, Charge.READY, Charge.SPENT]:
			return {}
		data.scans = KIT_HIDDEN
		if data.scanner != Charge.HIDDEN:
			data.scans = SCAN_CAPACITY - int(data.scanner == Charge.SPENT)
		data.erase("scanner")
		data.robot = ROBOT_PACKED
		data.version = 3
	if not data.get("shield") is int or data.shield not in [Charge.HIDDEN, Charge.READY, Charge.SPENT]:
		return {}
	if not data.get("scans") is int or data.scans < KIT_HIDDEN or data.scans > SCAN_CAPACITY:
		return {}
	if not data.get("robot") is int or data.robot < ROBOT_PACKED or data.robot > ROBOT_RANGE:
		return {}
	if data.scans == KIT_HIDDEN and data.robot != ROBOT_PACKED:
		return {}
	return data


## Same as reset_game(), then unlock buildings 0..max_building_index (presentation / debug helper).
func reset_game_with_unlock_up_to(max_building_index: int) -> void:
	reset_game()
	highest_unlocked_building_index = clampi(max_building_index, 0, BUILDING_COUNT - 1)
	unlock_changed.emit(highest_unlocked_building_index)


## Begin a board: expects at least `building_index` (int). Optional: `flags_remaining` (int).
## Sets state BOARD, resets level timer, loads BoardScene.
func start_level(level_data: Dictionary) -> void:
	get_tree().paused = false
	last_level_start_data = level_data.duplicate(true)
	pending_building_index = int(level_data.get("building_index", 0))
	current_level = pending_building_index
	last_summary_building_name = str(level_data.get("difficulty_name", building_name_for_index(pending_building_index)))
	pending_custom_level.clear()
	if level_data.has("grid_width") and level_data.has("grid_height") and level_data.has("mine_count"):
		var gw := clampi(int(level_data["grid_width"]), 4, 48)
		var gh := clampi(int(level_data["grid_height"]), 4, 48)
		var max_mines: int = gw * gh - 1
		var mc := clampi(int(level_data["mine_count"]), 1, maxi(1, max_mines))
		pending_custom_level = {
			"id": str(level_data.get("difficulty_name", "Custom")),
			"w": gw,
			"h": gh,
			"mines": mc,
			"hints": clampi(int(level_data.get("hints", 2)), 0, 99),
		}
	if level_data.has("flags_remaining"):
		set_flags_remaining(int(level_data["flags_remaining"]))
	elif not pending_custom_level.is_empty():
		set_flags_remaining(int(pending_custom_level["mines"]))
	else:
		var tier := DifficultyPresets.tier_for_building_index(pending_building_index)
		var preset := DifficultyPresets.get_preset(tier)
		set_flags_remaining(int(preset["mines"]))
	reset_level_timer()
	_set_state(GameState.BOARD)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.play_enter_building()
	if is_instance_valid(ScreenFade) and ScreenFade.has_method(&"flash_color"):
		await ScreenFade.flash_color(Color(1.0, 0.82, 0.42, 1.0), 0.22, 0.02, 0.12)
	await _change_scene_with_optional_fade("res://scenes/BoardScene.tscn")


## Leave board back to hub; clears pause; state CITY.
func return_to_city() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_state(GameState.CITY)
	await _change_scene_with_optional_fade("res://scenes/CityHub.tscn")


func go_to_main_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_state(GameState.CITY)
	await _change_scene_with_optional_fade("res://scenes/Main.tscn")


func add_score(amount: int) -> void:
	score += amount
	score_changed.emit(score)


## Returns true if no lives left (caller should trigger game over flow).
func lose_life() -> bool:
	lives -= 1
	run_life_lost = true
	lives_changed.emit(lives)
	return lives <= 0


func set_flags_remaining(value: int) -> void:
	flags_remaining = maxi(0, value)
	flags_remaining_changed.emit(flags_remaining)


func update_results_snapshot(hints_left: int = -1, hints_total: int = -1, flags_total: int = -1) -> void:
	last_summary_flags_remaining = flags_remaining
	if hints_left >= 0:
		last_summary_hints_left = hints_left
	if hints_total >= 0:
		last_summary_hints_total = hints_total
	if flags_total >= 0:
		last_summary_flags_total = flags_total


## Call from BoardScene each physics/process frame while the board is active.
func update_timer(delta: float) -> void:
	if game_state != GameState.BOARD:
		return
	timer += delta
	timer_changed.emit(timer)


## Reset only the per-level timer (e.g. new board after a non-fatal mine).
func reset_level_timer() -> void:
	timer = 0.0
	timer_changed.emit(timer)


func pause_game() -> void:
	if game_state == GameState.PAUSED:
		return
	if game_state == GameState.GAME_OVER:
		return
	_state_before_pause = game_state
	_set_state(GameState.PAUSED)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var root := get_tree().current_scene
	if root and root.has_node("CanvasLayerPause/PauseMenu"):
		(root.get_node("CanvasLayerPause/PauseMenu") as Control).visible = true


func resume_game() -> void:
	get_tree().paused = false
	var root := get_tree().current_scene
	if root and root.has_node("CanvasLayerPause/PauseMenu"):
		(root.get_node("CanvasLayerPause/PauseMenu") as Control).visible = false
	_set_state(_state_before_pause)
	if _state_before_pause == GameState.BOARD:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Current implementation rule: mine hit applies −50 score; use together with lose_life().
func apply_mine_penalty() -> void:
	add_score(-50)


## End run with loss or full-run victory: loads results scene.
func game_over(summary_reason: String = "", victory: bool = false) -> void:
	get_tree().paused = false
	last_run_summary_reason = summary_reason
	last_run_summary_victory = victory
	last_summary_display_time = run_elapsed_sec if victory else timer
	last_results_screen = ResultsScreen.RUN_VICTORY if victory else ResultsScreen.GAME_OVER
	update_results_snapshot()
	_set_state(GameState.GAME_OVER)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Brief beat so BoardScene can show mine / explosion feedback before the summary scene.
	if not victory and summary_reason == "You hit a mine.":
		await get_tree().create_timer(0.65, true).timeout
	await _change_scene_with_optional_fade("res://scenes/GameOverMenu.tscn")


## After a single board clear (not full run victory): results scene with Restart / Hub / Quit.
func present_level_complete_summary() -> void:
	get_tree().paused = false
	last_run_summary_reason = ""
	last_run_summary_victory = false
	last_summary_display_time = timer
	last_results_screen = ResultsScreen.LEVEL_COMPLETE
	update_results_snapshot()
	_set_state(GameState.LEVEL_COMPLETE)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _change_scene_with_optional_fade("res://scenes/GameOverMenu.tscn")


## Reload the last started board using `last_level_start_data`.
func restart_current_level() -> void:
	if last_level_start_data.is_empty():
		return
	var data := last_level_start_data.duplicate(true)
	get_tree().paused = false
	if last_results_screen == ResultsScreen.GAME_OVER:
		score = 0
		lives = STARTING_LIVES
		run_life_lost = false
		run_elapsed_sec = 0.0
		_emit_all_stats()
	await start_level(data)


func start_next_level() -> void:
	var next_building := current_level + 1
	if next_building >= BUILDING_COUNT or not is_building_enterable(next_building):
		await return_to_city()
		return
	await start_level({
		"building_index": next_building,
		"difficulty_name": building_name_for_index(next_building),
	})


## Mark current board as successfully cleared (still in BoardScene until player chooses hub).
func level_complete() -> void:
	_set_state(GameState.LEVEL_COMPLETE)


# ---------------------------------------------------------------------------
# Building progression (used by BoardScene + hub)
# ---------------------------------------------------------------------------

func notify_building_cleared(building_index: int) -> void:
	if not is_building_cleared(building_index):
		pending_city_restoration = building_index
	buildings_cleared_mask |= (1 << building_index)
	if building_index == highest_unlocked_building_index and highest_unlocked_building_index < BUILDING_COUNT - 1:
		highest_unlocked_building_index += 1
		unlock_changed.emit(highest_unlocked_building_index)

	if has_checkpoint():
		var checkpoint := _campaign_data(score, lives, buildings_cleared_mask, tutorial_completed,
				run_life_lost, run_elapsed_sec)
		checkpoint.scans = scans_left
		checkpoint.robot = robot_moves
		checkpoint.shield = shield_state
		_write_checkpoint(checkpoint)


func is_building_cleared(building_index: int) -> bool:
	return (buildings_cleared_mask & (1 << building_index)) != 0


func is_building_enterable(building_index: int) -> bool:
	return building_index <= highest_unlocked_building_index


func all_buildings_cleared() -> bool:
	var mask_all: int = (1 << BUILDING_COUNT) - 1
	return (buildings_cleared_mask & mask_all) == mask_all


func buildings_cleared_count() -> int:
	var c: int = 0
	var m: int = buildings_cleared_mask
	while m > 0:
		c += m & 1
		m >>= 1
	return c


func building_name_for_index(building_index: int) -> String:
	match clampi(building_index, 0, BUILDING_COUNT - 1):
		0:
			return "Tutorial Hall"
		1:
			return "Map Workshop"
		2:
			return "Office Block"
		3:
			return "Warehouse"
		_:
			return "Research Center"


# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _change_scene_with_optional_fade(path: String) -> void:
	if is_instance_valid(ScreenFade) and ScreenFade.has_method(&"change_scene_to_file"):
		await ScreenFade.change_scene_to_file(path)
	else:
		var err := get_tree().change_scene_to_file(path)
		if err != OK:
			push_warning("GameManager: change_scene_to_file failed: %s (%s)" % [path, err])
	if is_instance_valid(PrototypeAudio):
		PrototypeAudio.set_music_for_scene_path(path)


func _set_state(next: GameState) -> void:
	game_state = next
	game_state_changed.emit(game_state)


func _emit_all_stats() -> void:
	score_changed.emit(score)
	lives_changed.emit(lives)
	flags_remaining_changed.emit(flags_remaining)
	timer_changed.emit(timer)
	run_time_changed.emit(run_elapsed_sec)
