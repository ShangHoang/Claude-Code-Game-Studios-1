# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends CanvasLayer
## HUD drawn by hand on one overlay Control, plus real Buttons for the build menu and screens.

const T := preload("res://scripts/tuning.gd")

signal build_pressed(slot: int, type: String)
signal upgrade_pressed(slot: int)
signal sell_pressed(slot: int)
signal repair_pressed
signal start_pressed
signal restart_pressed
signal armory_buy(id: String)
signal map_chosen(index: int)
signal card_pick(id: String)
signal card_reroll
signal tree_buy(id: String)
signal to_maps
signal to_tree
signal armory_toggle

class Overlay extends Control:
	var hud
	func _draw() -> void:
		hud._draw_overlay(self)

const GOLD := Color(1.0, 0.78, 0.25)
const RED := Color(0.95, 0.22, 0.12)
const PALE := Color(0.95, 0.92, 0.85)
const DIM := Color(0.6, 0.58, 0.55)

var ov: Overlay
var font: Font
var st := {}           # latest state from main
var banner_text := ""
var banner_sub := ""
var banner_col := Color.WHITE
var banner_t := 0.0
var banner_dur := 1.0
var popups: Array = [] # {text, t, col, size}
var coins: Array = []  # {p, t, from}
var money_bump := 0.0
var screen := "title"  # title, play, end
var end_won := false
var end_stats := ""

var break_panel: PanelContainer
var break_label: Label
var repair_btn: Button
var start_btn: Button
var build_panel: PanelContainer
var build_box: VBoxContainer
var build_title: Label
var build_slot := -1
var start_screen_btn: Button
var restart_btn: Button
var cost_mult := 1.0  # turret price multiplier from the skill tree
var tree_btn: Button
var end_tree_btn: Button
var end_maps_btn: Button
var maps_panel: PanelContainer
var maps_box: VBoxContainer
var tree_panel: Control
var tree_shards: Label
var tree_back := "title"   # screen to go back to from the tree
var cards_panel: PanelContainer
var cards_row: HBoxContainer
var cards_reroll: Button
var cards_title: Label
var armory_btn: Button
var armory_panel: PanelContainer
var armory_grid: GridContainer
var armory_money: Label


func _ready() -> void:
	layer = 5
	font = ThemeDB.fallback_font
	ov = Overlay.new()
	ov.hud = self
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ov)
	_make_break_panel()
	_make_build_panel()
	_make_armory_panel()
	start_screen_btn = _btn("BẮT ĐẦU", 30)
	start_screen_btn.pressed.connect(func(): start_pressed.emit())
	add_child(start_screen_btn)
	restart_btn = _btn("CHƠI LẠI MÀN NÀY", 24)
	restart_btn.pressed.connect(func(): restart_pressed.emit())
	restart_btn.visible = false
	add_child(restart_btn)
	tree_btn = _btn("CÂY KỸ NĂNG", 22)
	tree_btn.pressed.connect(func(): open_tree("title"))
	add_child(tree_btn)
	end_tree_btn = _btn("CÂY KỸ NĂNG", 24)
	end_tree_btn.pressed.connect(func(): open_tree("end"))
	end_tree_btn.visible = false
	add_child(end_tree_btn)
	end_maps_btn = _btn("CHỌN MÀN", 24)
	end_maps_btn.pressed.connect(func(): open_maps())
	end_maps_btn.visible = false
	add_child(end_maps_btn)
	_make_maps_panel()
	_make_tree_panel()
	_make_cards_panel()


func _style(col: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _btn(text: String, size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _style(Color(0.12, 0.08, 0.06, 0.92), Color(0.75, 0.45, 0.15)))
	b.add_theme_stylebox_override("hover", _style(Color(0.35, 0.16, 0.06, 0.95), Color(1.0, 0.7, 0.25)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.5, 0.22, 0.05, 0.95), Color(1.0, 0.8, 0.3)))
	b.add_theme_stylebox_override("disabled", _style(Color(0.08, 0.08, 0.08, 0.85), Color(0.3, 0.3, 0.3)))
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.45))
	b.focus_mode = Control.FOCUS_NONE
	return b


