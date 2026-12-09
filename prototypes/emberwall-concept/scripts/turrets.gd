# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## Turret slots along the wall top. Gatling (hitscan), Flamer (cone + ignite), Mortar (lobbed shells at the densest crowd).

const T := preload("res://scripts/tuning.gd")
const M := preload("res://scripts/meshes.gd")

var horde
var fx
var audio
var wall
var main
var slots: Array = []
var rng := RandomNumberGenerator.new()
var flame_active := 0

var mat_metal: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_sand: StandardMaterial3D
var mat_red: StandardMaterial3D
var mat_brass: StandardMaterial3D
var mat_glow: StandardMaterial3D


var rate_mult := 1.0   # cards: all turrets fire faster
var dmg_mult := 1.0
var mortar_extra := 0


func build() -> void:
	rng.randomize()
	mat_metal = M.mat(Color(0.32, 0.34, 0.33), 0.45, 0.7)
	mat_dark = M.mat(Color(0.12, 0.12, 0.13), 0.5, 0.6)
	mat_sand = M.mat(Color(0.42, 0.37, 0.27), 0.95)
	mat_red = M.mat(Color(0.5, 0.1, 0.06), 0.6, 0.3)
	mat_brass = M.mat(Color(0.7, 0.55, 0.25), 0.35, 0.9)
	mat_glow = M.mat_emit(Color(1.0, 0.45, 0.1), 3.0)
	for x in T.TURRET_SLOTS_X:
		var root := Node3D.new()
		root.position = Vector3(x, T.WALL_HEIGHT, 0.2)
		add_child(root)
		# build pad: a ring of sandbags so an empty slot reads as a place to build
		var pad := Node3D.new()
		root.add_child(pad)
		for k in 8:
			var a := float(k) / 8.0 * TAU
			M.part(pad, M.boxm(0.9, 0.45, 0.5), mat_sand, Vector3(cos(a) * 1.5, 0.22, sin(a) * 1.5), Vector3(0, -a, 0))
		var marker := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.0
		tm.outer_radius = 1.2
		marker.mesh = tm
		marker.material_override = M.mat_emit(Color(1.0, 0.75, 0.2), 2.0)
		marker.position = Vector3(0, 0.1, 0)
		root.add_child(marker)
		slots.append({"x": x, "root": root, "marker": marker, "type": "", "level": 0, "node": null, "head": null, "barrel": null,
			"cd": 0.0, "spin": 0.0, "disabled": false, "seg": wall.seg_at_x(x), "aim": Vector3(x, 0, -30), "firing": false, "invested": 0, "stun": 0.0})


func show_markers(on: bool) -> void:
	for s in slots:
		s.marker.visible = on and not s.disabled


func build_turret(i: int, type: String) -> void:
	var s = slots[i]
	if s.node:
		s.node.queue_free()
	s.type = type
	s.level = 1
	_make_model(i)
	if audio:
		audio.play("build", 0.0, 0.1)
	fx.bricks(s.root.global_position + Vector3(0, 0.5, 0), 0)
	for k in 10:
		fx.spawn("dust", s.root.global_position + Vector3(rng.randf_range(-1.5, 1.5), 0.3, rng.randf_range(-1.5, 1.5)), Vector3(0, 1.5, 0), 0.6, 2.0, 1.0, 0.0)


func upgrade(i: int) -> void:
	var s = slots[i]
	s.level = mini(s.level + 1, T.TURRETS[s.type].cost.size())
	_make_model(i)
	if audio:
		audio.play("build", 2.0, 0.1)


func sell(i: int) -> void:
	var s = slots[i]
	if s.node:
		s.node.queue_free()
	s.node = null
	s.type = ""
	s.level = 0
	s.invested = 0


