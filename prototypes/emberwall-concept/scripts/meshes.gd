# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends RefCounted
## Procedural meshes. Zombie bodies encode limb ids in UV2.x (0 body, 1 L arm, 2 R arm, 3 L leg, 4 R leg)
## and a glow flag in UV2.y (1 eyes, 2 pustules) so one shader animates the whole horde.

static func add_box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, part: float = 0.0, flag: float = 0.0, b: Basis = Basis()) -> void:
	var h := s * 0.5
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for n in dirs:
		var u: Vector3 = Vector3.UP if absf(n.y) < 0.5 else Vector3.RIGHT
		var v: Vector3 = n.cross(u)
		var cn: Vector3 = n * h
		var cu: Vector3 = u * h
		var cv: Vector3 = v * h
		var q := [cn - cu - cv, cn + cu - cv, cn + cu + cv, cn - cu + cv]
		var nn: Vector3 = (b * n).normalized()
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_normal(nn)
			st.set_color(col)
			st.set_uv(Vector2(0, 0))
			st.set_uv2(Vector2(part, flag))
			st.add_vertex(c + b * q[idx])


static func _jit(col: Color, rng: RandomNumberGenerator, amt: float = 0.08) -> Color:
	var k := 1.0 + rng.randf_range(-amt, amt)
	return Color(col.r * k, col.g * k, col.b * k)


