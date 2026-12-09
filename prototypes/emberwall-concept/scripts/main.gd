# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node3D
## Game director: waves, the player's gun nest, projectiles, economy, camera and screens.
## Test hooks (after `--` on the command line): --wave=N --turrets --autofire --shots=dir --shot_times=a,b,c --quit_at=T

const T := preload("res://scripts/tuning.gd")
const M := preload("res://scripts/meshes.gd")
const FX := preload("res://scripts/fx.gd")
const HORDE := preload("res://scripts/horde.gd")
const WALL := preload("res://scripts/wall.gd")
const WORLD := preload("res://scripts/world.gd")
const TURRETS := preload("res://scripts/turrets.gd")
const AUDIO := preload("res://scripts/audio.gd")
const HUD := preload("res://scripts/hud.gd")

var fx
var horde
var wall
var world
var turrets
var audio
var hud
var cam: Camera3D
var cam_base := Transform3D()
var cam_kick := 0.0

# gun nest
var gun_yaw_node: Node3D
var gun_pitch_node: Node3D
var gun_muzzle: Node3D
var barrel_mat: StandardMaterial3D
var gun_light: OmniLight3D
var aim := Vector3(0, 0, -30)
var aim_locked := false
var test_retarget := 0.0
var test_mp := Vector2(800, 400)
var test_target = null
var test_slop := Vector2.ZERO
var shots_fired := 0
var shots_hit := 0
var return_stats_skip := false
var heat := 0.0
var overheated := 0.0
var fire_acc := 0.0
var grenades := T.GL_MAX
var up := {}           # armory id -> level
var cam_pan := 0.0     # sideways slide of the view along the wall
var cam_pan_v := 0.0
var gl_regen := 0.0
var moat_cd := 0.0
var moat_t := 0.0
var art_meter := 0
var art_queue: Array = []  # {t, pos}
var projectiles: Array = []

# runs & meta
var waves: Array = []        # the 20 waves of this map
var cards := {}              # night card id -> stacks this run
var card_offer: Array = []
var rerolls_left := 0
var bosses_felled := 0
var rage_t := 0.0            # skill tree "Thịnh nộ": no overheat while > 0
var cost_mult := 1.0

# game state
var state := "title"
var wave := 0
var groups: Array = []
var wave_t := 0.0
var wave_total := 0
var wave_spawned := 0
var break_t := 0.0
var money := T.START_MONEY
var lives := T.CITY_LIVES
var kills := 0
var lives_flash := 0.0
var groan_t := 1.0
var leak_msg_t := 0.0
var paused := false
var rng := RandomNumberGenerator.new()
var total_time := 0.0
var walls_lost := 0

# test hooks
var args := {}
var autofire := false
var shot_times: Array = []
var shot_dir := ""
var quit_at := -1.0
var shot_n := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	_parse_args()
	fx = FX.new()
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(fx)
	audio = AUDIO.new()
	audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(audio)
	if args.has("map"):
		Meta.map_index = clampi(int(args["map"]), 0, T.MAPS.size() - 1)
	waves = Meta.build_waves()
	world = WORLD.new()
	world.map = Meta.map().id
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	world.fx = fx
	world.audio = audio
	add_child(world)
	world.build()
	world.make_moat_lights()
	wall = WALL.new()
	wall.fx = fx
	wall.audio = audio
	add_child(wall)
	wall.build()
	wall.segment_collapsed.connect(_on_segment_collapsed)
	horde = HORDE.new()
	horde.wall = wall
	horde.fx = fx
	horde.audio = audio
	add_child(horde)
	horde.killed.connect(_on_killed)
	horde.leaked.connect(_on_leaked)
	horde.boulder_hit.connect(func(_p): cam_kick += 0.2)
	horde.lanes = world.lanes
	horde.lane_end_z = world.lane_end_z
	turrets = TURRETS.new()
	turrets.horde = horde
	turrets.fx = fx
	turrets.audio = audio
	turrets.wall = wall
	turrets.main = self
	add_child(turrets)
	turrets.build()
	horde.turrets = turrets
	_build_gun_nest()
	_build_camera()
	hud = HUD.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.start_pressed.connect(_on_start_pressed)
	hud.restart_pressed.connect(func(): _go_run(Meta.map_index))
	hud.map_chosen.connect(_go_run)
	hud.card_pick.connect(_on_card_pick)
	hud.card_reroll.connect(_on_card_reroll)
	hud.tree_buy.connect(func(id: String):
		if Meta.buy(id):
			audio.play("build", 2.0)
			hud.open_tree(hud.tree_back))
	hud.repair_pressed.connect(_repair_all)
	hud.build_pressed.connect(_on_build)
	hud.upgrade_pressed.connect(_on_upgrade)
	hud.sell_pressed.connect(_on_sell)
	hud.armory_buy.connect(_on_armory_buy)
	hud.armory_toggle.connect(_toggle_armory)
	turrets.show_markers(false)
	# title ambience: a loose crowd shambling out of the smoke
	for i in 70:
		horde.spawn("walker", rng.randf_range(-60, 60), rng.randf_range(-140, -60), rng.randf_range(-48, 48))
	if Meta.screen == "run" and not args.has("wave"):
		Meta.screen = "title"
		_begin_play()
		_start_wave()
	if args.has("wave"):
		var w := int(args["wave"])
		_begin_play()
		money = 3000
		if args.has("turrets"):
			var types := ["gatling", "mortar", "flamer", "gatling", "flamer", "flamer", "gatling", "flamer", "mortar", "gatling"]
			for i in types.size():
				turrets.build_turret(i, types[i])
				turrets.slots[i].invested = 150
				if args.has("up"):
					turrets.upgrade(i)
		wave = w - 1
		_start_wave()
	hud.show_screen("title" if state == "title" else "play")
	if args.has("menu"):
		match String(args["menu"]):
			"maps":
				hud.open_maps()
			"tree":
				Meta.shards = maxi(Meta.shards, 60)
				hud.open_tree("title")
			"cards":
				cards["fire"] = 1
				_offer_cards()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	autofire = args.has("autofire")
	if args.has("shots"):
		shot_dir = args["shots"]
	if args.has("shot_times"):
		for s in String(args["shot_times"]).split(","):
			shot_times.append(float(s))
	if args.has("quit_at"):
		quit_at = float(args["quit_at"])
	if args.has("fast"):
		# software-rendered test runs: allow big frame steps so game time keeps up
		Engine.physics_ticks_per_second = 10
		Engine.max_physics_steps_per_frame = 8


# ------------------------------------------------------------------ build

