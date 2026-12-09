# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## The city wall: 8 destructible segments around an indestructible central gun tower.
## Each segment is built of stone blocks; blocks break away as its HP drops, and it collapses at 0.

const T := preload("res://scripts/tuning.gd")
const M := preload("res://scripts/meshes.gd")

signal segment_collapsed(i: int)

const SEG_W := 12.0
const THICK := 3.2
const BLOCK_W := 2.0
const BLOCK_H := 1.4
const SEG_CENTERS := [-46.0, -34.0, -22.0, -10.0, 10.0, 22.0, 34.0, 46.0]

var seg_max: float = T.SEG_HP  # max HP of one segment (raised by the skill tree and cards)
var fx  # fx.gd
var audio
var segs: Array = []   # {x, hp, collapsed, blocks:[{i, tr, shown}], order:[], shown_count, body}
var mm: MultiMesh
var rng := RandomNumberGenerator.new()


func build() -> void:
	rng.seed = 42
	var cols := []
	var trs := []
	for si in SEG_CENTERS.size():
		var cx: float = SEG_CENTERS[si]
		var seg := {"x": cx, "hp": seg_max, "collapsed": false, "blocks": [], "order": [], "shown": 0, "body": null, "crack_t": 0.0}
		var nx := int(SEG_W / BLOCK_W)
		var ny := int(T.WALL_HEIGHT / BLOCK_H)
		for yy in ny:
			for xx in nx:
				var off := 0.5 if yy % 2 == 1 else 0.0
				var bx := cx - SEG_W * 0.5 + (xx + 0.5 + off * 0.0) * BLOCK_W
				var w := BLOCK_W - 0.06
				var pos := Vector3(bx, (yy + 0.5) * BLOCK_H, 0.0)
				var jitter := Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.08, 0.08))
				var b := Basis().scaled(Vector3(w, BLOCK_H - 0.06, THICK + rng.randf_range(-0.1, 0.1)))
				if yy % 2 == 1:
					pos.x += (BLOCK_W * 0.5) * (1.0 if xx % 2 == 0 else -1.0) * 0.0
				var tr := Transform3D(b, pos + jitter)
				seg.blocks.append({"i": trs.size(), "tr": tr, "y": yy})
				trs.append(tr)
				var g := rng.randf_range(0.42, 0.56)
				cols.append(Color(g, g * 0.96, g * 0.9))
		# crenellations
		for k in 6:
			var mx := cx - SEG_W * 0.5 + 1.0 + k * 2.0
			var tr := Transform3D(Basis().scaled(Vector3(1.2, 1.1, 0.9)), Vector3(mx, T.WALL_HEIGHT + 0.55, -THICK * 0.5 + 0.45))
			seg.blocks.append({"i": trs.size(), "tr": tr, "y": ny})
			trs.append(tr)
			var g2 := rng.randf_range(0.38, 0.5)
			cols.append(Color(g2, g2 * 0.95, g2 * 0.9))
		# removal order: top rows first, randomised within the row; bottom row never goes
		var keyed := []
		for bi in seg.blocks.size():
			if seg.blocks[bi].y > 0:
				keyed.append([float(seg.blocks[bi].y) * 10.0 + rng.randf() * 9.0, bi])
		keyed.sort_custom(func(a, b): return a[0] < b[0])  # removed from the end: top rows go first
		var order := []
		for kv in keyed:
			order.append(kv[1])
		seg.order = order
		seg.shown = order.size()
		# static collider for debris
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(SEG_W, T.WALL_HEIGHT, THICK)
		cs.shape = bs
		body.add_child(cs)
		body.position = Vector3(cx, T.WALL_HEIGHT * 0.5, 0)
		body.collision_layer = 1
		add_child(body)
		seg.body = body
		segs.append(seg)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	M.add_box(st, Vector3.ZERO, Vector3.ONE, Color.WHITE)
	mm.mesh = st.commit()
	mm.instance_count = trs.size()
	for i in trs.size():
		mm.set_instance_transform(i, trs[i])
		mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = M.stone_mat()
	add_child(mi)
	_build_tower()
	_build_wall_dressing()


