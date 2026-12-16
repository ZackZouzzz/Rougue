extends "res://game/world/landscapes/landscape.gd"

const Lang = preload("res://game/ui/language.gd")

const LampObjective = preload("res://game/world/lamp_objective.gd")
const LampStation = preload("res://game/world/lamp_station.gd")
const SpawnDirector = preload("res://game/world/spawn_director.gd")
const Shooter = preload("res://game/world/ranged_enemy.gd")
const Charger = preload("res://game/world/charger.gd")
const BridgeShield = preload("res://game/world/bridge_shield.gd")
const FerryBeam = preload("res://game/world/ferry_beam.gd")
const Crossing = preload("res://game/world/landscapes/crossing.gdshader")
const SHIELD_SCENE = preload("res://game/world/bridge_shield.tscn")
const Config = preload("res://game/content/combat_config.gd")
const BRIDGE := 0
const TOWER := 1
const TERMINAL := 2
const BRIDGE_Z := -1.85
const FORD_Z := 3.10
const CROSSING_Z := [FORD_Z, BRIDGE_Z]
const CHANNEL_HALF_WIDTH := 1.04
const RIVER_HALF_WIDTH := 1.50
const BANK_APPROACH := 2.12
const ROUTE_CLEARANCE := 0.46
const WATER_LAYER := 8
const BRIDGE_SENTRY := Vector3(2.62, 0.0, BRIDGE_Z)
const BRIDGE_SHIELD := Vector3(1.87, 0.0, BRIDGE_Z)
const BRIDGE_CHARGER := Vector3(4.35, 0.0, BRIDGE_Z)
const TOWER_SENTRY_POSITIONS := [Vector3(2.42, 0.0, 2.35), Vector3(2.93, 0.0, 4.0)]
const FORD_PATROL_POSITIONS := [Vector3(2.75, 0.0, 3.1), Vector3(3.45, 0.0, 4.3)]

var bridge_open := false
var both_banks := false
var beam := FerryBeam.new()
var tower_cleared := false
var first_crossing: StringName = &""
var bridge_shield: BridgeShield
var _objective: LampObjective
var _deck: Node3D
var _bridge_gate: StaticBody3D
var _closed_channel: StaticBody3D
var _bridge_sign: Label3D
var _tower_sign: Label3D
var _tower_shooters: Array[Shooter] = []
var _ford_patrol_released := false
var _ford_patrol_count := FORD_PATROL_POSITIONS.size()
var _bridge_encounter_released := false
var lure_point := Vector3.INF
var bridge_charger: Charger
const LURE_RADIUS := 0.46


func _ready() -> void:
	_landscape(Place.FERRY, preload("res://game/world/landscapes/ferry.glb"),
		preload("res://game/world/landscapes/ferry.webp"))
	var deck_paint := _material(Crossing)
	for part in ["SpanWest", "SpanEast", "Wharf"]:
		scenery.get_node(part).material_override = deck_paint
	var bank_paint := _material(Crossing)
	bank_paint.set_shader_parameter("kind", 1)
	bank_paint.set_shader_parameter("ford", FORD_Z)
	bank_paint.set_shader_parameter("rock", preload("res://game/world/terrain/basalt.png"))
	scenery.get_node("Banks").material_override = bank_paint
	add_child(beam)
	var river_width := RIVER_HALF_WIDTH * 2
	for span: Vector2 in [Vector2(-half_size.y, BRIDGE_Z - CHANNEL_HALF_WIDTH),
			Vector2(BRIDGE_Z + CHANNEL_HALF_WIDTH, FORD_Z - CHANNEL_HALF_WIDTH),
			Vector2(FORD_Z + CHANNEL_HALF_WIDTH, half_size.y)]:
		_barrier(Vector3(0.0, 0.22, (span.x + span.y) * 0.5),
			Vector3(river_width, 0.48, span.y - span.x), WATER_LAYER)
	_closed_channel = _barrier(Vector3(0.0, 0.22, BRIDGE_Z),
		Vector3(river_width, 0.48, CHANNEL_HALF_WIDTH * 2), WATER_LAYER)
	_bridge_gate = _barrier(Vector3(-RIVER_HALF_WIDTH, 0.46, BRIDGE_Z),
		Vector3(0.18, 0.94, CHANNEL_HALF_WIDTH * 2), 1)
	_deck = Node3D.new()
	add_child(_deck)
	_deck.hide()
	# A brass joint caps the two animated spans when they meet.
	var joint := BoxMesh.new()
	joint.size = Vector3(.069, .035, CHANNEL_HALF_WIDTH * 2)
	var trim := MeshInstance3D.new()
	trim.mesh = joint
	trim.material_override = _stone_material(Color("#dca553"))
	trim.position = Vector3(0, .032, BRIDGE_Z)
	_deck.add_child(trim)
	_set_spans(false, false)
	_bridge_sign = _sign(Vector3(0.0, 0.68, BRIDGE_Z), Lang.t("吊桥收起"), Color("#ffddaa"))
	bridge_shield = SHIELD_SCENE.instantiate() as BridgeShield
	bridge_shield.position = BRIDGE_SHIELD
	add_child(bridge_shield)
	_sign(Vector3(0.0, 0.28, FORD_Z), Lang.t("浅滩"), Color("#daf4eb"))
	_tower_sign = _sign(Vector3(3.3, 0.86, FORD_Z + 0.12), Lang.t("塔楼射线"), Color("#ffc3a7"))