func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 64.0
	cam.far = 900.0
	add_child(cam)
	cam_base = Transform3D(Basis(), Vector3(0, 31.0, 10.0)).looking_at(Vector3(0, 0.0, -25), Vector3.UP)
	cam.global_transform = cam_base
	var attrs := CameraAttributesPractical.new()
	cam.attributes = attrs


func _build_gun_nest() -> void:
	var sand := M.mat(Color(0.42, 0.37, 0.27), 0.95)
	var metal := M.mat(Color(0.2, 0.21, 0.2), 0.45, 0.8)
	var dark := M.mat(Color(0.08, 0.08, 0.085), 0.5, 0.7)
	var olive := M.mat(Color(0.22, 0.25, 0.16), 0.8)
	var brass := M.mat(Color(0.75, 0.58, 0.25), 0.35, 0.9)
	var top := 10.45
	# sandbag ring around the nest
	for k in 14:
		var a := PI + float(k) / 13.0 * PI
		M.part(self, M.boxm(1.1, 0.5, 0.6), sand, Vector3(cos(a) * 2.6, top + 0.25, sin(a) * 2.6 + 0.4), Vector3(0, -a + PI / 2, 0))
		M.part(self, M.boxm(1.1, 0.5, 0.6), sand, Vector3(cos(a + 0.12) * 2.6, top + 0.72, sin(a + 0.12) * 2.6 + 0.4), Vector3(0, -a + PI / 2, 0))
	# ammo crates
	M.part(self, M.boxm(0.9, 0.5, 0.6), olive, Vector3(1.6, top + 0.25, 1.6))
	M.part(self, M.boxm(0.9, 0.5, 0.6), olive, Vector3(1.5, top + 0.75, 1.7), Vector3(0, 0.3, 0))
	# tripod
	var base := Node3D.new()
	base.position = Vector3(0, top, 0.2)
	add_child(base)
	for k in 3:
		var a := float(k) / 3.0 * TAU + 0.5
		M.part(base, M.cyl(0.05, 1.3, 6), dark, Vector3(cos(a) * 0.35, 0.55, sin(a) * 0.35), Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45))
	gun_yaw_node = Node3D.new()
	gun_yaw_node.position = Vector3(0, 1.15, 0)
	base.add_child(gun_yaw_node)
	M.part(gun_yaw_node, M.cyl(0.12, 0.25, 8), metal, Vector3.ZERO)
	gun_pitch_node = Node3D.new()
	gun_pitch_node.position = Vector3(0, 0.2, 0)
	gun_yaw_node.add_child(gun_pitch_node)
	# receiver, shield, barrel with cooling jacket
	M.part(gun_pitch_node, M.boxm(0.32, 0.3, 1.1), metal, Vector3(0, 0.05, 0.1))
	M.part(gun_pitch_node, M.boxm(0.9, 0.5, 0.05), olive, Vector3(0, 0.0, -0.75))
	M.part(gun_pitch_node, M.boxm(0.12, 0.18, 0.35), dark, Vector3(0, -0.12, 0.55))  # grips
	M.part(gun_pitch_node, M.boxm(0.3, 0.26, 0.35), olive, Vector3(0.32, 0.0, 0.0))  # ammo can
	for k in 6:
		M.part(gun_pitch_node, M.boxm(0.06, 0.05, 0.09), brass, Vector3(0.18, 0.06 - k * 0.06, -0.02 + k * 0.01))  # belt
	M.part(gun_pitch_node, M.cyl(0.09, 1.1, 10), dark, Vector3(0, 0.05, -0.9), Vector3(PI / 2, 0, 0))
	barrel_mat = M.mat(Color(0.12, 0.12, 0.12), 0.4, 0.8)
	barrel_mat.emission_enabled = true
	barrel_mat.emission = Color(1.0, 0.3, 0.05)
	barrel_mat.emission_energy_multiplier = 0.0
	M.part(gun_pitch_node, M.cyl(0.045, 1.6, 8), barrel_mat, Vector3(0, 0.05, -1.9), Vector3(PI / 2, 0, 0))
	M.part(gun_pitch_node, M.cyl(0.07, 0.25, 8), dark, Vector3(0, 0.05, -2.7), Vector3(PI / 2, 0, 0))
	# grenade launcher slung under
	M.part(gun_pitch_node, M.cyl(0.07, 0.7, 8), olive, Vector3(0, -0.15, -0.6), Vector3(PI / 2, 0, 0))
	gun_muzzle = Node3D.new()
	gun_muzzle.position = Vector3(0, 0.05, -2.85)
	gun_pitch_node.add_child(gun_muzzle)
	gun_light = OmniLight3D.new()
	gun_light.light_color = Color(1.0, 0.7, 0.35)
	gun_light.omni_range = 14.0
	gun_light.light_energy = 0.0
	gun_light.position = Vector3(0, 0.3, -3.2)
	gun_pitch_node.add_child(gun_light)
	# the gunner, hunched behind the gun
	var gunner := Node3D.new()
	gunner.position = Vector3(0, 0, 0.95)
	gun_yaw_node.add_child(gunner)
	var uniform := M.mat(Color(0.2, 0.22, 0.16), 0.85)
	var skin := M.mat(Color(0.55, 0.42, 0.33), 0.8)
	M.part(gunner, M.boxm(0.5, 0.6, 0.3), uniform, Vector3(0, 0.05, 0), Vector3(-0.35, 0, 0))
	M.part(gunner, M.boxm(0.22, 0.22, 0.22), skin, Vector3(0, 0.45, -0.12))
	M.part(gunner, M.cyl(0.17, 0.12, 10, 0.12), olive, Vector3(0, 0.6, -0.12))  # helmet
	M.part(gunner, M.boxm(0.14, 0.5, 0.14), uniform, Vector3(-0.22, 0.02, -0.35), Vector3(1.3, 0, 0))
	M.part(gunner, M.boxm(0.14, 0.5, 0.14), uniform, Vector3(0.22, 0.02, -0.35), Vector3(1.3, 0, 0))
	M.part(gunner, M.boxm(0.18, 0.7, 0.2), uniform, Vector3(-0.15, -0.55, 0.2))
	M.part(gunner, M.boxm(0.18, 0.7, 0.2), uniform, Vector3(0.15, -0.55, 0.2))


# ------------------------------------------------------------------ flow

func _on_start_pressed() -> void:
	if state == "title":
		hud.open_maps()
	elif state == "break" and not hud.cards_panel.visible:
		_start_wave()


## Start a fresh run on a map: the scene reloads so the world is rebuilt for that map.
func _go_run(i: int) -> void:
	Meta.map_index = i
	Meta.screen = "run"
	get_tree().paused = false
	get_tree().reload_current_scene()


