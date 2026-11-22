class_name Tile
extends StaticBody3D
## Single 3D board cell: mirrored state, Label3D visuals, LMB/RMB → signals for the board.

signal reveal_requested(tile: Tile)
signal flag_requested(tile: Tile)

# Tiles only switch between these materials; no cell mutates them.
static var _covered_material := VisualTheme.tile_hidden_uniform()
static var _revealed_material := VisualTheme.tile_revealed_safe()
static var _pole_material := VisualTheme.tile_flag_pole()
static var _flag_material := VisualTheme.tile_flag_cloth()
static var _mine_material := VisualTheme.tile_mine()
static var _danger_material := VisualTheme.danger_mat()

@export var grid_position: Vector2i = Vector2i.ZERO
## Synced from `BoardManager` via `apply_visual`.
var has_mine: bool = false
var is_revealed: bool = false
var is_flagged: bool = false
var adjacent_mines: int = 0

## Ray-pick metadata (same as `grid_position`); kept for tooling / compatibility.
var grid_x: int:
	get:
		return grid_position.x
var grid_y: int:
	get:
		return grid_position.y

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _flag_pole: MeshInstance3D = $FlagPole
@onready var _flag_cloth: MeshInstance3D = $FlagCloth
@onready var _mine_detail: MeshInstance3D = $MineDetail
@onready var _label: Label3D = $Label3D


func _ready() -> void:
	input_ray_pickable = true
	_flag_pole.material_override = _pole_material
	_flag_cloth.material_override = _flag_material
	_mine_detail.material_override = _mine_material


func bind_coords(gx: int, gy: int) -> void:
	grid_position = Vector2i(gx, gy)


func apply_visual(is_mine: bool, revealed: bool, flagged: bool, adjacent: int) -> void:
	has_mine = is_mine
	is_revealed = revealed
	is_flagged = flagged
	adjacent_mines = adjacent
	_update_visuals()


func _update_visuals() -> void:
	_flag_pole.visible = false
	_flag_cloth.visible = false
	_mine_detail.visible = false

	# Flagged (hidden)
	if is_flagged and not is_revealed:
		_mesh.material_override = _covered_material
		_flag_pole.visible = true
		_flag_cloth.visible = true
		_label.text = ""
		return

	# Hidden
	if not is_revealed:
		_mesh.material_override = _covered_material
		_label.text = ""
		_label.modulate = Color.WHITE
		_label.outline_modulate = Color(0, 0, 0, 0.65)
		return

	# Revealed mine
	if has_mine:
		_mesh.material_override = _danger_material
		_mine_detail.visible = true
		_label.text = "*"
		_label.modulate = Color(1.0, 0.95, 0.85)
		_label.outline_modulate = Color(0.05, 0.02, 0.02, 0.9)
		return

	# Revealed safe (blank or number)
	_mesh.material_override = _revealed_material
	if adjacent_mines <= 0:
		_label.text = ""
		_label.modulate = Color(0.35, 0.45, 0.55)
		_label.outline_modulate = Color(0.9, 0.92, 0.95, 0.55)
	else:
		_label.text = str(adjacent_mines)
		_label.modulate = _number_color(adjacent_mines)
		_label.outline_modulate = Color(0.94, 0.97, 0.96, 0.82)


func _number_color(n: int) -> Color:
	match clampi(n, 1, 8):
		1:
			return Color(0.06, 0.32, 0.95)
		2:
			return Color(0.04, 0.40, 0.19)
		3:
			return Color(0.73, 0.10, 0.09)
		4:
			return Color(0.42, 0.1, 0.72)
		5:
			return Color(0.72, 0.12, 0.12)
		6:
			return Color(0.1, 0.55, 0.62)
		7:
			return Color(0.12, 0.12, 0.16)
		_:
			return Color(0.32, 0.32, 0.38)


func _input_event(_camera: Node, event: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if get_tree().paused:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			reveal_requested.emit(self)
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()
		MOUSE_BUTTON_RIGHT:
			flag_requested.emit(self)
			var vp2 := get_viewport()
			if vp2:
				vp2.set_input_as_handled()
