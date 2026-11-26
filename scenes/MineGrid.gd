class_name MineGrid
extends RefCounted
## Grid geometry and safe-cell expansion shared by campaign and local tournaments.

var width: int = 0
var height: int = 0
var _grid: Array = []


func get_cell(x: int, y: int) -> Dictionary:
	if not _in_bounds(x, y):
		return {"mine": false, "revealed": false, "flagged": false, "adj": 0}
	return _grid[x][y]


func _build_empty_grid() -> void:
	_grid.clear()
	for x in range(width):
		var col: Array = []
		for y in range(height):
			col.append({"mine": false, "revealed": false, "flagged": false, "flag_rewarded": false, "adj": 0})
		_grid.append(col)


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
		_on_safe_opened(p)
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


func _in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


func _on_safe_opened(_at: Vector2i) -> void:
	pass