## Apply the permanent skill tree to a fresh run.
func _begin_play() -> void:
	horde.clear_all()
	wall.seg_max = T.SEG_HP * (1.0 + 0.1 * Meta.rank("w_hp"))
	for i in 8:
		wall.repair(i)
	money = T.START_MONEY + 120 * Meta.rank("w_money")
	lives = T.CITY_LIVES + 4 * Meta.rank("w_lives")
	cost_mult = 1.0 - 0.08 * Meta.rank("w_cheap")
	hud.cost_mult = cost_mult
	grenades = gl_max()
	if Meta.rank("w_fort") > 0:
		for i in [3, 6]:
			turrets.build_turret(i, "gatling")
			turrets.upgrade(i)
			turrets.slots[i].invested = 0
	horde.moat_mult = 1.0 + 0.15 * Meta.rank("t_napalm")
	state = "break"
	hud.show_screen("play")


func _start_wave() -> void:
	wave += 1
	state = "wave"
	var w: Dictionary = waves[wave - 1]
	horde.hp_mult = (1.0 + T.HP_PER_WAVE * float(wave - 1)) * float(Meta.map().hp)
	hud.close_cards()
	art_meter = maxi(art_meter, int(art_need() * 0.35 * Meta.rank("f_art")))
	rage_t = 8.0 if Meta.rank("f_rage") > 0 else 0.0
	groups = []
	wave_total = 0
	wave_spawned = 0
	for g in w.groups:
		var gg: Dictionary = g.duplicate()
		gg["done"] = 0
		gg["acc"] = 0.0
		groups.append(gg)
		wave_total += int(g.count)
	wave_t = 0.0
	turrets.show_markers(false)
	hud.set_break(false, 0, 0, 0)
	var col := Color(1.0, 0.25, 0.12) if w.has("boss") else Color(1.0, 0.6, 0.25)
	hud.banner("ĐỢT %d — %s" % [wave, w.name], w.sub, col, 4.5)
	audio.play("horn", -2.0)
	if wave in [4, 8, 12, 16]:
		world.spawn_barrels()
	if w.has("boss"):
		audio.play("roar", 0.0)


func _end_wave() -> void:
	if wave >= waves.size():
		_win()
		return
	state = "break"
	break_t = T.BREAK_TIME
	var bonus := int((100 + 25 * wave) * (1.0 + 0.15 * Meta.rank("t_bonus")))
	if waves[wave - 1].has("boss"):
		hud.banner("NỬA ĐÊM", "Colossus đã ngã. Còn %d đợt tới bình minh." % (waves.size() - wave), Color(1.0, 0.8, 0.45), 4.0)
	money += bonus
	hud.banner("ĐÃ GIỮ ĐƯỢC ĐỢT %d" % wave, "+$%d tiền thưởng  ·  xây turret, sửa tường" % bonus, Color(0.6, 1.0, 0.5), 3.5)
	turrets.show_markers(true)
	grenades = gl_max()
	rerolls_left = Meta.rank("t_reroll")
	_offer_cards()


func _win() -> void:
	state = "won"
	world.dawn_target = 1.0
	Meta.finish_run(waves.size(), bosses_felled, true)
	hud.banner("BÌNH MINH", "", Color(1.0, 0.8, 0.45), 4.0)
	await get_tree().create_timer(4.0).timeout
	hud.show_screen("end", true, _stats())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _lose() -> void:
	state = "lost"
	Meta.finish_run(maxi(wave - 1, 0), bosses_felled, false)
	hud.show_screen("end", false, _stats())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _stats() -> String:
	var r: Dictionary = Meta.last_result
	var s := "%s   ·   Đợt: %d/%d   ·   Hạ gục: %d   ·   Thời gian: %d:%02d   ·   Đoạn tường sập: %d" % [Meta.map().name, wave, waves.size(), kills, int(total_time) / 60, int(total_time) % 60, walls_lost]
	s += "\n+%d TRO HỒNG  (tổng %d) — tiêu ở Cây kỹ năng" % [int(r.get("earned", 0)), Meta.shards]
	if r.get("unlocked_new", false):
		s += "\nĐÃ MỞ KHÓA MÀN MỚI: %s" % T.MAPS[Meta.map_index + 1].name
	return s


# ------------------------------------------------------------------ night cards

func card(id: String) -> int:
	return cards.get(id, 0)


func _offer_cards() -> void:
	var pool := []
	for id in T.CARDS:
		var d: Dictionary = T.CARDS[id]
		if card(id) >= d.max:
			continue
		var weight := 1.0
		if d.rare:
			weight = 0.35 * (2.0 if Meta.rank("t_rare") > 0 else 1.0)
		pool.append([id, weight])
	card_offer = []
	var n := 3 + Meta.rank("t_eye")
	while card_offer.size() < n and not pool.is_empty():
		var total := 0.0
		for e in pool:
			total += e[1]
		var r := rng.randf() * total
		for k in pool.size():
			r -= pool[k][1]
			if r <= 0.0:
				card_offer.append(pool[k][0])
				pool.remove_at(k)
				break
	hud.open_cards(card_offer, cards, rerolls_left)
	if autofire and not card_offer.is_empty():
		get_tree().create_timer(3.0).timeout.connect(func(): if hud.cards_panel.visible: _on_card_pick(card_offer[0]))  # test bot


func _on_card_reroll() -> void:
	if rerolls_left <= 0:
		return
	rerolls_left -= 1
	_offer_cards()


func _on_card_pick(id: String) -> void:
	cards[id] = card(id) + 1
	hud.close_cards()
	audio.play("coin", -2.0)
	hud.popup(T.CARDS[id].name.to_upper(), Color(1.0, 0.8, 0.4), 34)
	match id:
		"tur_rate":
			turrets.rate_mult = 1.0 + 0.15 * card(id)
		"tur_dmg":
			turrets.dmg_mult = 1.0 + 0.15 * card(id)
		"tur_armor":
			horde.stun_mult = maxf(1.0 - 0.4 * card(id), 0.2)
		"wall":
			wall.seg_max *= 1.15
			for i in 8:
				if not wall.segs[i].collapsed:
					wall.repair(i)
		"cash":
			money += 300
		"burn":
			horde.burn_mult = 1.0 + 0.5 * card(id)
		"mortar":
			turrets.mortar_extra = card(id)
		"breaker":
			horde.shield_mult = 1.0 / T.SHIELD_BULLET_MULT


