class_name DuelGridView
extends Control

var board: DuelBoard
var cursor := Vector2i.ZERO
var accent := Color("#80ddc9")
const NUMBERS := [Color.WHITE, Color("#a8d2ff"), Color("#9ae0ac"), Color("#ffab9c"),
	Color("#d1b7ff"), Color("#f8bd85"), Color("#8bdddc"), Color.WHITE, Color.LIGHT_GRAY]


func bind(value: DuelBoard, player: int) -> void:
	board = value
	var mid := floori((board.width - 2) * 0.5)
	cursor = Vector2i(mid - 1 if player == 0 else board.width - mid, mid)
	accent = Color("#80ddc9") if player == 0 else Color("#ffc48e")
	queue_redraw()


func move_cursor(offset: Vector2i) -> void:
	cursor = (cursor + offset).clampi(0, board.width - 1)
	queue_redraw()


func _draw() -> void:
	if board == null: return
	var side := floorf(minf(size.x, size.y) / board.width)
	if side < 2.0: return
	var origin := ((size - Vector2.ONE * side * board.width) * 0.5).floor()
	var font := ThemeDB.fallback_font
	var font_size := maxi(10, roundi(side * 0.57))
	for y in board.height:
		for x in board.width:
			var cell := board.get_cell(x, y)
			var at := origin + Vector2(x, y) * side
			var tile := Rect2(at + Vector2.ONE, Vector2.ONE * (side - 2))
			var base := Color("#182d39") if cell.revealed else Color("#385361")
			if cell.revealed and cell.mine: base = Color("#773d42")
			draw_rect(tile, base)
			if not cell.revealed:
				draw_line(tile.position, tile.position + Vector2(tile.size.x, 0), Color("#66818b"), 1)
			if cell.flagged and not cell.revealed:
				var pole := at + Vector2(side * 0.35, side * 0.22)
				draw_line(pole, pole + Vector2(0, side * 0.57), accent, 2)
				draw_colored_polygon(PackedVector2Array([pole,pole+Vector2(side*.36,side*.12),pole+Vector2(0,side*.27)]), accent)
			elif cell.revealed and cell.mine:
				draw_circle(tile.get_center(), side * 0.14, Color("#ffc3aa"))
			elif cell.revealed and cell.adj > 0:
				draw_string(font, at + Vector2(0, (side + font.get_ascent(font_size) - font.get_descent(font_size))*0.5), str(cell.adj), HORIZONTAL_ALIGNMENT_CENTER, side, font_size, NUMBERS[cell.adj])
	if board.status == DuelBoard.Status.PLAYING:
		draw_rect(Rect2(origin + Vector2(cursor) * side + Vector2.ONE * 2, Vector2.ONE * (side - 4)), accent, false, 3)
