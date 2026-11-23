class_name BoardManager
extends RefCounted
## Pure Minesweeper rules: grid, mines on first reveal, flood fill, flags, scores (+5 / +10 / +50), GameManager win/loss.

const SCORE_REVEAL_SAFE: int = 5
const SCORE_FLAG_MINE: int = 10
const SCORE_LEVEL_COMPLETE: int = 50

signal cell_changed(x: int, y: int)
signal booster_found(at: Vector2i)
signal robot_moved(hit_mine: bool)
signal shield_absorbed(at: Vector2i)
signal booster_save_failed()
signal flag_limit_reached()
signal board_refresh_requested()
signal level_solved()
## Fired on a losing mine reveal so the board scene can play a short VFX before results.
signal mine_detonated(at: Vector2i)
## Presentation only: many safe cells revealed in one click (flood fill).
signal many_safe_tiles_revealed(count: int, origin: Vector2i)

var width: int = 0
var height: int = 0

var _rng: RandomNumberGenerator
var _grid: Array = []
var _mine_total: int = 0
var _flags_placed: int = 0
var _first_click: bool = true
var booster_kind := GameManager.Booster.NONE
var _cache_cell := Vector2i(-1, -1)
var _playing: bool = true


func setup(p_width: int, p_height: int, p_mine_count: int, rng: RandomNumberGenerator = null) -> void:
	width = maxi(1, p_width)
	height = maxi(1, p_height)
	var max_mines: int = width * height - 1
	_mine_total = clampi(p_mine_count, 1, maxi(1, max_mines))
	_rng = rng if rng != null else RandomNumberGenerator.new()
	_rng.randomize()
	_flags_placed = 0
	_first_click = true
	_playing = true
	_build_empty_grid()
	_sync_flags_to_game_manager()


func is_playing() -> bool:
	return _playing


func get_mine_total() -> int:
	return _mine_total


func get_flags_placed() -> int:
	return _flags_placed


func mines_are_planted() -> bool:
	return not _first_click


func get_cell(x: int, y: int) -> Dictionary:
	if not _in_bounds(x, y):
		return {"mine": false, "revealed": false, "flagged": false, "adj": 0}
	return _grid[x][y]


## Left click: reveal. Flagged and revealed cells are no-ops.
func reveal_cell(x: int, y: int, manual := true) -> void:
	if not _playing:
		return
	if not _in_bounds(x, y):
		return
	var c: Dictionary = _grid[x][y]
	var at := Vector2i(x, y)
	if c["revealed"] and _cache_cell.x >= 0 and get_cell(_cache_cell.x, _cache_cell.y).revealed:
		# A flood fill may have opened the cache far from the pointer. Any open tile retries.
		_collect_cache(_cache_cell)
		_finish_if_solved()
		return
	if c["flagged"] or c["revealed"]:
		return
	if _first_click:
		_plant_mines(Rect2i(x, y, 1, 1), _mine_total, _reserve_cache(at))
		_compute_adjacency()
		_first_click = false
	if manual and booster_kind == GameManager.Booster.SCANNER and GameManager.robot_moves > 0:
		if not GameManager.use_robot_move(c.mine):
			booster_save_failed.emit()
			return
		robot_moved.emit(c.mine)
		if c.mine:
			c.revealed = true
			_emit_cell(x, y)
			return
	if c["mine"]:
		if booster_kind == GameManager.Booster.SHIELD and GameManager.shield_state == GameManager.Charge.READY:
			if not GameManager.advance_booster(booster_kind, GameManager.Charge.READY):
				booster_save_failed.emit()
				return
			c["revealed"] = true
			_emit_cell(x, y)
			shield_absorbed.emit(at)
			return
		c["revealed"] = true
		_reveal_all_mines_for_display()
		_playing = false
		GameManager.apply_mine_penalty()
		var out_of_lives := GameManager.lose_life()
		mine_detonated.emit(Vector2i(x, y))
		board_refresh_requested.emit()
		if out_of_lives:
			GameManager.game_over("You hit a mine.", false)
		return
	var revealed_count := _flood_reveal_safe(x, y)
	if revealed_count > 5:
		many_safe_tiles_revealed.emit(revealed_count, Vector2i(x, y))
	_finish_if_solved()


func _finish_if_solved() -> void:
	if _cache_cell.x < 0 and _all_safe_revealed():
		_playing = false
		GameManager.add_score(SCORE_LEVEL_COMPLETE)
		GameManager.level_complete()
		level_solved.emit()
		board_refresh_requested.emit()


## Each mine provides one reusable flag for the board.
func toggle_flag(x: int, y: int) -> void:
	if not _playing:
		return
	if not _in_bounds(x, y):
		return
	var c: Dictionary = _grid[x][y]
	if c["revealed"]:
		return
	if not c["flagged"] and _flags_placed >= _mine_total:
		flag_limit_reached.emit()
		return
	c["flagged"] = not c["flagged"]
	if c["flagged"]:
		_flags_placed += 1
		if c["mine"] and not c["flag_rewarded"]:
			c["flag_rewarded"] = true
			GameManager.add_score(SCORE_FLAG_MINE)
	else:
		_flags_placed = maxi(0, _flags_placed - 1)
	_emit_cell(x, y)
	_sync_flags_to_game_manager()


