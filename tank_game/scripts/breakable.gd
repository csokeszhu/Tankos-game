extends StaticBody3D
## Trees and fence segments: a tank driving into them knocks them over (WoT-style destructibles).
## Their visible meshes live in the terrain's MultiMesh batches; batch_refs keeps [ref, local transform]
## so the falling animation can move those instances too.

var broken := false
var extra_bodies: Array = []
var batch_refs: Array = []
var terrain_ref: Node = null


func _sync() -> void:
	if terrain_ref == null:
		return
	for r in batch_refs:
		terrain_ref.batch_set(r[0], global_transform * r[1])


func knock_down(push_dir: Vector3, _by: Node) -> void:
	if broken:
		return
	broken = true
	collision_layer = 0
	for b in extra_bodies:
		if is_instance_valid(b):
			b.collision_layer = 0
	var d := push_dir
	d.y = 0.0
	if d.length() < 0.01:
		d = Vector3.FORWARD
	d = d.normalized()
	var axis := Vector3.UP.cross(d).normalized()
	var start := global_transform
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void:
		global_transform = Transform3D(Basis(axis, a) * start.basis, start.origin)
		_sync()
	, 0.0, deg_to_rad(84.0), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(a: float) -> void:
		global_transform = Transform3D(Basis(axis, a) * start.basis, start.origin)
		_sync()
	, deg_to_rad(84.0), deg_to_rad(80.0), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var p := get_parent()
	if p:
		Sounds.play3d(p, "ground", global_position, -10.0, 1.6, 120.0)


func on_shell_hit(_pos: Vector3, dir: Vector3) -> void:
	if is_in_group("fragile"):
		knock_down(dir, null)