# ------------------------------------------------------------------ frame

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if state == "wave" or state == "break":
					paused = not paused
					get_tree().paused = paused
			KEY_ENTER, KEY_KP_ENTER:
				if state == "break" and not paused:
					_start_wave()
				elif state == "title":
					_on_start_pressed()
			KEY_SPACE:
				_fire_moat()
			KEY_Q:
				_call_artillery()
			KEY_R:
				_emergency_repair()
			KEY_B:
				_toggle_armory()
	if paused:
		return
	if e is InputEventMouseButton and e.pressed:
		if hud.mouse_over_ui():
			return
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_fire_grenade()
		elif e.button_index == MOUSE_BUTTON_LEFT and state == "break":
			var si := _slot_under_mouse()
			if si >= 0:
				hud.open_build(si, cam.unproject_position(turrets.slots[si].root.global_position), turrets.slots[si], money)


var prof_us := 0
var prof_n := 0
func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_inner(dt)
	prof_us += Time.get_ticks_usec() - t0
	prof_n += 1


func _process_inner(dt: float) -> void:
	_test_hooks(dt)
	if paused:
		_push_hud()
		return
	if state == "wave" or state == "break":
		total_time += dt
	_update_aim(dt)
	_update_gun(dt)
	_update_waves(dt)
	horde.update(dt)
	turrets.update(dt)
	audio.set_loop("flame", turrets.flame_active > 0, -10.0)
	_update_projectiles(dt)
	_update_abilities(dt)
	_update_camera(dt)
	_groans(dt)
	lives_flash = maxf(lives_flash - dt * 1.5, 0.0)
	leak_msg_t -= dt
	if horde.blast_kills > 0:
		horde.blast_kills = 0
	if state == "break":
		if not hud.cards_panel.visible:
			break_t -= dt
		hud.set_break(true, break_t, wall.total_repair_cost(), money)
		if break_t <= 0.0:
			_start_wave()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if (state == "wave" and not hud.mouse_over_ui()) else Input.MOUSE_MODE_VISIBLE
	_push_hud()


func _push_hud() -> void:
	var wf := []
	for s in wall.segs:
		wf.append(0.0 if s.collapsed else s.hp / wall.seg_max)
	var w: Dictionary = waves[clampi(wave - 1, 0, waves.size() - 1)]
	hud.st = {
		"wave": maxi(wave, 1), "wave_name": w.name, "wave_total": wave_total, "wave_left": wave_total - wave_spawned + horde.alive_count() if state == "wave" else 0,
		"alive": horde.alive_count(), "money": money, "kills": kills, "lives": lives,
		"heat": heat, "overheated": overheated > 0.0, "grenades": grenades,
		"moat_frac": 1.0 - moat_cd / moat_cooldown(), "art_frac": float(art_meter) / art_need(), "gl_max": gl_max(),
		"wall": wf, "pile": horde.seg_pile, "boss_frac": (horde.boss.hp / horde.boss.max_hp) if horde.boss else -1.0,
		"aiming": state == "wave" or state == "break", "lives_flash": lives_flash, "paused": paused,
		"wave_count": waves.size(), "map_name": Meta.map().name, "cards": cards.values().reduce(func(a, b): return a + b, 0),
	}
	_screen_marks()


## Markers for the HUD: the last few zombies of a wave, zombies at the wall that are off-screen,
## and the aim-assist lock.
func _screen_marks() -> void:
	var vsz := get_viewport().get_visible_rect().size
	var marks := []
	var edge := {"left": 0, "right": 0}
	var alive: int = horde.alive_count()
	var last_few: bool = state == "wave" and wave_spawned >= wave_total and alive > 0 and alive <= T.HIGHLIGHT_LAST
	horde.set_xray_all(last_few)
	if state == "wave":
		for o in horde.zs:
			if not o.alive:
				continue
			var c: Vector3 = o.pos + Vector3(0, 2.1 * o.scale, 0)
			var behind := cam.is_position_behind(c)
			var sp := cam.unproject_position(c)
			if behind:
				sp = Vector2(vsz.x * 0.5 + signf(o.pos.x - cam.global_position.x) * vsz.x, vsz.y)
			var on := not behind and sp.x >= 0.0 and sp.x <= vsz.x and sp.y >= 0.0 and sp.y <= vsz.y
			if last_few:
				marks.append([sp, on])
			elif not on and o.pos.z > -12.0:
				if sp.x < vsz.x * 0.5:
					edge.left += 1
				else:
					edge.right += 1
	hud.st["marks"] = marks
	hud.st["edge"] = edge
	hud.st["lock"] = cam.unproject_position(aim) if aim_locked and state == "wave" else Vector2.INF


func _update_waves(dt: float) -> void:
	if state != "wave":
		return
	wave_t += dt
	var all_done := true
	for g in groups:
		if g.done >= g.count:
			continue
		all_done = false
		if wave_t < g.delay:
			continue
		g.acc += g.rate * dt
		while g.acc >= 1.0 and g.done < g.count and horde.alive_count() < T.MAX_ALIVE:
			g.acc -= 1.0
			g.done += 1
			wave_spawned += 1
			_spawn_from_group(g)
	if all_done and horde.alive_count() == 0:
		_end_wave()


func _spawn_from_group(g: Dictionary) -> void:
	var kind: String = g.type
	var z := rng.randf_range(T.SPAWN_Z[0], T.SPAWN_Z[1])
	var x: float
	var tx: float
	if g.has("focus"):
		var sp: float = g.get("spread", 6.0)
		x = g.focus + rng.randf_range(-sp, sp) * 2.0
		tx = g.focus + rng.randf_range(-sp, sp)
	elif not world.lanes.is_empty():
		var lane: float = world.lanes[rng.randi() % world.lanes.size()]
		x = lane + rng.randf_range(-4, 4)
		tx = clampf(lane * 1.3 + rng.randf_range(-12, 12), -51, 51)
	else:
		x = rng.randf_range(-T.SPAWN_X, T.SPAWN_X)
		tx = clampf(x * 0.7 + rng.randf_range(-10, 10), -51, 51)
	if kind == "colossus":
		z = -125.0
		hud.banner("COLOSSUS", "Hạ nó trước khi nó xé nát bức tường.", Color(1.0, 0.2, 0.1), 4.0)
		audio.play("roar", 2.0)
		fx.shake = 1.0
	var lead = horde.spawn(kind, x, z, tx)
	if kind == "shield" and lead != null:
		# the meat shield walks point: a clump of walkers hides behind it at its pace
		for k in T.SHIELD_ESCORT:
			var e = horde.spawn("walker", x + rng.randf_range(-1.6, 1.6), z - rng.randf_range(2.0, 8.0), tx + rng.randf_range(-1.2, 1.2))
			if e != null:
				e.speed = lead.speed
				if lead.lane_x != INF:
					e.lane_x = lead.lane_x + rng.randf_range(-1.2, 1.2)