func _build_tower() -> void:
	var stone := M.stone_mat()
	var t := Node3D.new()
	add_child(t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	M.add_box(st, Vector3(0, 5.0, 0.4), Vector3(8.4, 10.0, 6.0), Color(0.48, 0.46, 0.43))
	M.add_box(st, Vector3(0, 10.2, 0.4), Vector3(9.0, 0.5, 6.6), Color(0.4, 0.38, 0.36))
	for k in 5:
		M.add_box(st, Vector3(-3.6 + k * 1.8, 11.0, -2.7), Vector3(1.0, 1.2, 0.8), Color(0.44, 0.42, 0.4))
	for k in 2:
		M.add_box(st, Vector3(-4.2 + k * 8.4, 11.0, 0.4), Vector3(0.8, 1.2, 5.0), Color(0.44, 0.42, 0.4))
	# buttresses
	M.add_box(st, Vector3(-4.6, 3.0, -2.0), Vector3(1.2, 6.0, 2.0), Color(0.42, 0.4, 0.38))
	M.add_box(st, Vector3(4.6, 3.0, -2.0), Vector3(1.2, 6.0, 2.0), Color(0.42, 0.4, 0.38))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = stone
	t.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(8.4, 10.0, 6.0)
	cs.shape = bs
	body.add_child(cs)
	body.position = Vector3(0, 5, 0.4)
	add_child(body)
	# end towers framing the wall
	for sx in [-1.0, 1.0]:
		var et := MeshInstance3D.new()
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		M.add_box(st2, Vector3(0, 6, 0), Vector3(7, 12, 7), Color(0.45, 0.43, 0.4))
		for k in 4:
			M.add_box(st2, Vector3(-2.6 + k * 1.75, 12.6, -3.1), Vector3(1.0, 1.2, 0.8), Color(0.42, 0.4, 0.38))
		et.mesh = st2.commit()
		et.material_override = stone
		et.position = Vector3(sx * 55.5, 0, 0.3)
		add_child(et)


func _build_wall_dressing() -> void:
	# a walkway behind the wall, so the top reads as a rampart
	var wood := M.mat(Color(0.24, 0.17, 0.11), 0.9)
	for sx in [-1.0, 1.0]:
		M.part(self, M.boxm(48.0, 0.3, 2.4), wood, Vector3(sx * 28.0, T.WALL_HEIGHT - 0.2, THICK * 0.5 + 1.1))
		for k in 9:
			M.part(self, M.boxm(0.3, T.WALL_HEIGHT - 0.3, 0.3), wood, Vector3(sx * (6.0 + k * 5.5), (T.WALL_HEIGHT - 0.3) * 0.5, THICK * 0.5 + 2.1))


func seg_at_x(x: float) -> int:
	var best := -1
	var bd := 1e9
	for i in SEG_CENTERS.size():
		var d := absf(x - SEG_CENTERS[i])
		if d < bd:
			bd = d
			best = i
	if bd > SEG_W * 0.5 + 0.5:
		return -1
	return best


func damage(i: int, amount: float, at: Vector3 = Vector3.INF) -> void:
	if i < 0 or i >= segs.size():
		return
	var s = segs[i]
	if s.collapsed:
		return
	s.hp = maxf(s.hp - amount, 0.0)
	_update_blocks(i, at)
	if s.hp <= 0.0:
		_collapse(i)


func _update_blocks(i: int, at: Vector3) -> void:
	var s = segs[i]
	var want := int(ceil(s.order.size() * (s.hp / seg_max)))
	while s.shown > want:
		s.shown -= 1
		var b = s.blocks[s.order[s.shown]]
		mm.set_instance_transform(b.i, Transform3D(Basis().scaled(Vector3.ZERO), b.tr.origin))
		if fx:
			fx.bricks(b.tr.origin + Vector3(0, 0, -0.5), 1, Vector3(0, 0, -1), 0.7)
		if audio and randf() < 0.4:
			audio.play("crumble", -10.0, 0.25)


func _collapse(i: int) -> void:
	var s = segs[i]
	s.collapsed = true
	s.body.get_child(0).disabled = true
	for bi in s.order:
		var b = s.blocks[bi]
		mm.set_instance_transform(b.i, Transform3D(Basis().scaled(Vector3.ZERO), b.tr.origin))
	s.shown = 0
	if fx:
		for k in 5:
			fx.bricks(Vector3(s.x + rng.randf_range(-5, 5), rng.randf_range(2, 6), 0), 4, Vector3(0, 0, -1), 1.3)
		for k in 30:
			fx.spawn("dust", Vector3(s.x + rng.randf_range(-6, 6), rng.randf_range(0.5, 6), rng.randf_range(-3, 3)), Vector3(rng.randf_range(-4, 4), rng.randf_range(1, 5), rng.randf_range(-6, 2)), 3.0, 9.0, rng.randf_range(3.0, 6.0), 0.2)
		fx.shake = 1.4
	if audio:
		audio.play("crumble", 2.0, 0.1)
		audio.play("explosion", -4.0, 0.2)
	segment_collapsed.emit(i)


func repair(i: int) -> void:
	var s = segs[i]
	s.hp = seg_max
	s.collapsed = false
	s.body.get_child(0).disabled = false
	for b in s.blocks:
		mm.set_instance_transform(b.i, b.tr)
	s.shown = s.order.size()


func repair_cost(i: int) -> int:
	var s = segs[i]
	var c: float = (seg_max - s.hp) * T.REPAIR_COST_PER_HP
	if s.collapsed:
		c += T.REBUILD_EXTRA
	return int(ceil(c))


func total_repair_cost() -> int:
	var c := 0
	for i in segs.size():
		c += repair_cost(i)
	return c


func most_damaged() -> int:
	var best := -1
	var lo := 1e9
	for i in segs.size():
		var s = segs[i]
		var v: float = -1.0 if s.collapsed else s.hp
		if v < lo and v < seg_max:
			lo = v
			best = i
	return best


func is_open(i: int) -> bool:
	return i >= 0 and segs[i].collapsed
