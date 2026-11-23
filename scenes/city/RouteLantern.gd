class_name RouteLantern
extends Node3D

@onready var _glass: StandardMaterial3D = $Glass.material_override
@onready var _pool: OmniLight3D = $Pool
var _fade: Tween


func set_power(power: float) -> void:
	_glass.albedo_color = Color("#605e58").lerp(Color("#ffdaa1"), power)
	_glass.emission_energy_multiplier = 1.75 * power
	_pool.light_energy = 0.85 * power
	_pool.visible = power > 0.001


func ignite() -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade.tween_method(set_power, 0.0, 1.0, 0.32)
