class_name OfficeDesk
extends Node3D

## Keep the inlay and the tools just outside the playable grid on any board size.
func fit_to_grid(grid_size: Vector2, top_y: float) -> void:
	position.y = top_y
	var top: MeshInstance3D = $Desktop
	var slab := top.mesh as BoxMesh
	slab.size = Vector3(grid_size.x + 4.8, 0.16, grid_size.y + 1.65)
	var surface: ShaderMaterial = top.material_override
	surface.set_shader_parameter(&"grid_half", grid_size * 0.5)
	$Drawing.position.x = grid_size.x * 0.5 + 1.25
	$Instruments.position.x = -grid_size.x * 0.5 - 1.24
	var legs := MultiMeshInstance3D.new()
	var feet := MultiMesh.new()
	feet.transform_format = MultiMesh.TRANSFORM_3D
	var post := BoxMesh.new()
	post.size = Vector3(0.16, 0.85, 0.16)
	feet.mesh = post
	feet.instance_count = 4
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("#3a3835")
	finish.metallic = 0.35
	legs.material_override = finish
	for i in 4:
		var corner := Vector2(1 if i & 1 else -1, 1 if i & 2 else -1)
		var foot := corner * (Vector2(slab.size.x, slab.size.z) * 0.5 - Vector2(0.27, 0.22))
		feet.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(foot.x, -0.575, foot.y)))
	legs.multimesh = feet
	add_child(legs)
