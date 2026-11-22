extends Control
## Board HUD: left dock + bottom hints, bound to GameManager signals.

var _level: Node = null

@onready var _left_dock: PanelContainer = $LeftDock
@onready var _bottom_bar: PanelContainer = $BottomBar
@onready var _lbl_score: Label = $LeftDock/Margin/Stack/ScoreCard/ScoreMargin/ScoreRow/LblScore
@onready var _lbl_lives: Label = $LeftDock/Margin/Stack/CoreStats/LivesCard/LivesMargin/LivesRow/LblLives
@onready var _lbl_flags: Label = $LeftDock/Margin/Stack/CoreStats/FlagsCard/FlagsMargin/FlagsRow/LblFlags
@onready var _lbl_time: Label = $LeftDock/Margin/Stack/CoreStats/TimerCard/TimerMargin/TimerRow/LblTime
@onready var _lbl_level: Label = $LeftDock/Margin/Stack/LevelCard/LevelMargin/LevelBox/LblLevel
@onready var _lbl_hints: Label = $LeftDock/Margin/Stack/CoreStats/HintsCard/HintsMargin/HintsRow/LblHints
@onready var _interaction_prompt: Label = $InteractionPrompt
@onready var _message_panel: PanelContainer = $MessageLayer/MessagePanel
@onready var _message_label: Label = $MessageLayer/MessagePanel/MarginMessage/LblMessage
@onready var _message_timer: Timer = $MessageLayer/MessageTimer


func _ready() -> void:
	_force_hud_panels_visible()
	# Full-screen sibling: keep hidden until a toast is shown (no fade / no tween).
	var msg_layer := get_node_or_null("MessageLayer") as Control
	if msg_layer:
		msg_layer.visible = false
		msg_layer.z_index = 0

	GameManager.score_changed.connect(_on_score)
	GameManager.lives_changed.connect(_on_lives)
	GameManager.flags_remaining_changed.connect(_on_flags)
	GameManager.timer_changed.connect(_on_timer)
	_on_score(GameManager.score)
	_on_lives(GameManager.lives)
	_on_flags(GameManager.flags_remaining)
	_on_timer(GameManager.timer)
	hide_interaction_prompt()
	_message_panel.visible = false
	_message_timer.timeout.connect(_on_message_timer_timeout)
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit_left_dock)
	_force_hud_panels_visible()
	call_deferred(&"_refit_left_dock")


func bind_level(level: Node) -> void:
	_level = level
	if level and level.has_method("get_difficulty_label"):
		_lbl_level.text = str(level.get_difficulty_label())
	else:
		_lbl_level.text = "-"


func set_board_time(sec: float) -> void:
	var m := int(sec) / 60
	var s := int(sec) % 60
	_lbl_time.text = "%02d:%02d" % [m, s]


func set_flags_display(remaining: int) -> void:
	_lbl_flags.text = str(maxi(0, remaining))


func set_hints(h: int) -> void:
	_lbl_hints.text = str(h)


func set_tutorial_prompt(instruction: String) -> void:
	var prompt: Label = $BottomBar/BottomMargin/TutorialPrompt
	prompt.text = instruction
	prompt.visible = not instruction.is_empty()
	$BottomBar/BottomMargin/PromptRow.visible = instruction.is_empty()


func show_interaction_prompt(text: String) -> void:
	_interaction_prompt.text = text
	_interaction_prompt.visible = true


func hide_interaction_prompt() -> void:
	_interaction_prompt.visible = false
	_interaction_prompt.text = ""


func show_message(text: String, duration_sec: float = 3.0) -> void:
	var msg_layer := get_node_or_null("MessageLayer") as Control
	if msg_layer:
		msg_layer.visible = true
		msg_layer.z_index = 200
	_message_label.text = text
	_message_panel.visible = true
	_message_panel.modulate = Color.WHITE
	_message_panel.scale = Vector2.ONE
	_message_panel.pivot_offset = _message_panel.size * 0.5
	_message_timer.stop()
	_message_timer.wait_time = duration_sec
	_message_timer.start()


func hide_message() -> void:
	_message_timer.stop()
	_message_panel.visible = false
	_message_label.text = ""
	var msg_layer := get_node_or_null("MessageLayer") as Control
	if msg_layer:
		msg_layer.visible = false
		msg_layer.z_index = 0


func _on_message_timer_timeout() -> void:
	hide_message()


func _on_score(v: int) -> void:
	_lbl_score.text = str(v)


func _on_lives(v: int) -> void:
	_lbl_lives.text = str(v)


func _on_flags(v: int) -> void:
	_lbl_flags.text = str(v)


func _on_timer(_v: float) -> void:
	set_board_time(GameManager.timer)


func _force_hud_panels_visible() -> void:
	var canvas := get_parent()
	if canvas is CanvasLayer:
		(canvas as CanvasLayer).visible = true
		(canvas as CanvasLayer).layer = 50

	visible = true
	modulate = Color.WHITE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var vs := get_viewport().get_visible_rect().size
	size = vs

	if is_instance_valid(_left_dock):
		_left_dock.visible = true
		_left_dock.modulate = Color.WHITE
		_left_dock.z_index = 100
		_left_dock.position = Vector2(18, 18)
		_left_dock.custom_minimum_size = Vector2(286, 0)
		_left_dock.move_to_front()

	if is_instance_valid(_bottom_bar):
		_bottom_bar.visible = true
		_bottom_bar.modulate = Color.WHITE


func _refit_left_dock() -> void:
	if not is_instance_valid(_left_dock):
		return
	var min_sz := _left_dock.get_combined_minimum_size()
	_left_dock.size = Vector2(maxf(286.0, min_sz.x), maxf(min_sz.y, 1.0))