func _make_model(i: int) -> void:
	var s = slots[i]
	if s.node:
		s.node.queue_free()
	var n := Node3D.new()
	s.root.add_child(n)
	s.node = n
	var lv: int = s.level
	# shared base: armoured drum on a tripod
	M.part(n, M.cyl(0.9, 0.5, 14), mat_dark, Vector3(0, 0.3, 0))
	M.part(n, M.cyl(0.55, 0.6, 10), mat_metal, Vector3(0, 0.8, 0))
	if lv >= 2:
		M.part(n, M.cyl(1.05, 0.25, 14), mat_red, Vector3(0, 0.5, 0))
	if lv >= 4:
		M.part(n, M.cyl(0.62, 0.12, 12), mat_brass, Vector3(0, 1.05, 0))
	if lv >= 5:
		M.part(n, M.cyl(1.12, 0.06, 16), mat_glow, Vector3(0, 0.66, 0))  # glowing max-level ring
	var head := Node3D.new()
	head.position = Vector3(0, 1.2, 0)
	n.add_child(head)
	s.head = head
	match s.type:
		"gatling":
			M.part(head, M.boxm(1.0, 0.7, 1.3), mat_metal, Vector3(0, 0, 0.2))
			M.part(head, M.boxm(1.3, 0.9, 0.1), mat_dark, Vector3(0, 0.1, -0.5))  # shield
			var barrel := Node3D.new()
			barrel.position = Vector3(0, 0.05, -0.6)
			head.add_child(barrel)
			s.barrel = barrel
			var nb := 6 if lv < 3 else 8
			for k in nb:
				var a := float(k) / nb * TAU
				M.part(barrel, M.cyl(0.05, 1.9, 6), mat_dark, Vector3(cos(a) * 0.15, sin(a) * 0.15, -0.95), Vector3(PI / 2, 0, 0))
			M.part(barrel, M.cyl(0.24, 0.12, 10), mat_metal, Vector3(0, 0, -1.6), Vector3(PI / 2, 0, 0))
			M.part(head, M.boxm(0.4, 0.4, 0.6), mat_brass, Vector3(0.7, -0.1, 0.3))  # ammo box
			if lv >= 2:
				M.part(head, M.boxm(0.4, 0.4, 0.6), mat_brass, Vector3(-0.7, -0.1, 0.3))
			if lv >= 3:
				M.part(barrel, M.cyl(0.05, 1.9, 6), mat_dark, Vector3(0, 0.38, -0.95), Vector3(PI / 2, 0, 0))
				M.part(barrel, M.cyl(0.05, 1.9, 6), mat_dark, Vector3(0, -0.38, -0.95), Vector3(PI / 2, 0, 0))
		"flamer":
			M.part(head, M.cyl(0.35, 1.3, 10), mat_red, Vector3(0.45, 0.1, 0.4), Vector3(0, 0, 0))
			M.part(head, M.cyl(0.35, 1.3, 10), mat_red, Vector3(-0.45, 0.1, 0.4), Vector3(0, 0, 0))
			if lv >= 2:
				M.part(head, M.cyl(0.3, 1.1, 10), mat_red, Vector3(0, 0.1, 0.8))
			M.part(head, M.boxm(0.6, 0.5, 1.0), mat_metal, Vector3(0, 0, -0.2))
			var barrel := Node3D.new()
			barrel.position = Vector3(0, 0.0, -0.7)
			head.add_child(barrel)
			s.barrel = barrel
			M.part(barrel, M.cyl(0.12, 1.4 + lv * 0.2, 8, 0.18), mat_dark, Vector3(0, 0, -0.7), Vector3(-PI / 2, 0, 0))
			M.part(barrel, M.cyl(0.06, 0.1, 6), mat_glow, Vector3(0, -0.12, -1.4 - lv * 0.1), Vector3(PI / 2, 0, 0))  # pilot light
		"mortar":
			M.part(head, M.boxm(1.2, 0.3, 1.2), mat_metal, Vector3(0, -0.15, 0))
			var barrel := Node3D.new()
			barrel.position = Vector3(0, 0.1, 0)
			head.add_child(barrel)
			s.barrel = barrel
			M.part(barrel, M.cyl(0.32, 2.0, 12), mat_dark, Vector3(0, 0.9, -0.2), Vector3(-0.35, 0, 0))
			M.part(barrel, M.cyl(0.4, 0.2, 12), mat_metal, Vector3(0, 1.85, -0.55), Vector3(-0.35, 0, 0))
			if lv >= 3:
				M.part(barrel, M.cyl(0.26, 1.8, 12), mat_dark, Vector3(0.75, 0.8, -0.2), Vector3(-0.35, 0, 0))
			for k in lv + 1:
				M.part(head, M.cyl(0.14, 0.6, 8), mat_brass, Vector3(-0.8 + k * 0.3, 0.1, 0.6))


## Knock a turret out for a while (rock hit, acid). It smokes and sparks until it recovers.
func stun(i: int, secs: float) -> void:
	var s = slots[i]
	if s.type == "":
		return
	s.stun = maxf(s.stun, secs)
	fx.explosion(s.root.global_position + Vector3(0, 1.2, 0), 1.2, 0.3)


func set_disabled_for_segment(seg: int, disabled: bool) -> void:
	for s in slots:
		if s.seg == seg:
			s.disabled = disabled
			if s.node:
				s.node.visible = not disabled
				if disabled:
					fx.explosion(s.root.global_position, 2.0, 0.6)


