# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## Effects. Particles are GPU-driven: the CPU only writes one transform when a particle is born,
## and the shader works out where it is from its birth time, velocity, drag and gravity.

const M := preload("res://scripts/meshes.gd")

const PARTICLE_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, %s;
uniform float now = 0.0;
uniform float drag = 1.0;
uniform vec4 c0 : source_color = vec4(1.0);
uniform vec4 c1 : source_color = vec4(1.0);
uniform vec4 c2 : source_color = vec4(0.0);
uniform float energy = 1.0;
uniform float edge = 0.35;
uniform float lumpy = 0.25;
uniform float fade_in = 0.06;
varying float v_t;
varying float v_seed;
void vertex() {
	mat4 m = MODEL_MATRIX;
	vec3 vel = m[0].xyz;
	vec3 sz = m[1].xyz;
	vec3 tm = m[2].xyz;
	vec3 p0 = m[3].xyz;
	float age = now - tm.x;
	float t = age / max(tm.y, 0.001);
	v_t = t;
	v_seed = tm.z;
	if (age < 0.0 || t >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 disp = vel * (1.0 - exp(-drag * age)) / drag;
		vec3 wp = p0 + disp + vec3(0.0, -0.5 * sz.z * age * age, 0.0);
		float size = mix(sz.x, sz.y, sqrt(t));
		vec4 vc = VIEW_MATRIX * vec4(wp, 1.0);
		float rot = v_seed * 6.2831 + age * (v_seed - 0.5) * 1.5;
		vec2 off = VERTEX.xy;
		off = vec2(off.x * cos(rot) - off.y * sin(rot), off.x * sin(rot) + off.y * cos(rot));
		vc.xy += off * size;
		POSITION = PROJECTION_MATRIX * vc;
	}
}
void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	float ang = atan(d.y, d.x);
	float lump = 1.0 + lumpy * (sin(ang * 5.0 + v_seed * 40.0) * 0.6 + sin(ang * 3.0 - v_seed * 17.0) * 0.4);
	float shape = 1.0 - smoothstep(edge, 1.0, r * lump);
	vec4 col = v_t < 0.5 ? mix(c0, c1, v_t * 2.0) : mix(c1, c2, (v_t - 0.5) * 2.0);
	float a = col.a * shape * smoothstep(0.0, fade_in, v_t);
	ALBEDO = col.rgb * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

