extends RefCounted
class_name VisualTheme
## Procedural StandardMaterial3D + NoiseTexture2D (Godot 4.2). No external assets.
##
## --- Where to assign each material (this project) ---
## - grass()                    → CityHub: `Floor/MeshInstance3D.material_override` (CityHub.gd `_ready`).
## - asphalt()                  → CityHub: road strip `MeshInstance3D` children under `HubDecor` (CityHub.gd `_add_road_strip`).
## - sidewalk_concrete()        → CityHub: sidewalk slabs under `HubDecor` (CityHub.gd `_add_sidewalk_pair`).
## - building_wall_base()       → BuildingEntrance: main volume `Pick/MeshInstance3D` (BuildingEntrance.gd `refresh_lock`).
## - building_roof()            → BuildingEntrance: `RoofMesh` when present (BuildingEntrance.gd `refresh_lock`).
## - building_accent_mat(i)     → BuildingEntrance: `AccentMesh` when present (BuildingEntrance.gd `refresh_lock`).
## - tile_hidden_dark/light()   → Board tiles: optional chess pattern.
## - tile_hidden_uniform()     → Board tiles: single hidden look (default in `Tile.gd`).
## - tile_revealed_safe()       → Board tiles: revealed safe cells (Tile.gd `apply_visual`).
## - tile_mine()                → Board: `Tile/MineDetail.material_override` (Tile.gd `_ready`).
## - tile_flag_pole/cloth()     → Board: `Tile/FlagPole` and `Tile/FlagCloth` (Tile.gd `_ready`).
## - tile_flag_cloth()          → Primary “flag fabric” look (striped procedural noise).
## - danger_mat()               → Board: revealed mine cell top mesh (Tile.gd `apply_visual`).
## - interaction_outline_rim()  → Optional: duplicate slightly enlarged shell around interactable meshes, OR assign as
##                                `StandardMaterial3D.next_pass` on a mesh when the player can interact (hub/building).
##                                Not wired by default — use when you add hover / focus feedback.
## - board_room_floor(), board_frame_wood(), lamp_*, trunk_*, foliage_* → BoardScene / CityHub decor as already used.
##
## Duplicate materials in gameplay code (e.g. per-tile) with `.duplicate()` when you tint instances independently.


const _NOISE_SIZE := 64


static func _noise_tex(p_seed: int, frequency: float = 0.06) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = p_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = frequency
	var tex := NoiseTexture2D.new()
	tex.width = _NOISE_SIZE
	tex.height = _NOISE_SIZE
	tex.seamless = true
	tex.generate_mipmaps = false
	tex.noise = n
	return tex


static func _noise_tex_normal(p_seed: int, frequency: float, bump: float = 4.0) -> NoiseTexture2D:
	var tex := _noise_tex(p_seed, frequency)
	tex.as_normal_map = true
	tex.bump_strength = bump
	return tex


static func _noise_tex_color_ramp(p_seed: int, frequency: float, ramp: Gradient) -> NoiseTexture2D:
	var tex := _noise_tex(p_seed, frequency)
	tex.color_ramp = ramp
	return tex


