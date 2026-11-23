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