func _make_break_panel() -> void:
	break_panel = PanelContainer.new()
	break_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.04, 0.04, 0.85), Color(0.6, 0.35, 0.12)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	break_panel.add_child(vb)
	break_label = Label.new()
	break_label.add_theme_font_size_override("font_size", 20)
	break_label.add_theme_color_override("font_color", PALE)
	break_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(break_label)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	armory_btn = _btn("KHO VŨ KHÍ  [B]", 20)
	armory_btn.pressed.connect(func(): armory_toggle.emit())
	hb.add_child(armory_btn)
	repair_btn = _btn("SỬA TƯỜNG", 20)
	repair_btn.pressed.connect(func(): repair_pressed.emit())
	hb.add_child(repair_btn)
	start_btn = _btn("ĐỢT TIẾP THEO  [ENTER]", 20)
	start_btn.pressed.connect(func(): start_pressed.emit())
	hb.add_child(start_btn)
	var tip := Label.new()
	tip.text = "Click vòng sáng trên tường để xây / nâng cấp turret"
	tip.add_theme_font_size_override("font_size", 15)
	tip.add_theme_color_override("font_color", DIM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tip)
	break_panel.visible = false
	add_child(break_panel)


func _make_armory_panel() -> void:
	armory_panel = PanelContainer.new()
	armory_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.04, 0.04, 0.95), Color(1.0, 0.7, 0.25)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	armory_panel.add_child(vb)
	var title := Label.new()
	title.text = "KHO VŨ KHÍ — nâng cấp súng của bạn"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	armory_money = Label.new()
	armory_money.add_theme_font_size_override("font_size", 18)
	armory_money.add_theme_color_override("font_color", PALE)
	armory_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(armory_money)
	armory_grid = GridContainer.new()
	armory_grid.columns = 2
	armory_grid.add_theme_constant_override("h_separation", 10)
	armory_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(armory_grid)
	var close := _btn("ĐÓNG  [B]", 18)
	close.pressed.connect(func(): armory_toggle.emit())
	vb.add_child(close)
	armory_panel.visible = false
	add_child(armory_panel)


## Rebuild the armory list. levels: id -> current level.
func open_armory(levels: Dictionary, money: int) -> void:
	for c in armory_grid.get_children():
		c.queue_free()
	armory_money.text = "Tiền: $%d" % money
	for id in T.ARMORY_ORDER:
		var d: Dictionary = T.ARMORY[id]
		var lv: int = levels.get(id, 0)
		var mx: int = d.cost.size()
		var pips := ""
		for i in mx:
			pips += "■" if i < lv else "□"
		var b: Button
		if lv >= mx:
			b = _btn("%s   %s\n%s — TỐI ĐA" % [d.name, pips, d.desc], 16)
			b.disabled = true
		else:
			var cost: int = d.cost[lv]
			b = _btn("%s   %s   $%d\n%s" % [d.name, pips, cost, d.desc], 16)
			b.disabled = money < cost
			b.pressed.connect(func(): armory_buy.emit(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(430, 0)
		armory_grid.add_child(b)
	armory_panel.visible = true
	close_build()
	await get_tree().process_frame
	armory_panel.reset_size()
	var vs := ov.size
	armory_panel.position = (vs - armory_panel.size) * 0.5 - Vector2(0, 40)


func close_armory() -> void:
	armory_panel.visible = false


func _make_build_panel() -> void:
	build_panel = PanelContainer.new()
	build_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.04, 0.04, 0.93), Color(1.0, 0.7, 0.25)))
	build_box = VBoxContainer.new()
	build_box.add_theme_constant_override("separation", 6)
	build_panel.add_child(build_box)
	build_panel.visible = false
	add_child(build_panel)


func open_build(slot: int, screen_pos: Vector2, s: Dictionary, money: int) -> void:
	build_slot = slot
	for c in build_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", GOLD)
	build_box.add_child(title)
	if s.type == "":
		title.text = "XÂY TURRET"
		for type in ["gatling", "flamer", "mortar"]:
			var d: Dictionary = T.TURRETS[type]
			var cost: int = int(d.cost[0] * cost_mult)
			var b := _btn("%s  —  $%d\n%s" % [d.name, cost, d.desc], 16)
			b.disabled = money < cost
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(func(): build_pressed.emit(slot, type))
			build_box.add_child(b)
	else:
		var d: Dictionary = T.TURRETS[s.type]
		title.text = "%s  —  CẤP %d" % [d.name, s.level]
		if s.level < d.cost.size():
			var cost: int = int(d.cost[s.level] * cost_mult)
			var b := _btn("NÂNG CẤP lên %d  —  $%d" % [s.level + 1, cost], 16)
			b.disabled = money < cost
			b.pressed.connect(func(): upgrade_pressed.emit(slot))
			build_box.add_child(b)
		else:
			var l := Label.new()
			l.text = "Cấp tối đa"
			l.add_theme_color_override("font_color", DIM)
			build_box.add_child(l)
		var sb := _btn("BÁN  +$%d" % int(s.invested * T.SELL_BACK), 16)
		sb.pressed.connect(func(): sell_pressed.emit(slot))
		build_box.add_child(sb)
	var close := _btn("ĐÓNG", 14)
	close.pressed.connect(close_build)
	build_box.add_child(close)
	build_panel.visible = true
	build_panel.reset_size()
	await get_tree().process_frame
	var vs := ov.size
	var sz := build_panel.size
	build_panel.position = Vector2(clampf(screen_pos.x - sz.x * 0.5, 10, vs.x - sz.x - 10), clampf(screen_pos.y - sz.y - 30, 10, vs.y - sz.y - 160))