static func asphalt() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.07, 0.07, 0.08))
	ramp.add_point(0.35, Color(0.1, 0.1, 0.11))
	ramp.add_point(0.65, Color(0.14, 0.14, 0.15))
	ramp.add_point(1.0, Color(0.09, 0.09, 0.1))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(901, 0.09, ramp)
	m.roughness = 0.96
	m.metallic = 0.06
	m.roughness_texture = _noise_tex(911, 0.14)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func sidewalk_concrete() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.52, 0.52, 0.54))
	ramp.add_point(0.5, Color(0.66, 0.66, 0.68))
	ramp.add_point(1.0, Color(0.58, 0.58, 0.6))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(902, 0.11, ramp)
	m.roughness = 0.9
	m.metallic = 0.02
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(912, 0.18, 3.2)
	m.normal_scale = 0.35
	m.roughness_texture = _noise_tex(922, 0.2)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func grass() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.14, 0.36, 0.13))
	ramp.add_point(0.35, Color(0.2, 0.48, 0.18))
	ramp.add_point(0.55, Color(0.26, 0.56, 0.22))
	ramp.add_point(0.75, Color(0.18, 0.44, 0.16))
	ramp.add_point(1.0, Color(0.16, 0.4, 0.14))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(903, 0.038, ramp)
	m.roughness = 0.97
	m.metallic = 0.0
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(913, 0.06, 2.4)
	m.normal_scale = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func building_wall_base() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.42, 0.5, 0.58))
	ramp.add_point(0.28, Color(0.52, 0.58, 0.66))
	ramp.add_point(0.52, Color(0.48, 0.54, 0.62))
	ramp.add_point(0.76, Color(0.56, 0.6, 0.68))
	ramp.add_point(1.0, Color(0.46, 0.52, 0.6))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(904, 0.055, ramp)
	m.roughness = 0.84
	m.metallic = 0.0
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(914, 0.07, 2.8)
	m.normal_scale = 0.28
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func building_roof() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.22, 0.24, 0.28))
	ramp.add_point(0.45, Color(0.3, 0.32, 0.36))
	ramp.add_point(1.0, Color(0.25, 0.27, 0.31))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(905, 0.075, ramp)
	m.roughness = 0.92
	m.metallic = 0.06
	m.roughness_texture = _noise_tex(915, 0.1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func accent_for_building_index(building_index: int) -> Color:
	match clampi(building_index, 0, 3):
		0:
			return Color(0.22, 0.82, 0.42)
		1:
			return Color(1, 0.58, 0.1)
		2:
			return Color(0.98, 0.28, 0.28)
		_:
			return Color(0.62, 0.32, 1)


static func hub_difficulty_short(building_index: int) -> String:
	match clampi(building_index, 0, 3):
		0:
			return "Easy"
		1:
			return "Medium"
		2:
			return "Hard"
		_:
			return "Expert"


static func building_accent_mat(building_index: int) -> StandardMaterial3D:
	var c := accent_for_building_index(building_index)
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.52
	m.metallic = 0.18
	m.emission_enabled = true
	m.emission = c * 0.24
	m.emission_energy_multiplier = 0.58
	m.roughness_texture = _noise_tex(916, 0.22)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func tile_hidden_dark() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.2, 0.24, 0.32))
	ramp.add_point(0.5, Color(0.28, 0.32, 0.42))
	ramp.add_point(1.0, Color(0.22, 0.27, 0.36))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(907, 0.12, ramp)
	m.roughness = 0.78
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(917, 0.25, 2.2)
	m.normal_scale = 0.22
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func tile_hidden_light() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.28, 0.34, 0.44))
	ramp.add_point(0.5, Color(0.36, 0.42, 0.54))
	ramp.add_point(1.0, Color(0.3, 0.36, 0.48))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(908, 0.12, ramp)
	m.roughness = 0.76
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(918, 0.25, 2.2)
	m.normal_scale = 0.22
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func tile_hidden_uniform() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.14, 0.18, 0.26))
	ramp.add_point(0.45, Color(0.2, 0.24, 0.34))
	ramp.add_point(1.0, Color(0.16, 0.2, 0.3))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(919, 0.1, ramp)
	m.roughness = 0.82
	m.metallic = 0.04
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(920, 0.22, 2.0)
	m.normal_scale = 0.22
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func tile_revealed_safe() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.78, 0.84, 0.92))
	ramp.add_point(0.5, Color(0.9, 0.93, 0.98))
	ramp.add_point(1.0, Color(0.84, 0.88, 0.96))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(909, 0.14, ramp)
	m.roughness = 0.58
	m.metallic = 0.06
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(919, 0.28, 1.2)
	m.normal_scale = 0.12
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func tile_mine() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.08, 0.08, 0.09))
	ramp.add_point(0.55, Color(0.14, 0.14, 0.16))
	ramp.add_point(1.0, Color(0.1, 0.1, 0.11))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(920, 0.2, ramp)
	m.roughness = 0.42
	m.metallic = 0.72
	m.roughness_texture = _noise_tex(921, 0.28)
	m.emission_enabled = true
	m.emission = Color(0.75, 0.1, 0.08)
	m.emission_energy_multiplier = 1.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func tile_flag_pole() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.26, 0.2, 0.14))
	ramp.add_point(1.0, Color(0.4, 0.32, 0.24))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(930, 0.24, ramp)
	m.roughness = 0.92
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(931, 0.4, 2.0)
	m.normal_scale = 0.2
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func tile_flag_cloth() -> StandardMaterial3D:
	## Striped / mottled red flag fabric from high-frequency ramped noise (no textures on disk).
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.55, 0.08, 0.08))
	ramp.add_point(0.12, Color(0.92, 0.18, 0.14))
	ramp.add_point(0.22, Color(0.65, 0.1, 0.1))
	ramp.add_point(0.35, Color(0.95, 0.22, 0.16))
	ramp.add_point(0.48, Color(0.58, 0.12, 0.1))
	ramp.add_point(0.62, Color(0.98, 0.24, 0.18))
	ramp.add_point(0.78, Color(0.62, 0.12, 0.1))
	ramp.add_point(1.0, Color(0.88, 0.16, 0.14))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(932, 0.28, ramp)
	m.roughness = 0.58
	m.emission_enabled = true
	m.emission = Color(0.35, 0.04, 0.04)
	m.emission_energy_multiplier = 0.4
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(933, 0.45, 1.8)
	m.normal_scale = 0.18
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