# ------------------------------------------------------------------ player weapons

func _update_aim(dt: float) -> void:
	var mp := get_viewport().get_mouse_position()
	if autofire:
		# test bot: hover the cursor near a zombie with human-like slop, then use the real aim path
		test_retarget -= dt
		if test_retarget <= 0.0:
			test_retarget = 0.6
			var cands := []
			for o in horde.zs:
				if o.alive and o.pos.z > -60.0:
					cands.append(o)
			if not cands.is_empty():
				test_target = cands[rng.randi() % cands.size()]
			test_slop = Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
		if test_target != null and test_target.alive:
			test_mp = cam.unproject_position(test_target.pos + Vector3(0, 1.1 * test_target.scale, 0)) + test_slop
		mp = test_mp
	# aim assist: snap to the zombie under (or right next to) the cursor
	var snap: Vector3 = horde.pick_on_screen(cam, mp, T.AIM_ASSIST_PX * get_viewport().get_visible_rect().size.y / 900.0)
	if snap != Vector3.INF:
		aim = snap
		aim_locked = true
		return
	aim_locked = false
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	var p := Vector3.ZERO
	if d.y < -0.01:
		var t := (1.0 - o.y) / d.y
		p = o + d * t
	else:
		p = o + d * 150.0
		p.y = 1.0
	if p.z > -2.5:
		p.z = -2.5
	aim = p


func _update_gun(dt: float) -> void:
	var pivot := gun_pitch_node.global_position
	var to := aim - pivot
	gun_yaw_node.rotation.y = lerp_angle(gun_yaw_node.rotation.y, atan2(-to.x, -to.z), minf(dt * 18.0, 1.0))
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	gun_pitch_node.rotation.x = lerp_angle(gun_pitch_node.rotation.x, pitch, minf(dt * 18.0, 1.0))
	heat = maxf(heat - T.MG_COOL_PER_SEC * (1.0 + T.ARMORY.mg_cool.per * uplv("mg_cool")) * dt * (0.5 if overheated > 0.0 else 1.0), 0.0)
	if overheated > 0.0:
		overheated -= dt
		if rng.randf() < dt * 10.0:
			fx.spawn("smoke", gun_muzzle.global_position, Vector3(0, 1.5, 0), 0.2, 1.0, 1.4, -0.3)
	barrel_mat.emission_energy_multiplier = heat * heat * 6.0
	gun_light.light_energy = maxf(gun_light.light_energy - dt * 60.0, 0.0)
	var firing: bool = (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not hud.mouse_over_ui() and hud.build_panel.visible == false) or (autofire and state == "wave")
	if state != "wave" and state != "break":
		firing = false
	if firing and overheated <= 0.0:
		fire_acc += dt * T.MG_RPS * (1.0 + T.ARMORY.mg_rate.per * uplv("mg_rate") + 0.25 * card("overdrive"))
		while fire_acc >= 1.0:
			fire_acc -= 1.0
			_mg_shot()
			if heat >= 1.0:
				overheated = T.MG_OVERHEAT_LOCK
				audio.play("overheat", -4.0)
				break
	else:
		fire_acc = minf(fire_acc, 1.0)


func _mg_shot() -> void:
	if aim_locked:
		_update_aim(0.0)  # the locked zombie may have died to the previous bullet
	var m := gun_muzzle.global_position
	var dir := (aim - m).normalized()
	var spread := deg_to_rad(T.MG_SPREAD_DEG) * (1.0 + heat * T.MG_HEAT_SPREAD)
	dir = dir.rotated(Vector3.UP, rng.randf_range(-spread, spread)).normalized()
	dir.y += rng.randf_range(-spread, spread) * 0.4
	dir = dir.normalized()
	var far := m + dir * 220.0
	if dir.y < -0.001:
		far = m + dir * minf(-m.y / dir.y, 220.0)
	var dmg := mg_damage()
	if card("crit") > 0 and rng.randf() < 0.1 * card("crit"):
		dmg *= 3.0
	var ign := rng.randf() < 0.12 * card("fire") + 0.05 * Meta.rank("f_fire")
	var end: Vector3 = horde.hit_ray(m, far, dmg, T.MG_PIERCE + uplv("mg_pierce") + card("pierce"), ign)
	fx.tracer(m, end, 0.22, 210.0, 12.0)
	fx.muzzle(m, dir, 1.0)
	if not aim_locked:
		return_stats_skip = true
	else:
		return_stats_skip = false
		shots_fired += 1
	if horde.last_hit_count > 0 and not return_stats_skip:
		shots_hit += 1
	if end.is_equal_approx(far):
		fx.dirt_hit(far)
		var blown: Array = world.damage_props(far, mg_damage())
		for p in blown:
			_prop_explode(p)
	fx.spawn("brass", m - dir * 2.2 + Vector3(0.2, 0, 0), Vector3(rng.randf_range(2, 4), rng.randf_range(2, 4), rng.randf_range(0, 2)), 0.1, 0.1, 1.0, 14.0)
	gun_light.light_energy = 6.0
	if rage_t <= 0.0:
		heat = minf(heat + T.MG_HEAT_PER_SHOT * (1.0 - T.ARMORY.mg_cool.per * uplv("mg_cool")) * (1.0 + 0.15 * card("overdrive")), 1.0)
	cam_kick = minf(cam_kick + 0.05, 0.4)
	fx.shake = minf(fx.shake + 0.02, 0.5)
	audio.play("mg", -6.0, 0.08)


func _fire_grenade() -> void:
	if grenades <= 0 or (state != "wave" and state != "break"):
		return
	grenades -= 1
	var m := gun_muzzle.global_position + Vector3(0, -0.2, 0.6)
	var tgt := aim
	tgt.y = 0.3
	var dist := m.distance_to(tgt)
	var tt := clampf(dist / T.GL_SPEED, 0.45, 2.2)
	var vel := (tgt - m) / tt + Vector3(0, 0.5 * 9.8 * tt, 0)
	_launch(m, vel, T.GL_DAMAGE * (1.0 + T.ARMORY.gl_dmg.per * uplv("gl_dmg")), T.GL_RADIUS * (1.0 + 0.08 * uplv("gl_dmg")), "grenade")
	fx.muzzle(m, vel.normalized(), 1.5)
	audio.play("launch", -2.0, 0.1)
	cam_kick += 0.25


func launch_shell(from: Vector3, to: Vector3, dmg: float, radius: float, tt: float) -> void:
	var vel := (to - from) / tt + Vector3(0, 0.5 * 9.8 * tt, 0)
	_launch(from, vel, dmg, radius, "mortar")


