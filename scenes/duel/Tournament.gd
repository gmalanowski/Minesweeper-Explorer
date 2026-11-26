extends Control

enum Phase { LOBBY, COUNTDOWN, ROUND, BREAK, FINAL, PAUSE }
const VENUES := ["Tutorial Hall", "Map Workshop", "Office Block", "Warehouse", "Research Center"]
const MINES := [10, 15, 19, 24, 30]
const ROUND_TIME := 90.0
var phase := Phase.LOBBY
var previous_phase := Phase.LOBBY
var rounds := 3
var round_no := 0
var clock := 0.0
var countdown_tick := -1
var clock_tween: Tween
var totals: Array[int] = [0, 0]
var campaign_clock_was_on := true
@onready var views: Array[DuelGridView] = [%LeftGrid, %RightGrid]
@onready var scores: Array[Label] = [%LeftScore, %RightScore]
@onready var states: Array[Label] = [%LeftState, %RightState]


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	campaign_clock_was_on = GameManager.is_processing()
	GameManager.set_process(false)
	%Primary.pressed.connect(_primary)
	%Secondary.pressed.connect(_secondary)
	%Menu.pressed.connect(_leave)
	%Pause.pressed.connect(_pause_match)
	_lobby()


func _exit_tree() -> void:
	GameManager.set_process(campaign_clock_was_on)


func _dialog(title: String, copy: String, primary: String, secondary := "") -> void:
	%Shade.show()
	%Heading.text = title
	%Copy.text = copy
	%Primary.text = primary
	%Secondary.text = secondary
	%Secondary.visible = not secondary.is_empty()
	%Primary.grab_focus()


func _lobby() -> void:
	phase = Phase.LOBBY
	%Playfield.hide()
	_dialog("Local tournament", "Two players, one keyboard. Each round lasts 90 seconds.\nYour starting cursor marks a safe tile. Each safe tile you uncover earns 5 points. Clear your board for 50 more, plus 1 per second left.\nA mine ends your board. Both players keep their points. Highest total wins.\n\nP1   WASD · F reveal · G flag\nP2   Arrows · Enter reveal · / flag", "Play 3 rounds", "Play 5 rounds")


func _primary() -> void:
	match phase:
		Phase.LOBBY: _start(3)
		Phase.BREAK: _next_round()
		Phase.FINAL: _start(rounds)
		Phase.PAUSE: _resume_match()


func _secondary() -> void:
	if phase == Phase.LOBBY: _start(5)
	elif phase == Phase.FINAL: _lobby()


func _start(count: int) -> void:
	totals = [0, 0]
	rounds = count
	round_no = 0
	%Playfield.show()
	_next_round()


func _next_round() -> void:
	round_no += 1
	var venue: int = ([0, 2, 4][round_no - 1] if rounds == 3 else round_no - 1)
	var side := 9 + venue
	var layout := DuelBoard.draw_layout(side, MINES[venue])
	for i in 2:
		views[i].bind(DuelBoard.new(side, layout, i == 1), i)
	%RoundTitle.text = "Round %d / %d   ·   %s" % [round_no, rounds, VENUES[venue]]
	%Shade.hide()
	%Pause.release_focus()
	clock = 3.0
	phase = Phase.COUNTDOWN
	_refresh()


func _process(delta: float) -> void:
	if phase not in [Phase.COUNTDOWN, Phase.ROUND]: return
	clock = maxf(0.0, clock - delta)
	if clock == 0:
		if phase == Phase.COUNTDOWN:
			phase = Phase.ROUND
			clock = ROUND_TIME
		else:
			for view in views:
				if view.board.status == DuelBoard.Status.PLAYING:
					view.board.status = DuelBoard.Status.TIME
			_finish_round()
	_refresh_clock()


func _refresh_clock() -> void:
	var tick := ceili(clock) if phase == Phase.COUNTDOWN else -1
	if tick != countdown_tick:
		countdown_tick = tick
		if clock_tween:
			clock_tween.kill()
		var label := %Clock as Label
		label.modulate = Color.WHITE
		if tick > 0:
			label.modulate = Color("#ffc48e")
			clock_tween = create_tween()
			clock_tween.set_trans(Tween.TRANS_SINE)
			clock_tween.tween_property(label, "modulate", Color.WHITE, 0.55)
	%Clock.text = "Ready  %d" % ceili(clock) if phase == Phase.COUNTDOWN else "%d:%02d" % [floori(ceili(clock) / 60.0), ceili(clock) % 60]


func _refresh() -> void:
	for i in 2:
		var b := views[i].board
		scores[i].text = "%d pts" % (totals[i] + b.points)
		states[i].text = ["Flags  %d / %d" % [b.flags, b.mine_count], "Board cleared", "Mine hit", "Time up"][b.status]
		views[i].queue_redraw()
	_refresh_clock()


func _finish_round() -> void:
	if phase != Phase.ROUND: return
	_refresh()
	for i in 2: totals[i] += views[i].board.points
	var summary := "Player 1    +%d     ·     Player 2    +%d\nTournament total    %d  :  %d" % [views[0].board.points, views[1].board.points, totals[0], totals[1]]
	if round_no < rounds:
		phase = Phase.BREAK
		_dialog("Round %d complete" % round_no, summary, "Next round")
	else:
		phase = Phase.FINAL
		var result := "Tournament tied" if totals[0] == totals[1] else "Player %d wins" % (1 if totals[0] > totals[1] else 2)
		_dialog(result, summary, "Rematch", "Tournament selection")


func _pause_match() -> void:
	if phase not in [Phase.COUNTDOWN, Phase.ROUND]: return
	previous_phase = phase
	phase = Phase.PAUSE
	_dialog("Paused", "Both boards and the round clock are paused.", "Resume")


func _resume_match() -> void:
	phase = previous_phase
	%Shade.hide()
	%Pause.release_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_pause_match()


func _leave() -> void:
	await ScreenFade.change_scene_to_file("res://scenes/Main.tscn")


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed: return
	var key: Key = event.physical_keycode
	if key == KEY_ESCAPE and not event.echo:
		if phase == Phase.PAUSE: _resume_match()
		elif phase in [Phase.COUNTDOWN, Phase.ROUND]: _pause_match()
		else: return
		get_viewport().set_input_as_handled()
		return
	if phase not in [Phase.ROUND, Phase.COUNTDOWN]: return
	var player := 0 if key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_F, KEY_G] else 1
	if key not in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_SLASH]: return
	get_viewport().set_input_as_handled()
	var view := views[player]
	if phase != Phase.ROUND or view.board.status != DuelBoard.Status.PLAYING: return
	match key:
		KEY_W, KEY_UP: view.move_cursor(Vector2i.UP)
		KEY_A, KEY_LEFT: view.move_cursor(Vector2i.LEFT)
		KEY_S, KEY_DOWN: view.move_cursor(Vector2i.DOWN)
		KEY_D, KEY_RIGHT: view.move_cursor(Vector2i.RIGHT)
		KEY_F, KEY_ENTER, KEY_KP_ENTER:
			if event.echo: return
			view.board.reveal(view.cursor, floori(clock))
		KEY_G, KEY_SLASH:
			if event.echo: return
			view.board.flag(view.cursor)
	_refresh()
	if views[0].board.status != DuelBoard.Status.PLAYING and views[1].board.status != DuelBoard.Status.PLAYING:
		_finish_round()
