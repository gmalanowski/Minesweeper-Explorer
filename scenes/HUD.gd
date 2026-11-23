class_name BoardHUD
extends Control

signal play_area_changed

const GUTTER := 14.0
const FLAG_LIMIT_MESSAGE := "All flags are in use. Right-click a flag to pick it up."

var _tutorial_text := ""
var _interaction_text := ""
var _message_text := ""

@onready var _left_dock: PanelContainer = $LeftDock
@onready var _bottom_bar: PanelContainer = $BottomBar
@onready var _prompt: Label = $BottomBar/BottomMargin/TutorialPrompt
@onready var _controls: HFlowContainer = $BottomBar/BottomMargin/PromptRow
@onready var _message_timer: Timer = $MessageTimer


func _ready() -> void:
	GameManager.score_changed.connect(_on_score)
	GameManager.lives_changed.connect(_on_lives)
	GameManager.flags_remaining_changed.connect(set_flags_display)
	GameManager.timer_changed.connect(set_board_time)
	_on_score(GameManager.score)
	_on_lives(GameManager.lives)
	set_flags_display(GameManager.flags_remaining)
	set_board_time(GameManager.timer)
	_message_timer.timeout.connect(hide_message)
	resized.connect(_layout_hud)
	_bottom_bar.item_rect_changed.connect(play_area_changed.emit)
	_layout_hud()


func _layout_hud() -> void:
	_left_dock.offset_right = GUTTER + clampf(size.x * 0.165, 174.0, 224.0)
	_bottom_bar.offset_left = _left_dock.get_rect().end.x + GUTTER
	play_area_changed.emit()


## Rectangle in viewport coordinates available for the board and its frame.
func get_play_area() -> Rect2:
	var start := Vector2(_left_dock.get_rect().end.x + GUTTER, GUTTER)
	var end := Vector2(size.x - GUTTER, _bottom_bar.position.y - GUTTER)
	return Rect2(start, (end - start).max(Vector2.ONE))


func bind_level(level: Node, board_size := Vector2i.ZERO, mines := 0) -> void:
	var title := GameManager.last_summary_building_name
	if title.is_empty() and level and level.has_method(&"get_difficulty_label"):
		title = str(level.get_difficulty_label())
	%LblLevel.text = title
	%BoardSize.visible = board_size != Vector2i.ZERO
	%BoardSize.text = "%d × %d   ·   %d mines" % [board_size.x, board_size.y, mines]


func set_board_time(sec: float) -> void:
	%LblTime.text = "%02d:%02d" % [int(sec) / 60, int(sec) % 60]


func set_flags_display(remaining: int) -> void:
	%LblFlags.text = str(maxi(0, remaining))
	if remaining > 0 and _message_text == FLAG_LIMIT_MESSAGE:
		hide_message()


func show_flag_limit() -> void:
	show_message(FLAG_LIMIT_MESSAGE, 2.6)


func set_booster(kind: GameManager.Booster) -> void:
	var label: Label = %BoosterStatus
	%Equipment.visible = kind != GameManager.Booster.NONE
	%RobotIcon.visible = kind == GameManager.Booster.SCANNER and GameManager.scans_left >= 0
	%RobotIcon.modulate = Color.DIM_GRAY if GameManager.robot_moves == 0 else Color.WHITE
	if not %Equipment.visible:
		return
	if kind == GameManager.Booster.SCANNER:
		if GameManager.scans_left == GameManager.KIT_HIDDEN:
			label.text = "Supply kit hidden near your first reveal"
			return
		var robot := "B  Deploy robot"
		if GameManager.robot_moves > 0:
			robot = "Robot: %d / %d" % [GameManager.robot_moves, GameManager.ROBOT_RANGE]
		elif GameManager.robot_moves == 0:
			robot = "Robot spent"
		label.text = "G  Scan (%d)\n%s" % [GameManager.scans_left, robot]
		return
	match GameManager.shield_state:
		GameManager.Charge.HIDDEN: label.text = "Empty tile: shield"
		GameManager.Charge.READY: label.text = "Shield armed (1)"
		GameManager.Charge.SPENT: label.text = "Shield spent"


func set_hints(h: int) -> void:
	%LblHints.text = str(h)


func _on_score(value: int) -> void:
	%LblScore.text = str(value)


func _on_lives(value: int) -> void:
	%LblLives.text = str(value)


func set_tutorial_prompt(instruction: String) -> void:
	_tutorial_text = instruction
	_refresh_prompt()


func show_interaction_prompt(instruction: String) -> void:
	_interaction_text = instruction
	_refresh_prompt()


func hide_interaction_prompt() -> void:
	show_interaction_prompt("")


func show_message(message: String, duration_sec: float = 3.0) -> void:
	_message_text = message
	_message_timer.start(duration_sec)
	_refresh_prompt()


func hide_message() -> void:
	_message_text = ""
	_message_timer.stop()
	_refresh_prompt()


func _refresh_prompt() -> void:
	var instruction := _message_text
	if instruction.is_empty():
		instruction = _interaction_text
	if instruction.is_empty():
		instruction = _tutorial_text
	_prompt.text = instruction
	_prompt.visible = not instruction.is_empty()
	_controls.visible = instruction.is_empty()
