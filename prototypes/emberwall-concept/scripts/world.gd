# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## The battlefield: night sky, scorched field, burning wrecks, fuel barrels, searchlights, smoke.
## Also owns explosive props (barrels, fuel trucks) and the dawn transition.

const T := preload("res://scripts/tuning.gd")
const M := preload("res://scripts/meshes.gd")

const SKY_SHADER := """
shader_type sky;
uniform float dawn = 0.0;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 top = vec3(0.008, 0.012, 0.035);
	vec3 hor = vec3(0.05, 0.05, 0.075);
	vec3 col = mix(hor, top, smoothstep(0.0, 0.45, h));
	float hg = exp(-max(h, 0.0) * 9.0);
	col += vec3(0.85, 0.3, 0.07) * hg * (0.18 + 0.45 * smoothstep(-0.3, 1.0, d.z));
	vec3 sp = floor(d * 260.0);
	float st = step(0.9965, hash(sp)) * smoothstep(0.05, 0.3, h) * (0.5 + 0.5 * sin(TIME * 2.0 + hash(sp + 1.0) * 30.0));
	col += vec3(0.8, 0.85, 1.0) * st * 0.9 * (1.0 - dawn);
	vec3 md = normalize(vec3(-0.45, 0.32, -0.83));
	float m = dot(d, md);
	col += vec3(0.85, 0.9, 1.0) * smoothstep(0.9990, 0.9994, m) * 3.0 * (1.0 - dawn);
	col += vec3(0.25, 0.3, 0.45) * pow(max(m, 0.0), 40.0) * 0.6 * (1.0 - dawn);
	vec3 sun = normalize(vec3(0.25, 0.06, -1.0));
	float s = max(dot(d, sun), 0.0);
	vec3 dc = mix(vec3(1.0, 0.55, 0.3), vec3(0.32, 0.45, 0.7), smoothstep(0.0, 0.55, h));
	dc += vec3(1.0, 0.75, 0.45) * pow(s, 300.0) * 30.0 + vec3(1.0, 0.5, 0.2) * pow(s, 6.0) * 0.8;
	col = mix(col, dc, dawn);
	if (h < 0.0) { col = mix(col, col * 0.4, smoothstep(0.0, -0.15, h)); }
	COLOR = col;
}
"""

const GROUND_SHADER := """
shader_type spatial;
uniform sampler2D n1 : repeat_enable, filter_linear_mipmap;
uniform sampler2D n2 : repeat_enable, filter_linear_mipmap;
uniform float moat_fire = 0.0;
uniform float now = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float a = texture(n1, wp.xz * 0.012).r;
	float b = texture(n2, wp.xz * 0.11).r;
	float c = texture(n2, wp.xz * 0.6).r;
	vec3 dirt = vec3(0.15, 0.12, 0.09);
	vec3 grass = vec3(0.075, 0.09, 0.05);
	vec3 mud = vec3(0.06, 0.05, 0.045);
	vec3 col = mix(dirt, grass, smoothstep(0.45, 0.7, a));
	col = mix(col, mud, smoothstep(0.5, 0.8, b) * 0.7);
	float road = 1.0 - smoothstep(3.2, 4.2, abs(wp.x + sin(wp.z * 0.045) * 4.0));
	road *= step(wp.z, -3.0);
	col = mix(col, vec3(0.1, 0.1, 0.1) * (0.8 + c * 0.4), road * 0.85);
	float moat = step(-9.5, wp.z) * step(wp.z, -3.2) * step(abs(wp.x), 52.0);
	col = mix(col, vec3(0.035, 0.03, 0.028), moat * 0.9);
	ALBEDO = col * (0.75 + c * 0.5);
	ROUGHNESS = mix(0.95, 0.6, moat);
	float fl = 0.5 + 0.5 * sin(now * 9.0 + wp.x * 1.3 + b * 20.0);
	EMISSION = vec3(1.0, 0.35, 0.05) * moat * moat_fire * (0.6 + b * 1.4) * (0.6 + fl * 0.6) * 2.0;
}
"""