func close_build() -> void:
	build_panel.visible = false
	build_slot = -1


func mouse_over_ui() -> bool:
	var mp := ov.get_local_mouse_position()
	for c in [build_panel, break_panel, start_screen_btn, restart_btn, armory_panel, cards_panel, tree_btn, end_tree_btn, end_maps_btn, maps_panel]:
		if c.visible and Rect2(c.global_position, c.size).has_point(mp):
			return true
	return false


func set_break(on: bool, time_left: float, repair_cost: int, money: int) -> void:
	break_panel.visible = on and not armory_panel.visible and not cards_panel.visible
	if not on:
		close_build()
		close_armory()
		return
	break_label.text = "NGHỈ GIỮA ĐỢT — đợt kế tiếp sau %d giây" % int(ceil(time_left))
	repair_btn.text = "SỬA TƯỜNG  $%d" % repair_cost if repair_cost > 0 else "TƯỜNG NGUYÊN VẸN"
	repair_btn.disabled = repair_cost <= 0 or money <= 0
	break_panel.reset_size()
	var vs := ov.size
	break_panel.position = Vector2(vs.x * 0.5 - break_panel.size.x * 0.5, vs.y - break_panel.size.y - 120)


func banner(text: String, sub: String = "", col: Color = PALE, dur: float = 3.0) -> void:
	banner_text = text
	banner_sub = sub
	banner_col = col
	banner_t = dur
	banner_dur = dur


func popup(text: String, col: Color = GOLD, size: int = 40) -> void:
	popups.append({"text": text, "t": 1.3, "col": col, "size": size, "y": 0.0})
	if popups.size() > 4:
		popups.pop_front()


func coin(from: Vector2) -> void:
	if coins.size() < 40:
		coins.append({"from": from, "t": 0.0})


func show_screen(which: String, won: bool = false, stats: String = "") -> void:
	screen = which
	if which == "end":
		end_won = won
		end_stats = stats
	start_screen_btn.visible = which == "title"
	tree_btn.visible = which == "title"
	restart_btn.visible = which == "end"
	end_tree_btn.visible = which == "end"
	end_maps_btn.visible = which == "end"
	maps_panel.visible = which == "maps"
	tree_panel.visible = which == "tree"
	if which != "play":
		close_cards()


# ------------------------------------------------------------------ map select

func _make_maps_panel() -> void:
	maps_panel = PanelContainer.new()
	maps_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.04, 0.04, 0.94), Color(1.0, 0.7, 0.25)))
	maps_box = VBoxContainer.new()
	maps_box.add_theme_constant_override("separation", 12)
	maps_panel.add_child(maps_box)
	maps_panel.visible = false
	add_child(maps_panel)


func open_maps() -> void:
	for c in maps_box.get_children():
		c.queue_free()
	var t := Label.new()
	t.text = "CHỌN MÀN — mỗi màn 20 đợt"
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	maps_box.add_child(t)
	for i in T.MAPS.size():
		var m: Dictionary = T.MAPS[i]
		var locked: bool = i >= Meta.unlocked
		var best: int = int(Meta.best.get(m.id, 0))
		var won: int = int(Meta.wins.get(m.id, 0))
		var info := "Kỷ lục: đợt %d/20" % best if best > 0 else "Chưa chơi"
		if won > 0:
			info += "  ·  Đã thắng %d lần" % won
		var txt := "%d. %s     x%.1f Tro hồng\n%s\n%s" % [i + 1, m.name, m.shards, m.desc, info]
		if locked:
			txt = "%d. %s     🔒\nThắng màn %d để mở khóa." % [i + 1, m.name, i]
		var b := _btn(txt, 18)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(620, 0)
		b.disabled = locked
		b.pressed.connect(func(): map_chosen.emit(i))
		maps_box.add_child(b)
	var back := _btn("QUAY LẠI", 18)
	back.pressed.connect(func(): show_screen("title" if not end_stats else "end", end_won, end_stats))
	maps_box.add_child(back)
	show_screen("maps")
	await get_tree().process_frame
	maps_panel.reset_size()
	maps_panel.position = (ov.size - maps_panel.size) * 0.5


