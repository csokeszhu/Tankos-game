extends Node3D
## "Kurszki sztyepp" map: procedural heightfield (fixed seed - always the same map), village, hill,
## ravine, roads, vegetation, bases, map border, AI navigation grid and minimap image.

const SIZE := 800.0
const HALF := 400.0
const RES := 257
const CELL := SIZE / (RES - 1)
const PLAY := 345.0
const BASE_R := 25.0
const BASES := [Vector3(-300, 0, 0), Vector3(300, 0, 0)]

var heights := PackedFloat32Array()
var road := PackedFloat32Array()
var obstacles: Array = []          # {p: Vector2, r: float}
var astar := AStar2D.new()
var nav_step := 15.0
var nav_n := 0
var minimap_tex: ImageTexture
var house_rects: Array = []
var visual_only := true

var n_big := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_small := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

const ROADS := [
	[Vector2(-330, 0), Vector2(-260, -60), Vector2(-200, -150), Vector2(-120, -232), Vector2(120, -232), Vector2(200, -150), Vector2(260, -60), Vector2(330, 0)],
	[Vector2(-330, 0), Vector2(-250, 90), Vector2(-150, 160), Vector2(-40, 172), Vector2(60, 168), Vector2(170, 150), Vector2(250, 90), Vector2(330, 0)],
	[Vector2(-300, 0), Vector2(-170, -18), Vector2(-60, -40), Vector2(60, -30), Vector2(170, 12), Vector2(300, 0)],
]


func generate(simulation_only := false) -> void:
	visual_only = not simulation_only
	rng.seed = 1943
	n_big.seed = 7
	n_big.frequency = 1.0 / 230.0
	n_big.fractal_octaves = 3
	n_mid.seed = 11
	n_mid.frequency = 1.0 / 60.0
	n_mid.fractal_octaves = 3
	n_small.seed = 23
	n_small.frequency = 1.0 / 14.0
	var t0 := Time.get_ticks_msec()
	_build_heights()
	if visual_only:
		_build_mesh()
	_build_collision()
	_build_border()
	_build_bases()
	batching = visual_only
	_build_village()
	_build_trees_and_bushes()
	_build_rocks_and_hay()
	if visual_only:
		_flush_batches()
		_build_grass()
	_build_nav()
	if visual_only:
		_build_minimap()
	print("terrain generated%s in %d ms" % ["" if visual_only else " (simulation only)", Time.get_ticks_msec() - t0])


# ============================================================================ heights
static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func road_dist(p: Vector2) -> float:
	var d := 1e9
	for r: Array in ROADS:
		for i in r.size() - 1:
			d = min(d, _dist_seg(p, r[i], r[i + 1]))
	return d


func _raw(x: float, z: float) -> float:
	var h := n_big.get_noise_2d(x, z) * 7.0 + n_mid.get_noise_2d(x, z) * 2.2 + n_small.get_noise_2d(x, z) * 0.35
	# central hill ("Hill 252")
	h += 17.0 * exp(-((x - 10.0) ** 2 + (z + 5.0) ** 2) / (2.0 * 78.0 ** 2))
	# low ridge between hill and village, broken into knolls - cover for the middle lane
	h += 4.5 * exp(-((z + 125.0) ** 2) / (2.0 * 13.0 ** 2)) * _smooth(190.0, 70.0, absf(x)) * (0.55 + 0.45 * sin(x / 21.0))
	# southern ravine (meandering)
	var zc := 228.0 + 22.0 * sin(x / 64.0)
	h -= 8.0 * exp(-((z - zc) ** 2) / (2.0 * 20.0 ** 2)) * _smooth(360.0, 250.0, absf(x))
	# rim hills around the map edge (out of bounds)
	var e := maxf(absf(x), absf(z))
	h += _smooth(335.0, 400.0, e) * 26.0
	return h


func _build_heights() -> void:
	heights.resize(RES * RES)
	road.resize(RES * RES)
	var vill := Vector2(0, -232)
	for j in RES:
		for i in RES:
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var h := _raw(x, z)
			var p := Vector2(x, z)
			# flatten bases
			for b: Vector3 in BASES:
				var d := p.distance_to(Vector2(b.x, b.z))
				var w := _smooth(70.0, 35.0, d)
				h = lerpf(h, _raw(b.x, b.z) * 0.6, w)
			# flatten village plateau
			var dv := Vector2(absf(x - vill.x) / 175.0, absf(z - vill.y) / 55.0).length()
			h = lerpf(h, 1.5 + n_mid.get_noise_2d(x, z) * 0.6, _smooth(1.25, 0.8, dv))
			var rd := road_dist(p)
			road[j * RES + i] = _smooth(6.5, 2.5, rd)
			heights[j * RES + i] = h
	# smooth along roads a bit (cut slightly into the ground)
	var src := heights.duplicate()
	for j in range(1, RES - 1):
		for i in range(1, RES - 1):
			var k := j * RES + i
			var r := road[k]
			if r > 0.01:
				var avg := (src[k - 1] + src[k + 1] + src[k - RES] + src[k + RES] + src[k]) / 5.0
				heights[k] = lerpf(src[k], avg - 0.25, r)


func height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, RES - 1.001)
	var fz := clampf((z + HALF) / CELL, 0.0, RES - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * RES + i
	var h00 := heights[k]
	var h10 := heights[k + 1]
	var h01 := heights[k + RES]
	var h11 := heights[k + RES + 1]
	# match the mesh triangulation (diagonal from (0,0) to (1,1))
	if tx > tz:
		return h00 + (h10 - h00) * tx + (h11 - h10) * tz
	return h00 + (h11 - h01) * tx + (h01 - h00) * tz


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.5
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func road_at(x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / CELL)), 0, RES - 1)
	var j := clampi(int(round((z + HALF) / CELL)), 0, RES - 1)
	return road[j * RES + i]