func _launch(from: Vector3, vel: Vector3, dmg: float, radius: float, kind: String) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16 if kind != "artillery" else 0.35
	sm.height = sm.radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = M.mat_emit(Color(1.0, 0.6, 0.25), 4.0)
	mi.position = from
	add_child(mi)
	projectiles.append({"n": mi, "vel": vel, "dmg": dmg, "r": radius, "kind": kind})


func _update_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p = projectiles[i]
		var mi: MeshInstance3D = p.n
		p.vel.y -= 9.8 * dt
		mi.position += p.vel * dt
		fx.spawn("smoke", mi.position, Vector3.ZERO, 0.25, 1.0 if p.kind != "artillery" else 2.5, 0.8, -0.3)
		if p.kind == "artillery":
			fx.spawn("fire", mi.position, Vector3(0, 2, 0), 0.6, 0.2, 0.25, 0.0)
		if mi.position.y <= 0.25:
			var pos := Vector3(mi.position.x, 0.2, mi.position.z)
			mi.queue_free()
			projectiles.remove_at(i)
			_explode(pos, p.r, p.dmg, 1.0 if p.kind != "artillery" else 1.6, p.kind)


func _explode(pos: Vector3, radius: float, dmg: float, big: float, kind: String) -> void:
	fx.explosion(pos, radius * 0.6, big)
	var k: int = horde.blast(pos, radius, dmg, dmg * 0.25 if pos.z > -5.0 else 0.0, kind == "artillery")
	for p in world.damage_props(pos, 999.0, radius):
		_prop_explode(p)
	audio.play("explosion" if big >= 1.0 else "explosion_small", -2.0 if kind != "mortar" else -6.0, 0.15)
	_multi_kill(k)
	if kind == "grenade" and card("cluster") > 0:
		for b in 4 * card("cluster"):
			var a := rng.randf() * TAU
			var v := Vector3(cos(a) * rng.randf_range(4, 8), rng.randf_range(5, 8), sin(a) * rng.randf_range(4, 8))
			_launch(pos + Vector3(0, 0.5, 0), v, dmg * 0.35, radius * 0.55, "bomblet")


func _prop_explode(p: Dictionary) -> void:
	if p.kind == "station":
		_station_explode(p)
		return
	if p.kind == "slide":
		_rockslide(p)
		return
	var big := 1.5 if p.kind == "barrels" else 2.4
	var r := 8.0 if p.kind == "barrels" else 13.0
	var pos: Vector3 = p.pos
	fx.explosion(pos, r * 0.6, big)
	fx.explosion(pos + Vector3(rng.randf_range(-2, 2), 2.0, rng.randf_range(-2, 2)), r * 0.4, big * 0.6)
	var k: int = horde.blast(pos, r, 380.0 if p.kind == "barrels" else 700.0, 0.0, true)
	horde.fire_zones.append({"pos": pos, "r": r * 0.6, "t": 9.0 if p.kind == "barrels" else 14.0})
	audio.play("explosion", 2.0, 0.1)
	fx.shake = minf(fx.shake + 0.6, 1.8)
	if p.kind == "truck":
		hud.popup("XE BỒN NỔ!", Color(1.0, 0.5, 0.15), 44)
	_multi_kill(k)


func _station_explode(p: Dictionary) -> void:
	var pos: Vector3 = p.pos
	for k in 6:
		fx.explosion(pos + Vector3(rng.randf_range(-6, 6), rng.randf_range(0.5, 5), rng.randf_range(-6, 6)), 7.0, 2.4)
	var k: int = horde.blast(pos, 18.0, 900.0, 0.0, true)
	horde.fire_zones.append({"pos": pos, "r": 12.0, "t": 18.0})
	audio.play("explosion", 4.0, 0.05)
	audio.play("explosion", 0.0, 0.2)
	fx.shake = 2.0
	hud.popup("TRẠM XĂNG NỔ!", Color(1.0, 0.45, 0.1), 52)
	_multi_kill(k)


func _rockslide(p: Dictionary) -> void:
	var pos: Vector3 = p.pos
	var side: float = signf(p.get("side", 1.0))
	var hw: float = world.canyon_half(pos.z)
	fx.explosion(pos + Vector3(0, 2, 0), 3.0, 1.2)
	audio.play("explosion", 2.0, 0.1)
	audio.play("crumble", 4.0, 0.1)
	hud.popup("ĐÁ LỞ!", Color(0.95, 0.75, 0.45), 50)
	fx.shake = 1.6
	for i in 8:
		var f := float(i) / 7.0
		var at := Vector3(side * hw * (1.0 - 2.0 * f), 0.5, pos.z + rng.randf_range(-3, 3))
		get_tree().create_timer(0.15 + 0.12 * i).timeout.connect(func():
			var kk: int = horde.blast(at, 5.0, 900.0, 0.0, false, "blast")
			fx.bricks(at + Vector3(0, 3, 0), 8, Vector3(-side, -0.5, 0), 1.6)
			for d in 6:
				fx.spawn("dust", at + Vector3(rng.randf_range(-3, 3), rng.randf_range(0.5, 3), rng.randf_range(-3, 3)), Vector3(rng.randf_range(-3, 3), rng.randf_range(1, 4), rng.randf_range(-3, 3)), 3.0, 8.0, rng.randf_range(2.5, 4.5), 0.2)
			audio.play("crumble", 0.0, 0.2)
			_multi_kill(kk))


func _multi_kill(k: int) -> void:
	if k >= 25:
		hud.popup("HỦY DIỆT x%d" % k, Color(1.0, 0.25, 0.1), 52)
	elif k >= 12:
		hud.popup("TÀN SÁT x%d" % k, Color(1.0, 0.45, 0.15), 44)
	elif k >= 6:
		hud.popup("x%d" % k, Color(1.0, 0.75, 0.3), 36)


func _fire_moat() -> void:
	if moat_cd > 0.0 or (state != "wave" and state != "break"):
		return
	moat_cd = moat_cooldown()
	moat_t = T.MOAT_DURATION + 3.0 * card("moat")
	audio.play("ignite", 2.0)
	audio.play("explosion", -4.0)
	hud.popup("HÀO LỬA!", Color(1.0, 0.5, 0.1), 44)
	for k in 12:
		fx.explosion(Vector3(-48 + k * 8.7, 0.3, (T.MOAT_Z0 + T.MOAT_Z1) * 0.5), 2.0, 0.5)


