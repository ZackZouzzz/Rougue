extends Node3D

const Lang = preload("res://game/ui/language.gd")
## Orange rails mark the exact lane for one strike. Only the host resolves hits.
const Charger = preload("res://game/world/charger.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const PERIOD := 8.0
const FIRST_SHOT := 2.5
const WARNING := 1.4
const HALF_WIDTH := 0.36
const DAMAGE := 12
const FLASH := 0.20

var remaining := 0
var flash := 0
var origin := Vector3.ZERO
var end := Vector3.ZERO
var shots := 0
var interrupts := 0
var _fill := StandardMaterial3D.new()
var _front: MeshInstance3D
var _source: MeshInstance3D


func _ready() -> void:
	hide()
	_fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rail := StandardMaterial3D.new()
	rail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rail.albedo_color = Color("#ff9938")
	_strip(0.0, HALF_WIDTH * 2, 1.0, _fill)
	for side in [-1, 1]:
		_strip(side * HALF_WIDTH, 0.035, 1.0, rail)
	_front = _strip(0.0, HALF_WIDTH * 2, 0.015, rail)
	_front.position.y = 0.014
	_source = Fx.glow(self, 1.52, Color("#ff8034"), true)
	_source.position.y = .45


func _strip(x: float, width: float, length: float, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.012, length)
	part.mesh = box
	part.material_override = material
	part.position = Vector3(x, 0.0, 0.5)
	add_child(part)
	return part


func advance(run: Node, drill_start: int = -1) -> void:
	var arena = run.ferry
	var boss_absent: bool = not is_instance_valid(run.boss) or run.boss.health <= 0
	if run.simple_mode or arena.tower_cleared or (drill_start < 0 and boss_absent):
		remaining = 0
		flash = 0
		hide()
		return
	var hz := Engine.physics_ticks_per_second
	var elapsed: int = run.elapsed_ticks - (drill_start if drill_start >= 0 else run.stats.boss_tick)
	var warn := roundi(WARNING * hz)
	var first_lock := roundi(FIRST_SHOT * hz) - warn
	if elapsed >= first_lock and (elapsed - first_lock) % roundi(PERIOD * hz) == 0:
		origin = run.objective.stations[arena.TOWER].position
		var target: Node3D = run._player if run.party == null else run.party.nearest_living(run.boss.position)
		if target == null:
			return
		lock_lane(target.position, arena)
		remaining = warn
	elif remaining > 0:
		remaining -= 1
		if remaining == 0:
			_fire(run)
			flash = roundi(FLASH * hz)
	elif flash > 0:
		flash -= 1
	_draw_lane()


func lock_lane(point: Vector3, arena: Node) -> void:
	var aim := Vector2(point.x - origin.x, point.z - origin.z).normalized()
	if aim.is_zero_approx():
		aim = Vector2.RIGHT
	var start := Vector2(origin.x, origin.z)
	var length := 32.0
	for axis in 2:
		if absf(aim[axis]) > 0.00001:
			length = minf(length, (signf(aim[axis]) * arena.half_size[axis] - start[axis]) / aim[axis])
	var stop := start + aim * length
	if not arena.bridge_open:
		var gate := Vector2(-arena.RIVER_HALF_WIDTH, arena.BRIDGE_Z)
		var span := Vector2(0.0, arena.CHANNEL_HALF_WIDTH)
		var hit = Geometry2D.segment_intersects_segment(start, stop, gate - span, gate + span)
		if hit != null:
			stop = hit
	end = Vector3(stop.x, 0, stop.y)


func covers(point: Vector3, extra := 0.0) -> bool:
	var offset := Vector3(point.x - origin.x, 0, point.z - origin.z)
	var axis := (end - origin).normalized()
	var along := offset.dot(axis)
	return along >= 0.0 and along <= origin.distance_to(end) and (offset - axis * along).length() <= HALF_WIDTH + extra


func _fire(run: Node) -> void:
	shots += 1
	var boss := run.boss as Charger
	if is_instance_valid(boss) and boss.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING] and covers(boss.position, boss.body_clearance):
		boss.interrupt_attack()
		interrupts += 1
		run.combat.show_combat_ring(boss.position, 0.9, Color("#80ffed"), 0.55, Lang.t("塔楼打断冲锋"))
	var targets: Array = [run._player] if run.party == null else run.party.living_players()
	for actor in targets:
		if covers(actor.position):
			run._damage_actor(actor, DAMAGE, &"tower_beam")


func _draw_lane() -> void:
	visible = remaining > 0 or flash > 0
	if not visible:
		return
	position = origin + Vector3.UP * 0.085
	rotation.y = atan2(end.x - origin.x, end.z - origin.z)
	scale.z = maxf(0.001, origin.distance_to(end))
	var progress := 1.0 - remaining / (WARNING * Engine.physics_ticks_per_second)
	_source.material_override.set_shader_parameter("power", .36 + .85 * progress)
	_front.visible = remaining > 0
	_front.position.z = progress
	_fill.albedo_color = Color("#fff4bb") if flash else Color(1.0, 0.26, 0.04, 0.16 + 0.38 * progress)


func snapshot() -> Array:
	return [remaining, flash, origin, end, shots, interrupts]


func sync(data: Array) -> void:
	remaining = data[0]
	flash = data[1]
	origin = data[2]
	end = data[3]
	shots = data[4]
	interrupts = data[5]
	_draw_lane()