# ============================================================================ mesh & material
func _build_mesh() -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.resize(RES * RES)
	norms.resize(RES * RES)
	uvs.resize(RES * RES)
	cols.resize(RES * RES)
	for j in RES:
		for i in RES:
			var k := j * RES + i
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			verts[k] = Vector3(x, heights[k], z)
			var hl := heights[k - 1] if i > 0 else heights[k]
			var hr := heights[k + 1] if i < RES - 1 else heights[k]
			var hd := heights[k - RES] if j > 0 else heights[k]
			var hu := heights[k + RES] if j < RES - 1 else heights[k]
			norms[k] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			uvs[k] = Vector2(float(i) / (RES - 1), float(j) / (RES - 1))
			cols[k] = Color(road[k], 0, 0)
	var idx := PackedInt32Array()
	idx.resize((RES - 1) * (RES - 1) * 6)
	var n := 0
	for j in RES - 1:
		for i in RES - 1:
			var a := j * RES + i
			var b := a + 1
			var c := a + RES
			var d := c + 1
			idx[n] = a; idx[n + 1] = b; idx[n + 2] = d
			idx[n + 3] = a; idx[n + 4] = d; idx[n + 5] = c
			n += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = am
	mi.material_override = _terrain_material()
	add_child(mi)


func _noise_tex(freq: float, seed_: int, size := 512) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.seed = seed_
	fn.frequency = freq
	fn.fractal_octaves = 5
	nt.noise = fn
	nt.seamless = true
	nt.width = size
	nt.height = size
	nt.generate_mipmaps = true
	return nt


func _terrain_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D noise_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_b : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying float roadm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	roadm = COLOR.r;
}
void fragment() {
	float n1 = texture(noise_a, wpos.xz * 0.0025).r;
	float n2 = texture(noise_a, wpos.xz * 0.021).r;
	float n3 = texture(noise_b, wpos.xz * 0.21).r;
	float n4 = texture(noise_b, wpos.xz * 1.3).r;
	vec3 grass_a = vec3(0.075, 0.095, 0.03);
	vec3 grass_b = vec3(0.15, 0.135, 0.045);
	vec3 dry = vec3(0.22, 0.17, 0.075);
	vec3 dirt = vec3(0.19, 0.14, 0.085);
	vec3 roadc = vec3(0.26, 0.205, 0.14);
	vec3 c = mix(grass_a, grass_b, smoothstep(0.35, 0.68, n1));
	c = mix(c, dry, smoothstep(0.52, 0.78, n2) * 0.7);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float slope = 1.0 - wn.y;
	c = mix(c, dirt, smoothstep(0.10, 0.26, slope + (n3 - 0.5) * 0.1));
	float rm = smoothstep(0.3, 0.7, roadm + (n3 - 0.5) * 0.35);
	vec3 rc = roadc * (0.8 + 0.45 * n4);
	// wheel ruts
	c = mix(c, rc, rm);
	c *= 0.78 + 0.42 * mix(n3, n4, 0.5);
	ALBEDO = c;
	ROUGHNESS = mix(0.96, 0.9, rm);
	SPECULAR = 0.2;
	NORMAL_MAP = normalize(vec3((n4 - 0.5) * 0.6 + 0.5, (n3 - 0.5) * 0.6 + 0.5, 1.0));
	NORMAL_MAP_DEPTH = 0.6;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_a", _noise_tex(0.008, 3))
	m.set_shader_parameter("noise_b", _noise_tex(0.03, 9))
	return m


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = Tank.LAYER_TERRAIN
	body.collision_mask = 0
	var hs := HeightMapShape3D.new()
	hs.map_width = RES
	hs.map_depth = RES
	var data := PackedFloat32Array()
	data.resize(RES * RES)
	for k in RES * RES:
		data[k] = heights[k] / CELL
	hs.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = hs
	cs.scale = Vector3(CELL, CELL, CELL)
	body.add_child(cs)
	add_child(body)


# ============================================================================ helpers
var _mat_cache := {}
var _unit := {}
var batching := false
var batches := {}                 # key -> {mesh, mat, shadows, xf: Array[Transform3D], mm}
const BATCH_CELL := 400.0


func _mat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), rough]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	_mat_cache[key] = m
	return m


func _unit_box() -> BoxMesh:
	if not _unit.has("box"):
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		_unit["box"] = b
	return _unit["box"]


func _unit_prism() -> PrismMesh:
	if not _unit.has("prism"):
		var p := PrismMesh.new()
		p.size = Vector3.ONE
		_unit["prism"] = p
	return _unit["prism"]


## Static props are collected into MultiMeshes (per mesh + material + map cell): a few dozen draw calls
## instead of thousands - this is what makes the browser (WebGL) version playable.
func _batch_add(mesh: Mesh, mat: Material, world: Transform3D, shadows: bool) -> Array:
	var cell := Vector2i(floori(world.origin.x / BATCH_CELL), floori(world.origin.z / BATCH_CELL))
	var key := "%d|%d|%s|%d|%d" % [mesh.get_instance_id(), mat.get_instance_id() if mat else 0, str(shadows), cell.x, cell.y]
	if not batches.has(key):
		batches[key] = {"mesh": mesh, "mat": mat, "shadows": shadows, "xf": [], "mm": null}
	batches[key].xf.append(world)
	return [key, batches[key].xf.size() - 1]