## Cyan rim + faint emission for “can interact” shells or `material.next_pass` overlays.
static func interaction_outline_rim() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.albedo_color = Color(0.5, 0.85, 1.0, 0.12)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.emission_enabled = true
	m.emission = Color(0.25, 0.75, 1.0)
	m.emission_energy_multiplier = 0.45
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.65
	m.roughness = 0.45
	m.metallic = 0.2
	return m


static func danger_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.roughness = 0.48
	m.metallic = 0.25
	m.emission_enabled = true
	m.emission = Color(0.45, 0.05, 0.04)
	m.emission_energy_multiplier = 0.55
	m.albedo_texture = _noise_tex_color_ramp(940, 0.22, _hot_spot_ramp())
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func _hot_spot_ramp() -> Gradient:
	var g := Gradient.new()
	g.add_point(0.0, Color(0.55, 0.1, 0.08))
	g.add_point(0.5, Color(0.9, 0.14, 0.1))
	g.add_point(1.0, Color(0.65, 0.1, 0.08))
	return g


static func safe_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.18, 0.65, 0.32)
	m.roughness = 0.55
	m.emission_enabled = true
	m.emission = Color(0.05, 0.25, 0.08)
	m.emission_energy_multiplier = 0.25
	return m


static func board_room_floor(building_index: int = 0) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.24, 0.26, 0.3).lerp(accent, 0.04))
	ramp.add_point(0.45, Color(0.34, 0.36, 0.4).lerp(accent, 0.06))
	ramp.add_point(1.0, Color(0.28, 0.3, 0.34).lerp(accent, 0.05))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(906 + building_index, 0.07, ramp)
	m.roughness = 0.88
	m.metallic = 0.06
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(960 + building_index, 0.1, 2.0)
	m.normal_scale = 0.22
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func board_room_wall(building_index: int) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.2, 0.22, 0.28).lerp(accent.darkened(0.55), 0.18))
	ramp.add_point(0.5, Color(0.3, 0.32, 0.38).lerp(accent.darkened(0.4), 0.14))
	ramp.add_point(1.0, Color(0.24, 0.26, 0.32).lerp(accent.darkened(0.48), 0.16))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(962 + building_index, 0.055, ramp)
	m.roughness = 0.92
	m.metallic = 0.04
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(972 + building_index, 0.08, 1.8)
	m.normal_scale = 0.18
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func board_room_ceiling(building_index: int) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.14, 0.15, 0.18).lerp(accent.darkened(0.7), 0.12)
	m.roughness = 0.96
	m.metallic = 0.02
	m.emission_enabled = true
	m.emission = accent * 0.08
	m.emission_energy_multiplier = 0.35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func board_pedestal(building_index: int) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.2, 0.21, 0.24))
	ramp.add_point(0.5, Color(0.28, 0.29, 0.34).lerp(accent.darkened(0.62), 0.06))
	ramp.add_point(1.0, Color(0.22, 0.23, 0.27))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.34, 0.38).lerp(accent.darkened(0.55), 0.05)
	m.albedo_texture = _noise_tex_color_ramp(982 + building_index, 0.09, ramp)
	m.roughness = 0.82
	m.metallic = 0.1
	m.emission_enabled = true
	m.emission = accent * 0.04
	m.emission_energy_multiplier = 0.12
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func board_accent_strip(building_index: int) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var m := StandardMaterial3D.new()
	m.albedo_color = accent
	m.roughness = 0.42
	m.metallic = 0.28
	m.emission_enabled = true
	m.emission = accent
	m.emission_energy_multiplier = 0.95
	return m