func update(dt: float) -> void:
	var any_flame := false
	for i in slots.size():
		var s = slots[i]
		if s.type == "" or s.disabled:
			continue
		var d: Dictionary = T.TURRETS[s.type]
		var lv: int = s.level - 1
		var base: Vector3 = s.root.global_position + Vector3(0, 1.3, 0)
		s.firing = false
		if s.stun > 0.0:
			s.stun -= dt
			if rng.randf() < dt * 8.0:
				fx.spawn("smoke", base, Vector3(rng.randf_range(-0.5, 0.5), 2.0, 0), 0.4, 1.6, 1.5, -0.3)
			if rng.randf() < dt * 6.0:
				fx.spawn("spark", base, Vector3(rng.randf_range(-3, 3), rng.randf_range(2, 5), rng.randf_range(-3, 3)), 0.1, 0.02, 0.4, 9.0)
			continue
		s.cd -= dt * rate_mult
		match s.type:
			"gatling":
				var tgt = horde.nearest(base, d.range[lv])
				if tgt:
					var aimp: Vector3 = tgt.pos + Vector3(0, 1.1 * tgt.scale, 0)
					_aim(s, aimp, dt, 9.0)
					s.spin += dt * 30.0
					s.firing = true
					while s.cd <= 0.0:
						s.cd += 1.0 / d.rps[lv]
						var muzzle: Vector3 = s.barrel.global_position + (aimp - base).normalized() * 1.7
						var dirv := (aimp - muzzle).normalized()
						dirv = (dirv + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.025).normalized()
						var far := _ground_hit(muzzle, dirv)
						var end: Vector3 = horde.hit_ray(muzzle, far, d.damage[lv] * dmg_mult, d.pierce[lv])
						fx.tracer(muzzle, end, 0.16, 200.0, 8.0)
						fx.muzzle(muzzle, dirv, 0.6)
						if end.is_equal_approx(far):
							fx.dirt_hit(far)
						if rng.randf() < 0.5:
							fx.spawn("brass", muzzle - dirv * 1.2, Vector3(rng.randf_range(1, 3), 3, rng.randf_range(-1, 1)), 0.09, 0.09, 0.8, 12.0)
						if audio:
							audio.play("gatling", -9.0, 0.12)
					if rng.randf() < 0.3:
						fx.flash(muzzle_pos(s), Color(1.0, 0.7, 0.3), 2.5, 7.0, 0.06)
				else:
					s.cd = maxf(s.cd, 0.0)
				s.spin = maxf(s.spin - dt * 10.0, 0.0)
				s.barrel.rotation.z += s.spin * dt
			"flamer":
				var tgt = horde.nearest(base, d.range[lv])
				if tgt:
					var aimp: Vector3 = tgt.pos + Vector3(0, 0.5, 0)
					_aim(s, aimp, dt, 5.0)
					s.firing = true
					any_flame = true
					var dirv: Vector3 = -s.head.global_transform.basis.z
					var nozzle: Vector3 = s.barrel.global_position + dirv * 1.6
					var dist: float = base.distance_to(aimp)
					var sp: float = dist * 1.4
					for k in 5:
						var v := (aimp - nozzle).normalized() * sp + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1.0), rng.randf_range(-1, 1)) * sp * 0.13
						fx.spawn("fire", nozzle, v, 0.3, 2.6 + lv * 0.4, rng.randf_range(0.6, 0.9), 2.5)
					if rng.randf() < 0.4:
						fx.spawn("smoke", aimp + Vector3(0, 1.5, 0), Vector3(0, 2.5, 0), 1.0, 4.0, 2.5, -0.3)
					if s.cd <= 0.0:
						s.cd = 0.1
						horde.cone(base, aimp - base, d.range[lv], cos(deg_to_rad(d.cone_deg[lv])), d.dps[lv] * 0.1 * dmg_mult)
					if rng.randf() < 0.25:
						fx.flash(aimp + Vector3(0, 1.5, 0), Color(1.0, 0.5, 0.15), 5.0, 12.0, 0.15)
			"mortar":
				if s.cd <= 0.0:
					var p: Vector3 = horde.densest(base, 12.0, d.range[lv])
					if p != Vector3.INF:
						s.cd = d.reload[lv]
						_aim(s, p, 1.0, 100.0)
						for k in d.shells[lv] + mortar_extra:
							var tp := p + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)) * float(k)
							var mz: Vector3 = s.barrel.global_position + Vector3(0, 2.0, -0.6)
							main.launch_shell(mz, tp, d.damage[lv] * dmg_mult, d.radius[lv], 2.2 + float(k) * 0.25)
							fx.muzzle(mz, Vector3(0, 1, -0.4).normalized(), 1.6)
							fx.flash(mz, Color(1.0, 0.6, 0.25), 6.0, 10.0, 0.15)
						if audio:
							audio.play("mortar", -3.0, 0.1)
					else:
						s.cd = 0.3
	flame_active = 1 if any_flame else 0


func muzzle_pos(s) -> Vector3:
	return s.barrel.global_position - s.head.global_transform.basis.z * 1.7


func _aim(s, p: Vector3, dt: float, speed: float) -> void:
	var head: Node3D = s.head
	var hp := head.global_position
	var to := p - hp
	var yaw := atan2(-to.x, -to.z)
	head.rotation.y = lerp_angle(head.rotation.y, yaw, minf(dt * speed, 1.0))
	if s.type == "gatling":
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		s.barrel.rotation.x = lerp_angle(s.barrel.rotation.x, pitch, minf(dt * speed, 1.0))


func _ground_hit(a: Vector3, dir: Vector3) -> Vector3:
	if dir.y < -0.001:
		var t := -a.y / dir.y
		return a + dir * minf(t, 200.0)
	return a + dir * 200.0