## kind: "walker", "runner", "brute", "bloater", "colossus", "shield", "thrower", "spitter", "leaper"
static func zombie(kind: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color(0.40, 0.46, 0.34)
	var skin_dark := Color(0.30, 0.33, 0.25)
	var shirt := Color(0.36, 0.31, 0.27)
	var pants := Color(0.19, 0.21, 0.25)
	var blood := Color(0.32, 0.03, 0.02)
	var bone := Color(0.75, 0.72, 0.6)
	var eye := Color(1.0, 0.85, 0.45)
	var w := 1.0  # width factor
	if kind == "runner":
		w = 0.85
		shirt = Color(0.25, 0.28, 0.33)
	elif kind == "brute" or kind == "colossus":
		w = 1.35
		shirt = Color(0.22, 0.2, 0.18)
		skin = Color(0.43, 0.40, 0.33)
	elif kind == "bloater":
		skin = Color(0.45, 0.50, 0.30)
		shirt = Color(0.42, 0.40, 0.30)
	elif kind == "shield":
		w = 1.45
		skin = Color(0.47, 0.42, 0.36)
		shirt = Color(0.30, 0.27, 0.22)
	elif kind == "thrower":
		w = 1.1
		skin = Color(0.38, 0.40, 0.36)
		shirt = Color(0.28, 0.24, 0.20)
	elif kind == "spitter":
		skin = Color(0.36, 0.48, 0.30)
		shirt = Color(0.24, 0.30, 0.22)
	elif kind == "leaper":
		w = 0.75
		skin = Color(0.42, 0.38, 0.40)
		shirt = Color(0.16, 0.14, 0.15)
	# legs
	for side in [-1.0, 1.0]:
		var part := 3.0 if side < 0.0 else 4.0
		add_box(st, Vector3(side * 0.12 * w, 0.5, 0.0), Vector3(0.17 * w, 0.9, 0.2), _jit(pants, rng), part)
		add_box(st, Vector3(side * 0.12 * w, 0.05, -0.06), Vector3(0.17 * w, 0.1, 0.3), Color(0.08, 0.07, 0.06), part)
		if rng.randf() < 0.6:  # torn trouser showing skin
			add_box(st, Vector3(side * 0.12 * w, 0.32, -0.101), Vector3(0.12 * w, 0.18, 0.01), skin_dark, part)
	# pelvis + torso
	add_box(st, Vector3(0, 0.98, 0), Vector3(0.4 * w, 0.18, 0.24), pants)
	add_box(st, Vector3(0, 1.27, 0.02), Vector3(0.46 * w, 0.52, 0.27 * w), shirt)
	add_box(st, Vector3(0.08 * w, 1.24, -0.125 * w), Vector3(0.2 * w, 0.22, 0.03), blood)
	add_box(st, Vector3(-0.1 * w, 1.36, -0.128 * w), Vector3(0.12 * w, 0.04, 0.02), bone)
	add_box(st, Vector3(-0.1 * w, 1.29, -0.128 * w), Vector3(0.12 * w, 0.04, 0.02), bone)
	# neck + head (hunched forward)
	add_box(st, Vector3(0, 1.55, -0.03), Vector3(0.12, 0.1, 0.12), skin_dark)
	add_box(st, Vector3(0, 1.69, -0.06), Vector3(0.26, 0.29, 0.28), skin)
	add_box(st, Vector3(0, 1.55, -0.12), Vector3(0.2, 0.07, 0.18), skin_dark)  # hanging jaw
	add_box(st, Vector3(0, 1.84, -0.04), Vector3(0.27, 0.05, 0.27), Color(0.1, 0.09, 0.08))  # matted hair
	add_box(st, Vector3(-0.065, 1.72, -0.21), Vector3(0.075, 0.05, 0.03), eye, 0.0, 1.0)
	add_box(st, Vector3(0.065, 1.72, -0.21), Vector3(0.075, 0.05, 0.03), eye, 0.0, 1.0)
	add_box(st, Vector3(0, 1.6, -0.205), Vector3(0.13, 0.03, 0.02), Color(0.12, 0.02, 0.02))  # mouth
	# arms
	for side in [-1.0, 1.0]:
		var part := 1.0 if side < 0.0 else 2.0
		var sx: float = side * 0.31 * w
		add_box(st, Vector3(sx, 1.4, 0.0), Vector3(0.15 * w, 0.18, 0.16), shirt, part)  # sleeve
		add_box(st, Vector3(sx, 1.1, 0.0), Vector3(0.12 * w, 0.5, 0.13), _jit(skin, rng), part)
		add_box(st, Vector3(sx, 0.8, -0.01), Vector3(0.12 * w, 0.13, 0.14), skin_dark, part)  # hand
		add_box(st, Vector3(sx, 0.71, -0.03), Vector3(0.1 * w, 0.06, 0.04), bone, part)  # claws
	if kind == "brute" or kind == "colossus":
		var metal := Color(0.30, 0.31, 0.32)
		var rust := Color(0.38, 0.2, 0.1)
		add_box(st, Vector3(0, 1.3, -0.17), Vector3(0.5, 0.42, 0.06), metal)  # chest plate
		add_box(st, Vector3(0, 1.3, 0.19), Vector3(0.5, 0.42, 0.06), rust)
		for side in [-1.0, 1.0]:
			var part := 1.0 if side < 0.0 else 2.0
			add_box(st, Vector3(side * 0.42, 1.5, 0.0), Vector3(0.24, 0.12, 0.3), metal, part)  # shoulder pads
			add_box(st, Vector3(side * 0.42, 0.95, -0.02), Vector3(0.2, 0.24, 0.2), rust, part)  # fist wraps
		add_box(st, Vector3(0, 1.86, -0.04), Vector3(0.3, 0.09, 0.3), metal)  # helmet band
		if kind == "colossus":
			# bone spikes and fused bodies on the back
			for i in 6:
				var a := float(i) / 6.0 * PI
				add_box(st, Vector3(cos(a) * 0.25, 1.45 + sin(a) * 0.2, 0.22), Vector3(0.05, 0.3, 0.05), bone, 0.0, 0.0, Basis(Vector3.RIGHT, -0.6))
			add_box(st, Vector3(0.12, 1.1, 0.2), Vector3(0.22, 0.4, 0.12), skin_dark)
			add_box(st, Vector3(-0.15, 1.25, 0.21), Vector3(0.18, 0.28, 0.1), blood)
	if kind == "bloater":
		var belly := Color(0.52, 0.55, 0.32)
		add_box(st, Vector3(0, 1.15, -0.12), Vector3(0.6, 0.55, 0.45), belly)
		add_box(st, Vector3(0, 1.2, 0.05), Vector3(0.66, 0.6, 0.42), belly)
		add_box(st, Vector3(0, 1.45, -0.05), Vector3(0.5, 0.25, 0.4), belly)
		for i in 9:
			var px := rng.randf_range(-0.28, 0.28)
			var py := rng.randf_range(0.95, 1.45)
			add_box(st, Vector3(px, py, -0.355 + absf(px) * 0.1), Vector3(0.08, 0.08, 0.04), Color(0.7, 0.95, 0.3), 0.0, 2.0)
	if kind == "shield":
		# a fat body with scrap plates strapped to the front: bullets stop here
		var fat := Color(0.50, 0.45, 0.38)
		add_box(st, Vector3(0, 1.15, -0.1), Vector3(0.75, 0.6, 0.5), fat)
		add_box(st, Vector3(0, 1.2, 0.08), Vector3(0.8, 0.65, 0.45), fat)
		var plate := Color(0.33, 0.33, 0.31)
		var rust := Color(0.42, 0.22, 0.10)
		add_box(st, Vector3(0, 1.15, -0.42), Vector3(0.95, 0.9, 0.07), plate)                  # chest door
		add_box(st, Vector3(0.02, 0.55, -0.36), Vector3(0.8, 0.45, 0.06), rust)                 # skirt plate
		add_box(st, Vector3(-0.05, 1.72, -0.3), Vector3(0.36, 0.3, 0.06), plate)               # face plate
		add_box(st, Vector3(0, 1.62, -0.36), Vector3(0.3, 0.04, 0.03), Color(1.0, 0.6, 0.2), 0.0, 1.0)  # eye slit glow
		for i in 6:
			add_box(st, Vector3(-0.36 + i * 0.145, 1.52, -0.47), Vector3(0.04, 0.04, 0.03), Color(0.6, 0.58, 0.5))  # rivets
			add_box(st, Vector3(-0.36 + i * 0.145, 0.78, -0.47), Vector3(0.04, 0.04, 0.03), Color(0.6, 0.58, 0.5))
		for side in [-1.0, 1.0]:
			var part := 1.0 if side < 0.0 else 2.0
			add_box(st, Vector3(side * 0.5, 1.1, -0.2), Vector3(0.25, 0.6, 0.25), fat, part)   # fat arms gripping the plate
	if kind == "thrower":
		for side in [-1.0, 1.0]:
			var part := 1.0 if side < 0.0 else 2.0
			var sx: float = side * 0.34
			add_box(st, Vector3(sx, 0.6, -0.02), Vector3(0.13, 0.4, 0.14), skin, part)          # very long forearms
			add_box(st, Vector3(sx, 0.38, -0.03), Vector3(0.16, 0.12, 0.17), skin_dark, part)
		add_box(st, Vector3(0.34, 0.2, -0.05), Vector3(0.42, 0.36, 0.4), Color(0.36, 0.34, 0.31), 2.0)  # rock in hand
		add_box(st, Vector3(0, 1.5, 0.12), Vector3(0.5, 0.25, 0.3), skin_dark)                  # hunched back
	if kind == "spitter":
		var sac := Color(0.55, 0.9, 0.25)
		add_box(st, Vector3(-0.1, 1.5, -0.12), Vector3(0.16, 0.16, 0.16), sac, 0.0, 2.0)        # glowing throat sacs
		add_box(st, Vector3(0.1, 1.48, -0.12), Vector3(0.15, 0.15, 0.15), sac, 0.0, 2.0)
		add_box(st, Vector3(0, 1.58, -0.22), Vector3(0.16, 0.08, 0.06), sac, 0.0, 2.0)          # dripping mouth
		for i in 4:
			add_box(st, Vector3(-0.15 + i * 0.1, 1.3 - i * 0.04, -0.15), Vector3(0.06, 0.06, 0.04), sac, 0.0, 2.0)
	if kind == "leaper":
		var bone2 := Color(0.8, 0.76, 0.66)
		for i in 5:
			add_box(st, Vector3(0, 1.2 + i * 0.12, 0.17), Vector3(0.05, 0.05, 0.16 + i * 0.03), bone2)  # spine spikes
		for side in [-1.0, 1.0]:
			var part := 1.0 if side < 0.0 else 2.0
			add_box(st, Vector3(side * 0.24, 0.66, -0.07), Vector3(0.05, 0.16, 0.05), bone2, part)  # long claws
			add_box(st, Vector3(side * 0.12, 0.05, -0.18), Vector3(0.1, 0.06, 0.14), bone2, 3.0 if side < 0.0 else 4.0)
	st.index()
	return st.commit()


## A pile of zombie limbs used for gib rigid bodies.
static func gib_meshes() -> Array:
	var out := []
	var cols := [Color(0.40, 0.46, 0.34), Color(0.36, 0.31, 0.27), Color(0.19, 0.21, 0.25), Color(0.32, 0.03, 0.02)]
	var sizes := [Vector3(0.14, 0.5, 0.14), Vector3(0.18, 0.45, 0.2), Vector3(0.26, 0.28, 0.27), Vector3(0.3, 0.25, 0.2), Vector3(0.12, 0.3, 0.12)]
	for i in sizes.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s: Vector3 = sizes[i]
		add_box(st, Vector3.ZERO, s, cols[i % cols.size()])
		add_box(st, Vector3(0, s.y * 0.5, 0), Vector3(s.x * 0.9, 0.04, s.z * 0.9), Color(0.45, 0.02, 0.02))  # torn wet end
		out.append(st.commit())
	return out


static func mat_vertex(rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	return m


static func mat(col: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func mat_emit(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


static func noise_tex(freq: float, size: int = 256, seed: int = 1) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.seed = seed
	n.fractal_octaves = 5
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	return t


static func stone_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = noise_tex(0.06, 256, 7)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.roughness = 0.92
	m.normal_enabled = true
	var nt := noise_tex(0.12, 256, 9)
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	m.normal_texture = nt
	return m


## Helper to add a MeshInstance3D child with a primitive.
static func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func boxm(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func cyl(r: float, h: float, seg: int = 12, r2: float = -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r if r2 < 0.0 else r2
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c