func _call_artillery() -> void:
	if art_meter < art_need() or (state != "wave"):
		return
	art_meter = 0
	hud.popup("PHÁO KÍCH ĐANG TỚI!", Color(1.0, 0.3, 0.15), 46)
	var center := aim
	var dir := Vector3(1, 0, 0).rotated(Vector3.UP, rng.randf_range(-0.3, 0.3))
	var shells := art_shells()
	for i in shells:
		var f := float(i) / float(shells - 1) - 0.5
		var p := center + dir * f * 50.0 + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-6, 6))
		p.z = minf(p.z, -6.0)
		art_queue.append({"t": 1.2 + float(i) / shells * T.ART_DURATION + rng.randf_range(0, 0.15), "pos": p, "whistled": false})
	audio.play("whistle", -2.0)


func _emergency_repair() -> void:
	if state != "wave" and state != "break":
		return
	var i: int = wall.most_damaged()
	if i < 0:
		return
	var cost := int(wall.repair_cost(i) * (1.5 if state == "wave" else 1.0))
	if money < cost:
		hud.popup("KHÔNG ĐỦ TIỀN ($%d)" % cost, Color(0.8, 0.3, 0.2), 28)
		return
	money -= cost
	var was_open: bool = wall.segs[i].collapsed
	wall.repair(i)
	if was_open:
		turrets.set_disabled_for_segment(i, false)
	audio.play("build", 0.0)
	hud.popup("ĐÃ SỬA ĐOẠN %d  −$%d" % [i + 1, cost], Color(0.6, 1.0, 0.5), 26)


func _update_abilities(dt: float) -> void:
	if state == "wave" or state == "break":
		grenades = mini(grenades, gl_max())
		if grenades < gl_max():
			gl_regen += dt
			if gl_regen >= T.GL_REGEN * (1.0 - 0.1 * uplv("gl_ammo")):
				gl_regen = 0.0
				grenades += 1
	moat_cd = maxf(moat_cd - dt, 0.0)
	if state == "wave":
		rage_t = maxf(rage_t - dt, 0.0)
		if card("regen") > 0:
			for i in wall.segs.size():
				var sg = wall.segs[i]
				if not sg.collapsed and sg.hp < wall.seg_max:
					sg.hp = minf(sg.hp + 3.0 * card("regen") * dt, wall.seg_max)
	if moat_t > 0.0:
		moat_t -= dt
	horde.moat_on = moat_t > 0.0
	world.moat_fire = move_toward(world.moat_fire, 1.0 if moat_t > 0.0 else 0.0, dt * (3.0 if moat_t > 0.0 else 0.6))
	for i in range(art_queue.size() - 1, -1, -1):
		var a = art_queue[i]
		a.t -= dt
		if a.t <= 0.0:
			art_queue.remove_at(i)
			var from: Vector3 = a.pos + Vector3(rng.randf_range(-10, 10), 70, 30)
			_launch(from, (a.pos - from) / 1.0 + Vector3(0, 0.5 * 9.8, 0), T.ART_DAMAGE, T.ART_RADIUS, "artillery")


# ------------------------------------------------------------------ events

var cause_stats := {}
func _on_killed(kind: String, pos: Vector3, cause: String) -> void:
	cause_stats[cause] = cause_stats.get(cause, 0) + 1
	if cause == "self":
		return
	var d: Dictionary = T.ZOMBIES[kind]
	money += int(d.money * (1.0 + 0.2 * card("harvest")))
	kills += 1
	if card("boom") > 0 and kind != "bloater" and rng.randf() < 0.06 * card("boom"):
		horde.pending_blasts.append({"pos": pos, "r": 3.5, "dmg": 140.0, "wall": 0.0})
		fx.explosion(pos + Vector3(0, 0.8, 0), 2.0, 0.5)
	if state == "wave":
		var was_full := art_meter >= art_need()
		art_meter = mini(art_meter + (5 if kind == "brute" else 1), art_need())
		if not was_full and art_meter >= art_need():
			hud.popup("PHÁO KÍCH SẴN SÀNG — NHẤN Q", Color(1.0, 0.35, 0.2), 30)
	if rng.randf() < 0.5 or kind != "walker":
		var sp := cam.unproject_position(pos + Vector3(0, 1.5, 0))
		hud.coin(sp)
	if rng.randf() < 0.15:
		audio.play("splat", -14.0, 0.3)
	if kills % 250 == 0:
		hud.popup("%d HẠ GỤC" % kills, Color(1.0, 0.85, 0.4), 40)
	if kind == "colossus":
		bosses_felled += 1
		hud.banner("COLOSSUS ĐÃ NGÃ", "", Color(1.0, 0.75, 0.3), 3.0)
		fx.shake = 1.8
		audio.play("explosion", 4.0)


func _on_leaked(_pos: Vector3) -> void:
	if state != "wave" and state != "break":
		return
	lives -= 1
	lives_flash = 1.0
	audio.play("crumble", -6.0, 0.3)
	if leak_msg_t <= 0.0:
		leak_msg_t = 2.0
		hud.popup("XÁC SỐNG ĐÃ VÀO THÀNH!", Color(1.0, 0.2, 0.1), 34)
	if lives <= 0:
		lives = 0
		_lose()


func _on_segment_collapsed(i: int) -> void:
	walls_lost += 1
	turrets.set_disabled_for_segment(i, true)
	hud.banner("TƯỜNG ĐÃ BỊ PHÁ!", "Đoạn %d sập — nhấn R để sửa khẩn cấp" % (i + 1), Color(1.0, 0.25, 0.1), 3.0)


func _repair_all() -> void:
	var order := []
	for i in 8:
		if wall.repair_cost(i) > 0:
			order.append(i)
	order.sort_custom(func(a, b): return wall.repair_cost(a) > wall.repair_cost(b))
	var did := false
	for i in order:
		var c: int = wall.repair_cost(i)
		if money >= c:
			money -= c
			var was_open: bool = wall.segs[i].collapsed
			wall.repair(i)
			if was_open:
				turrets.set_disabled_for_segment(i, false)
			did = true
	if did:
		audio.play("build", 0.0)


func _on_build(slot: int, type: String) -> void:
	var cost: int = int(T.TURRETS[type].cost[0] * cost_mult)
	if money < cost:
		return
	money -= cost
	turrets.build_turret(slot, type)
	turrets.slots[slot].invested = cost
	hud.close_build()


func _on_upgrade(slot: int) -> void:
	var s = turrets.slots[slot]
	var cost: int = int(T.TURRETS[s.type].cost[s.level] * cost_mult)
	if money < cost:
		return
	money -= cost
	s.invested += cost
	turrets.upgrade(slot)
	hud.close_build()


func _on_sell(slot: int) -> void:
	var s = turrets.slots[slot]
	money += int(s.invested * T.SELL_BACK)
	turrets.sell(slot)
	hud.close_build()


