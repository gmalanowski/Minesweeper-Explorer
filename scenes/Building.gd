extends Node3D
## Legacy hub building script (unused by CityHub; see BuildingEntrance).

@export var building_index: int = 0

@onready var pick: StaticBody3D = $Pick
@onready var label: Label3D = $Label3D


func _ready() -> void:
	pick.set_meta("building_index", building_index)
	pick.add_to_group("hub_building_pick")
	_refresh_label()


func refresh_lock(highest_unlocked: int) -> void:
	_refresh_label(highest_unlocked)


func _refresh_label(highest_unlocked: int = -1) -> void:
	var hi := highest_unlocked
	if hi < 0:
		hi = GameManager.highest_unlocked_building_index
	var tier := DifficultyPresets.tier_for_building_index(building_index)
	var preset := DifficultyPresets.get_preset(tier)
	var name: String = str(preset.get("id", "?"))
	var open := building_index <= hi
	label.text = "%s\n%s" % [name, "Dostępny — LMB: wejdź" if open else "Zablokowany"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.35, 0.55, 0.85) if open else Color(0.35, 0.35, 0.38)
	$Pick/MeshInstance3D.material_override = mat