var fx
var horde
var audio
var env: Environment
var sky_mat: ShaderMaterial
var ground_mat: ShaderMaterial
var moon: DirectionalLight3D
var fill: DirectionalLight3D
var emitters: Array = []    # {pos, kind, rate, acc, s0, s1, life, spread, vel}
var props: Array = []        # {pos, r, hp, kind, node, alive}
var spots: Array = []
var flicker_lights: Array = []
var rng := RandomNumberGenerator.new()
var now := 0.0
var dawn := 0.0
var dawn_target := 0.0
var moat_fire := 0.0
var moat_lights: Array = []


func build() -> void:
	rng.seed = 1337
	_environment()
	_ground()
	_field_props()
	_backdrop()
	_city_glow()
	_searchlights()
	_braziers()
	spawn_barrels()


func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	sky_mat.shader = sh
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.22, 0.28)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.6)
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.08, 0.1)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.7, 0.7, 0.75)
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_anisotropy = 0.5
	env.ssao_enabled = true
	env.ssao_intensity = 1.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 140.0
	moon.light_volumetric_fog_energy = 0.4
	add_child(moon)
	moon.look_at_from_position(Vector3(0, 0, 0), Vector3(0.45, -0.55, 0.83), Vector3.UP)
	# the burning city behind the wall throws warm light onto the field and the horde's faces
	fill = DirectionalLight3D.new()
	fill.light_color = Color(1.0, 0.5, 0.22)
	fill.light_energy = 0.6
	fill.shadow_enabled = false
	fill.light_volumetric_fog_energy = 0.0
	add_child(fill)
	fill.look_at_from_position(Vector3(0, 0, 0), Vector3(0.1, -0.32, -1.0), Vector3.UP)


func _ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(700, 700)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	ground_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	ground_mat.shader = sh
	ground_mat.set_shader_parameter("n1", M.noise_tex(0.02, 512, 3))
	ground_mat.set_shader_parameter("n2", M.noise_tex(0.05, 512, 5))
	mi.material_override = ground_mat
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	body.collision_layer = 1
	add_child(body)
	# trench lip in front of the moat
	var lip := M.mat(Color(0.12, 0.1, 0.08), 0.95)
	M.part(self, M.boxm(104, 0.4, 0.6), lip, Vector3(0, 0.1, T.MOAT_Z0 - 0.3))


func _field_props() -> void:
	var dark_metal := M.mat(Color(0.1, 0.1, 0.1), 0.6, 0.6)
	var rust := M.mat(Color(0.22, 0.12, 0.07), 0.8, 0.4)
	var charred := M.mat(Color(0.05, 0.045, 0.04), 0.9)
	var wood := M.mat(Color(0.18, 0.13, 0.09), 0.9)
	# tank traps (czech hedgehogs)
	for i in 26:
		var p := Vector3(rng.randf_range(-48, 48), 0, rng.randf_range(-70, -16))
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rng.randf() * TAU
		add_child(n)
		for k in 3:
			var r := Vector3.ZERO
			r[k] = PI / 4
			r[(k + 1) % 3] = PI / 4 if k != 1 else 0.0
			M.part(n, M.boxm(0.25, 2.6, 0.25), rust, Vector3(0, 0.75, 0), r)
	# barbed wire lines: posts + sagging wire
	for row in [-13.5, -24.0]:
		var x := -50.0
		while x < 50.0:
			M.part(self, M.boxm(0.12, 1.4, 0.12), wood, Vector3(x, 0.7, row + rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)))
			M.part(self, M.boxm(4.0, 0.03, 0.03), dark_metal, Vector3(x + 2.0, 1.0, row))
			M.part(self, M.boxm(4.0, 0.03, 0.03), dark_metal, Vector3(x + 2.0, 0.55, row))
			x += 4.0
	# burning wrecks (permanent fires)
	var wrecks := [Vector3(-30, 0, -38), Vector3(24, 0, -52), Vector3(-6, 0, -78), Vector3(41, 0, -30), Vector3(-44, 0, -64)]
	for p in wrecks:
		var car := _car(charred, dark_metal)
		car.position = p
		car.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
		add_child(car)
		emitters.append({"pos": p + Vector3(0, 1.2, 0), "kind": "fire", "rate": 22.0, "acc": 0.0, "s0": 0.8, "s1": 2.2, "life": 0.9, "spread": 1.4, "vel": Vector3(0, 3.0, 0)})
		emitters.append({"pos": p + Vector3(0, 2.5, 0), "kind": "smoke", "rate": 4.0, "acc": 0.0, "s0": 1.5, "s1": 7.0, "life": 7.0, "spread": 0.8, "vel": Vector3(0.6, 3.2, 0.3)})
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, 2.0, 0)
		l.light_color = Color(1.0, 0.45, 0.12)
		l.light_energy = 4.0
		l.omni_range = 16.0
		l.light_volumetric_fog_energy = 1.5
		add_child(l)
		flicker_lights.append({"l": l, "base": 4.0})
	# dead trees
	for i in 14:
		var p := Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-130, -40))
		var n := Node3D.new()
		n.position = p
		add_child(n)
		var h := rng.randf_range(4, 8)
		M.part(n, M.cyl(0.25, h, 6, 0.1), charred, Vector3(0, h * 0.5, 0), Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)))
		for k in 4:
			var bh := rng.randf_range(h * 0.4, h * 0.9)
			M.part(n, M.cyl(0.08, rng.randf_range(1.5, 3.0), 5, 0.03), charred, Vector3(0, bh, 0), Vector3(rng.randf_range(0.6, 1.2), rng.randf() * TAU, 0))


