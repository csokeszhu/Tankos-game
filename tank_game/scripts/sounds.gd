class_name Sounds
extends RefCounted
## Sound helpers. All sounds are synthesized WAVs in res://assets/sounds (tools/make_sounds.py).

static var _cache := {}


static func get_stream(sname: String) -> AudioStream:
	if _cache.has(sname):
		return _cache[sname]
	var path := "res://assets/sounds/%s.wav" % sname
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[sname] = s
	return s


static func loop(sname: String) -> AudioStream:
	var key := sname + "#loop"
	if _cache.has(key):
		return _cache[key]
	var s: AudioStream = get_stream(sname)
	if s is AudioStreamWAV:
		var w: AudioStreamWAV = s.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		var bytes_per := 2 * (2 if w.stereo else 1)
		w.loop_end = int(w.data.size() / bytes_per)
		s = w
	_cache[key] = s
	return s


static func play3d(parent: Node, sname: String, pos: Vector3, vol := 0.0, pitch := 1.0, max_dist := 400.0) -> void:
	if Tank.HEADLESS:
		return
	var s := get_stream(sname)
	if s == null or parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = pitch
	p.max_distance = max_dist
	p.unit_size = 18.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


static func play_ui(parent: Node, sname: String, vol := 0.0, pitch := 1.0) -> void:
	if Tank.HEADLESS:
		return
	var s := get_stream(sname)
	if s == null or parent == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = pitch
	parent.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