const TRACER_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_add;
uniform float now = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float energy = 4.0;
varying float v_f;
void vertex() {
	mat4 m = MODEL_MATRIX;
	vec3 a = m[0].xyz;
	vec3 b = m[1].xyz;
	float t0 = m[2].x;
	float spd = m[2].y;
	float w = m[2].z;
	float len = m[3].x;
	float dist = length(b - a);
	vec3 dir = (b - a) / max(dist, 0.001);
	float trav = (now - t0) * spd;
	float head = min(trav, dist);
	float tail = clamp(trav - len, 0.0, dist);
	v_f = VERTEX.y + 0.5;
	if (now < t0 || tail >= dist - 0.01) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 wp = a + dir * mix(tail, head, v_f);
		vec3 camp = INV_VIEW_MATRIX[3].xyz;
		vec3 side = normalize(cross(dir, wp - camp));
		wp += side * VERTEX.x * w;
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
	}
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.0, 1.0, x);
	ALBEDO = mix(color.rgb, vec3(1.0, 0.95, 0.8), core * core) * energy * (0.25 + v_f);
	ALPHA = core * (0.2 + 0.8 * v_f);
}
"""

const SPLAT_SHADER := """
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 v_col;
varying float v_seed;
void vertex() {
	v_col = COLOR;
	v_seed = fract(MODEL_MATRIX[3].x * 0.137 + MODEL_MATRIX[3].z * 0.311);
}
void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	float ang = atan(d.y, d.x);
	float lump = 1.0 + 0.3 * sin(ang * 7.0 + v_seed * 60.0) + 0.15 * sin(ang * 13.0 - v_seed * 30.0);
	float a = 1.0 - smoothstep(0.45, 1.0, r * lump);
	ALBEDO = v_col.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.05;
	ALPHA = a * v_col.a;
}
"""

class Pool:
	var mm: MultiMesh
	var mat: ShaderMaterial
	var idx := 0
	var n := 0

var pools := {}
var tracers: Pool
var splats: MultiMesh
var splat_idx := 0
var now := 0.0

var gib_bodies: Array = []
var gib_idx := 0
var brick_bodies: Array = []
var brick_idx := 0
var lights: Array = []
var light_idx := 0

var shake := 0.0  # read by main for camera shake
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_make_pool("fire", 3200, "blend_add", 1.2, Color(1.0, 0.85, 0.5, 1.0), Color(1.0, 0.38, 0.06, 0.9), Color(0.25, 0.05, 0.02, 0.0), 3.2, 0.1, 0.1)
	_make_pool("smoke", 2600, "blend_mix", 0.7, Color(0.16, 0.13, 0.11, 0.0), Color(0.09, 0.085, 0.08, 0.55), Color(0.05, 0.05, 0.055, 0.0), 1.0, 0.2, 0.15, 0.12)
	_make_pool("dust", 1200, "blend_mix", 1.6, Color(0.3, 0.25, 0.2, 0.7), Color(0.2, 0.17, 0.14, 0.45), Color(0.12, 0.1, 0.09, 0.0), 1.0, 0.2, 0.12)
	_make_pool("blood", 2400, "blend_mix", 2.0, Color(0.45, 0.02, 0.01, 0.95), Color(0.3, 0.01, 0.01, 0.8), Color(0.15, 0.0, 0.0, 0.0), 1.0, 0.45, 0.2, 0.02)
	_make_pool("spark", 2400, "blend_add", 0.8, Color(1.0, 0.9, 0.6, 1.0), Color(1.0, 0.55, 0.15, 1.0), Color(0.6, 0.1, 0.0, 0.0), 6.0, 0.05, 0.0, 0.01)
	_make_pool("brass", 300, "blend_mix", 0.3, Color(0.95, 0.75, 0.3, 1.0), Color(0.8, 0.6, 0.25, 1.0), Color(0.6, 0.45, 0.2, 0.0), 1.3, 0.6, 0.0, 0.01)
	_make_pool("flash", 300, "blend_add", 0.1, Color(1.0, 0.95, 0.75, 1.0), Color(1.0, 0.6, 0.2, 0.8), Color(1.0, 0.3, 0.05, 0.0), 6.0, 0.1, 0.12, 0.01)
	_make_pool("gas", 600, "blend_mix", 1.5, Color(0.5, 0.7, 0.2, 0.6), Color(0.35, 0.45, 0.15, 0.4), Color(0.2, 0.25, 0.1, 0.0), 1.2, 0.3, 0.3)
	_make_pool("ring", 120, "blend_add", 0.5, Color(1.0, 0.8, 0.5, 0.6), Color(1.0, 0.5, 0.2, 0.25), Color(0.5, 0.2, 0.1, 0.0), 2.0, 0.85, 0.0, 0.01)
	tracers = _make_tracers(400)
	_make_splats(500)
	_make_gibs()
	for i in 10:
		var l := OmniLight3D.new()
		l.light_energy = 0.0
		l.omni_range = 16.0
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 2.0
		add_child(l)
		lights.append({"l": l, "t": 0.0, "dur": 1.0, "e": 0.0})


func _make_pool(pname: String, count: int, blend: String, drag: float, c0: Color, c1: Color, c2: Color, energy: float, edge: float, lumpy: float, fade_in: float = 0.06) -> void:
	var p := Pool.new()
	var sh := Shader.new()
	sh.code = PARTICLE_SHADER % blend
	p.mat = ShaderMaterial.new()
	p.mat.shader = sh
	p.mat.set_shader_parameter("drag", drag)
	p.mat.set_shader_parameter("c0", c0)
	p.mat.set_shader_parameter("c1", c1)
	p.mat.set_shader_parameter("c2", c2)
	p.mat.set_shader_parameter("energy", energy)
	p.mat.set_shader_parameter("edge", edge)
	p.mat.set_shader_parameter("lumpy", lumpy)
	p.mat.set_shader_parameter("fade_in", fade_in)
	p.mm = MultiMesh.new()
	p.mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	p.mm.mesh = q
	p.mm.instance_count = count
	p.n = count
	var dead := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3(-100.0, 0.0, 0.0)), Vector3.ZERO)
	for i in count:
		p.mm.set_instance_transform(i, dead)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = p.mm
	mi.material_override = p.mat
	mi.custom_aabb = AABB(Vector3(-1000, -1000, -1000), Vector3(2000, 2000, 2000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	pools[pname] = p


func _make_tracers(count: int) -> Pool:
	var p := Pool.new()
	var sh := Shader.new()
	sh.code = TRACER_SHADER
	p.mat = ShaderMaterial.new()
	p.mat.shader = sh
	p.mm = MultiMesh.new()
	p.mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	p.mm.mesh = q
	p.mm.instance_count = count
	p.n = count
	var dead := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3(-100.0, 1.0, 0.0)), Vector3.ZERO)
	for i in count:
		p.mm.set_instance_transform(i, dead)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = p.mm
	mi.material_override = p.mat
	mi.custom_aabb = AABB(Vector3(-1000, -1000, -1000), Vector3(2000, 2000, 2000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return p


func _make_splats(count: int) -> void:
	splats = MultiMesh.new()
	splats.transform_format = MultiMesh.TRANSFORM_3D
	splats.use_colors = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	splats.mesh = pm
	splats.instance_count = count
	for i in count:
		splats.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -5, 0)))
		splats.set_instance_color(i, Color(0, 0, 0, 0))
	var sh := Shader.new()
	sh.code = SPLAT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = -1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = splats
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-1000, -10, -1000), Vector3(2000, 20, 2000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_gibs() -> void:
	var gm := M.gib_meshes()
	var flesh := M.mat_vertex(0.6)
	for i in 110:
		var b := RigidBody3D.new()
		var mesh: ArrayMesh = gm[i % gm.size()]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = flesh
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = mesh.get_aabb().size
		cs.shape = bs
		b.add_child(cs)
		b.collision_layer = 2
		b.collision_mask = 1
		b.mass = 0.6
		b.freeze = true
		b.visible = false
		b.position = Vector3(0, -50, 0)
		b.angular_damp = 1.0
		add_child(b)
		gib_bodies.append({"b": b, "t": 0.0})
	var stone := M.stone_mat()
	for i in 90:
		var b := RigidBody3D.new()
		var s := Vector3(rng.randf_range(0.5, 1.4), rng.randf_range(0.35, 0.8), rng.randf_range(0.5, 1.2))
		var mi := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var g := rng.randf_range(0.42, 0.55)
		M.add_box(st, Vector3.ZERO, s, Color(g, g * 0.95, g * 0.88))
		mi.mesh = st.commit()
		mi.material_override = stone
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s
		cs.shape = bs
		b.add_child(cs)
		b.collision_layer = 2
		b.collision_mask = 1
		b.mass = 8.0
		b.freeze = true
		b.visible = false
		b.position = Vector3(0, -60, 0)
		add_child(b)
		brick_bodies.append({"b": b, "t": 0.0})


func _process(dt: float) -> void:
	now += dt
	for k in pools:
		pools[k].mat.set_shader_parameter("now", now)
	tracers.mat.set_shader_parameter("now", now)
	# recycle gibs
	for arr in [gib_bodies, brick_bodies]:
		for g in arr:
			if g.t > 0.0:
				g.t -= dt
				var b: RigidBody3D = g.b
				if g.t < 1.0:
					b.scale = Vector3.ONE * maxf(g.t, 0.05)
				if g.t <= 0.0:
					b.freeze = true
					b.visible = false
					b.position = Vector3(0, -50, 0)
	for L in lights:
		if L.t > 0.0:
			L.t -= dt
			var k: float = clampf(L.t / L.dur, 0.0, 1.0)
			L.l.light_energy = L.e * k * k * (0.85 + rng.randf() * 0.3)
			if L.t <= 0.0:
				L.l.light_energy = 0.0
	shake = maxf(shake - dt * 1.8, 0.0)


# --- Spawning primitives ---

func spawn(pname: String, pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, grav: float = 0.0) -> void:
	var p: Pool = pools[pname]
	var tr := Transform3D(Basis(vel, Vector3(size0, size1, grav), Vector3(now, life, rng.randf())), pos)
	p.mm.set_instance_transform(p.idx, tr)
	p.idx = (p.idx + 1) % p.n


func tracer(a: Vector3, b: Vector3, width: float = 0.12, speed: float = 320.0, length: float = 6.0) -> void:
	var tr := Transform3D(Basis(a, b, Vector3(now, speed, width)), Vector3(length, 0, 0))
	tracers.mm.set_instance_transform(tracers.idx, tr)
	tracers.idx = (tracers.idx + 1) % tracers.n


func splat(pos: Vector3, size: float, col: Color) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, 1.0, size * rng.randf_range(0.7, 1.3)))
	splats.set_instance_transform(splat_idx, Transform3D(b, Vector3(pos.x, 0.03 + float(splat_idx % 17) * 0.002, pos.z)))
	splats.set_instance_color(splat_idx, col)
	splat_idx = (splat_idx + 1) % splats.instance_count


func flash(pos: Vector3, col: Color, energy: float, rng_m: float, dur: float) -> void:
	var L = lights[light_idx]
	light_idx = (light_idx + 1) % lights.size()
	L.l.global_position = pos
	L.l.light_color = col
	L.l.omni_range = rng_m
	L.e = energy
	L.t = dur
	L.dur = dur
	L.l.light_energy = energy


func _rv(s: float) -> Vector3:
	return Vector3(rng.randf_range(-s, s), rng.randf_range(-s, s), rng.randf_range(-s, s))


# --- Composite effects ---

func blood_hit(pos: Vector3, dir: Vector3, amount: int = 4) -> void:
	for i in amount:
		spawn("blood", pos, dir * rng.randf_range(2.0, 6.0) + _rv(2.5) + Vector3(0, 2.0, 0), 0.25, 0.5, rng.randf_range(0.35, 0.7), 9.0)
	spawn("blood", pos, Vector3(0, 0.3, 0), 0.4, 0.9, 0.4, 0.0)


func dirt_hit(pos: Vector3) -> void:
	for i in 2:
		spawn("dust", pos, Vector3(0, rng.randf_range(2.0, 4.0), 0) + _rv(1.5), 0.3, 0.9, rng.randf_range(0.5, 0.9), 6.0)
	spawn("spark", pos + Vector3(0, 0.1, 0), _rv(4.0) + Vector3(0, 3, 0), 0.08, 0.02, 0.25, 9.0)


func gore_burst(pos: Vector3, from: Vector3, power: float, count: int, charred: bool = false) -> void:
	var dir := (pos - from)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	for i in 10:
		spawn("blood", pos + Vector3(0, 1.0, 0), dir * rng.randf_range(2, 8) * power + _rv(4.0) + Vector3(0, rng.randf_range(2, 7), 0), 0.3, 0.7, rng.randf_range(0.5, 1.0), 10.0)
	spawn("blood", pos + Vector3(0, 1.0, 0), dir * 1.5, 0.8, 2.2, 0.6, 0.0)
	splat(pos + dir * rng.randf_range(0.5, 2.0), rng.randf_range(1.2, 2.4), Color(0.18, 0.01, 0.01, 0.85))
	for i in count:
		var g = gib_bodies[gib_idx]
		gib_idx = (gib_idx + 1) % gib_bodies.size()
		var b: RigidBody3D = g.b
		b.freeze = false
		b.visible = true
		b.scale = Vector3.ONE
		b.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.6, 1.6), rng.randf_range(-0.3, 0.3))
		b.linear_velocity = dir * rng.randf_range(3, 9) * power + Vector3(rng.randf_range(-3, 3), rng.randf_range(4, 11) * power, rng.randf_range(-3, 3))
		b.angular_velocity = _rv(14.0)
		var mi: MeshInstance3D = b.get_child(0)
		mi.transparency = 0.0
		g.t = rng.randf_range(4.0, 6.0)
	if charred:
		for i in 4:
			spawn("smoke", pos + Vector3(0, 1, 0), _rv(1.0) + Vector3(0, 2, 0), 0.8, 2.5, 2.0, -0.4)


func bricks(pos: Vector3, count: int, outward: Vector3 = Vector3(0, 0, -1), power: float = 1.0) -> void:
	for i in count:
		var g = brick_bodies[brick_idx]
		brick_idx = (brick_idx + 1) % brick_bodies.size()
		var b: RigidBody3D = g.b
		b.freeze = false
		b.visible = true
		b.scale = Vector3.ONE
		b.global_position = pos + _rv(1.2)
		b.linear_velocity = outward * rng.randf_range(2, 8) * power + Vector3(rng.randf_range(-3, 3), rng.randf_range(1, 6) * power, 0)
		b.angular_velocity = _rv(6.0)
		g.t = rng.randf_range(6.0, 9.0)
	for i in 6:
		spawn("dust", pos + _rv(1.5), _rv(3.0) + Vector3(0, 2, 0) + outward * 2.0, 1.5, 4.5, rng.randf_range(1.5, 3.0), 0.3)


func muzzle(pos: Vector3, dir: Vector3, big: float = 1.0) -> void:
	spawn("flash", pos, dir * 6.0, 0.9 * big, 0.3 * big, 0.05)
	spawn("flash", pos + dir * 0.4, dir * 14.0, 0.6 * big, 0.2 * big, 0.06)
	spawn("smoke", pos + dir * 0.5, dir * 3.0 + Vector3(0, 1.0, 0), 0.25 * big, 1.2 * big, 0.9, -0.5)


func explosion(pos: Vector3, radius: float, big: float = 1.0) -> void:
	var p := Vector3(pos.x, maxf(pos.y, 0.2), pos.z)
	# core flash + fireball
	spawn("flash", p + Vector3(0, 0.8, 0), Vector3.ZERO, radius * 1.4 * big, radius * 2.0 * big, 0.12)
	for i in int(18 * big):
		var v := _rv(1.0).normalized() * rng.randf_range(4.0, 11.0) * big
		v.y = absf(v.y) * 1.2 + 2.0
		spawn("fire", p + Vector3(0, 0.6, 0), v, rng.randf_range(1.2, 2.4) * big, rng.randf_range(2.5, 4.5) * big, rng.randf_range(0.5, 1.0), -1.0)
	# rolling smoke column
	for i in int(14 * big):
		var v := _rv(1.0) * 5.0 * big
		v.y = rng.randf_range(2.0, 6.0) * big
		spawn("smoke", p + Vector3(0, 1.0, 0) + _rv(radius * 0.3), v, rng.randf_range(1.5, 2.5) * big, rng.randf_range(5.0, 9.0) * big, rng.randf_range(3.0, 6.0), -0.25)
	# dirt thrown up
	for i in int(12 * big):
		var v := _rv(1.0) * 7.0
		v.y = rng.randf_range(8.0, 16.0) * big
		spawn("dust", p, v, 0.5, 1.6, rng.randf_range(1.0, 1.6), 14.0)
	# sparks / shrapnel
	for i in int(30 * big):
		var v := _rv(1.0).normalized() * rng.randf_range(10.0, 26.0)
		v.y = absf(v.y) + 3.0
		spawn("spark", p + Vector3(0, 0.5, 0), v, 0.18, 0.05, rng.randf_range(0.4, 1.1), 14.0)
	# shockwave ring (flat-ish expanding glow)
	spawn("ring", p + Vector3(0, 0.3, 0), Vector3.ZERO, radius * 0.5, radius * 3.0 * big, 0.35)
	splat(p, radius * rng.randf_range(0.9, 1.3), Color(0.03, 0.025, 0.02, 0.92))
	flash(p + Vector3(0, 2.0, 0), Color(1.0, 0.55, 0.2), 14.0 * big, radius * 4.0, 0.6 * big + 0.2)
	shake = minf(shake + 0.35 * big, 1.6)


func gas_burst(pos: Vector3) -> void:
	for i in 16:
		spawn("gas", pos + Vector3(0, 1.0, 0), _rv(1.0) * 7.0 + Vector3(0, 2.0, 0), 1.0, 4.5, rng.randf_range(1.8, 3.0), -0.2)
	for i in 16:
		spawn("blood", pos + Vector3(0, 1.2, 0), _rv(1.0) * 12.0 + Vector3(0, 5, 0), 0.4, 0.8, rng.randf_range(0.6, 1.1), 10.0)
	splat(pos, 3.0, Color(0.2, 0.25, 0.05, 0.85))


func fire_puff(pos: Vector3, scale: float = 1.0) -> void:
	spawn("fire", pos, Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(1.5, 3.0), rng.randf_range(-0.4, 0.4)) * scale, 0.5 * scale, 1.3 * scale, rng.randf_range(0.4, 0.8), -2.0)
