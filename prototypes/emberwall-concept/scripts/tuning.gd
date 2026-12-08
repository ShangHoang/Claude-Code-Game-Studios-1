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
	"colossus":{"hp": 42000.0, "speed": [1.25, 1.25], "wall_dps": 160.0, "money": 800, "scale": [5.2, 5.2], "pile": 0.0, "radius": 3.2, "freq": 0.45},
}
const BLOATER_BLAST_RADIUS := 6.5
const BLOATER_BLAST_DAMAGE := 160.0
const BLOATER_WALL_DAMAGE := 420.0
const COLOSSUS_THROW_EVERY := 5.5
const COLOSSUS_BOULDER_WALL_DAMAGE := 320.0

# --- Turrets: per level [L1, L2, L3] ---
const TURRETS := {
	"gatling": {
		"name": "GATLING", "desc": "Xả đạn liên tục, tầm xa",
		"cost": [150, 200, 300], "range": [46.0, 52.0, 58.0], "rps": [8.0, 12.0, 18.0], "damage": [16.0, 18.0, 21.0], "pierce": [1, 1, 2],
	},
	"flamer": {
		"name": "PHUN LỬA", "desc": "Thiêu đám đông chân tường, lửa lan",
		"cost": [200, 260, 360], "range": [17.0, 21.0, 25.0], "dps": [40.0, 60.0, 90.0], "cone_deg": [16.0, 19.0, 22.0],
	},
	"mortar": {
		"name": "CỐI", "desc": "Nã đạn nổ vào chỗ đông nhất",
		"cost": [250, 320, 420], "range": [70.0, 85.0, 100.0], "reload": [3.2, 2.5, 2.0], "damage": [150.0, 200.0, 250.0], "radius": [4.0, 4.6, 5.2], "shells": [1, 1, 2],
	},
}
const TURRET_SLOTS_X := [-44.0, -30.0, -16.0, 16.0, 30.0, 44.0]
const SELL_BACK := 0.7

# --- Waves ---
# Each group: type, count, rate (spawns per second), delay (s after wave start), focus (x to crowd around, or null), spread (m)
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
		{"type": "walker", "count": 260, "rate": 7.8, "delay": 0.0},
		{"type": "bloater", "count": 10, "rate": 0.5, "delay": 6.0},
		{"type": "runner", "count": 80, "rate": 3.2, "delay": 10.0},
		{"type": "brute", "count": 10, "rate": 0.4, "delay": 15.0},
	]},
	{"name": "MƯA THỊT", "sub": "Một bầy Bloater. Tường sẽ rung chuyển.", "groups": [
		{"type": "bloater", "count": 30, "rate": 1.2, "delay": 0.0},
		{"type": "walker", "count": 285, "rate": 9.1, "delay": 3.0},
		{"type": "runner", "count": 80, "rate": 3.9, "delay": 8.0},
	]},
	{"name": "NGƯỜI KHỔNG LỒ", "sub": "Bầy Brute. Turret cối là bạn thân của bạn.", "groups": [
		{"type": "walker", "count": 365, "rate": 10.4, "delay": 0.0},
		{"type": "brute", "count": 21, "rate": 0.7, "delay": 4.0},
		{"type": "runner", "count": 115, "rate": 4.5, "delay": 8.0},
		{"type": "bloater", "count": 13, "rate": 0.7, "delay": 14.0},
	]},
	{"name": "BIỂN XÁC", "sub": "Tất cả những gì còn lại của thế giới. Giữ vững.", "groups": [
		{"type": "walker", "count": 600, "rate": 18.2, "delay": 0.0},
		{"type": "runner", "count": 155, "rate": 5.2, "delay": 5.0},
		{"type": "brute", "count": 25, "rate": 0.8, "delay": 10.0},
		{"type": "bloater", "count": 21, "rate": 0.8, "delay": 12.0},
	]},
	{"name": "COLOSSUS", "sub": "Thứ gì đó khổng lồ đang tới. Cầm cự đến bình minh.", "boss": true, "groups": [
		{"type": "colossus", "count": 1, "rate": 1.3, "delay": 4.0, "focus": -6.0, "spread": 0.0},
		{"type": "walker", "count": 415, "rate": 9.1, "delay": 0.0},
		{"type": "runner", "count": 130, "rate": 3.9, "delay": 10.0},
		{"type": "brute", "count": 16, "rate": 0.5, "delay": 20.0},
		{"type": "bloater", "count": 13, "rate": 0.5, "delay": 25.0},
	]},
]
const MAX_ALIVE := 620
const SPAWN_Z := [-115.0, -95.0]
const SPAWN_X := 70.0
const HP_PER_WAVE := 0.07   # zombie HP grows 7% each wave
