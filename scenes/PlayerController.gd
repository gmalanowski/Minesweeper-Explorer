class_name PlayerController
extends CharacterBody3D
## First-person movement + look + jump + interact (E) + pause (ESC).
##
## Attach this script to the root CharacterBody3D node named `Player` in `Player.tscn`.
## Required children: CollisionShape3D, Camera3D, InteractionArea3D (with its own CollisionShape3D).

# --- Movement / look (tune in Inspector) -------------------------------------------------
@export var move_speed: float = 6.0
@export var mouse_sensitivity: float = 0.0022
## If false (e.g. on BoardScene), mouse is free for clicking tiles; no look from mouse motion.
@export var mouse_look_enabled: bool = true
@export var jump_velocity: float = 4.5
## If false, the jump action does nothing.
@export var jump_enabled: bool = true
@export var gravity: float = 12.0
@export var camera_bob_enabled: bool = true
@export var camera_bob_amplitude: float = 0.034
@export var camera_bob_frequency_hz: float = 1.85

# --- Interaction ------------------------------------------------------------------------
## Max distance (m) for camera-forward raycast onto building colliders (layer mask 8).
@export var interact_max_distance: float = 5.0
@export var interact_collision_mask: int = 8

@export var hub_bounds_half: float = 37.8
@export var hub_fall_respawn: Vector3 = Vector3(0.0, 0.2, 15.0)

var _proximity_building_index: int = -1
var _cam_bob_phase: float = 0.0
var _cam_base_y: float = 1.55


func _ready() -> void:
	add_to_group(&"player")
	var cam := $Camera3D as Camera3D
	if cam:
		_cam_base_y = cam.position.y
	_apply_mouse_mode_from_look_setting()


func _apply_mouse_mode_from_look_setting() -> void:
	if mouse_look_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if not mouse_look_enabled:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		var cam := $Camera3D as Camera3D
		if cam == null:
			return
		cam.rotate_x(-event.relative.y * mouse_sensitivity)
		cam.rotation.x = clampf(cam.rotation.x, -1.25, 1.25)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed(&"ui_cancel"):
		var vp_cancel := get_viewport()
		if _can_pause():
			GameManager.pause_game()
		if vp_cancel:
			vp_cancel.set_input_as_handled()
		return
	if event.is_action_pressed(&"interact"):
		## Cache before `_try_interact()` — `start_level()` can free this node; then `get_viewport()` is null.
		var vp_interact := get_viewport()
		_try_interact()
		if vp_interact:
			vp_interact.set_input_as_handled()


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	var x := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var y := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var ib := Vector2(x, y)
	var dir := (transform.basis * Vector3(ib.x, 0.0, ib.y)).normalized()
	velocity.x = dir.x * move_speed
	velocity.z = dir.z * move_speed
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	if jump_enabled and Input.is_action_just_pressed(&"jump") and is_on_floor():
		velocity.y = jump_velocity
	move_and_slide()
	if GameManager.game_state == GameManager.GameState.CITY:
		_enforce_city_bounds()
	_update_proximity_building()
	_update_camera_bob(delta)
	if GameManager.game_state == GameManager.GameState.CITY:
		_update_hub_hover_ray()


func _enforce_city_bounds() -> void:
	var p := global_position
	var changed := false
	var half := hub_bounds_half
	if p.x < -half or p.x > half:
		p.x = clampf(p.x, -half, half)
		changed = true
	if p.z < -half or p.z > half:
		p.z = clampf(p.z, -half, half)
		changed = true
	if p.y < -2.0:
		p = hub_fall_respawn
		changed = true
	if changed:
		global_position = p
		velocity = Vector3.ZERO


func _update_camera_bob(delta: float) -> void:
	if not camera_bob_enabled:
		return
	var cam := $Camera3D as Camera3D
	if cam == null:
		return
	var spd := Vector3(velocity.x, 0.0, velocity.z).length()
	if is_on_floor() and spd > 0.25:
		_cam_bob_phase += delta * TAU * camera_bob_frequency_hz * clampf(spd / move_speed, 0.35, 1.05)
		cam.position.y = _cam_base_y + sin(_cam_bob_phase) * camera_bob_amplitude
	else:
		_cam_bob_phase = 0.0
		cam.position.y = lerpf(cam.position.y, _cam_base_y, clampf(delta * 12.0, 0.0, 1.0))


func _update_hub_hover_ray() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if not scene.has_method(&"set_hub_building_hover"):
		return
	var cam := $Camera3D as Camera3D
	if cam == null:
		scene.set_hub_building_hover(-1)
		return
	var from := cam.global_position
	var to := from + (-cam.global_transform.basis.z) * interact_max_distance
	var w3 := get_world_3d()
	if w3 == null:
		scene.set_hub_building_hover(-1)
		return
	var space := w3.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = interact_collision_mask
	var hit := space.intersect_ray(q)
	var idx: int = -1
	if not hit.is_empty():
		var col: Object = hit.collider
		if col is CollisionObject3D and col.is_in_group(&"hub_building_pick"):
			idx = int(col.get_meta(&"building_index", -1))
	if idx >= 0 and not GameManager.is_building_enterable(idx):
		idx = -1
	scene.set_hub_building_hover(idx)


func _update_proximity_building() -> void:
	var area := $InteractionArea3D as Area3D
	if area == null:
		_proximity_building_index = -1
		return
	_proximity_building_index = -1
	for b in area.get_overlapping_bodies():
		if b is CollisionObject3D and b.is_in_group(&"hub_building_pick"):
			_proximity_building_index = int(b.get_meta(&"building_index", -1))
			return


func _can_pause() -> bool:
	var scene := get_tree().current_scene
	if scene and scene.has_method(&"player_can_pause"):
		return scene.player_can_pause()
	return true


func _try_interact() -> void:
	if GameManager.game_state != GameManager.GameState.CITY:
		return
	var scene := get_tree().current_scene
	if scene and scene.has_method(&"hub_try_interact") and scene.hub_try_interact():
		return
	var cam := $Camera3D as Camera3D
	if cam == null:
		return
	var from := cam.global_position
	var to := from + (-cam.global_transform.basis.z) * interact_max_distance
	var w3 := get_world_3d()
	if w3 == null:
		return
	var space := w3.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = interact_collision_mask
	var hit := space.intersect_ray(q)
	var idx: int = -1
	if not hit.is_empty():
		var col: Object = hit.collider
		if col is CollisionObject3D and col.is_in_group(&"hub_building_pick"):
			idx = int(col.get_meta(&"building_index", -1))
	if idx < 0 and _proximity_building_index >= 0:
		idx = _proximity_building_index
	if idx >= 0 and GameManager.is_building_enterable(idx):
		GameManager.start_level({"building_index": idx})