func _flush_batches() -> void:
	if "--batchstats" in Game.dbg_args:
		var st := {}
		for key in batches:
			var b: Dictionary = batches[key]
			var nm := "%s/%s" % [b.mesh.get_class() if b.mesh.resource_name == "" else b.mesh.resource_name, str(b.mesh.get_instance_id()).right(4)]
			if not st.has(nm):
				st[nm] = [0, 0, b.mesh.get_faces().size() / 3, b.get("lod", false)]
			st[nm][0] += 1
			st[nm][1] += b.xf.size()
		for nm in st:
			print("BATCH %s cells=%d inst=%d tris=%d lod=%s" % [nm, st[nm][0], st[nm][1], st[nm][2], st[nm][3]])
	for key in batches:
		var b: Dictionary = batches[key]
		if b.has("lod"):
			_flush_lod(b)
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b.mesh
		mm.instance_count = b.xf.size()
		for i in b.xf.size():
			mm.set_instance_transform(i, b.xf[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.add_to_group("dbg_veg")
		if b.mat:
			mmi.material_override = b.mat
		if not b.shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		b.mm = mm
		b.mms = [mm]
		b.xf = []
	batching = false


func batch_set(ref: Array, world: Transform3D) -> void:
	var b: Dictionary = batches.get(ref[0], {})
	for mm: MultiMesh in b.get("mms", []):
		mm.set_instance_transform(ref[1], world)


func _static_box(parent: Node3D, size: Vector3, pos: Vector3, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = pos
	b.add_child(cs)
	parent.add_child(b)
	return b


func _mesh(parent: Node3D, mesh: Mesh, xf: Transform3D, mat: Material = null, shadows := true) -> MeshInstance3D:
	if not visual_only:
		return null
	if batching:
		var ref := _batch_add(mesh, mat, parent.global_transform * xf, shadows)
		if "batch_refs" in parent:
			parent.batch_refs.append([ref, xf])
			parent.terrain_ref = self
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	if mat:
		mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _blocked(p: Vector2, margin := 0.0) -> bool:
	for o: Dictionary in obstacles:
		if p.distance_to(o.p) < o.r + margin:
			return true
	return false


# ============================================================================ border & bases
func _build_border() -> void:
	if not visual_only:
		for side in 4:
			var horizontal := side < 2
			var s := -1.0 if side % 2 == 0 else 1.0
			var size := Vector3(2 * PLAY + 20, 80, 6) if horizontal else Vector3(6, 80, 2 * PLAY + 20)
			var pos := Vector3(0, 30, s * (PLAY + 3)) if horizontal else Vector3(s * (PLAY + 3), 30, 0)
			_static_box(self, size, pos, Tank.LAYER_OBSTACLE)
		return
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
void fragment() {
	float stripes = step(0.5, fract((UV.x * 140.0) - UV.y * 2.0));
	float fade = (1.0 - UV.y);
	ALBEDO = vec3(0.9, 0.08, 0.05) * (0.35 + 0.65 * stripes);
	ALPHA = fade * 0.3;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for side in 4:
		var horizontal := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var pm := PlaneMesh.new()
		pm.size = Vector2(2 * PLAY, 3.0)
		pm.orientation = PlaneMesh.FACE_Z
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if horizontal:
			mi.position = Vector3(0, 0, s * PLAY)
		else:
			mi.position = Vector3(s * PLAY, 0, 0)
			mi.rotation.y = PI / 2.0
		mi.position.y = 0.0
		# follow the ground: use a strip of segments instead of a flat plane
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 140
		for i in segs:
			var a := -PLAY + 2.0 * PLAY * i / segs
			var b := -PLAY + 2.0 * PLAY * (i + 1) / segs
			var pa := Vector3(a, 0, s * PLAY) if horizontal else Vector3(s * PLAY, 0, a)
			var pb := Vector3(b, 0, s * PLAY) if horizontal else Vector3(s * PLAY, 0, b)
			pa.y = height_at(pa.x, pa.z) - 0.2
			pb.y = height_at(pb.x, pb.z) - 0.2
			var ua := float(i) / segs
			var ub := float(i + 1) / segs
			st.set_uv(Vector2(ua, 1)); st.add_vertex(pa)
			st.set_uv(Vector2(ub, 1)); st.add_vertex(pb)
			st.set_uv(Vector2(ub, 0)); st.add_vertex(pb + Vector3.UP * 3.2)
			st.set_uv(Vector2(ua, 1)); st.add_vertex(pa)
			st.set_uv(Vector2(ub, 0)); st.add_vertex(pb + Vector3.UP * 3.2)
			st.set_uv(Vector2(ua, 0)); st.add_vertex(pa + Vector3.UP * 3.2)
		mi.mesh = st.commit()
		mi.transform = Transform3D.IDENTITY
		# invisible wall
		var size := Vector3(2 * PLAY + 20, 80, 6) if horizontal else Vector3(6, 80, 2 * PLAY + 20)
		var pos := Vector3(0, 30, s * (PLAY + 3)) if horizontal else Vector3(s * (PLAY + 3), 30, 0)
		_static_box(self, size, pos, Tank.LAYER_OBSTACLE)


func _build_bases() -> void:
	if not visual_only:
		for t in 2:
			var b: Vector3 = BASES[t]
			obstacles.append({"p": Vector2(b.x, b.z), "r": 1.0})
		return
	var cols := [Color(0.25, 0.9, 0.3), Color(0.95, 0.2, 0.15)]
	for t in 2:
		var b: Vector3 = BASES[t]
		var y := height_at(b.x, b.z)
		var root := Node3D.new()
		root.name = "Base_%d" % t
		add_child(root)
		root.position = Vector3(b.x, y, b.z)
		# capture ring
		var tor := TorusMesh.new()
		tor.inner_radius = BASE_R - 0.12
		tor.outer_radius = BASE_R + 0.12
		tor.rings = 96
		tor.ring_segments = 6
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cols[t]
		m.emission_enabled = true
		m.emission = cols[t]
		_mesh(root, tor, Transform3D(Basis().scaled(Vector3(1, 0.25, 1)), Vector3(0, 0.25, 0)), m, false)
		# translucent disc
		var disc := CylinderMesh.new()
		disc.top_radius = BASE_R
		disc.bottom_radius = BASE_R
		disc.height = 0.05
		disc.radial_segments = 64
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c: Color = cols[t]
		c.a = 0.0
		dm.albedo_color = c
		_mesh(root, disc, Transform3D(Basis(), Vector3(0, 0.3, 0)), dm, false)
		# flag pole + waving flag
		var pole := CylinderMesh.new()
		pole.top_radius = 0.06
		pole.bottom_radius = 0.09
		pole.height = 9.0
		_mesh(root, pole, Transform3D(Basis(), Vector3(0, 4.5, 0)), _mat(Color(0.35, 0.3, 0.25)))
		var flag := PlaneMesh.new()
		flag.size = Vector2(3.2, 2.0)
		flag.subdivide_width = 16
		flag.subdivide_depth = 4
		flag.orientation = PlaneMesh.FACE_Z
		var fsh := Shader.new()
		fsh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 col;
void vertex() {
	float u = (VERTEX.x + 1.6) / 3.2;
	VERTEX.z += sin(TIME * 4.0 - u * 6.0) * 0.25 * u;
	VERTEX.y -= u * u * 0.25;
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.8; }
"""
		var fm := ShaderMaterial.new()
		fm.shader = fsh
		fm.set_shader_parameter("col", Vector3(c.r, c.g, c.b) * 0.8)
		_mesh(root, flag, Transform3D(Basis(), Vector3(1.65, 7.8, 0)), fm)
		obstacles.append({"p": Vector2(b.x, b.z), "r": 1.0})


# ============================================================================ village
func _house(parent: Node3D, pos: Vector3, yaw: float, ruined: bool, w := 9.0, d := 6.0) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = pos
	root.rotation.y = yaw
	var wall_col := Color(0.82, 0.8, 0.72) if not ruined else Color(0.55, 0.52, 0.47)
	var wm := _mat(wall_col, 0.95)
	var h := 3.0
	var t := 0.35
	var walls := [[Vector3(0, 0, -d / 2), Vector3(w, h, t)], [Vector3(0, 0, d / 2), Vector3(w, h, t)],
		[Vector3(-w / 2, 0, 0), Vector3(t, h, d)], [Vector3(w / 2, 0, 0), Vector3(t, h, d)]]
	var skip := rng.randi_range(0, 3) if ruined else -1
	for i in walls.size():
		if i == skip:
			continue
		var size: Vector3 = walls[i][1]
		if ruined:
			size.y = rng.randf_range(1.0, h)
		_mesh(root, _unit_box(), Transform3D(Basis().scaled(size), walls[i][0] + Vector3(0, size.y / 2 - 0.3, 0)), wm)
	# dark windows
	var winm := _mat(Color(0.05, 0.05, 0.05))
	for s: float in [-1.0, 1.0]:
		for k: float in [-2.2, 2.2]:
			if not ruined or rng.randf() < 0.5:
				_mesh(root, _unit_box(), Transform3D(Basis().scaled(Vector3(0.9, 0.9, 0.06)), Vector3(k, 1.5, s * (d / 2 + 0.18))), winm, false)
	# plinth & roof
	_mesh(root, _unit_box(), Transform3D(Basis().scaled(Vector3(w + 0.3, 0.5, d + 0.3)), Vector3(0, -0.1, 0)), _mat(Color(0.35, 0.33, 0.3)))
	if not ruined:
		var roof := _mat(Color(0.52, 0.43, 0.25), 1.0)
		_mesh(root, _unit_prism(), Transform3D(Basis(Vector3.UP, PI / 2).scaled_local(Vector3(d + 1.4, 2.6, w + 1.0)), Vector3(0, h + 1.0, 0)), roof)
	else:
		var bmat := _mat(Color(0.08, 0.07, 0.06))
		for k in 3:
			var bx := rng.randf_range(-w / 2 + 1, w / 2 - 1)
			_mesh(root, _unit_box(), Transform3D(Basis(Vector3(1, 0, 0), rng.randf_range(-0.5, 0.5)).scaled_local(Vector3(0.2, 0.2, d + 0.8)), Vector3(bx, h * 0.8, 0)), bmat)
	var body := _static_box(root, Vector3(w, h + 2.0, d), Vector3(0, (h + 2.0) / 2 - 0.3, 0), Tank.LAYER_OBSTACLE)
	body.set_meta("house", true)
	obstacles.append({"p": Vector2(pos.x, pos.z), "r": maxf(w, d) * 0.6})
	house_rects.append({"p": Vector2(pos.x, pos.z), "w": w, "d": d, "yaw": yaw})


func _fence(parent: Node3D, a: Vector3, b: Vector3) -> void:
	var dir := b - a
	var L := Vector2(dir.x, dir.z).length()
	var segs := maxi(1, int(L / 4.0))
	var fm := _mat(Color(0.33, 0.25, 0.16), 1.0)
	for i in segs:
		var p0 := a + dir * (float(i) / segs)
		var p1 := a + dir * (float(i + 1) / segs)
		var mid := (p0 + p1) * 0.5
		mid.y = height_at(mid.x, mid.z)
		var seg := StaticBody3D.new()
		seg.set_script(preload("res://scripts/breakable.gd"))
		seg.add_to_group("fragile")
		seg.collision_layer = Tank.LAYER_OBSTACLE
		seg.collision_mask = 0
		add_child(seg)
		seg.position = mid
		seg.rotation.y = atan2(-(p1 - p0).z, (p1 - p0).x)
		var ln := (p1 - p0).length()
		_mesh(seg, _unit_box(), Transform3D(Basis().scaled(Vector3(ln, 1.1, 0.12)), Vector3(0, 0.55, 0)), fm)
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(ln, 1.2, 0.3)
		cs.shape = bx
		cs.position = Vector3(0, 0.6, 0)
		seg.add_child(cs)


func _build_village() -> void:
	var v := Node3D.new()
	v.name = "Village"
	add_child(v)
	var xs := range(-140, 150, 26)
	for x: int in xs:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.18:
				continue
			var z := -232.0 + side * rng.randf_range(15.0, 20.0)
			var px := float(x) + rng.randf_range(-4.0, 4.0)
			var yaw := rng.randf_range(-0.08, 0.08)
			var p := Vector3(px, height_at(px, z), z)
			_house(v, p, yaw, rng.randf() < 0.35)
			# yard fence behind the house
			var fz := z + side * 9.0
			_fence(v, Vector3(px - 10.0, 0, fz), Vector3(px + 10.0, 0, fz))
	# a long collective-farm barn at the east end and a ruined church-like hall
	var barn_p := Vector3(185, height_at(185, -200), -200)
	_house(v, barn_p, 0.6, false, 24.0, 9.0)
	var hall_p := Vector3(-190, height_at(-190, -205), -205)
	_house(v, hall_p, -0.5, true, 14.0, 10.0)


# ============================================================================ vegetation
var _tree_meshes := {}


func _tree_assets() -> void:
	if not _tree_meshes.is_empty():
		return
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.28
	trunk.height = 6.0
	trunk.radial_segments = 8
	var birch_trunk := CylinderMesh.new()
	birch_trunk.top_radius = 0.1
	birch_trunk.bottom_radius = 0.18
	birch_trunk.height = 8.0
	birch_trunk.radial_segments = 7
	var crowns := [_blob_mesh(11), _blob_mesh(12), _blob_mesh(13), _blob_mesh(14)]
	var crown: Mesh = crowns[0]
	var crowns_lo := [_blob_mesh(11, 8, 5), _blob_mesh(12, 8, 5), _blob_mesh(13, 8, 5), _blob_mesh(14, 8, 5)]
	var leaves := _leaf_mat()
	var leaves_dark := leaves
	var leaves_light := leaves
	var bark := _mat(Color(0.18, 0.14, 0.1))
	var birch := _mat(Color(0.75, 0.73, 0.68))
	_tree_meshes = {"trunk": trunk, "birch_trunk": birch_trunk, "crown": crown, "crowns": crowns, "crowns_lo": crowns_lo, "leaves": leaves, "leaves_dark": leaves_dark,
		"leaves_light": leaves_light, "bark": bark, "birch": birch}


func _tree(p: Vector3, kind: int) -> void:
	if visual_only:
		_tree_assets()
	var tm := _tree_meshes
	var body := StaticBody3D.new()
	body.set_script(preload("res://scripts/breakable.gd"))
	body.collision_layer = Tank.LAYER_OBSTACLE
	body.collision_mask = 0
	add_child(body)
	body.position = p
	body.rotation.y = rng.randf() * TAU
	var s := rng.randf_range(0.8, 1.3)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.35 * s
	cyl.height = 6.0
	cs.shape = cyl
	cs.position = Vector3(0, 3, 0)
	body.add_child(cs)
	var leaves: Color = LEAF_DARK if rng.randf() < 0.5 else LEAF_LIGHT
	if kind == 0:
		if visual_only:
			_mesh(body, tm.trunk, Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(0, 3 * s, 0)), tm.bark)
		for k in 6:
			var a := TAU * k / 6.0 + rng.randf() * 0.5
			var rr := rng.randf_range(0.8, 1.7) if k > 0 else 0.0
			var off := Vector3(cos(a) * rr, rng.randf_range(5.6, 7.8) + (0.8 if k == 0 else 0.0), sin(a) * rr) * s
			var sc := rng.randf_range(1.5, 2.3) * s
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * 0.85, sc))
			_crown(body, rng.randi() % 4, Transform3D(b, off), leaves)
	else:
		if visual_only:
			_mesh(body, tm.birch_trunk, Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(0, 4 * s, 0)), tm.birch)
		for k in 4:
			var off := Vector3(rng.randf_range(-0.5, 0.5), 5.0 + k * 1.5 + rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5)) * s
			var sc := Vector3(1.4, 1.6, 1.4) * (1.15 - k * 0.15) * rng.randf_range(0.85, 1.1) * s
			_crown(body, rng.randi() % 4, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), off), leaves)
	# foliage body: blocks line of sight (camouflage) but not shells or tanks
	var fol := StaticBody3D.new()
	fol.collision_layer = Tank.LAYER_FOLIAGE
	fol.collision_mask = 0
	var fcs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 3.0 * s
	fcs.shape = sph
	fcs.position = Vector3(0, 6.5 * s, 0)
	fol.add_child(fcs)
	body.add_child(fol)
	body.extra_bodies.append(fol)
	obstacles.append({"p": Vector2(p.x, p.z), "r": 1.2})


func _bush(p: Vector3) -> void:
	if visual_only:
		_tree_assets()
	var s := rng.randf_range(0.7, 1.4)
	var root := StaticBody3D.new()
	root.collision_layer = Tank.LAYER_FOLIAGE
	root.collision_mask = 0
	add_child(root)
	root.position = p
	var leaves: Color = LEAF_DARK if rng.randf() < 0.6 else LEAF_LIGHT
	for k in 3:
		var sc := Vector3(rng.randf_range(1.2, 1.8), rng.randf_range(0.9, 1.3), rng.randf_range(1.2, 1.8)) * s
		_crown(root, rng.randi() % 4, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), Vector3(rng.randf_range(-1.0, 1.0), 0.7 * s, rng.randf_range(-1.0, 1.0))), leaves)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.0 * s
	cs.shape = sph
	cs.position = Vector3(0, 1.2 * s, 0)
	root.add_child(cs)


func _build_trees_and_bushes() -> void:
	# groves along the ravine banks
	for i in 120:
		var x := rng.randf_range(-320, 320)
		var zc := 228.0 + 22.0 * sin(x / 64.0)
		var z := zc + rng.randf_range(-48, 48)
		if absf(z - zc) < 9.0:
			continue
		var p2 := Vector2(x, z)
		if road_dist(p2) < 8.0 or _blocked(p2, 3.0):
			continue
		_tree(Vector3(x, height_at(x, z) - 0.2, z), 0 if rng.randf() < 0.6 else 1)
	# poplar/birch lines along the northern road
	for r: Array in [ROADS[0]]:
		for i in r.size() - 1:
			var a: Vector2 = r[i]
			var b: Vector2 = r[i + 1]
			var L := a.distance_to(b)
			var nrm := (b - a).normalized().orthogonal()
			var k := 0.0
			while k < L:
				for s: float in [-1.0, 1.0]:
					if rng.randf() < 0.55:
						var p2 := a + (b - a) * (k / L) + nrm * s * rng.randf_range(10.0, 12.0)
						var near_base := p2.distance_to(Vector2(-300, 0)) < 70.0 or p2.distance_to(Vector2(300, 0)) < 70.0
						if not near_base and not _blocked(p2, 4.0) and absf(p2.x) < PLAY - 5 and absf(p2.y) < PLAY - 5:
							_tree(Vector3(p2.x, height_at(p2.x, p2.y) - 0.2, p2.y), 1)
				k += rng.randf_range(11.0, 16.0)
	# copses scattered on the steppe
	for c in 14:
		var cx := rng.randf_range(-280, 280)
		var cz := rng.randf_range(-300, 150)
		if Vector2(cx, cz).distance_to(Vector2(10, -5)) < 70.0:
			continue
		for i in rng.randi_range(4, 9):
			var x := cx + rng.randf_range(-16, 16)
			var z := cz + rng.randf_range(-16, 16)
			var p2 := Vector2(x, z)
			if road_dist(p2) < 7.0 or _blocked(p2, 3.0) or p2.distance_to(Vector2(-300, 0)) < 60 or p2.distance_to(Vector2(300, 0)) < 60:
				continue
			_tree(Vector3(x, height_at(x, z) - 0.2, z), rng.randi_range(0, 1))
	# bushes: hill top, ridge, around copses and village
	for i in 420:
		var x := rng.randf_range(-PLAY + 10, PLAY - 10)
		var z := rng.randf_range(-PLAY + 10, PLAY - 10)
		var p2 := Vector2(x, z)
		if road_dist(p2) < 6.0 or _blocked(p2, 2.0):
			continue
		if p2.distance_to(Vector2(-300, 0)) < 50 or p2.distance_to(Vector2(300, 0)) < 50:
			continue
		_bush(Vector3(x, height_at(x, z) - 0.3, z))


func _rock_mesh(seed_: int) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.6
	sm.radial_segments = 12
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var fn := FastNoiseLite.new()
	fn.seed = seed_
	fn.frequency = 0.9
	for i in vs.size():
		var v := vs[i]
		var k := 1.0 + fn.get_noise_3dv(v * 1.7) * 0.35
		vs[i] = Vector3(v.x * k, v.y * k * 0.8, v.z * k)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()


func _build_rocks_and_hay() -> void:
	var meshes: Array = []
	var rm: Material = null
	if visual_only:
		meshes = [_rock_mesh(1), _rock_mesh(2), _rock_mesh(3)]
		rm = _mat(Color(0.33, 0.31, 0.28), 0.95)
	var spots: Array = []
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10, 75)
		spots.append(Vector2(10 + cos(a) * r, -5 + sin(a) * r))
	for i in 34:
		spots.append(Vector2(rng.randf_range(-320, 320), rng.randf_range(-320, 320)))
	for p2: Vector2 in spots:
		if road_dist(p2) < 7.0 or _blocked(p2, 4.0) or absf(p2.x) > PLAY - 8 or absf(p2.y) > PLAY - 8:
			continue
		if p2.distance_to(Vector2(-300, 0)) < 55 or p2.distance_to(Vector2(300, 0)) < 55:
			continue
		var s := rng.randf_range(1.4, 3.6)
		var body := StaticBody3D.new()
		body.collision_layer = Tank.LAYER_OBSTACLE
		body.collision_mask = 0
		add_child(body)
		body.position = Vector3(p2.x, height_at(p2.x, p2.y) - 0.25 * s, p2.y)
		body.rotation.y = rng.randf() * TAU
		var rock_idx := rng.randi() % 3
		if visual_only:
			_mesh(body, meshes[rock_idx], Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3.ZERO), rm)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = s * 0.95
		cs.shape = sph
		body.add_child(cs)
		obstacles.append({"p": p2, "r": s + 1.0})
	# haystacks in the eastern / western fields
	var hm: Material = null
	var hay: Mesh = null
	if visual_only:
		hm = _mat(Color(0.55, 0.45, 0.22), 1.0)
		var cyl_mesh := CylinderMesh.new()
		cyl_mesh.top_radius = 0.6
		cyl_mesh.bottom_radius = 2.0
		cyl_mesh.height = 3.2
		cyl_mesh.radial_segments = 12
		hay = cyl_mesh
	for i in 22:
		var x := rng.randf_range(-260, 260)
		var z := rng.randf_range(-170, 120)
		var p2 := Vector2(x, z)
		if road_dist(p2) < 8.0 or _blocked(p2, 5.0) or p2.distance_to(Vector2(10, -5)) < 80:
			continue
		if p2.distance_to(Vector2(-300, 0)) < 55 or p2.distance_to(Vector2(300, 0)) < 55:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = Tank.LAYER_OBSTACLE | Tank.LAYER_FOLIAGE
		body.collision_mask = 0
		add_child(body)
		body.position = Vector3(x, height_at(x, z), z)
		if visual_only:
			_mesh(body, hay, Transform3D(Basis(), Vector3(0, 1.5, 0)), hm)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 1.8
		cyl.height = 3.2
		cs.shape = cyl
		cs.position = Vector3(0, 1.6, 0)
		body.add_child(cs)
		obstacles.append({"p": p2, "r": 3.0})


func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for b in 9:
		var a := r.randf() * TAU
		var lean := r.randf_range(0.1, 0.5)
		var h := r.randf_range(0.35, 0.75)
		var w := r.randf_range(0.025, 0.04)
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var base := d * r.randf_range(0.0, 0.12)
		var tip := base + d * lean * h + Vector3.UP * h
		var midp := base + d * lean * h * 0.35 + Vector3.UP * h * 0.55
		var c0 := Color(0.09, 0.1, 0.035)
		var c1 := Color(0.34, 0.3, 0.13)
		st.set_color(c0); st.set_uv(Vector2(0, 0)); st.add_vertex(base - side * w)
		st.set_color(c0); st.set_uv(Vector2(1, 0)); st.add_vertex(base + side * w)
		st.set_color(c1.lerp(c0, 0.4)); st.set_uv(Vector2(1, 0.55)); st.add_vertex(midp + side * w * 0.7)
		st.set_color(c0); st.set_uv(Vector2(0, 0)); st.add_vertex(base - side * w)
		st.set_color(c1.lerp(c0, 0.4)); st.set_uv(Vector2(1, 0.55)); st.add_vertex(midp + side * w * 0.7)
		st.set_color(c1.lerp(c0, 0.4)); st.set_uv(Vector2(0, 0.55)); st.add_vertex(midp - side * w * 0.7)
		st.set_color(c1.lerp(c0, 0.4)); st.set_uv(Vector2(0, 0.55)); st.add_vertex(midp - side * w * 0.7)
		st.set_color(c1.lerp(c0, 0.4)); st.set_uv(Vector2(1, 0.55)); st.add_vertex(midp + side * w * 0.7)
		st.set_color(c1); st.set_uv(Vector2(0.5, 1)); st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


func _build_grass() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float sway = 0.12;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = UV.y * UV.y;
	VERTEX.x += sin(TIME * 1.7 + w.x * 0.15 + w.z * 0.09) * sway * k;
	VERTEX.z += cos(TIME * 1.3 + w.z * 0.13) * sway * 0.6 * k;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = COLOR.rgb * (0.85 + 0.3 * UV.y);
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.25, 0.22, 0.1);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mesh := _grass_mesh()
	mesh.surface_set_material(0, mat)
	var chunk := 40.0
	var nchunk := int(ceil(2.0 * PLAY / chunk))
	var patch := FastNoiseLite.new()
	patch.seed = 77
	patch.frequency = 1.0 / 45.0
	for cj in nchunk:
		for ci in nchunk:
			var x0 := -PLAY + ci * chunk
			var z0 := -PLAY + cj * chunk
			var xf: Array[Transform3D] = []
			var tries: int = [450, 850, 1400][Game.quality_level()]
			for k in tries:
				var x := x0 + rng.randf() * chunk
				var z := z0 + rng.randf() * chunk
				var pv := patch.get_noise_2d(x, z) * 0.5 + 0.5
				if rng.randf() > pv * 1.3:
					continue
				if road_at(x, z) > 0.25:
					continue
				var y := height_at(x, z)
				var s := rng.randf_range(0.6, 1.3) * (0.7 + pv * 0.6)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
				xf.append(Transform3D(b, Vector3(x, y - 0.03, z)))
			if xf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = xf.size()
			for i in xf.size():
				mm.set_instance_transform(i, xf[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = [45.0, 70.0, 95.0][Game.quality_level()]
			mmi.visibility_range_end_margin = 15.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.add_to_group("dbg_grass")
			add_child(mmi)


# ============================================================================ AI navigation
func _build_nav() -> void:
	nav_n = int(2.0 * (PLAY - 10.0) / nav_step) + 1
	var ok := {}
	for j in nav_n:
		for i in nav_n:
			var x := -PLAY + 10.0 + i * nav_step
			var z := -PLAY + 10.0 + j * nav_step
			var p2 := Vector2(x, z)
			if _blocked(p2, 3.5):
				continue
			var nrm := normal_at(x, z)
			if nrm.y < 0.9:
				continue
			var id := j * nav_n + i
			# roads are cheaper
			astar.add_point(id, p2, 0.7 if road_at(x, z) > 0.4 else 1.0)
			ok[id] = true
	for j in nav_n:
		for i in nav_n:
			var id := j * nav_n + i
			if not ok.has(id):
				continue
			for d: Array in [[1, 0], [0, 1], [1, 1], [1, -1]]:
				var ni: int = i + d[0]
				var nj: int = j + d[1]
				if ni < 0 or nj < 0 or ni >= nav_n or nj >= nav_n:
					continue
				var nid := nj * nav_n + ni
				if not ok.has(nid):
					continue
				var mid := (astar.get_point_position(id) + astar.get_point_position(nid)) * 0.5
				if _blocked(mid, 3.0):
					continue
				astar.connect_points(id, nid)


func find_path(from: Vector3, to: Vector3) -> PackedVector2Array:
	var a := astar.get_closest_point(Vector2(from.x, from.z))
	var b := astar.get_closest_point(Vector2(to.x, to.z))
	if a < 0 or b < 0:
		return PackedVector2Array()
	return astar.get_point_path(a, b)


# ============================================================================ minimap
func _build_minimap() -> void:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	for y in s:
		for x in s:
			var wx := -PLAY + (x + 0.5) / s * 2.0 * PLAY
			var wz := -PLAY + (y + 0.5) / s * 2.0 * PLAY
			var h := height_at(wx, wz)
			var nrm := normal_at(wx, wz)
			var shade := clampf(0.55 + nrm.dot(Vector3(-0.6, 0.6, -0.5).normalized()) * 0.6, 0.3, 1.2)
			var c := Color(0.42, 0.44, 0.27).lerp(Color(0.58, 0.54, 0.36), clampf((h + 4.0) / 22.0, 0.0, 1.0))
			c = c.lerp(Color(0.55, 0.47, 0.35), road_at(wx, wz) * 0.8)
			img.set_pixel(x, y, c * shade)
	# houses and trees as dark marks
	for o: Dictionary in obstacles:
		var px := int((o.p.x + PLAY) / (2.0 * PLAY) * s)
		var py := int((o.p.y + PLAY) / (2.0 * PLAY) * s)
		var r := clampi(int(o.r / (2.0 * PLAY) * s), 1, 6)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy <= r * r and px + dx >= 0 and py + dy >= 0 and px + dx < s and py + dy < s:
					img.set_pixel(px + dx, py + dy, img.get_pixel(px + dx, py + dy) * 0.6)
	minimap_tex = ImageTexture.create_from_image(img)


func _blob_mesh(seed_: int, radial := 16, rings := 10) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = radial
	sm.rings = rings
	var arr := sm.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var fn := FastNoiseLite.new()
	fn.seed = seed_
	fn.frequency = 1.6
	fn.fractal_octaves = 3
	for i in vs.size():
		var v := vs[i]
		var k := 1.0 + fn.get_noise_3dv(v * 1.3) * 0.45
		vs[i] = v * k
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()


const LEAF_DARK := Color(0.085, 0.13, 0.04)
const LEAF_LIGHT := Color(0.15, 0.19, 0.06)
const CROWN_CELL := 400.0
const CROWN_LOD := 130.0


## One shared foliage material; the leaf colour comes from the MultiMesh instance colour.
func _leaf_mat() -> Material:
	if OS.has_feature("web"):
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.albedo_color = Color(1, 1, 1)
		sm.roughness = 0.92
		sm.disable_receive_shadows = true
		return sm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley;
varying vec3 wpos;
varying float vn;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vn = h(floor(VERTEX * 4.0));
	VERTEX += NORMAL * sin(TIME * 1.3 + wpos.x * 0.4 + wpos.y) * 0.04;
}
void fragment() {
	vec3 col = COLOR.rgb;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float top = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = col * (0.75 + 0.45 * vn) * (0.7 + 0.45 * top);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	BACKLIGHT = col * 0.5;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## Tree/bush crown: batched with a distance LOD (full sphere near, light sphere beyond CROWN_LOD).
func _crown(parent: Node3D, idx: int, xf: Transform3D, col: Color) -> void:
	# Consume the colour variation even in simulation-only mode: later tree placement
	# uses the same shared RNG stream and must stay identical on server and client.
	var c := col * rng.randf_range(0.88, 1.12)
	if not visual_only:
		return
	_tree_assets()
	idx = idx % 2
	var world := parent.global_transform * xf
	if OS.has_feature("web"):
		c = c * 1.25
	c.a = 1.0
	var cell := Vector2i(floori(world.origin.x / CROWN_CELL), floori(world.origin.z / CROWN_CELL))
	var key := "crown|%d|%d|%d" % [idx, cell.x, cell.y]
	if not batches.has(key):
		batches[key] = {"lod": true, "mesh": _tree_meshes.crowns[idx], "lo": _tree_meshes.crowns_lo[idx],
			"mat": _tree_meshes.leaves, "xf": [], "col": [], "mms": []}
	batches[key].xf.append(world)
	batches[key].col.append(c)
	if "batch_refs" in parent:
		parent.batch_refs.append([[key, batches[key].xf.size() - 1], xf])
		parent.terrain_ref = self


func _flush_lod(b: Dictionary) -> void:
	for level in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = b.mesh if level == 0 else b.lo
		mm.instance_count = b.xf.size()
		for i in b.xf.size():
			mm.set_instance_transform(i, b.xf[i])
			mm.set_instance_color(i, b.col[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = b.mat
		mmi.add_to_group("dbg_veg")
		if level == 0:
			mmi.visibility_range_end = CROWN_LOD
		else:
			mmi.visibility_range_begin = CROWN_LOD
		add_child(mmi)
		b.mms.append(mm)
	b.xf = []
	b.col = []
