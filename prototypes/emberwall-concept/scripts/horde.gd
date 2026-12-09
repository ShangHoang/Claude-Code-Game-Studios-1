# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## The horde: simulation + rendering of hundreds of zombies.
## One MultiMesh per kind; the shader swings limbs from the per-instance custom data,
## so the CPU only writes one transform + 8 floats per zombie per frame.

const T := preload("res://scripts/tuning.gd")
const M := preload("res://scripts/meshes.gd")

signal killed(kind: String, pos: Vector3, cause: String)
signal leaked(pos: Vector3)
signal boulder_hit(pos: Vector3)

const KINDS := ["walker", "runner", "brute", "bloater", "colossus", "shield", "thrower", "spitter", "leaper"]
const CAPS := [760, 280, 50, 50, 3, 30, 40, 40, 90]
const K_SHIELD := 5
const K_THROWER := 6
const K_SPITTER := 7
const K_LEAPER := 8
const ST_WALK := 0
const ST_WALL := 1
const ST_THROUGH := 2
const ST_OVER := 3
const ST_RANGED := 4  # thrower / spitter standing off and lobbing

const ZOMBIE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float now = 0.0;
uniform float lean = 0.22;
uniform float leg_amp = 0.55;
uniform float arm_base = 1.35;
uniform float arm_amp = 0.25;
uniform float shoulder_y = 1.47;
uniform float hip_y = 0.96;
uniform vec3 eye_color : source_color = vec3(1.0, 0.8, 0.35);
uniform float eye_glow = 7.0;
uniform float corpse = 0.0;
varying float v_flag;
varying float v_flash;
varying float v_burn;
varying float v_seed;