## Hint / helper: reveal one hidden safe cell (must be after mines are placed).
func reveal_random_safe_unrevealed() -> bool:
	var pick := random_hidden_safe_cell()
	if pick.x < 0:
		return false
	reveal_cell(pick.x, pick.y, false)
	return true


func random_hidden_safe_cell() -> Vector2i:
	if not _playing or _first_click:
		return Vector2i(-1, -1)
	var candidates: Array[Vector2i] = []
	for x in range(width):
		for y in range(height):
			var c: Dictionary = _grid[x][y]
			if not c["mine"] and not c["revealed"] and not c["flagged"]:
				candidates.append(Vector2i(x, y))
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func reset_for_new_board_same_size() -> void:
	_flags_placed = 0
	_first_click = true
	_playing = true
	_build_empty_grid()
	board_refresh_requested.emit()
	_sync_flags_to_game_manager()


func _build_empty_grid() -> void:
	_cache_cell = Vector2i(-1, -1)
	_grid.clear()
	for x in range(width):
		var col: Array = []
		for y in range(height):
			col.append({"mine": false, "revealed": false, "flagged": false, "flag_rewarded": false, "adj": 0})
		_grid.append(col)


## Reserve a zero cell and its neighbors without changing mine count or first-click safety.
func _reserve_cache(first: Vector2i) -> Rect2i:
	if booster_kind == GameManager.Booster.NONE or GameManager.booster_state(booster_kind) != GameManager.Charge.HIDDEN:
		return Rect2i()
	var bounds := Rect2i(0, 0, width, height)
	var candidates: Array[Vector2i] = []
	var nearby: Array[Vector2i] = []
	var safe_count := width * height - _mine_total
	for x in width:
		for y in height:
			var area := Rect2i(x - 1, y - 1, 3, 3).intersection(bounds)
			if area.get_area() + int(not area.has_point(first)) <= safe_count:
				var cell := Vector2i(x, y)
				candidates.append(cell)
				if booster_kind == GameManager.Booster.SCANNER and maxi(absi(x - first.x), absi(y - first.y)) <= 4:
					nearby.append(cell)
	if not nearby.is_empty():
		candidates = nearby
	if candidates.is_empty():
		return Rect2i()
	_cache_cell = candidates[_rng.randi_range(0, candidates.size() - 1)]
	return Rect2i(_cache_cell - Vector2i.ONE, Vector2i(3, 3)).intersection(bounds)


func _collect_cache(at: Vector2i) -> void:
	if GameManager.advance_booster(booster_kind, GameManager.Charge.HIDDEN):
		_cache_cell = Vector2i(-1, -1)
		booster_found.emit(at)
	else:
		booster_save_failed.emit()


func _plant_mines(reserved: Rect2i, count: int, cache_area := Rect2i()) -> void:
	var cells: Array[Vector2i] = []
	for x in range(width):
		for y in range(height):
			var cell := Vector2i(x, y)
			if not reserved.has_point(cell) and not cache_area.has_point(cell):
				cells.append(cell)
	cells.shuffle()
	for i in range(mini(count, cells.size())):
		var p: Vector2i = cells[i]
		_grid[p.x][p.y]["mine"] = true


func _compute_adjacency() -> void:
	for x in range(width):
		for y in range(height):
			var cell: Dictionary = _grid[x][y]
			if cell["mine"]:
				cell["adj"] = -1
				continue
			var n := 0
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx := x + dx
					var ny := y + dy
					if not _in_bounds(nx, ny):
						continue
					if _grid[nx][ny]["mine"]:
						n += 1
			cell["adj"] = n


## Iterative flood fill (avoids deep recursion / stack overflow on large boards).
func _flood_reveal_safe(x: int, y: int) -> int:
	var count := 0
	var stack: Array[Vector2i] = [Vector2i(x, y)]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		var cx := p.x
		var cy := p.y
		if not _in_bounds(cx, cy):
			continue
		var c: Dictionary = _grid[cx][cy]
		if c["revealed"] or c["flagged"] or c["mine"]:
			continue
		c["revealed"] = true
		GameManager.add_score(SCORE_REVEAL_SAFE)
		_emit_cell(cx, cy)
		if p == _cache_cell:
			_collect_cache(p)
		count += 1
		if int(c["adj"]) != 0:
			continue
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nx := cx + dx
				var ny := cy + dy
				if not _in_bounds(nx, ny):
					continue
				stack.append(Vector2i(nx, ny))
	return count


func _all_safe_revealed() -> bool:
	for x in range(width):
		for y in range(height):
			var c: Dictionary = _grid[x][y]
			if not c["mine"] and not c["revealed"]:
				return false
	return true


func _reveal_all_mines_for_display() -> void:
	for x in range(width):
		for y in range(height):
			var c: Dictionary = _grid[x][y]
			if c["mine"]:
				c["revealed"] = true


func _sync_flags_to_game_manager() -> void:
	GameManager.set_flags_remaining(maxi(0, _mine_total - _flags_placed))


func _emit_cell(x: int, y: int) -> void:
	cell_changed.emit(x, y)


func _in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height
