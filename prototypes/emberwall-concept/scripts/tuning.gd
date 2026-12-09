# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends RefCounted
## Every gameplay tuning value lives here. Change numbers here, not in the systems.

# --- Economy & stakes ---
const START_MONEY := 250
const CITY_LIVES := 20
const BREAK_TIME := 35.0            # seconds between waves before the next one starts by itself
const STREAK_FOR_ARTILLERY := 140   # kills to fill the artillery meter

# --- Wall ---
const WALL_HEIGHT := 7.0
const WALL_FRONT_Z := -1.6          # where zombies stand to claw the wall
const SEG_HP := 1600.0
const REPAIR_COST_PER_HP := 0.12
const REBUILD_EXTRA := 120          # extra cost to rebuild a collapsed segment
const PILE_START := 34              # zombies on one segment before they start stacking
const PILE_PER_ZOMBIE := 0.2        # metres of pile per extra zombie
const OVER_INTERVAL := 0.45         # seconds between zombies spilling over a full pile

# --- Player heavy machine gun ---
const MG_RPS := 14.0
const MG_DAMAGE := 28.0
const MG_PIERCE := 2
const MG_SPREAD_DEG := 0.3          # cone half-angle when cold
const MG_HEAT_SPREAD := 1.0         # spread grows by this x heat (hot gun = 2x spread)
const AIM_ASSIST_PX := 34.0         # cursor snaps to a zombie within this many pixels (at 900p)
const MG_HEAT_PER_SHOT := 0.017
const MG_COOL_PER_SEC := 0.38
const MG_OVERHEAT_LOCK := 1.6

# --- Grenade launcher ---
const GL_MAX := 4
const GL_REGEN := 3.2
const GL_DAMAGE := 300.0
const GL_RADIUS := 6.5
const GL_SPEED := 46.0

# --- Napalm moat ---
const MOAT_Z0 := -9.5
const MOAT_Z1 := -3.2
const MOAT_DURATION := 7.0
const MOAT_COOLDOWN := 26.0
const MOAT_DPS := 70.0

# --- Artillery ---
const ART_SHELLS := 16
const ART_DURATION := 3.2
const ART_DAMAGE := 420.0
const ART_RADIUS := 7.5

# --- Burning ---
const BURN_DPS := 13.0
const BURN_TIME := 4.0
const BURN_SPREAD_CHANCE := 0.12    # per check (every 0.3 s) to set one neighbour alight