# ------------------------------------------------------------------ permanent skill tree

func _make_tree_panel() -> void:
	tree_panel = Control.new()
	tree_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tree_panel.visible = false
	add_child(tree_panel)


func open_tree(back_to: String) -> void:
	tree_back = back_to
	for c in tree_panel.get_children():
		c.queue_free()
	var vs := ov.size
	var col_w := 360.0
	var x0 := vs.x * 0.5 - col_w * 1.5
	for bi in T.TREE_BRANCHES.size():
		var hl := Label.new()
		hl.text = T.TREE_BRANCHES[bi]
		hl.add_theme_font_size_override("font_size", 24)
		hl.add_theme_color_override("font_color", GOLD)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.position = Vector2(x0 + bi * col_w, 150)
		hl.size = Vector2(col_w, 30)
		tree_panel.add_child(hl)
	for id in T.TREE:
		var n: Dictionary = T.TREE[id]
		var r: int = Meta.rank(id)
		var mx: int = Meta.max_rank(id)
		var pips := ""
		for k in mx:
			pips += "■" if k < r else "□"
		var cost: int = Meta.next_cost(id)
		var line2 := "TỐI ĐA" if cost < 0 else ("%d tro" % cost if Meta.req_met(id) else "Cần nhánh trên")
		var b := _btn("%s  %s\n%s\n%s" % [n.name, pips, n.desc, line2], 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size = Vector2(col_w - 30, 108)
		b.position = Vector2(x0 + n.col * col_w + 15, 190 + n.row * 122)
		b.disabled = not Meta.can_buy(id)
		if r >= mx:
			b.add_theme_color_override("font_disabled_color", GOLD)
		elif r > 0:
			b.add_theme_color_override("font_disabled_color", PALE)
		b.pressed.connect(func(): tree_buy.emit(id))
		tree_panel.add_child(b)
	tree_shards = Label.new()
	tree_shards.text = "TRO HỒNG: %d" % Meta.shards
	tree_shards.add_theme_font_size_override("font_size", 30)
	tree_shards.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3))
	tree_shards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tree_shards.position = Vector2(0, 92)
	tree_shards.size = Vector2(vs.x, 40)
	tree_panel.add_child(tree_shards)
	var back := _btn("QUAY LẠI", 20)
	back.position = Vector2(vs.x * 0.5 - 70, vs.y - 70)
	back.pressed.connect(func(): show_screen(tree_back, end_won, end_stats))
	tree_panel.add_child(back)
	show_screen("tree")


# ------------------------------------------------------------------ night cards

