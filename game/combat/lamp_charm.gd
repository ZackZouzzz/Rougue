extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## Per wearer, evaluated by the host after movement and lamp placement.

const COPPER := &"copper"
const KNOT := &"return_knot"
const CENSER := &"censer"
const IDS := [&"", COPPER, KNOT, CENSER]
const NAMES := ["不佩戴", "铜漏", "归途结", "余烬盏"]
const RANGE := 3.0
const BLOCK := 8

var id: StringName = &""
var inside_ticks := 0
var away_ticks := 0
var cooldown := 0
var ready := false
var uses := 0
var total := 0
var stations: Array[Dictionary] = []
var _was_inside := false
var _station := -1


func configure(choice: StringName, count: int) -> void:
	id = choice
	for index in count:
		stations.append({"inside_ticks": 0, "first_exit": -1, "first_return": -1,
			"exits": 0, "returns": 0, "uses": 0, "total": 0})


func leave_field() -> void:
	inside_ticks = 0
	away_ticks = 0
	ready = false
	_was_inside = false
	_station = -1


func advance(actor: Node3D, objective: Node, alive: bool, tick: int) -> bool:
	cooldown = maxi(0, cooldown - 1)
	if not alive or objective.carrying:
		leave_field()
		return false
	_station = objective.stations.find(objective.station) if objective.aligned else -1
	var inside: bool = objective.contains(actor.position)
	var hz := Engine.physics_ticks_per_second
	var pull := false
	if inside:
		inside_ticks += 1
		if _station >= 0:
			stations[_station].inside_ticks += 1
		if away_ticks > 0:
			_track("returns", "first_return", tick)
			pull = id == KNOT and away_ticks >= hz and cooldown == 0
		away_ticks = 0
		ready = id == COPPER and cooldown == 0 and inside_ticks >= 2 * hz
	else:
		inside_ticks = 0
		ready = false
		if _was_inside and actor.walked_out:
			_track("exits", "first_exit", tick)
			away_ticks = 1
		elif away_ticks > 0:
			away_ticks += 1
	_was_inside = inside
	return pull


func _track(counter: String, first: String, tick: int) -> void:
	if _station >= 0:
		var record := stations[_station]
		record[counter] += 1
		if record[first] < 0:
			record[first] = tick


func trigger(amount: int) -> void:
	ready = false
	cooldown = (8 if id == COPPER else 6) * Engine.physics_ticks_per_second
	uses += 1
	total += amount
	if _station >= 0:
		stations[_station].uses += 1
		stations[_station].total += amount


func hint() -> String:
	var hz := float(Engine.physics_ticks_per_second)
	if id == CENSER:
		return Lang.t("余烬盏 · 守圈 3 秒留下火圈") if cooldown == 0 else Lang.t("%s · 冷却 %.1f 秒") % [Lang.t("余烬盏"), ceilf(cooldown * 10.0 / hz) / 10.0]
	var title := Lang.t("铜漏") if id == COPPER else Lang.t("归途结")
	if cooldown > 0:
		return Lang.t("%s · 冷却 %.1f 秒") % [title, ceilf(cooldown * 10.0 / hz) / 10.0]
	if id == COPPER:
		if ready:
			return Lang.t("铜漏 · 下次受击减伤 8")
		return Lang.t("铜漏 · 圈内再守 %.1f 秒") % (ceilf((2.0 - inside_ticks / hz) * 10.0) / 10.0)
	if away_ticks >= hz:
		return Lang.t("归途结 · 返阵吸取 3 米内经验")
	if away_ticks > 0:
		return Lang.t("归途结 · 圈外再等 %.1f 秒") % (ceilf((1.0 - away_ticks / hz) * 10.0) / 10.0)
	return Lang.t("归途结 · 离阵 1 秒再回圈")


func snapshot() -> Array:
	return [inside_ticks, away_ticks, cooldown, ready, uses, total]


func sync(data: Array) -> void:
	inside_ticks = data[0]
	away_ticks = data[1]
	cooldown = data[2]
	ready = data[3]
	uses = data[4]
	total = data[5]