func _car(body_mat: Material, metal: Material) -> Node3D:
	var n := Node3D.new()
	M.part(n, M.boxm(2.0, 0.8, 4.4), body_mat, Vector3(0, 0.75, 0))
	M.part(n, M.boxm(1.8, 0.7, 2.2), body_mat, Vector3(0, 1.45, 0.2))
	for sx in [-1.0, 1.0]:
		for sz in [-1.4, 1.4]:
			M.part(n, M.cyl(0.38, 0.3, 10), metal, Vector3(sx * 1.0, 0.38, sz), Vector3(0, 0, PI / 2))
	return n


func _backdrop() -> void:
	var ruin := M.mat(Color(0.13, 0.12, 0.12), 0.95)
	var rock := M.mat(Color(0.1, 0.095, 0.09), 1.0)
	var win := M.mat_emit(Color(1.0, 0.5, 0.15), 3.0)
	# ruined town on the far side of the field
	for i in 22:
		var p := Vector3(rng.randf_range(-110, 110), 0, rng.randf_range(-210, -160))
		var w := rng.randf_range(8, 18)
		var h := rng.randf_range(6, 22)
		var n := Node3D.new()
		n.position = p
		add_child(n)
		M.part(n, M.boxm(w, h, rng.randf_range(8, 14)), ruin, Vector3(0, h * 0.5, 0))
		# broken top
		M.part(n, M.boxm(w * 0.5, rng.randf_range(2, 5), 6), ruin, Vector3(rng.randf_range(-w * 0.25, w * 0.25), h + 1.0, 0), Vector3(0, 0, rng.randf_range(-0.4, 0.4)))
		for k in rng.randi_range(0, 4):
			M.part(n, M.boxm(1.2, 1.6, 0.2), win, Vector3(rng.randf_range(-w * 0.4, w * 0.4), rng.randf_range(2, h - 2), -7.1))
		if rng.randf() < 0.45:
			emitters.append({"pos": p + Vector3(0, h + 1.0, 0), "kind": "fire", "rate": 10.0, "acc": 0.0, "s0": 3.0, "s1": 7.0, "life": 1.2, "spread": w * 0.3, "vel": Vector3(0, 5, 0)})
			emitters.append({"pos": p + Vector3(0, h + 3.0, 0), "kind": "smoke", "rate": 2.0, "acc": 0.0, "s0": 6.0, "s1": 26.0, "life": 14.0, "spread": 3.0, "vel": Vector3(2.0, 5.0, 0.5)})
	# cliffs framing the field
	for sx in [-1.0, 1.0]:
		for k in 9:
			var p := Vector3(sx * rng.randf_range(62, 80), 0, -k * 22.0 + rng.randf_range(-6, 6))
			var s := Vector3(rng.randf_range(14, 24), rng.randf_range(10, 24), rng.randf_range(16, 26))
			M.part(self, M.boxm(s.x, s.y, s.z), rock, p + Vector3(0, s.y * 0.4, 0), Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
	# great smoke pillars on the horizon
	for p in [Vector3(-70, 10, -240), Vector3(40, 10, -260), Vector3(120, 10, -200), Vector3(-140, 10, -190)]:
		emitters.append({"pos": p, "kind": "smoke", "rate": 2.5, "acc": 0.0, "s0": 14.0, "s1": 45.0, "life": 18.0, "spread": 8.0, "vel": Vector3(3.0, 7.0, 1.0)})
		emitters.append({"pos": p - Vector3(0, 8, 0), "kind": "fire", "rate": 8.0, "acc": 0.0, "s0": 6.0, "s1": 12.0, "life": 1.5, "spread": 6.0, "vel": Vector3(0, 6, 0)})


func _city_glow() -> void:
	# the city behind the wall is burning: orange light from behind, embers drifting overhead
	for x in [-30.0, 0.0, 30.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 10, 22)
		l.light_color = Color(1.0, 0.42, 0.12)
		l.light_energy = 3.5
		l.omni_range = 45.0
		l.light_volumetric_fog_energy = 0.6
		add_child(l)
		flicker_lights.append({"l": l, "base": 3.5})
	var house := M.mat(Color(0.14, 0.12, 0.11), 0.9)
	var roof := M.mat(Color(0.2, 0.09, 0.07), 0.8)
	for i in 16:
		var p := Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(10, 45))
		if absf(p.x) < 9.0:
			p.x += 18.0 * signf(p.x + 0.1)
		var h := rng.randf_range(4, 9)
		M.part(self, M.boxm(6, h, 6), house, p + Vector3(0, h * 0.5, 0))
		M.part(self, M.boxm(6.6, 1.5, 6.6), roof, p + Vector3(0, h + 0.75, 0), Vector3(0, 0, 0.1))
		if rng.randf() < 0.4:
			emitters.append({"pos": p + Vector3(0, h + 1.5, 0), "kind": "fire", "rate": 12.0, "acc": 0.0, "s0": 1.5, "s1": 4.0, "life": 1.0, "spread": 2.0, "vel": Vector3(0, 4, 0)})
			emitters.append({"pos": p + Vector3(0, h + 3.0, 0), "kind": "smoke", "rate": 2.0, "acc": 0.0, "s0": 3.0, "s1": 14.0, "life": 9.0, "spread": 1.5, "vel": Vector3(1.0, 4.0, -1.0)})
	# drifting embers over the battlefield
	emitters.append({"pos": Vector3(0, 6, -10), "kind": "spark", "rate": 28.0, "acc": 0.0, "s0": 0.09, "s1": 0.05, "life": 5.0, "spread": 45.0, "vel": Vector3(1.5, 1.2, -1.0), "ember": true})


