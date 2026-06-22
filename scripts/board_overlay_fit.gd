extends Control
## Keeps centered result/mine panels within the viewport at 720p–1080p widths.

func _ready() -> void:
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_refit)
	_refit()


func _refit() -> void:
	var w: float = get_viewport().get_visible_rect().size.x
	var half := clampf(w * 0.22, 200.0, 420.0)
	for c in get_children():
		if c is Panel:
			var p := c as Panel
			p.offset_left = -half
			p.offset_right = half