mat3 rotx(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c)); }
mat3 rotz(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0)); }

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float freq = floor(cu.x) / 100.0;
	v_seed = fract(cu.x);
	float mode = cu.y;
	float ph = (now * freq + v_seed * 7.0) * 6.2831;
	float part = UV2.x;
	v_flag = UV2.y;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float a = 0.0;
	float body = -lean;
	float roll = sin(ph * 0.5) * 0.07;
	float bob = abs(sin(ph)) * 0.05;
	if (mode < 0.5) {
		if (part > 2.5) { a = sin(ph) * leg_amp * (part < 3.5 ? 1.0 : -1.0); }
		else if (part > 0.5) { a = arm_base + sin(ph + 1.3) * arm_amp * (part < 1.5 ? 1.0 : -1.0) + v_seed * 0.3; }
	} else if (mode < 1.5) {
		bob = 0.0;
		body = -lean - 0.1;
		if (part > 2.5) { a = (part < 3.5 ? 0.25 : -0.15); }
		else if (part > 0.5) { a = 2.0 + sin(now * 9.0 + v_seed * 20.0 + (part < 1.5 ? 0.0 : 2.2)) * 0.75; }
	} else if (mode < 2.5) {
		bob = 0.0;
		body = -0.35;
		float cl = sin(now * 6.0 + v_seed * 30.0);
		if (part > 2.5) { a = 0.9 + cl * 0.6 * (part < 3.5 ? 1.0 : -1.0); }
		else if (part > 0.5) { a = 2.75 + cl * 0.45 * (part < 1.5 ? 1.0 : -1.0); }
	} else {
		bob = 0.0;
		roll = (v_seed - 0.5) * 0.6;
		float k = clamp((now - cu.z) / 0.45, 0.0, 1.0);
		body = -mix(lean, 1.52, k * k);
		if (part > 2.5) { a = (part < 3.5 ? 0.35 : -0.25) * k; }
		else if (part > 0.5) { a = mix(arm_base, (part < 1.5 ? 2.8 : 0.9), k); }
		v_flag = 0.0;
	}
	if (part > 0.5) {
		float py = part > 2.5 ? hip_y : shoulder_y;
		vec3 piv = vec3(0.0, py, 0.0);
		mat3 R = rotx(a);
		p = R * (p - piv) + piv;
		n = R * n;
	}
	mat3 B = rotz(roll) * rotx(body);
	p = B * p;
	n = B * n;
	p.y += bob;
	VERTEX = p;
	NORMAL = n;
	v_flash = (mode < 2.5 && now - cu.z < 0.07) ? 1.0 : 0.0;
	v_burn = cu.w;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float charred = v_burn > 0.5 ? 1.0 : 0.0;
	col = mix(col, vec3(0.045, 0.035, 0.03), charred * 0.75);
	col = mix(col, vec3(0.1, 0.04, 0.03), corpse * 0.6) * (1.0 - corpse * 0.55);
	ALBEDO = col;
	ROUGHNESS = 0.8 + corpse * 0.2;
	SPECULAR = 0.5 - corpse * 0.45;
	vec3 em = vec3(0.0);
	if (v_flag > 0.5 && v_flag < 1.5) { em += eye_color * eye_glow; }
	if (v_flag > 1.5) { em += vec3(0.55, 0.95, 0.2) * (1.2 + 0.6 * sin(now * 5.0 + v_seed * 9.0)); }
	em += vec3(1.0, 0.85, 0.75) * v_flash * 1.6;
	if (v_burn > 0.5 && v_burn < 1.5) {
		float f = 0.55 + 0.45 * sin(now * 31.0 + v_seed * 50.0 + VERTEX.y * 9.0);
		em += vec3(1.0, 0.32, 0.04) * f * 2.2;
	}
	EMISSION = em;
}
"""

## Second pass: draws a glowing silhouette only where a zombie is hidden behind the wall,
## so the crowd at the wall foot stays visible and shootable.
const XRAY_FRAGMENT := """
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 xray_color : source_color = vec3(1.0, 0.25, 0.08);
uniform float xray_all = 0.0;
void fragment() {
	float scene = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float scene_lin = -sv.z / sv.w;
	float me_lin = -VERTEX.z;
	if (me_lin < scene_lin + 1.2 || (v_wz < -9.0 && xray_all < 0.5)) { discard; }
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(-VERTEX)));
	float eye = (v_flag > 0.5 && v_flag < 1.5) ? 1.0 : 0.0;
	ALBEDO = xray_color * (0.6 + rim * 1.4) + vec3(1.0, 0.85, 0.4) * eye * 2.0;
	ALPHA = 0.32 + rim * 0.35 + eye * 0.5;
}
"""


const HIT_PAD := 0.3  # extra hit radius (m) so shots that look like hits are hits


## Show every hidden zombie as a silhouette (used for the last few of a wave).
func set_xray_all(on: bool) -> void:
	for m in xmats:
		m.set_shader_parameter("xray_all", 1.0 if on else 0.0)


## The living zombie whose body is nearest the cursor on screen, within max_px; INF if none.
func pick_on_screen(cam: Camera3D, mp: Vector2, max_px: float) -> Vector3:
	var best := Vector3.INF
	var best_d := max_px * max_px
	for o in zs:
		if not o.alive:
			continue
		var c: Vector3 = o.pos + Vector3(0, 1.05 * o.scale, 0)
		if cam.is_position_behind(c):
			continue
		var sp := cam.unproject_position(c)
		var d2 := sp.distance_squared_to(mp)
		# bigger zombies get a bigger catch area
		var k: float = 1.0 + (o.scale - 1.2) * 0.5
		d2 /= k * k
		if d2 < best_d:
			best_d = d2
			best = c
	return best


class Z:
	var kind := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var hp := 1.0
	var max_hp := 1.0
	var speed := 1.0
	var scale := 1.0
	var freq := 1.0
	var seed := 0.0
	var cseed := 0.0
	var depth := 0.0
	var state := 0
	var seg := -1
	var tx := 0.0
	var hit_t := -10.0
	var burn := 0.0
	var tint := Color.WHITE
	var alive := true
	var radius := 0.4
	var timer := 0.0
	var over_t := 0.0
	var hold_z := 0.0
	var lane_x := INF

var wall  # wall.gd
var fx    # fx.gd
var audio
var zs: Array = []
var mms: Array = []
var bufs: Array = []
var mats: Array = []
var corpse_mm: Array = []
var corpse_idx := [0, 0]
var corpse_mat: Array = []
var xmats: Array = []
var last_hit_count := 0
var moat_mult := 1.0
var shield_mult := 1.0  # bullet damage vs shields (cards can raise it)
var stun_mult := 1.0    # how long turrets stay knocked out
var turrets  # turrets.gd, for throwers and spitters to target
var lanes: Array = []      # streets / canyon lines to follow while z < lane_end_z
var lane_end_z := -999.0
var burn_mult := 1.0
var now := 0.0
var rng := RandomNumberGenerator.new()
var grid := {}
var seg_load: Array = []
var seg_pile: Array = []
var seg_over_t: Array = []
var pending_blasts: Array = []
var fire_zones: Array = []   # {pos, r, t}
var moat_on := false
var spread_t := 0.0
var boulders: Array = []
var boss: Z = null
var hp_mult := 1.0
var kill_streak_frame := 0   # kills during this frame (for multi-kill callouts)
var blast_kills := 0


func _ready() -> void:
	rng.randomize()
	var sh := Shader.new()
	sh.code = ZOMBIE_SHADER
	var xsh := Shader.new()
	var base_code: String = ZOMBIE_SHADER.substr(0, ZOMBIE_SHADER.find("void fragment()"))
	xsh.code = base_code.replace("render_mode cull_disabled;", "render_mode cull_disabled, unshaded, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;").replace("varying float v_seed;", "varying float v_seed;\nvarying float v_wz;").replace("v_burn = cu.w;", "v_burn = cu.w;\n\tv_wz = (MODEL_MATRIX * vec4(p, 1.0)).z;") + XRAY_FRAGMENT
	for ki in KINDS.size():
		var kind: String = KINDS[ki]
		var mesh := M.zombie(kind)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		if kind == "runner":
			mat.set_shader_parameter("lean", 0.45)
			mat.set_shader_parameter("leg_amp", 0.85)
			mat.set_shader_parameter("arm_amp", 0.6)
			mat.set_shader_parameter("arm_base", 0.9)
		elif kind == "brute":
			mat.set_shader_parameter("lean", 0.15)
			mat.set_shader_parameter("arm_base", 0.4)
			mat.set_shader_parameter("arm_amp", 0.5)
			mat.set_shader_parameter("eye_color", Color(1.0, 0.35, 0.1))
		elif kind == "bloater":
			mat.set_shader_parameter("lean", 0.05)
			mat.set_shader_parameter("leg_amp", 0.35)
			mat.set_shader_parameter("arm_base", 0.6)
			mat.set_shader_parameter("eye_color", Color(0.7, 1.0, 0.3))
		elif kind == "colossus":
			mat.set_shader_parameter("lean", 0.12)
			mat.set_shader_parameter("leg_amp", 0.4)
			mat.set_shader_parameter("arm_base", 0.5)
			mat.set_shader_parameter("arm_amp", 0.6)
			mat.set_shader_parameter("eye_color", Color(1.0, 0.1, 0.05))
			mat.set_shader_parameter("eye_glow", 9.0)
		elif kind == "shield":
			mat.set_shader_parameter("lean", 0.05)
			mat.set_shader_parameter("leg_amp", 0.3)
			mat.set_shader_parameter("arm_base", 1.2)
			mat.set_shader_parameter("arm_amp", 0.05)
		elif kind == "thrower":
			mat.set_shader_parameter("lean", 0.35)
			mat.set_shader_parameter("arm_base", 0.3)
			mat.set_shader_parameter("arm_amp", 0.4)
			mat.set_shader_parameter("eye_color", Color(1.0, 0.55, 0.2))
		elif kind == "spitter":
			mat.set_shader_parameter("eye_color", Color(0.6, 1.0, 0.3))
			mat.set_shader_parameter("lean", 0.3)
		elif kind == "leaper":
			mat.set_shader_parameter("lean", 0.6)
			mat.set_shader_parameter("leg_amp", 0.95)
			mat.set_shader_parameter("arm_base", 0.6)
			mat.set_shader_parameter("arm_amp", 0.7)
			mat.set_shader_parameter("eye_color", Color(1.0, 0.15, 0.1))
			mat.set_shader_parameter("eye_glow", 9.0)
		var xm := ShaderMaterial.new()
		xm.shader = xsh
		for pn in ["lean", "leg_amp", "arm_base", "arm_amp"]:
			if mat.get_shader_parameter(pn) != null:
				xm.set_shader_parameter(pn, mat.get_shader_parameter(pn))
		mat.next_pass = xm
		xmats.append(xm)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = CAPS[ki]
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 80, 600))
		add_child(mi)
		mms.append(mm)
		mats.append(mat)
		var buf := PackedFloat32Array()
		buf.resize(CAPS[ki] * 20)
		bufs.append(buf)
	# corpses: 0 = small (walker mesh), 1 = big (brute mesh)
	for ci in 2:
		var mesh := M.zombie("walker" if ci == 0 else "brute")
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("corpse", 1.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = 500 if ci == 0 else 40
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -20, 0)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 80, 600))
		add_child(mi)
		corpse_mm.append(mm)
		corpse_mat.append(mat)
	for i in 8:
		seg_load.append(0.0)
		seg_pile.append(0.0)
		seg_over_t.append(0.0)


func alive_count() -> int:
	return zs.size()


func spawn(kind: String, x: float, z: float, tx: float) -> Z:
	var d: Dictionary = T.ZOMBIES[kind]
	var o := Z.new()
	o.kind = KINDS.find(kind)
	o.pos = Vector3(x, 0, z)
	o.hp = d.hp * hp_mult
	o.max_hp = o.hp
	o.speed = rng.randf_range(d.speed[0], d.speed[1])
	o.scale = rng.randf_range(d.scale[0], d.scale[1])
	o.freq = d.freq * o.speed / ((d.speed[0] + d.speed[1]) * 0.5) * rng.randf_range(0.9, 1.1)
	o.seed = rng.randf() * 0.98
	o.cseed = rng.randf()
	o.depth = rng.randf_range(0.0, 2.6) if o.kind < 2 else rng.randf_range(0.0, 0.8)
	if o.kind == K_THROWER:
		o.hold_z = rng.randf_range(T.THROWER_STOP_Z[0], T.THROWER_STOP_Z[1])
	elif o.kind == K_SPITTER:
		o.hold_z = rng.randf_range(T.SPITTER_STOP_Z[0], T.SPITTER_STOP_Z[1])
	o.radius = d.radius * o.scale
	# keep away from the central tower and the wall ends
	if absf(tx) < 5.6:
		tx = 5.6 * (1.0 if tx >= 0.0 else -1.0) + rng.randf_range(0.0, 2.0) * signf(tx + 0.001)
	o.tx = clampf(tx, -51.5, 51.5)
	if not lanes.is_empty():
		var best_l: float = lanes[0]
		for l in lanes:
			if absf(l - x) < absf(best_l - x):
				best_l = l
		o.lane_x = best_l + rng.randf_range(-3.2, 3.2)
	var g := rng.randf_range(0.8, 1.1)
	o.tint = Color(g * rng.randf_range(0.9, 1.1), g, g * rng.randf_range(0.9, 1.1))
	o.timer = rng.randf_range(0.0, T.COLOSSUS_THROW_EVERY)
	if o.kind == K_THROWER or o.kind == K_SPITTER:
		o.timer = rng.randf_range(0.5, 2.0)
	zs.append(o)
	if o.kind == 4:
		boss = o
	return o


func clear_all() -> void:
	zs.clear()
	boss = null
	boulders.clear()


# ------------------------------------------------------------------ update

func update(dt: float) -> void:
	now += dt
	for m in mats:
		m.set_shader_parameter("now", now)
	for m in corpse_mat:
		m.set_shader_parameter("now", now)
	for m in xmats:
		m.set_shader_parameter("now", now)
	kill_streak_frame = 0
	_build_grid()
	# pile load per wall segment
	for i in 8:
		seg_load[i] = 0.0
	for o in zs:
		if o.alive and o.state == ST_WALL and o.seg >= 0:
			seg_load[o.seg] += T.ZOMBIES[KINDS[o.kind]].pile
	var wall_dmg := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 8:
		var target := maxf(0.0, seg_load[i] - T.PILE_START) * T.PILE_PER_ZOMBIE
		seg_pile[i] = move_toward(seg_pile[i], minf(target, T.WALL_HEIGHT + 0.6), dt * 2.0)
	for o in zs:
		if not o.alive:
			continue
		_step(o, dt, wall_dmg)
	for i in 8:
		if wall_dmg[i] > 0.0:
			wall.damage(i, wall_dmg[i] * dt)
		# spill over a full pile
		if seg_pile[i] >= T.WALL_HEIGHT - 0.4 and not wall.is_open(i):
			seg_over_t[i] -= dt
			if seg_over_t[i] <= 0.0:
				seg_over_t[i] = T.OVER_INTERVAL
				_send_one_over(i)
	_fire_spread(dt)
	_update_zones(dt)
	_update_boulders(dt)
	while pending_blasts.size() > 0:
		var b = pending_blasts.pop_front()
		blast(b.pos, b.r, b.dmg, b.wall, false, "blast")
	_compact()
	_render()


func _step(o: Z, dt: float, wall_dmg: Array) -> void:
	var kind: String = KINDS[o.kind]
	# burning
	if o.burn > 0.0:
		o.burn -= dt
		_damage(o, T.BURN_DPS * burn_mult * dt, "fire", o.pos)
		if not o.alive:
			return
		if rng.randf() < dt * (7.0 if o.kind != 4 else 40.0):
			fx.fire_puff(o.pos + Vector3(rng.randf_range(-0.2, 0.2), (0.6 + rng.randf() * 1.0) * o.scale, rng.randf_range(-0.2, 0.2)), o.scale * 0.9)
		if rng.randf() < dt * 1.5:
			fx.spawn("smoke", o.pos + Vector3(0, 1.8 * o.scale, 0), Vector3(0, 2.0, 0), 0.5, 2.2, 2.0, -0.3)
	if moat_on and o.pos.z > T.MOAT_Z0 and o.pos.z < T.MOAT_Z1 and o.state != ST_THROUGH:
		o.burn = T.BURN_TIME
		_damage(o, T.MOAT_DPS * moat_mult * dt, "fire", o.pos)
		if not o.alive:
			return
	var front: float = T.WALL_FRONT_Z - o.depth - (o.radius - 0.4)
	match o.state:
		ST_WALK:
			var target := Vector3(o.tx + sin(now * 0.4 + o.seed * 20.0) * 1.5, 0, front)
			if o.lane_x != INF and o.pos.z < lane_end_z:
				target = Vector3(o.lane_x + sin(now * 0.4 + o.seed * 20.0) * 1.2, 0, lane_end_z + 2.0)
			var to := target - o.pos
			to.y = 0.0
			var dist := to.length()
			var spd := o.speed * (1.25 if o.burn > 0.0 else 1.0)
			if (o.kind == K_THROWER or o.kind == K_SPITTER) and o.pos.z >= o.hold_z:
				o.state = ST_RANGED
			elif dist < 0.3 or o.pos.z >= front - 0.05:
				_arrive(o)
			else:
				var dir := to / dist
				o.pos += dir * minf(spd * dt, dist)
				o.yaw = lerp_angle(o.yaw, atan2(-dir.x, -dir.z), dt * 4.0)
			if o.kind == 4:
				_boss_think(o, dt)
		ST_WALL:
			o.yaw = lerp_angle(o.yaw, 0.0, dt * 5.0)
			if wall.is_open(o.seg):
				o.state = ST_THROUGH
				return
			var d: Dictionary = T.ZOMBIES[kind]
			wall_dmg[o.seg] += d.wall_dps
			if o.kind < 2:
				var ty: float = seg_pile[o.seg] * o.cseed
				o.pos.y = move_toward(o.pos.y, ty, dt * 2.5)
				if o.pos.y > 0.4:
					o.pos.z = move_toward(o.pos.z, T.WALL_FRONT_Z - 0.2 - (1.0 - o.cseed) * 1.4, dt * 2.0)
			elif o.kind == 2:
				o.timer -= dt
				if o.timer <= 0.0:
					o.timer = rng.randf_range(1.2, 1.8)
					fx.spawn("dust", Vector3(o.pos.x, 2.0, -1.8), Vector3(rng.randf_range(-2, 2), 2, -3), 1.0, 2.6, 1.4, 0.5)
					fx.shake = minf(fx.shake + 0.08, 1.5)
					if audio:
						audio.play("crumble", -14.0, 0.3)
			elif o.kind == 4:
				_boss_think(o, dt)
			elif o.kind == K_LEAPER:
				# crouch on the rubble, then vault the wall
				o.timer -= dt
				o.pos.y = move_toward(o.pos.y, 1.2, dt * 3.0)
				if o.timer <= 0.0:
					o.state = ST_OVER
					o.over_t = 0.0
					if audio:
						audio.play("roar", -10.0, 0.3)
		ST_RANGED:
			o.yaw = lerp_angle(o.yaw, 0.0, dt * 3.0)
			o.timer -= dt
			if o.timer <= 0.0:
				if o.kind == K_THROWER:
					o.timer = T.THROW_EVERY * rng.randf_range(0.85, 1.15)
					_lob(o, "rock")
				else:
					o.timer = T.SPIT_EVERY * rng.randf_range(0.85, 1.15)
					_lob(o, "acid")
		ST_THROUGH:
			o.pos.y = move_toward(o.pos.y, 0.6 if o.pos.z < 2.0 else 0.0, dt * 2.0)
			o.pos += Vector3(0, 0, o.speed * (0.45 if o.pos.z < 2.0 else 1.0) * dt)  # scrambling over rubble
			o.yaw = lerp_angle(o.yaw, PI, dt * 4.0)
			if o.pos.z > 9.0:
				o.alive = false
				leaked.emit(o.pos)
		ST_OVER:
			o.over_t += dt
			var k := clampf(o.over_t / 0.9, 0.0, 1.0)
			if o.kind == K_LEAPER:
				k = clampf(o.over_t / 0.6, 0.0, 1.0)
			o.pos.y = lerpf(o.pos.y, T.WALL_HEIGHT + 0.9 + (2.5 if o.kind == K_LEAPER else 0.0) * sin(k * PI), k)
			o.pos.z = lerpf(T.WALL_FRONT_Z, 2.5, k * k)
			if k >= 1.0:
				o.alive = false
				fx.blood_hit(o.pos, Vector3(0, 0, 1), 6)
				leaked.emit(o.pos)


func _arrive(o: Z) -> void:
	o.seg = wall.seg_at_x(o.pos.x)
	if o.seg < 0:
		o.tx = clampf(o.pos.x, -50.0, 50.0)
		if absf(o.tx) < 6.0:
			o.tx = 6.5 * signf(o.tx + 0.001)
		o.pos.z = minf(o.pos.z, T.WALL_FRONT_Z - 1.0)
		return
	if o.kind == 3:
		# bloaters burst against the wall
		_damage(o, 99999.0, "self", o.pos)
		return
	if wall.is_open(o.seg):
		o.state = ST_THROUGH
	else:
		o.state = ST_WALL
		o.timer = rng.randf_range(0.5, 1.5)
		if o.kind == K_LEAPER:
			o.timer = T.LEAP_DELAY


func _send_one_over(seg: int) -> void:
	var best: Z = null
	for o in zs:
		if o.alive and o.state == ST_WALL and o.seg == seg and o.kind < 2:
			if best == null or o.pos.y > best.pos.y:
				best = o
	if best:
		best.state = ST_OVER
		best.over_t = 0.0


func _boss_think(o: Z, dt: float) -> void:
	o.timer -= dt
	if rng.randf() < dt * 3.0:
		fx.spawn("dust", o.pos + Vector3(rng.randf_range(-2, 2), 0.3, rng.randf_range(-2, 2)), Vector3(0, 1.5, 0), 2.0, 5.0, 2.0, 0.0)
	if o.timer <= 0.0 and o.pos.z > -110.0:
		o.timer = T.COLOSSUS_THROW_EVERY
		# rip a chunk of earth / masonry and hurl it at the wall
		var targets := []
		for i in 8:
			if not wall.segs[i].collapsed:
				targets.append(i)
		if targets.is_empty():
			return
		var si: int = targets[rng.randi() % targets.size()]
		var tgt := Vector3(wall.segs[si].x + rng.randf_range(-4, 4), T.WALL_HEIGHT * 0.7, 0.0)
		var start := o.pos + Vector3(0, 9.5, 0)
		var tt := clampf(start.distance_to(tgt) / 26.0, 1.4, 3.2)
		var vel := (tgt - start) / tt + Vector3(0, 0.5 * 9.8 * tt, 0)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.3
		sm.height = 2.2
		sm.radial_segments = 7
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = M.mat_emit(Color(0.9, 0.35, 0.08), 0.6)
		mi.position = start
		add_child(mi)
		boulders.append({"n": mi, "vel": vel, "seg": si, "t": 0.0})
		if audio:
			audio.play("roar", -2.0, 0.15)


## Thrower rock / spitter acid: an arcing projectile at a turret or the wall.
func _lob(o: Z, what: String) -> void:
	var built := []
	if turrets:
		for i in turrets.slots.size():
			var sl = turrets.slots[i]
			if sl.type != "" and not sl.disabled:
				if what == "rock" or absf(sl.x - o.pos.x) < 18.0:
					built.append(i)
	var tgt := Vector3(clampf(o.pos.x + rng.randf_range(-6, 6), -50, 50), rng.randf_range(2.0, 6.0), -1.7)
	var slot := -1
	if not built.is_empty() and rng.randf() < (0.6 if what == "rock" else 0.7):
		slot = built[rng.randi() % built.size()]
		tgt = turrets.slots[slot].root.global_position + Vector3(0, 1.2, 0)
	var start := o.pos + Vector3(0, 2.2 * o.scale, 0)
	var tt := clampf(start.distance_to(tgt) / (24.0 if what == "rock" else 16.0), 0.7, 2.2)
	var vel := (tgt - start) / tt + Vector3(0, 0.5 * 9.8 * tt, 0)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.45 if what == "rock" else 0.3
	sm.height = sm.radius * 1.7
	sm.radial_segments = 6
	sm.rings = 3
	mi.mesh = sm
	mi.material_override = M.mat(Color(0.35, 0.33, 0.3), 0.9) if what == "rock" else M.mat_emit(Color(0.5, 1.0, 0.2), 2.5)
	mi.position = start
	add_child(mi)
	boulders.append({"n": mi, "vel": vel, "seg": wall.seg_at_x(tgt.x), "t": 0.0, "what": what, "slot": slot, "tz": tgt.z})
	if audio:
		audio.play("launch" if what == "rock" else "splat", -14.0, 0.3)


func _lob_hit(b: Dictionary, p: Vector3) -> void:
	var seg: int = wall.seg_at_x(p.x)
	if b.what == "rock":
		if seg >= 0:
			wall.damage(seg, T.ROCK_WALL_DAMAGE)
		fx.bricks(p, 2, Vector3(0, 0.4, -1), 0.7)
		fx.explosion(p, 1.5, 0.35)
		if b.slot >= 0:
			turrets.stun(b.slot, T.ROCK_STUN * stun_mult)
	else:
		if seg >= 0:
			wall.damage(seg, T.SPIT_WALL_DAMAGE)
		fx.gas_burst(p - Vector3(0, 1.0, 0))
		for k in 10:
			fx.spawn("spark", p, Vector3(rng.randf_range(-4, 4), rng.randf_range(1, 5), rng.randf_range(-4, 1)), 0.12, 0.03, 0.6, 9.0)
		if turrets:
			for i in turrets.slots.size():
				var sl = turrets.slots[i]
				if sl.type != "" and absf(sl.x - p.x) < T.SPIT_STUN_RADIUS:
					turrets.stun(i, T.SPIT_STUN * stun_mult)
		if audio:
			audio.play("splat", -6.0, 0.2)


func _update_boulders(dt: float) -> void:
	for i in range(boulders.size() - 1, -1, -1):
		var b = boulders[i]
		b.vel.y -= 9.8 * dt
		var mi: MeshInstance3D = b.n
		mi.position += b.vel * dt
		mi.rotation += Vector3(3, 2, 1) * dt
		b.t += dt
		if b.get("what", "") != "":
			if b.what == "acid":
				fx.spawn("gas", mi.position, -b.vel * 0.05, 0.3, 0.9, 0.6, 0.0)
			else:
				fx.spawn("dust", mi.position, -b.vel * 0.05, 0.3, 1.0, 0.6, 0.0)
			if mi.position.z >= b.tz - 0.2 or mi.position.y < 0.3:
				_lob_hit(b, mi.position)
				mi.queue_free()
				boulders.remove_at(i)
			continue
		if rng.randf() < 0.9:
			fx.spawn("fire", mi.position, -b.vel * 0.1, 1.4, 2.8, 0.5, -1.0)
			fx.spawn("smoke", mi.position, -b.vel * 0.05, 1.0, 4.0, 2.5, -0.2)
		if mi.position.z >= -1.8 or mi.position.y < 0.5:
			wall.damage(b.seg, T.COLOSSUS_BOULDER_WALL_DAMAGE)
			fx.explosion(mi.position, 5.0, 1.3)
			fx.bricks(mi.position, 6, Vector3(0, 0.3, -1), 1.2)
			boulder_hit.emit(mi.position)
			blast(mi.position, 5.0, 80.0, 0.0, false, "blast", false)
			mi.queue_free()
			boulders.remove_at(i)


# ------------------------------------------------------------------ damage

func _damage(o: Z, amount: float, cause: String, from: Vector3) -> void:
	if not o.alive:
		return
	o.hp -= amount
	if cause != "fire":
		o.hit_t = now
	if o.hp <= 0.0:
		_kill(o, cause, from)


func _kill(o: Z, cause: String, from: Vector3) -> void:
	o.alive = false
	kill_streak_frame += 1
	var kind: String = KINDS[o.kind]
	var p := o.pos
	if o.kind == 3:
		# bloater: always bursts
		fx.gas_burst(p)
		fx.explosion(p + Vector3(0, 0.6, 0), 3.0, 0.6)
		var wd := T.BLOATER_WALL_DAMAGE if p.z > -6.0 else 0.0
		pending_blasts.append({"pos": p, "r": T.BLOATER_BLAST_RADIUS, "dmg": T.BLOATER_BLAST_DAMAGE, "wall": wd})
		if audio:
			audio.play("splat", 0.0, 0.2)
			audio.play("explosion_small", -2.0, 0.2)
	elif o.kind == 4:
		boss = null
		for k in 6:
			fx.explosion(p + Vector3(rng.randf_range(-5, 5), rng.randf_range(0, 8), rng.randf_range(-5, 5)), 6.0, 1.6)
		fx.gore_burst(p, from, 2.0, 30)
		_add_corpse(o, cause == "fire")
	elif cause == "blast":
		var n := 2 if o.kind < 2 else 6
		fx.gore_burst(p, from, 1.0 if o.kind < 2 else 0.7, n, false)
		if o.kind == 2:
			_add_corpse(o, false)
	elif cause == "fire":
		_add_corpse(o, true)
		fx.spawn("smoke", p + Vector3(0, 1.0, 0), Vector3(0, 2, 0), 0.8, 3.0, 2.5, -0.3)
	else:
		_add_corpse(o, false)
		fx.blood_hit(p + Vector3(0, 1.3 * o.scale, 0), (p - from).normalized(), 6)
		if rng.randf() < 0.25 or o.kind == 2:
			fx.gore_burst(p, from, 0.6, 1 if o.kind < 2 else 3)
		fx.splat(p, rng.randf_range(0.8, 1.5) * o.scale, Color(0.2, 0.01, 0.01, 0.8))
	killed.emit(kind, p, cause)


func _add_corpse(o: Z, charred: bool) -> void:
	var ci := 1 if o.kind >= 2 and o.kind <= K_SHIELD else 0
	var mm: MultiMesh = corpse_mm[ci]
	var idx: int = corpse_idx[ci]
	corpse_idx[ci] = (idx + 1) % mm.instance_count
	var s := o.scale
	var pos := o.pos
	pos.y = maxf(pos.y * 0.5 - 0.05, 0.0) if o.state == ST_WALL else 0.0
	var b := Basis(Vector3.UP, o.yaw).scaled(Vector3(s, s, s))
	mm.set_instance_transform(idx, Transform3D(b, pos))
	mm.set_instance_color(idx, o.tint)
	mm.set_instance_custom_data(idx, Color(floor(o.freq * 100.0) + o.seed, 3.0, now, 2.0 if charred else 0.0))


func ignite(o: Z) -> void:
	o.burn = T.BURN_TIME


## Hitscan with pierce. Returns where the shot stopped.
func hit_ray(a: Vector3, b: Vector3, dmg: float, pierce: int, ignite_hit: bool = false) -> Vector3:
	var d := b - a
	var L := d.length()
	if L < 0.01:
		return b
	var dn := d / L
	var hits := []
	var hx := Vector2(dn.x, dn.z)
	var hl2 := hx.length_squared()
	for o in zs:
		if not o.alive:
			continue
		var sc: float = o.scale
		# body = vertical cylinder from the feet to the top of the head, a little generous
		var r: float = o.radius * sc * 0.85 + HIT_PAD
		var y0: float = o.pos.y - 0.1
		var y1: float = o.pos.y + 1.95 * sc
		# t-range where the ray is inside the body's height
		var t0 := 0.0
		var t1 := L
		if absf(dn.y) > 0.0001:
			var ta := (y0 - a.y) / dn.y
			var tb := (y1 - a.y) / dn.y
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		elif a.y < y0 or a.y > y1:
			continue
		if t0 > t1:
			continue
		# closest horizontal approach inside that range
		var rel := Vector2(o.pos.x - a.x, o.pos.z - a.z)
		var tc := t0
		if hl2 > 0.000001:
			tc = clampf(rel.dot(hx) / hl2, t0, t1)
		var q := rel - hx * tc
		if q.length_squared() < r * r:
			hits.append([tc, o])
	last_hit_count = hits.size()
	if hits.is_empty():
		return b
	hits.sort_custom(func(x, y): return x[0] < y[0])
	var stop := b
	var n := mini(pierce, hits.size())
	for i in n:
		var o: Z = hits[i][1]
		var hp_point := a + dn * float(hits[i][0])
		if o.kind == K_SHIELD:
			# scrap plates: sparks, reduced damage, and the bullet goes no further
			fx.spawn("spark", hp_point, -dn * 6.0 + Vector3(0, 3, 0), 0.08, 0.02, 0.35, 9.0)
			fx.spawn("spark", hp_point, (-dn + Vector3(rng.randf_range(-1, 1), 1, 0)) * 5.0, 0.08, 0.02, 0.3, 9.0)
			_damage(o, dmg * T.SHIELD_BULLET_MULT * shield_mult, "bullet", a)
			return hp_point
		fx.blood_hit(hp_point, dn, 3)
		if ignite_hit:
			o.burn = T.BURN_TIME
		_damage(o, dmg, "bullet", a)
		if i == n - 1 and n >= pierce:
			stop = hp_point
	return stop


func blast(center: Vector3, radius: float, dmg: float, wall_dmg: float = 0.0, set_fire: bool = false, cause: String = "blast", count_kills: bool = true) -> int:
	var before := kill_streak_frame
	var r2 := radius * radius
	for o in zs:
		if not o.alive:
			continue
		var dx: float = o.pos.x - center.x
		var dz: float = o.pos.z - center.z
		var dy: float = (o.pos.y + 1.0) - center.y
		var d2 := dx * dx + dz * dz + dy * dy * 0.5
		var rr: float = radius + o.radius
		if d2 < rr * rr:
			var f := 1.0 - sqrt(d2) / rr
			if set_fire:
				o.burn = T.BURN_TIME
			_damage(o, dmg * (0.35 + 0.65 * f), cause, center)
			if o.alive and o.state == ST_WALL and o.pos.y > 0.5:
				o.pos.y *= 0.5  # knocked off the pile
	if wall_dmg > 0.0:
		var si: int = wall.seg_at_x(center.x)
		if si >= 0 and center.z > -6.0:
			wall.damage(si, wall_dmg, center)
	var k := kill_streak_frame - before
	if count_kills:
		blast_kills += k
	return k


func cone(origin: Vector3, dir: Vector3, rng_m: float, cos_half: float, dmg: float) -> void:
	var dh := Vector3(dir.x, 0, dir.z).normalized()
	for o in zs:
		if not o.alive:
			continue
		var to: Vector3 = o.pos - origin
		to.y = 0.0
		var dd := to.length()
		if dd > rng_m or dd < 0.5:
			continue
		if to.dot(dh) / dd > cos_half:
			o.burn = T.BURN_TIME
			_damage(o, dmg, "fire", origin)


func nearest(pos: Vector3, rng_m: float) -> Z:
	var best: Z = null
	var bd := rng_m * rng_m
	for o in zs:
		if not o.alive or o.state == ST_THROUGH or o.state == ST_OVER:
			continue
		var d2: float = (o.pos.x - pos.x) * (o.pos.x - pos.x) + (o.pos.z - pos.z) * (o.pos.z - pos.z)
		# threats at the wall count as closer
		if o.state == ST_WALL:
			d2 *= 0.5
		if o.kind == 3 or o.kind == 2:
			d2 *= 0.7
		if d2 < bd:
			bd = d2
			best = o
	return best


func densest(pos: Vector3, min_r: float, max_r: float) -> Vector3:
	var best := Vector3.INF
	var bc := 2
	for key in grid:
		var arr: Array = grid[key]
		if arr.size() <= bc:
			continue
		var o: Z = arr[0]
		var d := Vector2(o.pos.x - pos.x, o.pos.z - pos.z).length()
		if d < min_r or d > max_r:
			continue
		bc = arr.size()
		best = o.pos
	return best


# ------------------------------------------------------------------ internals

func _build_grid() -> void:
	grid.clear()
	for o in zs:
		if not o.alive:
			continue
		var key := int(floor((o.pos.x + 200.0) / 3.0)) * 1000 + int(floor((o.pos.z + 300.0) / 3.0))
		if grid.has(key):
			grid[key].append(o)
		else:
			grid[key] = [o]


func _fire_spread(dt: float) -> void:
	spread_t -= dt
	if spread_t > 0.0:
		return
	spread_t = 0.3
	for key in grid:
		var arr: Array = grid[key]
		var burning := false
		for o in arr:
			if o.burn > 0.0:
				burning = true
				break
		if not burning:
			continue
		for o in arr:
			if o.burn <= 0.0 and rng.randf() < T.BURN_SPREAD_CHANCE:
				o.burn = T.BURN_TIME


func _update_zones(dt: float) -> void:
	for i in range(fire_zones.size() - 1, -1, -1):
		var z = fire_zones[i]
		z.t -= dt
		if z.t <= 0.0:
			fire_zones.remove_at(i)
			continue
		var r: float = z.r
		for k in 3:
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * r
			fx.fire_puff(z.pos + Vector3(cos(a) * rr, 0.2, sin(a) * rr), 1.6)
		if rng.randf() < 0.3:
			fx.spawn("smoke", z.pos + Vector3(rng.randf_range(-r, r), 1.5, rng.randf_range(-r, r)), Vector3(0, 2.5, 0), 1.5, 5.0, 4.0, -0.2)
		for o in zs:
			if o.alive and o.burn <= 0.0 and o.pos.distance_squared_to(z.pos) < r * r:
				o.burn = T.BURN_TIME


func _compact() -> void:
	var i := 0
	while i < zs.size():
		if not zs[i].alive:
			zs[i] = zs[zs.size() - 1]
			zs.pop_back()
		else:
			i += 1


func _render() -> void:
	var by_kind := []
	for k in KINDS.size():
		by_kind.append([])
	for o in zs:
		if by_kind[o.kind].size() < CAPS[o.kind]:
			by_kind[o.kind].append(o)
	for k in KINDS.size():
		var buf: PackedFloat32Array = bufs[k]
		bufs[k] = PackedFloat32Array()  # drop the shared reference so writes below don't copy per element
		var j := 0
		for o in by_kind[k]:
			var s: float = o.scale
			var cy := cos(o.yaw) * s
			var sy := sin(o.yaw) * s
			var mode := 0.0
			if o.state == ST_WALL:
				mode = 2.0 if o.pos.y > 0.4 else 1.0
			elif o.state == ST_OVER:
				mode = 2.0
			elif o.state == ST_RANGED:
				mode = 1.0
			buf[j] = cy
			buf[j + 1] = 0.0
			buf[j + 2] = sy
			buf[j + 3] = o.pos.x
			buf[j + 4] = 0.0
			buf[j + 5] = s
			buf[j + 6] = 0.0
			buf[j + 7] = o.pos.y
			buf[j + 8] = -sy
			buf[j + 9] = 0.0
			buf[j + 10] = cy
			buf[j + 11] = o.pos.z
			buf[j + 12] = o.tint.r
			buf[j + 13] = o.tint.g
			buf[j + 14] = o.tint.b
			buf[j + 15] = 1.0
			buf[j + 16] = floor(o.freq * 100.0) + o.seed
			buf[j + 17] = mode
			buf[j + 18] = o.hit_t
			buf[j + 19] = 1.0 if o.burn > 0.0 else 0.0
			j += 20
		var mm: MultiMesh = mms[k]
		mm.buffer = buf
		mm.visible_instance_count = by_kind[k].size()
		bufs[k] = buf