# --- Zombies ---
# speed: [min, max] m/s · wall_dps: damage per second while clawing · pile: how much one counts toward the pile
const ZOMBIES := {
	"walker":  {"hp": 100.0,   "speed": [2.0, 3.0], "wall_dps": 2.2,  "money": 4,   "scale": [1.1, 1.3], "pile": 1.0, "radius": 0.42, "freq": 1.1},
	"runner":  {"hp": 55.0,    "speed": [5.4, 6.6], "wall_dps": 2.0,  "money": 6,   "scale": [1.05, 1.15],  "pile": 1.0, "radius": 0.40, "freq": 2.6},
	"brute":   {"hp": 1100.0,   "speed": [1.3, 1.6], "wall_dps": 45.0, "money": 30,  "scale": [1.75, 1.9], "pile": 3.0, "radius": 0.8,  "freq": 0.8},
	"bloater": {"hp": 200.0,   "speed": [1.1, 1.4], "wall_dps": 0.0,  "money": 15,  "scale": [1.35, 1.45], "pile": 2.0, "radius": 0.7, "freq": 0.7},
	"shield":  {"hp": 900.0,   "speed": [1.7, 1.9], "wall_dps": 8.0,  "money": 35,  "scale": [1.6, 1.7], "pile": 3.0, "radius": 0.95, "freq": 0.75},
	"thrower": {"hp": 260.0,   "speed": [1.6, 2.0], "wall_dps": 3.0,  "money": 25,  "scale": [1.3, 1.4], "pile": 1.5, "radius": 0.5, "freq": 0.9},
	"spitter": {"hp": 170.0,   "speed": [1.8, 2.3], "wall_dps": 2.0,  "money": 20,  "scale": [1.2, 1.3], "pile": 1.0, "radius": 0.45, "freq": 1.0},
	"leaper":  {"hp": 90.0,    "speed": [6.2, 7.2], "wall_dps": 1.0,  "money": 15,  "scale": [1.05, 1.15], "pile": 0.5, "radius": 0.38, "freq": 2.9},
	"colossus":{"hp": 42000.0, "speed": [1.25, 1.25], "wall_dps": 160.0, "money": 800, "scale": [5.2, 5.2], "pile": 0.0, "radius": 3.2, "freq": 0.45},
}
const BLOATER_BLAST_RADIUS := 6.5
const BLOATER_BLAST_DAMAGE := 160.0
const BLOATER_WALL_DAMAGE := 420.0
const COLOSSUS_THROW_EVERY := 5.5
const COLOSSUS_BOULDER_WALL_DAMAGE := 320.0
# Meat shield: bullets stop at its plates and do reduced damage; it walks in front of an escort
const SHIELD_BULLET_MULT := 0.35
const SHIELD_ESCORT := 8
# Rock thrower: stops this far out and lobs rocks at turrets and the wall
const THROWER_STOP_Z := [-44.0, -34.0]
const THROW_EVERY := 4.5
const ROCK_WALL_DAMAGE := 70.0
const ROCK_STUN := 4.0              # seconds a hit turret is knocked out
# Spitter: stops near the moat and spits acid that eats the wall and shorts out turrets
const SPITTER_STOP_Z := [-17.0, -12.0]
const SPIT_EVERY := 3.2
const SPIT_WALL_DAMAGE := 30.0
const SPIT_STUN := 6.0
const SPIT_STUN_RADIUS := 5.0
# Leaper: does not wait for the corpse pile, vaults the wall after a short crouch
const LEAP_DELAY := 1.4

# --- Turrets: per level [L1, L2, L3] ---
const TURRETS := {
	"gatling": {
		"name": "GATLING", "desc": "Xả đạn liên tục, tầm xa",
		"cost": [150, 200, 300, 450, 650], "range": [46.0, 52.0, 58.0, 62.0, 66.0], "rps": [8.0, 12.0, 18.0, 24.0, 30.0],
		"damage": [16.0, 18.0, 21.0, 25.0, 30.0], "pierce": [1, 1, 2, 2, 3],
	},
	"flamer": {
		"name": "PHUN LỬA", "desc": "Thiêu đám đông chân tường, lửa lan",
		"cost": [200, 260, 360, 520, 750], "range": [17.0, 21.0, 25.0, 28.0, 31.0], "dps": [40.0, 60.0, 90.0, 130.0, 180.0],
		"cone_deg": [16.0, 19.0, 22.0, 25.0, 28.0],
	},
	"mortar": {
		"name": "CỐI", "desc": "Nã đạn nổ vào chỗ đông nhất",
		"cost": [250, 320, 420, 600, 850], "range": [70.0, 85.0, 100.0, 110.0, 120.0], "reload": [3.2, 2.5, 2.0, 1.6, 1.3],
		"damage": [150.0, 200.0, 250.0, 320.0, 400.0], "radius": [4.0, 4.6, 5.2, 5.8, 6.4], "shells": [1, 1, 2, 2, 3],
	},
}
# 10 build pads along the wall (the centre tower holds the player's gun)
const TURRET_SLOTS_X := [-50.0, -41.0, -32.0, -23.0, -14.0, 14.0, 23.0, 32.0, 41.0, 50.0]
const SELL_BACK := 0.7