# ------------------------------------------------------------------ armory

func uplv(id: String) -> int:
	return up.get(id, 0)


func mg_damage() -> float:
	return T.MG_DAMAGE * (1.0 + T.ARMORY.mg_dmg.per * uplv("mg_dmg")) * (1.0 + 0.08 * Meta.rank("f_dmg"))


func gl_max() -> int:
	return T.GL_MAX + uplv("gl_ammo") + Meta.rank("f_gl")


func moat_cooldown() -> float:
	return T.MOAT_COOLDOWN * (1.0 - 0.1 * uplv("moat")) * (1.0 - 0.1 * Meta.rank("t_napalm"))


func art_need() -> int:
	return maxi(int(T.STREAK_FOR_ARTILLERY * (1.0 - 0.1 * uplv("art")) * (1.0 - 0.2 * card("art"))), 8)


func art_shells() -> int:
	return T.ART_SHELLS + int(T.ARMORY.art.per) * uplv("art")


func _toggle_armory() -> void:
	if state != "break":
		return
	if hud.armory_panel.visible:
		hud.close_armory()
	else:
		hud.open_armory(up, money)


func _on_armory_buy(id: String) -> void:
	var d: Dictionary = T.ARMORY[id]
	var lv := uplv(id)
	if lv >= d.cost.size() or money < d.cost[lv]:
		return
	money -= d.cost[lv]
	up[id] = lv + 1
	if id == "moat":
		horde.moat_mult = 1.0 + d.per * up[id]
	if id == "gl_ammo":
		grenades = gl_max()
	audio.play("build", 2.0, 0.1)
	audio.play("coin", -4.0, 0.1)
	hud.open_armory(up, money)


func _slot_under_mouse() -> int:
	var mp := get_viewport().get_mouse_position()
	var best := -1
	var bd := 60.0
	for i in turrets.slots.size():
		var s = turrets.slots[i]
		if s.disabled:
			continue
		var sp := cam.unproject_position(s.root.global_position + Vector3(0, 0.8, 0))
		var d := sp.distance_to(mp)
		if d < bd:
			bd = d
			best = i
	return best


func _groans(dt: float) -> void:
	groan_t -= dt
	var n: int = horde.alive_count()
	if groan_t <= 0.0 and n > 0:
		groan_t = rng.randf_range(0.25, 1.6) * (1.0 if n > 40 else 2.5)
		audio.play("groan%d" % rng.randi_range(0, 2), -18.0 + minf(n / 40.0, 8.0), 0.25)


# ------------------------------------------------------------------ camera

func _update_camera(dt: float) -> void:
	var t := cam_base
	if state == "title":
		var a := sin(Time.get_ticks_msec() / 6000.0) * 0.12
		t = Transform3D(Basis(), Vector3(sin(a) * 6.0, 21.0, 14.0)).looking_at(Vector3(sin(a) * 20.0, 2.0, -45), Vector3.UP)
	else:
		# slide along the wall: cursor at the left/right edge, or A/D / arrow keys.
		# Driven by input only (never by the aim point), so aim-assist snaps can't jerk the view.
		var want := 0.0
		if state == "wave" or state == "break":
			var mp := get_viewport().get_mouse_position()
			var w := get_viewport().get_visible_rect().size.x
			var edge := w * T.CAM_EDGE_FRAC
			if not hud.mouse_over_ui() and not autofire:
				if mp.x < edge:
					want = -(1.0 - mp.x / edge)
				elif mp.x > w - edge:
					want = (mp.x - (w - edge)) / edge
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				want = -1.0
			elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				want = 1.0
		cam_pan_v = lerpf(cam_pan_v, want * T.CAM_PAN_SPEED, minf(dt * 8.0, 1.0))
		cam_pan = clampf(cam_pan + cam_pan_v * dt, -T.CAM_PAN_MAX, T.CAM_PAN_MAX)
		if args.has("pan"):
			cam_pan = float(args["pan"])
		t = Transform3D(Basis(), cam_base.origin + Vector3(cam_pan, 0, 0)).looking_at(Vector3(cam_pan * 1.12, 0.0, -25), Vector3.UP)
	if args.has("cam"):
		var c: PackedStringArray = String(args["cam"]).split(",")
		t = Transform3D(Basis(), Vector3(float(c[0]), float(c[1]), float(c[2]))).looking_at(Vector3(float(c[3]), float(c[4]), float(c[5])), Vector3.UP)
	cam_kick = maxf(cam_kick - dt * 3.0, 0.0)
	var sh: float = fx.shake * fx.shake
	var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * sh * 0.5
	t.origin += t.basis * off + t.basis.z * cam_kick * 0.4
	t.basis = t.basis.rotated(t.basis.x, cam_kick * 0.02 + rng.randf_range(-1, 1) * sh * 0.01)
	cam.global_transform = t


# ------------------------------------------------------------------ test hooks

func _test_hooks(dt: float) -> void:
	if shot_times.is_empty() and quit_at < 0.0:
		return
	var tt: float = Time.get_ticks_msec() / 1000.0
	if args.has("dawn") and tt > float(args["dawn"]) and state == "wave":
		horde.clear_all()
		wave = waves.size()
		_win()
	if args.has("armory") and state == "break" and not hud.armory_panel.visible:
		up = {"mg_dmg": 2, "mg_rate": 1, "gl_ammo": 4, "art": 1}
		hud.open_armory(up, money)
	if args.has("openbuild") and state == "break" and not hud.build_panel.visible:
		hud.open_build(2, cam.unproject_position(turrets.slots[2].root.global_position), turrets.slots[2], money)
	if autofire and state == "wave":
		if grenades > 0 and rng.randf() < dt * 0.3:
			_fire_grenade()
		if moat_cd <= 0.0 and horde.alive_count() > 60:
			_fire_moat()
		if art_meter >= art_need():
			_call_artillery()
		if lives < 6:
			lives = 6
	if shot_n < shot_times.size() and tt >= shot_times[shot_n]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%02d.png" % [shot_dir, shot_n])
		print("CAUSES ", cause_stats, " wall=", wall.segs.map(func(x): return int(x.hp)))
		print("PROF avg ms/frame: ", float(prof_us) / maxf(prof_n, 1) / 1000.0, " frames=", prof_n)
		prof_us = 0
		prof_n = 0
		print("ACCURACY ", shots_hit, "/", shots_fired)
		print("SHOT ", shot_n, " t=", tt, " alive=", horde.alive_count(), " fps=", Engine.get_frames_per_second(), " wave=", wave)
		shot_n += 1
	if quit_at > 0.0 and tt >= quit_at:
		get_tree().quit()
