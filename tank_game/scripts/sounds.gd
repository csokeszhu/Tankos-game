class_name Sounds
extends RefCounted
## Sound helpers. All sounds are synthesized WAVs in res://assets/sounds (tools/make_sounds.py).

static var _cache := {}
static var _voices := {}            # host instance id -> {"3d": [...], "ui": [...]}


static func _host_for(parent: Node) -> Node:
	var n: Node = parent
	while n != null:
		if n.is_in_group("fx_host"):
			return n
		n = n.get_parent()
	return null


static func _voice_list(host: Node, kind: String) -> Array:
	var id := host.get_instance_id()
	if not _voices.has(id):
		_voices[id] = {"3d": [], "ui": []}
		host.tree_exiting.connect(_drop_host.bind(id))
	var d: Dictionary = _voices[id]
	return d[kind]


static func _drop_host(id: int) -> void:
	_voices.erase(id)


static func _release_3d(p: AudioStreamPlayer3D, host_id: int, kind: String) -> void:
	if _voices.has(host_id):
		(_voices[host_id][kind] as Array).append(p)


static func _release_ui(p: AudioStreamPlayer, host_id: int, kind: String) -> void:
	if _voices.has(host_id):
		(_voices[host_id][kind] as Array).append(p)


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
	var host := _host_for(parent)
	if host == null:
		# Outside a battle/lobby scene (rare): keep the original one-shot node.
		var legacy := AudioStreamPlayer3D.new()
		legacy.stream = s
		legacy.bus = "SFX"
		legacy.volume_db = vol
		legacy.pitch_scale = pitch
		legacy.max_distance = max_dist
		legacy.unit_size = 18.0
		legacy.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		parent.add_child(legacy)
		legacy.global_position = pos
		legacy.play()
		legacy.finished.connect(legacy.queue_free)
		return
	var voices := _voice_list(host, "3d")
	var p: AudioStreamPlayer3D
	if voices.is_empty():
		p = AudioStreamPlayer3D.new()
		host.add_child(p)
		p.finished.connect(_release_3d.bind(p, host.get_instance_id(), "3d"))
	else:
		p = voices.pop_back()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = vol
	p.pitch_scale = pitch
	p.max_distance = max_dist
	p.unit_size = 18.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.global_position = pos
	p.play()


static func play_ui(parent: Node, sname: String, vol := 0.0, pitch := 1.0) -> void:
	if Tank.HEADLESS:
		return
	var s := get_stream(sname)
	if s == null or parent == null:
		return
	var host := _host_for(parent)
	if host == null:
		var legacy := AudioStreamPlayer.new()
		legacy.stream = s
		legacy.bus = "SFX"
		legacy.volume_db = vol
		legacy.pitch_scale = pitch
		parent.add_child(legacy)
		legacy.play()
		legacy.finished.connect(legacy.queue_free)
		return
	var voices := _voice_list(host, "ui")
	var p: AudioStreamPlayer
	if voices.is_empty():
		p = AudioStreamPlayer.new()
		host.add_child(p)
		p.finished.connect(_release_ui.bind(p, host.get_instance_id(), "ui"))
	else:
		p = voices.pop_back()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = vol
	p.pitch_scale = pitch
	p.play()