func _make_cards_panel() -> void:
	cards_panel = PanelContainer.new()
	cards_panel.add_theme_stylebox_override("panel", _style(Color(0.05, 0.04, 0.04, 0.94), Color(1.0, 0.7, 0.25)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	cards_panel.add_child(vb)
	cards_title = Label.new()
	cards_title.add_theme_font_size_override("font_size", 26)
	cards_title.add_theme_color_override("font_color", GOLD)
	cards_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(cards_title)
	cards_row = HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 14)
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(cards_row)
	cards_reroll = _btn("ĐỔI BỘ THẺ", 18)
	cards_reroll.pressed.connect(func(): card_reroll.emit())
	vb.add_child(cards_reroll)
	cards_panel.visible = false
	add_child(cards_panel)


## ids: card ids to offer · have: id -> stacks already taken · rerolls: left this night
func open_cards(ids: Array, have: Dictionary, rerolls: int) -> void:
	for c in cards_row.get_children():
		c.queue_free()
	cards_title.text = "CHỌN MỘT NÂNG CẤP CHO ĐÊM NAY"
	for id in ids:
		var d: Dictionary = T.CARDS[id]
		var n: int = have.get(id, 0)
		var tag := "  ★ HIẾM" if d.rare else ""
		var stack := "\n(đang có %d/%d)" % [n, d.max] if n > 0 else ""
		var b := _btn("%s%s\n\n%s%s" % [d.name, tag, d.desc, stack], 17)
		b.custom_minimum_size = Vector2(250, 190)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if d.rare:
			b.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
		b.pressed.connect(func(): card_pick.emit(id))
		cards_row.add_child(b)
	cards_reroll.visible = rerolls > 0
	cards_reroll.text = "ĐỔI BỘ THẺ (còn %d)" % rerolls
	cards_panel.visible = true
	break_panel.visible = false
	close_build()
	close_armory()
	await get_tree().process_frame
	cards_panel.reset_size()
	cards_panel.position = (ov.size - cards_panel.size) * 0.5 - Vector2(0, 40)


func close_cards() -> void:
	if cards_panel:
		cards_panel.visible = false


func _process(dt: float) -> void:
	banner_t = maxf(banner_t - dt, 0.0)
	for p in popups:
		p.t -= dt
	popups = popups.filter(func(p): return p.t > 0.0)
	for c in coins:
		c.t += dt * 1.6
	var before := coins.size()
	coins = coins.filter(func(c): return c.t < 1.0)
	if coins.size() < before:
		money_bump = 1.0
	money_bump = maxf(money_bump - dt * 4.0, 0.0)
	var vs := ov.size
	start_screen_btn.reset_size()
	start_screen_btn.position = Vector2(vs.x * 0.5 - start_screen_btn.size.x * 0.5, vs.y * 0.66)
	tree_btn.reset_size()
	tree_btn.position = Vector2(vs.x * 0.5 - tree_btn.size.x * 0.5, vs.y * 0.66 + 74)
	restart_btn.reset_size()
	end_tree_btn.reset_size()
	end_maps_btn.reset_size()
	var tw := restart_btn.size.x + end_tree_btn.size.x + end_maps_btn.size.x + 40
	var bx := vs.x * 0.5 - tw * 0.5
	restart_btn.position = Vector2(bx, vs.y * 0.74)
	end_maps_btn.position = Vector2(bx + restart_btn.size.x + 20, vs.y * 0.74)
	end_tree_btn.position = Vector2(end_maps_btn.position.x + end_maps_btn.size.x + 20, vs.y * 0.74)
	ov.queue_redraw()


# ------------------------------------------------------------------ drawing

func _txt(c: Control, pos: Vector2, text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 6) -> void:
	if outline > 0:
		c.draw_string_outline(font, pos, text, align, width, size, outline, Color(0, 0, 0, 0.85 * col.a))
	c.draw_string(font, pos, text, align, width, size, col)


func _bar(c: Control, r: Rect2, frac: float, col: Color, back := Color(0, 0, 0, 0.6)) -> void:
	c.draw_rect(r.grow(2), Color(0, 0, 0, 0.7))
	c.draw_rect(r, back)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)


func _shell_icon(c: Control, p: Vector2, full: bool) -> void:
	var col := GOLD if full else Color(0.3, 0.28, 0.25)
	c.draw_rect(Rect2(p + Vector2(0, 8), Vector2(12, 18)), col)
	var pts := PackedVector2Array([p + Vector2(0, 8), p + Vector2(6, -2), p + Vector2(12, 8)])
	c.draw_colored_polygon(pts, col.darkened(0.15))
	c.draw_rect(Rect2(p + Vector2(-1, 22), Vector2(14, 4)), col.darkened(0.4))


func _skull(c: Control, p: Vector2, s: float, col: Color) -> void:
	c.draw_rect(Rect2(p + Vector2(-6, -7) * s, Vector2(12, 10) * s), col)
	c.draw_rect(Rect2(p + Vector2(-4, 3) * s, Vector2(8, 4) * s), col)
	c.draw_rect(Rect2(p + Vector2(-4, -4) * s, Vector2(3, 3) * s), Color(0, 0, 0))
	c.draw_rect(Rect2(p + Vector2(1, -4) * s, Vector2(3, 3) * s), Color(0, 0, 0))


func _house(c: Control, p: Vector2, col: Color) -> void:
	c.draw_rect(Rect2(p + Vector2(-5, -2), Vector2(10, 8)), col)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -2), p + Vector2(0, -8), p + Vector2(7, -2)]), col)


func _coin_icon(c: Control, p: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := float(i) / 10.0 * TAU
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	c.draw_colored_polygon(pts, GOLD)
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.55, 0.35, 0.05), 2.0)
	_txt(c, p + Vector2(-r * 0.4, r * 0.45), "$", int(r * 1.3), Color(0.5, 0.3, 0.05), HORIZONTAL_ALIGNMENT_LEFT, -1, 0)