func _searchlights() -> void:
	var metal := M.mat(Color(0.15, 0.15, 0.16), 0.5, 0.7)
	for sx in [-1.0, 1.0]:
		var n := Node3D.new()
		n.position = Vector3(sx * 55.5, 13.4, -1.0)
		add_child(n)
		M.part(n, M.cyl(0.8, 1.2, 12), metal, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		var s := SpotLight3D.new()
		s.light_color = Color(0.85, 0.9, 1.0)
		s.light_energy = 14.0
		s.spot_range = 160.0
		s.spot_angle = 7.5
		s.spot_attenuation = 0.6
		s.shadow_enabled = false
		s.light_volumetric_fog_energy = 6.0
		n.add_child(s)
		spots.append({"n": n, "s": s, "phase": 0.0 if sx < 0 else 2.0, "side": sx})


func _braziers() -> void:
	var iron := M.mat(Color(0.1, 0.09, 0.08), 0.7, 0.5)
	for x in [-50.0, -40.0, -28.0, -16.0, 16.0, 28.0, 40.0, 50.0]:
		var p := Vector3(x + 5.0, T.WALL_HEIGHT, 1.2)
		if absf(p.x) > 53.0:
			p.x -= 10.0 * signf(p.x)
		M.part(self, M.cyl(0.35, 0.6, 8, 0.5), iron, p + Vector3(0, 0.3, 0))
		emitters.append({"pos": p + Vector3(0, 0.8, 0), "kind": "fire", "rate": 14.0, "acc": 0.0, "s0": 0.4, "s1": 0.9, "life": 0.7, "spread": 0.25, "vel": Vector3(0, 2.0, 0)})
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, 1.4, 0)
		l.light_color = Color(1.0, 0.5, 0.18)
		l.light_energy = 2.2
		l.omni_range = 11.0
		add_child(l)
		flicker_lights.append({"l": l, "base": 2.2})


