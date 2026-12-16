extends Node
## Verifies the light-culling helper against a real camera frustum.


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.far = 100.0
	cam.global_position = Vector3.ZERO
	cam.look_at(Vector3(0, 0, -10), Vector3.UP)
	await get_tree().process_frame
	assert(FX._sphere_in_view(self, Vector3(0, 0, -10), 1.0), "object in front should be visible")
	assert(not FX._sphere_in_view(self, Vector3(0, 0, 10), 1.0), "object behind camera should be culled")
	assert(not FX._sphere_in_view(self, Vector3(0, 0, -500), 1.0), "object beyond far plane should be culled")
	assert(not FX._sphere_in_view(self, Vector3(70, 0, -10), 1.0), "object outside the side plane should be culled")
	assert(FX._sphere_in_view(self, Vector3(0, 0, -96), 8.0), "sphere touching the far plane must not be culled")
	print("FRUSTUM_TEST ok")
	get_tree().quit()