func _set_spans(open: bool, animate: bool) -> void:
	for side: int in [-1, 1]:
		var span := scenery.get_node("SpanWest" if side < 0 else "SpanEast") as Node3D
		var angle := 0.0 if open else -side * 1.01
		if animate:
			span.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_property(
				span, "rotation:z", angle, 0.24)
		else:
			span.rotation.z = angle


func bind_objective(objective: LampObjective) -> void:
	_objective = objective
	for index in objective.stations.size():
		objective.stations[index].display_name = [Lang.t("桥头灯"), Lang.t("塔下灯"), Lang.t("渡口末台")][index]
	objective.stations[TERMINAL].locked = true
	for station in objective.stations:
		station.update_display(objective.required_ticks())
	objective.station_lit.connect(_on_station_lit)


func populate(director: SpawnDirector) -> void:
	var settings := Config.difficulty(director.difficulty_id)
	var bridge_sentry := _add_sentry(director, BRIDGE_SENTRY)
	if director.difficulty_id != Config.EASY:
		bridge_shield.set_active(true)
		bridge_sentry.spell_cover = bridge_shield
		bridge_sentry.tree_exiting.connect(bridge_shield.set_active.bind(false), CONNECT_ONE_SHOT)
		bridge_shield.broken.connect(func(point: Vector3) -> void:
			director.attack_feedback.emit(point, 0.85, Color("#7ce7da"), Lang.t("挡板撞碎")))
	for point: Vector3 in TOWER_SENTRY_POSITIONS.slice(0, int(settings.ferryTowerSentries)):
		_tower_shooters.append(_add_sentry(director, point))
	_ford_patrol_count = int(settings.ferryPatrolCount)


func advance_encounter(positions: Array[Vector3], director: SpawnDirector) -> void:
	var patrol_threshold := 0.0 if director.difficulty_id == Config.NORMAL else -2.9
	for point in positions:
		if first_crossing == &"" and point.x > RIVER_HALF_WIDTH:
			first_crossing = &"bridge" if absf(point.z - BRIDGE_Z) <= CHANNEL_HALF_WIDTH else &"ford"
		if not _ford_patrol_released and point.x > patrol_threshold and absf(point.z - FORD_Z) < CHANNEL_HALF_WIDTH:
			_ford_patrol_released = true
			for spawn: Vector3 in FORD_PATROL_POSITIONS.slice(0, _ford_patrol_count):
				director.add_chaser(spawn)
		if (bridge_open and bridge_shield.active and not _bridge_encounter_released
				and absf(point.x) <= RIVER_HALF_WIDTH and absf(point.z - BRIDGE_Z) <= 0.6):
			if lure_point.is_finite() and (point.distance_to(lure_point) > LURE_RADIUS
					or not director.has_encounter_room(Config.CHARGER)):
				continue
			_bridge_encounter_released = true
			bridge_charger = director.add_enemy(Config.CHARGER, BRIDGE_CHARGER) as Charger


func cancel_ford_patrol() -> void:
	_ford_patrol_released = true