## Explosive props: clusters of fuel barrels and a few fuel trucks out in the field.
func spawn_barrels() -> void:
	for p in props:
		if p.alive and p.node:
			p.node.queue_free()
	props.clear()
	var red := M.mat(Color(0.55, 0.08, 0.05), 0.5, 0.4)
	var band := M.mat(Color(0.8, 0.65, 0.15), 0.5, 0.5)
	var spots_xz := [Vector2(-36, -22), Vector2(-12, -34), Vector2(14, -27), Vector2(34, -40), Vector2(-24, -55), Vector2(6, -60), Vector2(40, -18)]
	for xz in spots_xz:
		var n := Node3D.new()
		n.position = Vector3(xz.x, 0, xz.y)
		add_child(n)
		for k in 4:
			var o := Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2))
			M.part(n, M.cyl(0.42, 1.2, 12), red, o + Vector3(0, 0.6, 0))
			M.part(n, M.cyl(0.44, 0.08, 12), band, o + Vector3(0, 0.9, 0))
		props.append({"pos": n.position, "r": 2.4, "hp": 60.0, "kind": "barrels", "node": n, "alive": true})
	# fuel trucks: bigger, tougher, bigger boom
	var tank := M.mat(Color(0.6, 0.6, 0.58), 0.4, 0.8)
	var cab := M.mat(Color(0.35, 0.1, 0.08), 0.6, 0.3)
	var metal := M.mat(Color(0.08, 0.08, 0.08), 0.6, 0.5)
	for xz in [Vector2(-18, -44), Vector2(24, -64)]:
		var n := Node3D.new()
		n.position = Vector3(xz.x, 0, xz.y)
		n.rotation.y = rng.randf_range(-0.6, 0.6) + PI / 2
		add_child(n)
		M.part(n, M.cyl(1.2, 6.0, 14), tank, Vector3(0, 1.9, 0.6), Vector3(PI / 2, 0, 0))
		M.part(n, M.boxm(2.4, 2.0, 2.0), cab, Vector3(0, 1.5, -3.6))
		for sz in [-3.4, -0.5, 2.5]:
			for sx in [-1.1, 1.1]:
				M.part(n, M.cyl(0.5, 0.4, 10), metal, Vector3(sx, 0.5, sz), Vector3(0, 0, PI / 2))
		props.append({"pos": n.position, "r": 3.6, "hp": 220.0, "kind": "truck", "node": n, "alive": true})


## Returns a list of props that blew up (main applies the blast).
func damage_props(point: Vector3, dmg: float, radius: float = 0.0) -> Array:
	var out := []
	for p in props:
		if not p.alive:
			continue
		var d := Vector2(point.x - p.pos.x, point.z - p.pos.z).length()
		if d < p.r + radius:
			p.hp -= dmg
			if p.hp <= 0.0:
				p.alive = false
				p.node.queue_free()
				p.node = null
				out.append(p)
	return out


