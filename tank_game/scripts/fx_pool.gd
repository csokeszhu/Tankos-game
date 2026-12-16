class_name FXPool
extends Node
## Per-scene pool for one-shot particle systems and flash lights.
## Effects keep their nodes, GPU buffers and materials; only position and a few runtime
## properties change between uses. The pool is owned by the battle/lobby warm-up scene, so
## leaving the scene frees every node and nothing leaks between battles.

var _idle_particles := {}          # recipe key -> Array[GPUParticles3D]
var _active_particles := {}        # GPUParticles3D -> recipe key
var _idle_lights: Array[OmniLight3D] = []
var _active_lights: Array = []     # [light, initial_energy, remaining, duration]


func acquire_particle(key: String) -> GPUParticles3D:
	var list: Array = _idle_particles.get(key, [])
	if list.is_empty():
		return null
	var p := list.pop_back() as GPUParticles3D
	_active_particles[p] = key
	p.visible = true
	return p


## First use of a recipe: take ownership of a freshly built emitter and make it active.
func adopt_particle(key: String, p: GPUParticles3D) -> GPUParticles3D:
	add_child(p)
	p.visible = true
	p.finished.connect(_on_particle_finished.bind(p))
	_active_particles[p] = key
	return p


func _on_particle_finished(p: GPUParticles3D) -> void:
	if not _active_particles.has(p):
		return
	var key: String = str(_active_particles[p])
	_active_particles.erase(p)
	p.visible = false
	p.emitting = false
	if not _idle_particles.has(key):
		_idle_particles[key] = []
	_idle_particles[key].append(p)


## Stop everything that is still playing (used after pre-warming behind a loading screen).
func cancel_all() -> void:
	for p in _active_particles.keys():
		var node := p as GPUParticles3D
		if not is_instance_valid(node):
			continue
		var key: String = str(_active_particles[p])
		node.emitting = false
		node.visible = false
		if not _idle_particles.has(key):
			_idle_particles[key] = []
		_idle_particles[key].append(node)
	_active_particles.clear()
	for a in _active_lights:
		var l := a[0] as OmniLight3D
		if is_instance_valid(l):
			l.visible = false
			l.light_energy = 0.0
			_idle_lights.append(l)
	_active_lights.clear()


func flash_light(pos: Vector3, color: Color, energy: float, radius: float, dur: float) -> void:
	var l: OmniLight3D
	if _idle_lights.is_empty():
		l = OmniLight3D.new()
		l.shadow_enabled = false
		add_child(l)
	else:
		l = _idle_lights.pop_back()
	l.visible = true
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.global_position = pos
	_active_lights.append([l, energy, dur, maxf(dur, 0.001)])


func _process(dt: float) -> void:
	if _active_lights.is_empty():
		return
	for i in range(_active_lights.size() - 1, -1, -1):
		var a: Array = _active_lights[i]
		a[2] = float(a[2]) - dt
		if float(a[2]) <= 0.0:
			var done := a[0] as OmniLight3D
			done.visible = false
			done.light_energy = 0.0
			_idle_lights.append(done)
			_active_lights.remove_at(i)
		else:
			var l := a[0] as OmniLight3D
			l.light_energy = float(a[1]) * clampf(float(a[2]) / float(a[3]), 0.0, 1.0)