static func board_frame_wood(building_index: int = 0) -> StandardMaterial3D:
	var accent := accent_for_building_index(building_index)
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.28, 0.18, 0.1).lerp(accent.darkened(0.35), 0.08))
	ramp.add_point(0.5, Color(0.42, 0.3, 0.18).lerp(accent.darkened(0.25), 0.1))
	ramp.add_point(1.0, Color(0.32, 0.22, 0.13).lerp(accent.darkened(0.3), 0.08))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(961 + building_index, 0.1, ramp)
	m.roughness = 0.76
	m.metallic = 0.08
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func trunk_bark() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.22, 0.14)
	m.roughness = 0.95
	m.albedo_texture = _noise_tex_color_ramp(950, 0.14, _bark_ramp())
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func _bark_ramp() -> Gradient:
	var g := Gradient.new()
	g.add_point(0.0, Color(0.22, 0.15, 0.1))
	g.add_point(0.5, Color(0.36, 0.26, 0.16))
	g.add_point(1.0, Color(0.28, 0.2, 0.12))
	return g


static func foliage_lowpoly() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.1, 0.42, 0.14))
	ramp.add_point(0.5, Color(0.18, 0.55, 0.22))
	ramp.add_point(1.0, Color(0.12, 0.48, 0.16))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(951, 0.06, ramp)
	m.roughness = 0.92
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func lamp_metal() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.22, 0.24)
	m.metallic = 0.75
	m.roughness = 0.35
	m.roughness_texture = _noise_tex(952, 0.25)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func lamp_glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.92, 0.55)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.85, 0.35)
	m.emission_energy_multiplier = 2.0
	return m


static func with_smooth_filter(mat: StandardMaterial3D) -> StandardMaterial3D:
	var m := mat.duplicate() as StandardMaterial3D
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func hub_plaza_stone() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.46, 0.48, 0.52))
	ramp.add_point(0.35, Color(0.58, 0.6, 0.64))
	ramp.add_point(0.62, Color(0.52, 0.54, 0.58))
	ramp.add_point(1.0, Color(0.48, 0.5, 0.54))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(953, 0.08, ramp)
	m.roughness = 0.88
	m.metallic = 0.04
	m.normal_enabled = true
	m.normal_texture = _noise_tex_normal(954, 0.14, 2.6)
	m.normal_scale = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func hub_road_marking() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.94, 0.98)
	m.roughness = 0.72
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = Color(0.95, 0.97, 1.0)
	m.emission_energy_multiplier = 0.08
	return m


static func hub_fountain_water() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.18, 0.48, 0.82, 0.72)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.12
	m.emission_enabled = true
	m.emission = Color(0.2, 0.55, 0.95)
	m.emission_energy_multiplier = 0.35
	return m


