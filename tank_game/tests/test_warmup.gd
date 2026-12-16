extends Node
## Exercises the lobby warm-up path (terrain, lighting, shared effect catalog, pool cleanup).


func _ready() -> void:
	Tank.HEADLESS = false
	var warm := Node3D.new()
	warm.set_script(load("res://scripts/warmup.gd"))
	add_child(warm)
	var waited := 0.0
	while not warm.done and waited < 40.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	assert(warm.done, "warmup did not finish")
	assert(warm.terrain != null, "warmup should have a terrain")
	var pool := warm.get_node_or_null("FXPool") as FXPool
	assert(pool != null, "warmup should own an effect pool")
	assert(pool._active_particles.is_empty(), "warmup must cancel active pooled emitters")
	print("WARMUP_TEST ok pool_nodes=%d" % pool.get_child_count())
	get_tree().quit()