# --- Armory: upgrades for the player's own weapons, bought between waves ---
# per: bonus per level (meaning depends on the id, see main.gd up_*), cost per level
const ARMORY_ORDER := ["mg_dmg", "mg_rate", "mg_cool", "mg_pierce", "gl_ammo", "gl_dmg", "moat", "art"]
const ARMORY := {
	"mg_dmg":    {"name": "Đạn xuyên giáp",  "desc": "Súng máy +20% sát thương",            "per": 0.20, "cost": [120, 200, 320, 480, 700]},
	"mg_rate":   {"name": "Cơ cấu bắn nhanh", "desc": "Súng máy +12% tốc độ bắn",            "per": 0.12, "cost": [150, 240, 380, 560, 800]},
	"mg_cool":   {"name": "Nòng tản nhiệt",   "desc": "Súng máy nóng chậm hơn 15%",          "per": 0.15, "cost": [100, 170, 270, 400, 580]},
	"mg_pierce": {"name": "Đạn xuyên thấu",   "desc": "Mỗi viên xuyên thêm 1 con",           "per": 1.0,  "cost": [250, 500, 900]},
	"gl_ammo":   {"name": "Băng lựu đạn",     "desc": "+1 lựu tối đa, nạp nhanh hơn 10%",    "per": 1.0,  "cost": [150, 260, 420, 650]},
	"gl_dmg":    {"name": "Thuốc nổ mạnh",    "desc": "Lựu +20% sát thương, +8% bán kính",   "per": 0.20, "cost": [140, 230, 360, 540, 780]},
	"moat":      {"name": "Dầu napalm",       "desc": "Hào lửa +25% sát thương, hồi -10%",   "per": 0.25, "cost": [180, 300, 480, 720]},
	"art":       {"name": "Pháo binh",        "desc": "Pháo kích +4 quả, nạp nhanh hơn 10%", "per": 4.0,  "cost": [200, 340, 540, 800]},
}

# --- Night cards: after every wave pick 1 of 3 (lost when the run ends) ---
# max: how many times it can be taken · rare: shows up less often
const CARDS := {
	"fire":      {"name": "Đạn lửa",          "desc": "Súng máy: 12% mỗi viên đốt cháy mục tiêu", "max": 3, "rare": false},
	"cluster":   {"name": "Lựu chùm",         "desc": "Mỗi quả lựu nổ ra 4 quả bom con", "max": 1, "rare": true},
	"tur_rate":  {"name": "Động cơ turret",   "desc": "Mọi turret bắn nhanh hơn 15%", "max": 3, "rare": false},
	"tur_dmg":   {"name": "Đạn turret nặng",  "desc": "Mọi turret +15% sát thương", "max": 3, "rare": false},
	"tur_armor": {"name": "Vỏ bọc turret",    "desc": "Turret bị đá/axit hạ gục ngắn hơn 40%", "max": 2, "rare": false},
	"harvest":   {"name": "Thu hoạch",        "desc": "+20% tiền mỗi con bị hạ", "max": 3, "rare": false},
	"wall":      {"name": "Vữa thép",         "desc": "Tường +15% máu tối đa, sửa đầy ngay", "max": 3, "rare": false},
	"crit":      {"name": "Chí mạng",         "desc": "Súng máy: 10% đạn gây x3 sát thương", "max": 3, "rare": false},
	"moat":      {"name": "Hào sâu",          "desc": "Hào lửa cháy thêm 3 giây", "max": 2, "rare": false},
	"art":       {"name": "Pháo thủ lành nghề", "desc": "Thanh pháo kích đầy nhanh hơn 20%", "max": 2, "rare": false},
	"boom":      {"name": "Xác nổ",           "desc": "Mỗi con bị hạ có 6% phát nổ", "max": 3, "rare": true},
	"regen":     {"name": "Thợ xây đêm",      "desc": "Tường tự hồi 3 máu/giây mỗi đoạn", "max": 3, "rare": false},
	"cash":      {"name": "Rương vàng",       "desc": "+$300 ngay lập tức", "max": 9, "rare": false},
	"pierce":    {"name": "Đạn xé",           "desc": "Súng máy xuyên thêm 1 con", "max": 2, "rare": true},
	"burn":      {"name": "Lửa dữ",           "desc": "Lửa thiêu +50% sát thương", "max": 2, "rare": false},
	"mortar":    {"name": "Cối chùm",         "desc": "Mọi turret cối bắn thêm 1 quả", "max": 2, "rare": true},
	"breaker":   {"name": "Đạn phá giáp",     "desc": "Đạn gây đủ sát thương lên Khiên thịt", "max": 1, "rare": true},
	"overdrive": {"name": "Nòng kép",         "desc": "Súng máy +25% tốc độ bắn, nóng hơn 15%", "max": 2, "rare": true},
}