static func hub_window_glass(accent: Color, lit: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var glow := accent.lightened(0.35) if lit else Color(0.14, 0.16, 0.2)
	m.albedo_color = Color(glow.r, glow.g, glow.b, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.18
	m.metallic = 0.42
	m.emission_enabled = lit
	m.emission = accent * 0.55
	m.emission_energy_multiplier = 0.85 if lit else 0.0
	return m


static func hub_grass_tuft() -> StandardMaterial3D:
	var ramp := Gradient.new()
	ramp.add_point(0.0, Color(0.12, 0.4, 0.12))
	ramp.add_point(0.5, Color(0.2, 0.58, 0.18))
	ramp.add_point(1.0, Color(0.14, 0.48, 0.14))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex_color_ramp(955, 0.18, ramp)
	m.roughness = 0.94
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func make_board_environment(building_index: int = 0) -> Environment:
	var accent := accent_for_building_index(building_index)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	_apply_board_room_sky(env, building_index)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.56, 0.6, 0.68).lerp(accent, 0.08)
	env.ambient_light_energy = 0.68
	env.ambient_light_sky_contribution = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.8
	env.tonemap_exposure = 1.1
	env.ssr_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 1.42
	env.ssao_intensity = 2.35
	env.sdfgi_enabled = false
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.006
	env.fog_light_color = Color(0.5, 0.58, 0.72).lerp(accent, 0.08)
	env.fog_light_energy = 0.48
	env.fog_aerial_perspective = 0.14
	env.fog_sky_affect = 0.28
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.78
	env.glow_bloom = 0.035
	env.glow_hdr_threshold = 0.95
	return env


static func make_city_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	_apply_city_plaza_sky(env)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.58, 0.6, 0.72)
	env.ambient_light_energy = 0.64
	env.ambient_light_sky_contribution = 0.82
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.2
	env.tonemap_exposure = 1.08
	env.ssao_enabled = true
	env.ssao_radius = 1.55
	env.ssao_intensity = 2.05
	env.sdfgi_enabled = false
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.016
	env.fog_light_color = Color(0.62, 0.74, 0.96)
	env.fog_light_energy = 0.72
	env.fog_aerial_perspective = 0.42
	env.fog_sky_affect = 0.62
	env.fog_sun_scatter = 0.18
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_strength = 0.88
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.92
	return env


static func _apply_city_plaza_sky(env: Environment) -> void:
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.08, 0.14, 0.38)
	mat.sky_horizon_color = Color(0.55, 0.68, 0.94)
	mat.ground_bottom_color = Color(0.1, 0.12, 0.14)
	mat.ground_horizon_color = Color(0.34, 0.4, 0.46)
	mat.sun_angle_max = 38.0
	mat.sun_curve = 0.12
	mat.energy_multiplier = 1.18
	sky.sky_material = mat
	env.sky = sky


static func _apply_board_room_sky(env: Environment, building_index: int = 0) -> void:
	var accent := accent_for_building_index(building_index)
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.22, 0.26, 0.34).lerp(accent.darkened(0.55), 0.12)
	mat.sky_horizon_color = Color(0.46, 0.52, 0.64).lerp(accent.darkened(0.35), 0.1)
	mat.ground_bottom_color = Color(0.16, 0.17, 0.2)
	mat.ground_horizon_color = Color(0.32, 0.35, 0.42).lerp(accent.darkened(0.45), 0.08)
	mat.sun_angle_max = 62.0
	mat.sun_curve = 0.14
	mat.energy_multiplier = 1.05
	sky.sky_material = mat
	env.sky = sky


## Multiplies facade albedo tint so hub buildings read differently at a glance.
static func building_facade_albedo_tint(building_index: int) -> Color:
	match clampi(building_index, 0, 3):
		0:
			return Color(0.9, 0.98, 0.93)
		1:
			return Color(1.0, 0.96, 0.9)
		2:
			return Color(1.0, 0.92, 0.92)
		_:
			return Color(0.93, 0.9, 1.0)