func sync_objective() -> void:
	var stations := _objective.stations
	if bridge_open != stations[BRIDGE].lit:
		bridge_open = stations[BRIDGE].lit
		_deck.visible = bridge_open
		_set_spans(bridge_open, true)
		_bridge_gate.visible = not bridge_open
		_bridge_gate.collision_layer = 0 if bridge_open else 1
		_closed_channel.collision_layer = 0 if bridge_open else WATER_LAYER
		_bridge_sign.text = Lang.t("吊桥已放下") if bridge_open else Lang.t("吊桥收起")
	if tower_cleared != stations[TOWER].lit:
		tower_cleared = stations[TOWER].lit
		_sweep.visible = not tower_cleared
		_lamplight.light_color = Color("#8debd7") if tower_cleared else AMBER_LIGHT
		_tower_sign.modulate = Color("#8debd7") if tower_cleared else Color("#ffc3a7")
		_tower_sign.text = Lang.t("塔楼已撤防") if tower_cleared else Lang.t("塔楼射线")
		if tower_cleared:
			for shooter in _tower_shooters:
				if is_instance_valid(shooter):
					shooter.queue_free()
	var terminal := stations[TERMINAL]
	terminal.locked = not ((bridge_open and tower_cleared) if both_banks else (bridge_open or tower_cleared))
	terminal.update_display(_objective.required_ticks())


func terminal_lit() -> bool:
	return _objective.stations[TERMINAL].lit


func spawn_allowed(point: Vector3) -> bool:
	return absf(point.x) >= BANK_APPROACH


func waypoint(from: Vector3, to: Vector3) -> Vector3:
	if (from.x <= -RIVER_HALF_WIDTH and to.x <= -RIVER_HALF_WIDTH
			or from.x >= RIVER_HALF_WIDTH and to.x >= RIVER_HALF_WIDTH):
		return Vector3.INF
	var entry_z := from.z
	var exit_z := to.z
	var dx := to.x - from.x
	if not is_zero_approx(dx):
		var entry_x := clampf(from.x, -RIVER_HALF_WIDTH, RIVER_HALF_WIDTH)
		var exit_x := clampf(to.x, -RIVER_HALF_WIDTH, RIVER_HALF_WIDTH)
		entry_z = lerpf(from.z, to.z, clampf((entry_x - from.x) / dx, 0.0, 1.0))
		exit_z = lerpf(from.z, to.z, clampf((exit_x - from.x) / dx, 0.0, 1.0))
	var lane := FORD_Z
	var cost := INF
	for index in (CROSSING_Z.size() if bridge_open else 1):
		var candidate: float = CROSSING_Z[index]
		if maxf(absf(entry_z - candidate), absf(exit_z - candidate)) < CHANNEL_HALF_WIDTH - ROUTE_CLEARANCE:
			return Vector3.INF
		var distance := absf(from.z - candidate) + absf(to.z - candidate)
		if (absf(from.x) < RIVER_HALF_WIDTH or absf(to.x) < RIVER_HALF_WIDTH):
			var in_river := from if absf(from.x) < RIVER_HALF_WIDTH else to
			distance += 3.0 * absf(in_river.z - candidate)
		if distance < cost:
			cost = distance
			lane = candidate
	var side := -1.0 if from.x < 0.0 else 1.0
	# Join the lane on the current bank before steering across the river.
	if absf(from.x) < RIVER_HALF_WIDTH or absf(from.z - lane) < 0.10:
		var exit_side := -1.0 if to.x < 0.0 else 1.0
		return Vector3(exit_side * BANK_APPROACH, 0.0, lane)
	return Vector3(side * BANK_APPROACH, 0.0, lane)


func _on_station_lit(_station: LampStation) -> void:
	sync_objective()


func _add_sentry(director: SpawnDirector, point: Vector3) -> Shooter:
	var shooter := director.add_enemy(Config.SHOOTER, point) as Shooter
	shooter.hold_position = true
	shooter.knockback_resist = 1.0
	return shooter


func _barrier(center: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.position = center
	wall.collision_layer = layer
	wall.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	wall.add_child(collider)
	add_child(wall)
	return wall


func _sign(point: Vector3, title: String, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.position = point
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.pixel_size = 0.0043
	label.outline_size = 8
	label.outline_modulate = Color("#17272c")
	label.modulate = tint
	label.text = title
	add_child(label)
	return label