# --- Permanent skill tree (kept between runs), paid with Ember shards ---
# col: branch (0 Hỏa lực, 1 Công sự, 2 Chiến thuật) · row: depth · req: [id, rank] needed first
const TREE_BRANCHES := ["HỎA LỰC", "CÔNG SỰ", "CHIẾN THUẬT"]
const TREE := {
	"f_dmg":    {"col": 0, "row": 0, "name": "Thép tôi",        "desc": "Súng máy +8% sát thương mỗi bậc", "cost": [3, 5, 8], "req": []},
	"f_gl":     {"col": 0, "row": 1, "name": "Ổ lựu sâu",       "desc": "+1 lựu đạn tối đa mỗi bậc", "cost": [6, 10], "req": ["f_dmg", 1]},
	"f_fire":   {"col": 0, "row": 2, "name": "Đạn cháy",        "desc": "Súng máy: 5% mỗi viên đốt cháy, mỗi bậc", "cost": [6, 9, 13], "req": ["f_dmg", 2]},
	"f_art":    {"col": 0, "row": 3, "name": "Pháo nạp sẵn",    "desc": "Mỗi đợt bắt đầu với thanh pháo kích 35% mỗi bậc", "cost": [10, 16], "req": ["f_gl", 1]},
	"f_rage":   {"col": 0, "row": 4, "name": "Thịnh nộ",        "desc": "8 giây đầu mỗi đợt súng máy không bao giờ quá nhiệt", "cost": [25], "req": ["f_fire", 2]},
	"w_hp":     {"col": 1, "row": 0, "name": "Đá tảng",         "desc": "Tường +10% máu mỗi bậc", "cost": [3, 5, 8], "req": []},
	"w_money":  {"col": 1, "row": 1, "name": "Quỹ chiến tranh", "desc": "+$120 tiền khởi đầu mỗi bậc", "cost": [4, 7, 11], "req": ["w_hp", 1]},
	"w_cheap":  {"col": 1, "row": 2, "name": "Thợ cả",          "desc": "Turret rẻ hơn 8% mỗi bậc", "cost": [8, 14], "req": ["w_money", 1]},
	"w_lives":  {"col": 1, "row": 3, "name": "Dân phòng",       "desc": "Thành +4 mạng mỗi bậc", "cost": [8, 14], "req": ["w_hp", 2]},
	"w_fort":   {"col": 1, "row": 4, "name": "Pháo đài",        "desc": "Mỗi lượt bắt đầu với 2 Gatling cấp 2 miễn phí", "cost": [25], "req": ["w_cheap", 2]},
	"t_eye":    {"col": 2, "row": 0, "name": "Mắt cú",          "desc": "Chọn từ 4 thẻ thay vì 3", "cost": [6], "req": []},
	"t_bonus":  {"col": 2, "row": 1, "name": "Tiền thưởng",     "desc": "Thưởng cuối đợt +15% mỗi bậc", "cost": [4, 7, 11], "req": ["t_eye", 1]},
	"t_reroll": {"col": 2, "row": 2, "name": "Đổi bài",         "desc": "Đổi bộ thẻ 1 lần mỗi đêm, mỗi bậc", "cost": [8, 14], "req": ["t_eye", 1]},
	"t_napalm": {"col": 2, "row": 3, "name": "Napalm hảo hạng", "desc": "Hào lửa hồi nhanh hơn 10%, +15% sát thương mỗi bậc", "cost": [5, 8, 12], "req": ["t_bonus", 1]},
	"t_rare":   {"col": 2, "row": 4, "name": "Thẻ hiếm",        "desc": "Thẻ hiếm xuất hiện gấp đôi", "cost": [20], "req": ["t_reroll", 1]},
}
# Shards for a run: per wave held (1 + wave/5), per boss felled, and for reaching dawn; x the map's multiplier
const SHARD_BOSS := 8
const SHARD_WIN := 30

# --- Camera & readability ---
const CAM_PAN_MAX := 34.0       # how far (m) the view can slide left/right along the wall
const CAM_PAN_SPEED := 45.0     # m/s when the cursor is at the screen edge or A/D is held
const CAM_EDGE_FRAC := 0.07     # cursor this close to the left/right edge pans the view
const HIGHLIGHT_LAST := 10      # when this few zombies are left in a wave, mark every one

