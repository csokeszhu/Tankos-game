extends Node
## Headless regression test for the effect/audio pools. Run with:
##   godot --headless --path tank_game res://tests/test_pools.tscn


func _ready() -> void:
	Tank.HEADLESS = false       # exercise the visual-effect code in the dummy headless renderer
	var host := Node3D.new()
	host.name = "TestHost"
	host.add_to_group("fx_host")
	add_child(host)
	await get_tree().process_frame

	var xf := Transform3D(Basis.IDENTITY, Vector3(0, 1, 0))
	FX.muzzle_flash(host, xf, true)
	FX.ground_blast(host, Vector3(0, 0, 0), _FlatTerrain.new())
	FX.sparks(host, Vector3.UP, Vector3.UP, 45, 15.0)
	FX.penetration(host, Vector3.UP, Vector3.UP)
	FX.ricochet_streak(host, Vector3.UP, Vector3.UP)
	FX.dirt_hit(host, Vector3.UP)
	FX.explosion(host, Vector3.UP, 1.0)
	FX.smoke_trail(host)

	var pool := host.get_node_or_null("FXPool") as FXPool
	assert(pool != null, "FXPool should be created under the host")
	assert(pool._active_particles.size() > 0, "effects should be active after creation")
	var created_active: int = pool._active_particles.size()
	var created_nodes: int = pool.get_child_count()
	FX.cancel_active(host)
	assert(pool._active_particles.is_empty(), "cancel_active should release every emitter")
	FX.muzzle_flash(host, xf, true)
	FX.explosion(host, Vector3.UP, 1.0)
	assert(pool.get_child_count() == created_nodes, "replaying effects must reuse pooled nodes")
	assert(pool._active_particles.size() > 0, "replayed effects should be active")
	FX.cancel_active(host)
	print("POOL_TEST particles_active=%d nodes=%d reused=true" % [created_active, created_nodes])

	Sounds.play_ui(host, "click", -6.0)
	Sounds.play3d(host, "shot_heavy", Vector3.ZERO, 0.0, 1.0, 300.0)
	Sounds.play3d(host, "shot_heavy", Vector3(1, 0, 0), 0.0, 1.0, 300.0)
	var id := host.get_instance_id()
	assert(Sounds._voices.has(id), "audio pool should be registered")
	var voices_before := host.get_child_count()
	# The dummy headless audio driver does not advance playback, so complete the voices
	# explicitly to exercise the pool's release/reuse path.
	for c in host.get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.emit_signal("finished")
	await get_tree().process_frame
	Sounds.play3d(host, "nonpen", Vector3(1, 0, 0), 0.0, 1.0, 300.0)
	Sounds.play_ui(host, "click", -6.0)
	assert(host.get_child_count() == voices_before, "replayed sounds must reuse pooled players")
	assert((Sounds._voices[id]["3d"] as Array).size() + (Sounds._voices[id]["ui"] as Array).size() > 0,
		"finished sounds should return to the pool")
	print("POOL_TEST audio_nodes=%d idle_3d=%d idle_ui=%d reused=true" % [
		host.get_child_count(), (Sounds._voices[id]["3d"] as Array).size(),
		(Sounds._voices[id]["ui"] as Array).size()])
	get_tree().quit()


class _FlatTerrain:
	extends Node
	func height_at(_x: float, _z: float) -> float:
		return 0.0
