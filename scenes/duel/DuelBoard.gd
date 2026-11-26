class_name DuelBoard
extends MineGrid

enum Status { PLAYING, CLEARED, MINE, TIME }
var status := Status.PLAYING
var points := 0
var mine_count := 0
var flags := 0


static func draw_layout(side: int, amount: int) -> Array[Vector2i]:
	var options: Array[Vector2i] = []
	var corner := floori((side - 2) * 0.5)
	var opening := Rect2i(corner, corner, 2, 2)
	var starting_cursor := Vector2i(corner - 1, corner)
	for x in side:
		for y in side:
			var at := Vector2i(x, y)
			if at != starting_cursor and not opening.has_point(at):
				options.append(Vector2i(x, y))
	options.shuffle()
	return options.slice(0, amount)


func _init(side: int, layout: Array[Vector2i], mirror: bool) -> void:
	width = side
	height = side
	mine_count = layout.size()
	_build_empty_grid()
	for mine in layout:
		var x := side - 1 - mine.x if mirror else mine.x
		_grid[x][mine.y].mine = true
	_compute_adjacency()
	var corner := floori((side - 2) * 0.5)
	for x in range(corner, corner + 2):
		for y in range(corner, corner + 2):
			_grid[side - 1 - x if mirror else x][y].revealed = true


func reveal(at: Vector2i, seconds_left: int) -> void:
	if status != Status.PLAYING or not _in_bounds(at.x, at.y):
		return
	var cell := get_cell(at.x, at.y)
	if cell.revealed or cell.flagged:
		return
	if cell.mine:
		status = Status.MINE
		cell.revealed = true
		return
	points += 5 * _flood_reveal_safe(at.x, at.y)
	if _all_safe_revealed():
		status = Status.CLEARED
		points += 50 + seconds_left


func flag(at: Vector2i) -> void:
	if status != Status.PLAYING or not _in_bounds(at.x, at.y):
		return
	var cell := get_cell(at.x, at.y)
	if cell.revealed or (not cell.flagged and flags >= mine_count):
		return
	cell.flagged = not cell.flagged
	flags += 1 if cell.flagged else -1