# --- Waves: one 20-wave template; each map scales it (see MAPS and waves.gd) ---
# Each group: type, count, rate (spawns per second), delay (s after wave start), focus (x to crowd around), spread (m)
# New kinds arrive late: shield wave 7, thrower 9, spitter 12, leaper 14.
const WAVES := [
	{"name": "BÓNG ĐÊM", "sub": "Chúng đến rồi. Giữ chuột trái để bắn.", "groups": [
		{"type": "walker", "count": 60, "rate": 2.9, "delay": 0.0},
	]},
	{"name": "BỌN CHẠY", "sub": "Runner rất nhanh. Chuột phải: lựu đạn. Space: đốt hào dầu.", "groups": [
		{"type": "walker", "count": 105, "rate": 3.9, "delay": 0.0},
		{"type": "runner", "count": 30, "rate": 1.6, "delay": 12.0},
	]},
	{"name": "THỊT GIÁP", "sub": "Brute đập nát tường. Tập trung hỏa lực.", "groups": [
		{"type": "walker", "count": 145, "rate": 4.5, "delay": 0.0},
		{"type": "runner", "count": 40, "rate": 2.0, "delay": 8.0},
		{"type": "brute", "count": 5, "rate": 0.3, "delay": 14.0},
	]},
	{"name": "LỬA CHÁY LAN", "sub": "Thùng xăng ngoài đồng: bắn để kích nổ.", "groups": [
		{"type": "walker", "count": 210, "rate": 6.5, "delay": 0.0},
		{"type": "runner", "count": 60, "rate": 2.6, "delay": 6.0},
		{"type": "brute", "count": 8, "rate": 0.3, "delay": 10.0},
	]},
	{"name": "THÁP XÁC", "sub": "Chúng trèo lên nhau để vượt tường! Đừng để đống xác chạm đỉnh.", "groups": [
		{"type": "walker", "count": 220, "rate": 11.7, "delay": 0.0, "focus": -22.0, "spread": 7.0},
		{"type": "walker", "count": 220, "rate": 11.7, "delay": 4.0, "focus": 22.0, "spread": 7.0},
		{"type": "runner", "count": 65, "rate": 3.9, "delay": 8.0},
	]},
	{"name": "TÚI MỦ", "sub": "Bloater phát nổ khi chạm tường. Hạ chúng từ xa.", "groups": [
		{"type": "bloater", "count": 22, "rate": 0.9, "delay": 0.0},
		{"type": "walker", "count": 270, "rate": 8.0, "delay": 2.0},
		{"type": "runner", "count": 80, "rate": 3.2, "delay": 10.0},
		{"type": "brute", "count": 8, "rate": 0.4, "delay": 15.0},
	]},
	{"name": "KHIÊN THỊT", "sub": "Gã mập đeo giáp sắt chặn đạn súng máy. Dùng lựu, cối — hoặc bắn bầy phía sau từ bên sườn.", "groups": [
		{"type": "shield", "count": 5, "rate": 0.25, "delay": 2.0},
		{"type": "walker", "count": 240, "rate": 7.5, "delay": 0.0},
		{"type": "runner", "count": 70, "rate": 3.0, "delay": 10.0},
	]},
	{"name": "NGƯỜI KHỔNG LỒ", "sub": "Bầy Brute. Turret cối là bạn thân của bạn.", "groups": [
		{"type": "walker", "count": 340, "rate": 10.4, "delay": 0.0},
		{"type": "brute", "count": 20, "rate": 0.7, "delay": 4.0},
		{"type": "runner", "count": 110, "rate": 4.5, "delay": 8.0},
		{"type": "shield", "count": 4, "rate": 0.2, "delay": 10.0},
		{"type": "bloater", "count": 12, "rate": 0.7, "delay": 14.0},
	]},
	{"name": "MƯA ĐÁ", "sub": "Kẻ ném đá đứng xa và nhắm vào turret. Hạ chúng trước khi turret câm lặng.", "groups": [
		{"type": "thrower", "count": 10, "rate": 0.5, "delay": 3.0},
		{"type": "walker", "count": 380, "rate": 11.0, "delay": 0.0},
		{"type": "runner", "count": 120, "rate": 4.5, "delay": 6.0},
		{"type": "brute", "count": 12, "rate": 0.5, "delay": 12.0},
	]},
	{"name": "COLOSSUS", "sub": "Thứ gì đó khổng lồ đang tới. Hạ nó để qua được nửa đêm.", "boss": true, "groups": [
		{"type": "colossus", "count": 1, "rate": 1.3, "delay": 4.0, "focus": -6.0, "spread": 0.0},
		{"type": "walker", "count": 415, "rate": 9.1, "delay": 0.0},
		{"type": "runner", "count": 130, "rate": 3.9, "delay": 10.0},
		{"type": "brute", "count": 16, "rate": 0.5, "delay": 20.0},
		{"type": "thrower", "count": 6, "rate": 0.3, "delay": 15.0},
	]},
	{"name": "TRO TÀN", "sub": "Nửa đêm đã qua. Chúng vẫn đến.", "groups": [
		{"type": "walker", "count": 420, "rate": 12.0, "delay": 0.0},
		{"type": "runner", "count": 140, "rate": 5.0, "delay": 5.0},
		{"type": "shield", "count": 8, "rate": 0.3, "delay": 6.0},
		{"type": "thrower", "count": 10, "rate": 0.4, "delay": 10.0},
		{"type": "bloater", "count": 16, "rate": 0.7, "delay": 14.0},
	]},
	{"name": "AXIT", "sub": "Kẻ phun axit ăn mòn tường và làm chập turret. Đừng để chúng tới gần hào.", "groups": [
		{"type": "spitter", "count": 16, "rate": 0.6, "delay": 4.0},
		{"type": "walker", "count": 440, "rate": 12.5, "delay": 0.0},
		{"type": "runner", "count": 150, "rate": 5.0, "delay": 6.0},
		{"type": "brute", "count": 18, "rate": 0.6, "delay": 12.0},
	]},
	{"name": "BIỂN XÁC", "sub": "Tất cả những gì còn lại của thế giới. Giữ vững.", "groups": [
		{"type": "walker", "count": 620, "rate": 18.2, "delay": 0.0},
		{"type": "runner", "count": 170, "rate": 5.5, "delay": 5.0},
		{"type": "brute", "count": 25, "rate": 0.8, "delay": 10.0},
		{"type": "bloater", "count": 20, "rate": 0.8, "delay": 12.0},
		{"type": "spitter", "count": 10, "rate": 0.4, "delay": 16.0},
	]},
	{"name": "KẺ NHẢY", "sub": "Chúng không chờ đống xác — chúng nhảy thẳng qua tường. Hạ trước khi chạm chân tường!", "groups": [
		{"type": "leaper", "count": 40, "rate": 1.6, "delay": 5.0},
		{"type": "walker", "count": 460, "rate": 13.0, "delay": 0.0},
		{"type": "runner", "count": 160, "rate": 5.0, "delay": 3.0},
		{"type": "shield", "count": 8, "rate": 0.3, "delay": 8.0},
	]},
	{"name": "TƯỜNG SỐNG", "sub": "Một hàng khiên thịt dẫn đầu cả bầy.", "groups": [
		{"type": "shield", "count": 18, "rate": 0.7, "delay": 0.0},
		{"type": "walker", "count": 480, "rate": 13.5, "delay": 2.0},
		{"type": "brute", "count": 24, "rate": 0.8, "delay": 10.0},
		{"type": "thrower", "count": 12, "rate": 0.5, "delay": 12.0},
	]},
	{"name": "PHÁO ĐÁ", "sub": "Đá và axit từ mọi phía. Bảo vệ turret.", "groups": [
		{"type": "thrower", "count": 22, "rate": 0.8, "delay": 2.0},
		{"type": "spitter", "count": 22, "rate": 0.8, "delay": 6.0},
		{"type": "walker", "count": 500, "rate": 14.0, "delay": 0.0},
		{"type": "runner", "count": 180, "rate": 6.0, "delay": 8.0},
	]},
	{"name": "BẦY ĐIÊN", "sub": "Runner và Kẻ nhảy. Nhanh — và nhiều.", "groups": [
		{"type": "runner", "count": 420, "rate": 12.0, "delay": 0.0},
		{"type": "leaper", "count": 70, "rate": 2.5, "delay": 4.0},
		{"type": "walker", "count": 300, "rate": 10.0, "delay": 8.0},
		{"type": "bloater", "count": 20, "rate": 0.8, "delay": 12.0},
	]},
	{"name": "THỦY TRIỀU THỊT", "sub": "Mọi loại cùng lúc.", "groups": [
		{"type": "walker", "count": 640, "rate": 18.0, "delay": 0.0},
		{"type": "runner", "count": 200, "rate": 6.0, "delay": 4.0},
		{"type": "shield", "count": 14, "rate": 0.5, "delay": 6.0},
		{"type": "brute", "count": 30, "rate": 0.9, "delay": 10.0},
		{"type": "thrower", "count": 14, "rate": 0.5, "delay": 12.0},
		{"type": "spitter", "count": 14, "rate": 0.5, "delay": 14.0},
		{"type": "leaper", "count": 40, "rate": 1.5, "delay": 16.0},
	]},
	{"name": "ĐÊM DÀI NHẤT", "sub": "Bình minh đã gần. Đừng gục lúc này.", "groups": [
		{"type": "walker", "count": 700, "rate": 19.0, "delay": 0.0},
		{"type": "runner", "count": 220, "rate": 6.5, "delay": 3.0},
		{"type": "brute", "count": 36, "rate": 1.0, "delay": 8.0},
		{"type": "bloater", "count": 28, "rate": 1.0, "delay": 10.0},
		{"type": "shield", "count": 16, "rate": 0.5, "delay": 10.0},
		{"type": "leaper", "count": 60, "rate": 2.0, "delay": 14.0},
		{"type": "spitter", "count": 16, "rate": 0.6, "delay": 16.0},
	]},
	{"name": "HAI GÃ KHỔNG LỒ", "sub": "Hai Colossus. Cầm cự đến bình minh.", "boss": true, "groups": [
		{"type": "colossus", "count": 1, "rate": 1.0, "delay": 4.0, "focus": -24.0, "spread": 0.0},
		{"type": "colossus", "count": 1, "rate": 1.0, "delay": 18.0, "focus": 24.0, "spread": 0.0},
		{"type": "walker", "count": 560, "rate": 12.0, "delay": 0.0},
		{"type": "runner", "count": 180, "rate": 5.0, "delay": 8.0},
		{"type": "shield", "count": 10, "rate": 0.4, "delay": 12.0},
		{"type": "thrower", "count": 12, "rate": 0.5, "delay": 16.0},
		{"type": "leaper", "count": 40, "rate": 1.2, "delay": 20.0},
	]},
]
# Wave in which each new kind first appears on map 1; later maps bring them in earlier (MAPS.early)
const KIND_INTRO := {"shield": 7, "thrower": 9, "spitter": 12, "leaper": 14}

# --- Maps: a run is 20 waves on one map; beat a map to unlock the next ---
# hp / count: multipliers on the template; early: how many waves sooner the new kinds show up
const MAPS := [
	{"id": "field", "name": "CÁNH ĐỒNG ĐÊM", "desc": "Đồng trống, xác xe cháy, thùng xăng rải rác.", "hp": 1.0, "count": 1.0, "early": 0, "shards": 1.0},
	{"id": "city", "name": "THÀNH PHỐ CHÁY", "desc": "Phố phường dồn zombie thành dòng. Trạm xăng nổ cả dãy phố.", "hp": 1.35, "count": 1.12, "early": 2, "shards": 1.5},
	{"id": "pass", "name": "ĐÈO NÚI", "desc": "Hẻm núi hẹp. Bắn kho thuốc nổ trên vách để gây đá lở.", "hp": 1.8, "count": 1.25, "early": 4, "shards": 2.2},
]
const MAX_ALIVE := 620
const SPAWN_Z := [-115.0, -95.0]
const SPAWN_X := 70.0
const HP_PER_WAVE := 0.06   # zombie HP grows 6% each wave