func _process(dt: float) -> void:
	now += dt
	ground_mat.set_shader_parameter("now", now)
	ground_mat.set_shader_parameter("moat_fire", moat_fire)
	# emitters
	for e in emitters:
		var rate: float = e.rate
		if e.has("ember"):
			rate *= 1.0 - dawn * 0.7
		e.acc += rate * dt
		while e.acc >= 1.0:
			e.acc -= 1.0
			var sp: float = e.spread
			var p: Vector3 = e.pos + Vector3(rng.randf_range(-sp, sp), rng.randf_range(-0.2, 0.2) * sp * (0.2 if not e.has("ember") else 0.4), rng.randf_range(-sp, sp) * (0.5 if not e.has("ember") else 1.2))
			var v: Vector3 = e.vel + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5)) * e.vel.length() * 0.3
			var grav := -0.6 if e.kind == "fire" else (-0.15 if e.kind == "smoke" else -0.05)
			fx.spawn(e.kind, p, v, e.s0, e.s1, e.life * rng.randf_range(0.8, 1.2), grav)
	for f in flicker_lights:
		f.l.light_energy = f.base * (0.75 + 0.25 * sin(now * 13.0 + f.l.position.x) * sin(now * 7.3 + f.l.position.z) + rng.randf() * 0.12) * (1.0 - dawn * 0.6)
	for s in spots:
		s.phase += dt * 0.35
		var yaw: float = sin(s.phase) * 0.55 - s.side * 0.25
		var pitch := -0.17 + sin(s.phase * 1.7) * 0.05
		s.n.rotation = Vector3(pitch, yaw, 0)
		s.s.light_energy = 14.0 * (1.0 - dawn)
	# moat fire light + flames
	for l in moat_lights:
		l.light_energy = moat_fire * (6.0 + rng.randf() * 2.0)
	if moat_fire > 0.01:
		for k in int(70.0 * moat_fire * dt * 60.0 / 60.0 * 2.0) + 1:
			var p := Vector3(rng.randf_range(-51, 51), 0.2, rng.randf_range(T.MOAT_Z0 + 0.3, T.MOAT_Z1 - 0.3))
			fx.spawn("fire", p, Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(3.0, 6.5), rng.randf_range(-0.5, 0.5)) * moat_fire, 0.9, 2.8 * moat_fire + 0.5, rng.randf_range(0.5, 1.0), -1.5)
		if rng.randf() < 0.5 * moat_fire:
			fx.spawn("smoke", Vector3(rng.randf_range(-51, 51), 3.0, rng.randf_range(T.MOAT_Z0, T.MOAT_Z1)), Vector3(0, 4, -1), 2.0, 8.0, 4.0, -0.2)
	# dawn
	dawn = move_toward(dawn, dawn_target, dt / 7.0)
	sky_mat.set_shader_parameter("dawn", dawn)
	moon.light_color = Color(0.55, 0.65, 1.0).lerp(Color(1.0, 0.72, 0.5), dawn)
	moon.light_energy = lerpf(0.45, 1.6, dawn)
	if dawn > 0.0:
		var tr := Transform3D()
		var dir := Vector3(0.45, -0.55, 0.83).lerp(Vector3(-0.25, -0.18, 1.0), dawn).normalized()
		moon.global_transform = tr.looking_at(dir, Vector3.UP)
	env.ambient_light_energy = lerpf(0.4, 0.8, dawn)
	fill.light_energy = lerpf(0.6, 0.2, dawn)
	env.ambient_light_color = Color(0.24, 0.22, 0.28).lerp(Color(0.6, 0.5, 0.45), dawn)
	env.fog_light_color = Color(0.09, 0.08, 0.1).lerp(Color(0.55, 0.42, 0.35), dawn)


func make_moat_lights() -> void:
	for x in [-40.0, -20.0, 0.0, 20.0, 40.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 3.0, (T.MOAT_Z0 + T.MOAT_Z1) * 0.5)
		l.light_color = Color(1.0, 0.45, 0.12)
		l.light_energy = 0.0
		l.omni_range = 22.0
		l.light_volumetric_fog_energy = 2.0
		add_child(l)
		moat_lights.append(l)