func _draw_overlay(c: Control) -> void:
	var vs := c.size
	if screen == "title":
		_draw_title(c, vs)
		return
	if screen == "maps" or screen == "tree":
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.7))
		if screen == "tree":
			_txt(c, Vector2(0, 70), "CÂY KỸ NĂNG VĨNH VIỄN", 44, Color(1.0, 0.6, 0.2), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 10)
			# links between nodes
			var col_w := 360.0
			var x0 := vs.x * 0.5 - col_w * 1.5
			for id in T.TREE:
				var n: Dictionary = T.TREE[id]
				if n.req.is_empty():
					continue
				var pn: Dictionary = T.TREE[n.req[0]]
				var a := Vector2(x0 + pn.col * col_w + col_w * 0.5, 190 + pn.row * 122 + 108)
				var b := Vector2(x0 + n.col * col_w + col_w * 0.5, 190 + n.row * 122)
				var lit: bool = Meta.req_met(id)
				c.draw_line(a, b, Color(1.0, 0.55, 0.2, 0.9) if lit else Color(0.35, 0.3, 0.28, 0.8), 3.0)
		return
	if st.is_empty():
		return
	# top-left: wave
	_txt(c, Vector2(28, 52), "ĐỢT %d/%d" % [st.wave, st.get("wave_count", 20)], 38, PALE)
	_txt(c, Vector2(30, 128), st.get("map_name", ""), 16, DIM)
	var ccount: int = st.get("cards", 0)
	if ccount > 0:
		_txt(c, Vector2(30, 150), "Thẻ đêm nay: %d" % ccount, 16, Color(1.0, 0.75, 0.35))
	_txt(c, Vector2(30, 80), st.wave_name, 20, Color(1.0, 0.6, 0.3))
	if st.wave_total > 0:
		_bar(c, Rect2(30, 92, 240, 8), 1.0 - float(st.wave_left) / float(st.wave_total), Color(0.85, 0.3, 0.12))
		_skull(c, Vector2(290, 96), 1.0, PALE)
		_txt(c, Vector2(302, 103), "%d" % st.alive, 18, PALE)
	# top-right: money + kills
	var mx := vs.x - 30
	_coin_icon(c, Vector2(mx - 200, 40), 15)
	_txt(c, Vector2(mx - 178, 52), "%d" % st.money, int(34 + money_bump * 8), GOLD)
	_txt(c, Vector2(mx - 178, 82), "Hạ gục: %d" % st.kills, 18, DIM)
	# top-centre: city lives
	var cx := vs.x * 0.5
	_txt(c, Vector2(cx - 200, 38), "THÀNH", 18, PALE, HORIZONTAL_ALIGNMENT_CENTER, 400)
	var lives: int = st.lives
	for i in T.CITY_LIVES:
		var col := Color(1.0, 0.55, 0.2) if i < lives else Color(0.2, 0.18, 0.17)
		_house(c, Vector2(cx - T.CITY_LIVES * 9.0 + i * 18.0 + 9.0, 58), col)
	if st.boss_frac >= 0.0:
		_txt(c, Vector2(cx - 300, 96), "COLOSSUS", 22, RED, HORIZONTAL_ALIGNMENT_CENTER, 600)
		_bar(c, Rect2(cx - 300, 104, 600, 14), st.boss_frac, Color(0.8, 0.1, 0.05))
	# wall integrity strip (bottom centre), laid out like the wall itself
	var wy := vs.y - 44
	var segw := 46.0
	_txt(c, Vector2(cx - 220, wy - 14), "TƯỜNG THÀNH", 15, DIM, HORIZONTAL_ALIGNMENT_CENTER, 440)
	for i in 8:
		var x := cx - 4.5 * segw + i * segw + (segw * 0.5 if i >= 4 else 0.0) - (segw * 0.25)
		var f: float = st.wall[i]
		var r := Rect2(x, wy, segw - 6, 16)
		if f <= 0.0:
			c.draw_rect(r, Color(0.15, 0.0, 0.0, 0.9))
			c.draw_line(r.position, r.end, RED, 2.0)
			c.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), RED, 2.0)
		else:
			_bar(c, r, f, Color(1.0 - f, 0.25 + f * 0.6, 0.15).lerp(Color(0.8, 0.75, 0.6), 0.2))
		if st.pile[i] > 0.5:
			var pf: float = st.pile[i] / T.WALL_HEIGHT
			c.draw_rect(Rect2(x, wy - 4 - 18 * pf, segw - 6, 18 * pf), Color(0.6, 0.1, 0.05, 0.85))
	c.draw_rect(Rect2(cx - segw * 0.25 - 4, wy - 6, segw * 0.5 + 8 - 6, 22), Color(0.5, 0.48, 0.45))
	# bottom-left: weapons
	var bx := 30.0
	var by := vs.y - 120
	_txt(c, Vector2(bx, by), "SÚNG MÁY", 16, DIM)
	var heat: float = st.heat
	var hc := Color(1.0, 0.85 - heat * 0.6, 0.2 - heat * 0.2)
	if st.overheated:
		hc = RED if fmod(Time.get_ticks_msec() / 120.0, 2.0) < 1.0 else Color(0.5, 0.1, 0.05)
	_bar(c, Rect2(bx, by + 8, 220, 12), heat, hc)
	if st.overheated:
		_txt(c, Vector2(bx + 230, by + 20), "QUÁ NHIỆT!", 16, RED)
	_txt(c, Vector2(bx, by + 46), "LỰU [CHUỘT PHẢI]", 16, DIM)
	for i in st.get("gl_max", T.GL_MAX):
		_shell_icon(c, Vector2(bx + 170 + i * 20, by + 26), i < st.grenades)
	_txt(c, Vector2(bx, by + 76), "HÀO LỬA [SPACE]", 16, DIM)
	_bar(c, Rect2(bx + 170, by + 64, 120, 10), st.moat_frac, Color(1.0, 0.45, 0.1) if st.moat_frac >= 1.0 else Color(0.5, 0.3, 0.15))
	_txt(c, Vector2(bx, by + 104), "PHÁO KÍCH [Q]", 16, DIM)
	var af: float = st.art_frac
	var acol := Color(1.0, 0.25, 0.15) if af >= 1.0 else Color(0.55, 0.2, 0.15)
	if af >= 1.0 and fmod(Time.get_ticks_msec() / 250.0, 2.0) < 1.0:
		acol = GOLD
	_bar(c, Rect2(bx + 170, by + 92, 120, 10), af, acol)
	# banner
	if banner_t > 0.0:
		var k := clampf(minf(banner_t, banner_dur - banner_t) / 0.35, 0.0, 1.0)
		var bc := Color(banner_col.r, banner_col.g, banner_col.b, k)
		c.draw_rect(Rect2(0, vs.y * 0.27, vs.x, 110), Color(0, 0, 0, 0.45 * k))
		_txt(c, Vector2(0, vs.y * 0.27 + 62), banner_text, 56, bc, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 10)
		if banner_sub != "":
			_txt(c, Vector2(0, vs.y * 0.27 + 96), banner_sub, 22, Color(PALE.r, PALE.g, PALE.b, k), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# kill popups
	var py := vs.y * 0.2
	for p in popups:
		var a: float = clampf(p.t / 0.4, 0.0, 1.0)
		var sc: float = 1.0 + maxf(p.t - 1.1, 0.0) * 3.0
		var col: Color = p.col
		_txt(c, Vector2(0, py), p.text, int(p.size * sc), Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 8)
		py += p.size + 8
	# flying coins
	for co in coins:
		var t: float = co.t
		var to := Vector2(mx - 200, 40)
		var from: Vector2 = co.from
		var mid := (from + to) * 0.5 + Vector2(0, -120)
		var p := from.lerp(mid, t).lerp(mid.lerp(to, t), t)
		_coin_icon(c, p, 7)
	# last zombies of the wave: a marker over each, clamped to the screen edge when off-screen
	var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 120.0)
	for mk in st.get("marks", []):
		var p: Vector2 = mk[0]
		if mk[1]:
			var tip := p + Vector2(0, -6)
			c.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9, -14), tip + Vector2(9, -14)]), Color(1.0, 0.25, 0.1, pulse))
			c.draw_arc(p + Vector2(0, 18), 16.0, 0, TAU, 20, Color(1.0, 0.3, 0.1, pulse * 0.8), 2.0)
		else:
			var q := Vector2(clampf(p.x, 34, vs.x - 34), clampf(p.y, 130, vs.y - 60))
			var dirv := (p - q).normalized() if p.distance_to(q) > 1.0 else Vector2.UP
			var side := dirv.orthogonal()
			c.draw_colored_polygon(PackedVector2Array([q + dirv * 18, q - dirv * 8 + side * 12, q - dirv * 8 - side * 12]), Color(1.0, 0.25, 0.1, pulse))
	# zombies attacking the wall off-screen: big arrows on that side with a count
	var edge: Dictionary = st.get("edge", {})
	for sd in ["left", "right"]:
		var n: int = edge.get(sd, 0)
		if n <= 0:
			continue
		var ex := 26.0 if sd == "left" else vs.x - 26.0
		var ey := vs.y * 0.62
		var dx := -1.0 if sd == "left" else 1.0
		var a := Color(1.0, 0.2, 0.08, 0.55 + 0.45 * pulse)
		c.draw_colored_polygon(PackedVector2Array([Vector2(ex + dx * 6, ey), Vector2(ex - dx * 22, ey - 26), Vector2(ex - dx * 22, ey + 26)]), a)
		_txt(c, Vector2(ex - dx * 12 - 30, ey + 52), "%d" % n, 24, a, HORIZONTAL_ALIGNMENT_CENTER, 60)
	# aim-assist lock ring
	if st.get("lock", Vector2.INF) != Vector2.INF and screen == "play":
		var lp: Vector2 = st.lock
		c.draw_arc(lp, 13.0, 0, TAU, 18, Color(1.0, 0.85, 0.3, 0.75), 2.0)
	# crosshair
	if screen == "play" and st.aiming:
		var m := c.get_local_mouse_position()
		var cc := RED if st.overheated else Color(1, 1, 1, 0.9)
		var g := 7.0 + heat * 10.0
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			c.draw_line(m + d * g, m + d * (g + 11), Color(0, 0, 0, 0.7), 4.0)
			c.draw_line(m + d * g, m + d * (g + 11), cc, 2.0)
		c.draw_rect(Rect2(m - Vector2(1.5, 1.5), Vector2(3, 3)), cc)
	if st.lives_flash > 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.6, 0.0, 0.0, st.lives_flash * 0.35))
	if screen == "end":
		_draw_end(c, vs)
	if st.paused:
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.5))
		_txt(c, Vector2(0, vs.y * 0.45), "TẠM DỪNG", 60, PALE, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 10)
		_txt(c, Vector2(0, vs.y * 0.45 + 44), "ESC để tiếp tục", 22, DIM, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func _draw_title(c: Control, vs: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.35))
	_txt(c, Vector2(0, vs.y * 0.3), "EMBERWALL", 110, Color(1.0, 0.6, 0.2), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 14)
	_txt(c, Vector2(0, vs.y * 0.3 + 56), "T Ư Ờ N G   L Ử A", 30, PALE, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 8)
	var lines := [
		"Bức tường cuối cùng. Hai mươi đợt xác sống mỗi màn. Cầm cự đến bình minh.",
		"",
		"Chuột: ngắm      Chuột trái: súng máy hạng nặng      Chuột phải: súng phóng lựu",
		"Space: đốt hào dầu      Q: pháo kích (khi thanh đầy)      R: sửa khẩn cấp đoạn tường yếu nhất",
		"A/D hoặc đưa chuột ra mép: lia camera      Giữa các đợt: click vòng sáng để xây turret, B: kho vũ khí      Esc: tạm dừng",
	]
	var y := vs.y * 0.3 + 120
	for l in lines:
		_txt(c, Vector2(0, y), l, 20, PALE if l.begins_with("Bức") else DIM, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		y += 32
	_txt(c, Vector2(vs.x - 330, 50), "TRO HỒNG: %d" % Meta.shards, 26, Color(1.0, 0.55, 0.3))


func _draw_end(c: Control, vs: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.45 if end_won else 0.6))
	if end_won:
		_txt(c, Vector2(0, vs.y * 0.36), "BÌNH MINH", 100, Color(1.0, 0.8, 0.45), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 14)
		_txt(c, Vector2(0, vs.y * 0.36 + 52), "Thành đã đứng vững qua đêm dài nhất.", 26, PALE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	else:
		_txt(c, Vector2(0, vs.y * 0.36), "THÀNH THẤT THỦ", 90, RED, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 14)
		_txt(c, Vector2(0, vs.y * 0.36 + 52), "Xác sống đã tràn vào thành.", 26, PALE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var y := vs.y * 0.36 + 100
	for l in end_stats.split("\n"):
		_txt(c, Vector2(0, y), l, 22, DIM, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		y += 30
