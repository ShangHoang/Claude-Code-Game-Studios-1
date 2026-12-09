# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-09
extends Node
## Autoload "Meta": what survives between runs. Ember shards, the permanent skill tree,
## unlocked maps and best waves, saved to user://emberwall_save.json.
## Also builds the 20-wave list for a map from the template in tuning.gd.

const T := preload("res://scripts/tuning.gd")
const SAVE_PATH := "user://emberwall_save.json"

var shards := 0
var tree := {}          # node id -> rank
var unlocked := 1       # how many maps are open
var best := {}          # map id -> best wave reached
var wins := {}          # map id -> times won
var map_index := 0      # map chosen for the next run
var screen := "title"   # which menu to show when the scene (re)loads: title, maps, tree
var last_result := {}   # summary of the run that just ended, for the results screen


func _ready() -> void:
	load_save()


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	shards = int(d.get("shards", 0))
	tree = d.get("tree", {})
	for k in tree.keys():
		tree[k] = int(tree[k])
	unlocked = clampi(int(d.get("unlocked", 1)), 1, T.MAPS.size())
	best = d.get("best", {})
	wins = d.get("wins", {})


func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"shards": shards, "tree": tree, "unlocked": unlocked, "best": best, "wins": wins}))


func reset_all() -> void:
	shards = 0
	tree = {}
	unlocked = 1
	best = {}
	wins = {}
	save()


# ------------------------------------------------------------------ skill tree

func rank(id: String) -> int:
	return int(tree.get(id, 0))


func max_rank(id: String) -> int:
	return T.TREE[id].cost.size()


func next_cost(id: String) -> int:
	var r := rank(id)
	if r >= max_rank(id):
		return -1
	return int(T.TREE[id].cost[r])


func req_met(id: String) -> bool:
	var req: Array = T.TREE[id].req
	if req.is_empty():
		return true
	return rank(req[0]) >= int(req[1])


func can_buy(id: String) -> bool:
	var c := next_cost(id)
	return c >= 0 and req_met(id) and shards >= c


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	shards -= next_cost(id)
	tree[id] = rank(id) + 1
	save()
	return true


# ------------------------------------------------------------------ runs

func map() -> Dictionary:
	return T.MAPS[map_index]


## Shards for a finished run. waves_held: waves fully cleared.
func shards_for(waves_held: int, bosses: int, won: bool) -> int:
	var s := 0
	for w in range(1, waves_held + 1):
		s += 1 + w / 5
	s += bosses * T.SHARD_BOSS
	if won:
		s += T.SHARD_WIN
	return int(round(s * float(map().shards)))


## Book a finished run: add shards, record best wave, unlock the next map on a win.
func finish_run(waves_held: int, bosses: int, won: bool) -> int:
	var earned := shards_for(waves_held, bosses, won)
	shards += earned
	var id: String = map().id
	best[id] = maxi(int(best.get(id, 0)), waves_held)
	var newly := false
	if won:
		wins[id] = int(wins.get(id, 0)) + 1
		if map_index + 1 < T.MAPS.size() and unlocked <= map_index + 1:
			unlocked = map_index + 2
			newly = true
	last_result = {"earned": earned, "waves": waves_held, "won": won, "bosses": bosses, "unlocked_new": newly}
	save()
	return earned


## The 20 waves for the current map: the template scaled up, with new kinds coming in earlier.
func build_waves() -> Array:
	var m := map()
	var out := []
	for wi in T.WAVES.size():
		var w: Dictionary = T.WAVES[wi].duplicate(true)
		var wave := wi + 1
		for g in w.groups:
			if g.type != "colossus":
				g.count = maxi(1, int(round(g.count * float(m.count))))
		var early: int = m.early
		if early > 0:
			for kind in T.KIND_INTRO:
				var intro: int = T.KIND_INTRO[kind]
				if wave >= intro - early and wave < intro:
					w.groups.append({"type": kind, "count": 3 + wave / 3, "rate": 0.35, "delay": 8.0})
		out.append(w)
	return out
