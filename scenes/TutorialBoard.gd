class_name TutorialBoard
extends BoardManager

enum Step { REVEAL_CORNER, FLAG_MINE, FIND_SAFE, FREE_PLAY }

signal prompt_requested(step: Step, retry: bool)

# Two adjacent edge cells start open. The corner's only other neighbor is the mine.
const OPENING := Rect2i(0, 0, 3, 2)
const CORNER := Vector2i(0, 0)
const EDGE_CLUE := Vector2i(1, 0)
const MINE := Vector2i(1, 1)
const SAFE_CHOICES: Array[Vector2i] = [Vector2i(2, 0), Vector2i(2, 1)]

var step := Step.FREE_PLAY


func begin_lesson() -> void:
	# A custom, very dense board may need these cells for its normal mine count.
	var remaining_cells := width * height - OPENING.get_area()
	if width < OPENING.size.x or height < OPENING.size.y or _mine_total - 1 > remaining_cells:
		return
	_plant_mines(OPENING, _mine_total - 1)
	get_cell(MINE.x, MINE.y)["mine"] = true
	_compute_adjacency()
	_first_click = false
	get_cell(EDGE_CLUE.x, EDGE_CLUE.y)["revealed"] = true
	get_cell(0, 1)["revealed"] = true
	_advance(Step.REVEAL_CORNER)


func reveal_cell(x: int, y: int, manual := true) -> void:
	var pos := Vector2i(x, y)
	if step == Step.FREE_PLAY:
		super.reveal_cell(x, y, manual)
	elif step == Step.REVEAL_CORNER and pos == CORNER:
		super.reveal_cell(x, y, manual)
		_advance(Step.FLAG_MINE)
	elif step == Step.FIND_SAFE and pos in SAFE_CHOICES:
		super.reveal_cell(x, y, manual)
		_advance(Step.FREE_PLAY)
	else:
		prompt_requested.emit(step, true)


func toggle_flag(x: int, y: int) -> void:
	if step == Step.FREE_PLAY:
		super.toggle_flag(x, y)
	elif step == Step.FLAG_MINE and Vector2i(x, y) == MINE:
		super.toggle_flag(x, y)
		_advance(Step.FIND_SAFE)
	else:
		prompt_requested.emit(step, true)


func reveal_random_safe_unrevealed() -> bool:
	if step == Step.FREE_PLAY:
		return super.reveal_random_safe_unrevealed()
	prompt_requested.emit(step, true)
	return false


func _advance(next: Step) -> void:
	step = next
	prompt_requested.emit(step, false)
