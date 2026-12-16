extends Node3D

signal enemy_died(entity_id: int, ground_position: Vector3)
signal reaction_triggered(id: StringName)
signal shake_requested
signal spell_cast(element: StringName)
signal solar_impact(point: Vector3)

const Fx = preload("res://game/world/heroes/hero_fx.gd")
const Config = preload("res://game/content/combat_config.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Projectile = preload("res://game/combat/straight_projectile.gd")
const Elemental = preload("res://game/combat/elemental_combat.gd")
const SpellDisplay = preload("res://game/combat/fx/spell_display.gd")
const FIRE_BOLT: PackedScene = preload("res://game/combat/fire_bolt.tscn")
const FIREBALL: PackedScene = preload("res://game/combat/small_fireball.tscn")
const FROST_NEEDLE: PackedScene = preload("res://game/combat/frost_needle.tscn")
const WIND_BLADE: PackedScene = preload("res://game/combat/wind_blade.tscn")
const HOSTILE_BOLT: PackedScene = preload("res://game/combat/hostile_bolt.tscn")
const HOSTILE_DEFINITION = preload("res://game/content/hostile_bolt.tres")
const LAUNCH_HEIGHT := Vector3(0.0, 0.21, 0.0)
const REACTION_COLORS := {
	&"react_steam": Color("#ffd5ad"), &"react_overload": Color("#ffc471"),
	&"react_tornado": Color("#ff7b52"), &"react_supercond": Color("#9eb8ff"),
	&"react_blizzard": Color("#99e5ff"), &"react_storm": Color("#b4d0ff"),
}
const FEEDBACK_LIMIT := 64
const FUSION_SHADER = preload("res://game/combat/fusion_field.gdshader")
const PULSE_SHADER = preload("res://game/combat/volt_pulse.gdshader")
const LANTERN_WAVE := &"lantern_wave"

@export var auto_cast := true

@onready var bolts: Node3D = $Bolts
@onready var hostile_bolts: Node3D = $HostileBolts
@onready var _effects: Node3D = $Effects

var simple_mode := false
var spell_scale := 1.0
var visuals: SpellDisplay
var elemental := Elemental.new()
var steam_burst_count := 0
var reaction_count := 0
var feedback_events: Array[Array] = []
var _query := PhysicsRayQueryParameters3D.new()
var _hostile_query := PhysicsRayQueryParameters3D.new()
var _ring_meshes: Dictionary[Color, TorusMesh] = {}
var _feedback_clock := 0.0
static var _feedback_id := 0


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		visuals = SpellDisplay.new(bolts)
		add_child(visuals, false, Node.INTERNAL_MODE_BACK)
	_query.collision_mask = 5
	_query.hit_from_inside = true
	_hostile_query.collision_mask = 3
	_hostile_query.hit_from_inside = true


func configure(objective: Node, progression: Node, seed_value: int, hero_id: StringName) -> void:
	elemental.configure(self, objective, progression, seed_value, hero_id, simple_mode)


func projectile_scene(element: StringName) -> PackedScene:
	match element:
		&"ICE": return FROST_NEEDLE
		&"WIND": return WIND_BLADE
		_: return FIREBALL if simple_mode else FIRE_BOLT


func advance_statuses(enemies: Array[Node]) -> void:
	for enemy: Chaser in enemies:
		if enemy.health == 0:
			continue
		var burn_damage := enemy.status.advance_tick()
		if burn_damage > 0:
			_resolve_hit(enemy, burn_damage)
		enemy.update_status_marks()


func advance(delta: float, origin: Vector3, enemies: Array[Node]) -> void:
	_feedback_clock += delta
	while not feedback_events.is_empty() and _feedback_clock >= float(feedback_events[0][8]):
		feedback_events.pop_front()
	elemental.advance(delta, origin, enemies, auto_cast, _query)


func _resolve_hit(enemy: Chaser, damage: int, show_number: bool = false, critical: bool = false) -> void:
	if spell_scale != 1.0:
		damage = roundi(damage * spell_scale)
	if show_number and _effects.get_child_count() < FEEDBACK_LIMIT:
		var effective := enemy.effective_damage(damage)
		_show_text(str(effective), enemy.position, Color("#ffd86a") if critical else Color.WHITE, 35 if critical else 27)
	if enemy.apply_hit(damage):
		_draw_ring(enemy.position, 0.4, Color("#ffb264"), 0.25)
		enemy_died.emit(enemy.entity_id, enemy.position)


func strike_from_tower(target: Chaser, origin: Vector3, damage: int) -> void:
	show_lightning(origin, target.position, Color("#ffac67"))
	_resolve_hit(target, damage, true)


func _launch_bolt(origin: Vector3, direction: Vector3) -> void:
	var fire := Config.spell(Config.FIRE)
	elemental.spawn_bolt(fire, {}, float(fire.simpleDamage if simple_mode else fire.baseDamage), origin + LAUNCH_HEIGHT, direction, false)


func launch_hostile_bolt(origin: Vector3, direction: Vector3, speed: float, damage: int, source: StringName) -> void:
	var bolt := HOSTILE_BOLT.instantiate() as Projectile
	bolt.launch(origin + LAUNCH_HEIGHT, direction, HOSTILE_DEFINITION, 1)
	bolt.set_hostile_stats(speed, damage, source)
	hostile_bolts.add_child(bolt)


func advance_hostile(delta: float) -> Dictionary[Node3D, Projectile]:
	var hits: Dictionary[Node3D, Projectile] = {}
	for bolt: Projectile in hostile_bolts.get_children():
		if bolt.is_queued_for_deletion():
			continue
		for body in bolt.advance(delta, _hostile_query):
			if body is CharacterBody3D and not hits.has(body):
				hits[body] = bolt
	return hits


func record_reaction(id: StringName, title: String, point: Vector3, radius: float, duration: float) -> void:
	if id == &"react_steam":
		steam_burst_count += 1
	reaction_count += 1
	var color: Color = REACTION_COLORS[id]
	show_combat_ring(point, radius, color, duration, title)
	shake_requested.emit()
	reaction_triggered.emit(id)


func show_combat_ring(point: Vector3, radius: float, color: Color,
		duration: float = 0.28, title: String = "", kind: StringName = &"ring") -> Array:
	_draw_ring(point, radius, color, duration, kind)
	if not title.is_empty():
		_show_text(title, point, color, 43)
	return _record_feedback(kind, point, Vector3.ZERO, radius, color, duration, title)


func show_lightning(from: Vector3, to: Vector3, color: Color) -> void:
	_draw_lightning(from, to, color, 0.24)
	_record_feedback(&"beam", from, to, 0.0, color, 0.24, "")


func replay_feedback(event: Array) -> void:
	if event[1] == &"beam":
		_draw_lightning(event[2], event[3], event[5], event[6])
	else:
		_draw_ring(event[2], event[4], event[5], event[6], event[1])
		if not String(event[7]).is_empty():
			_show_text(event[7], event[2], event[5], 43)
			shake_requested.emit()


func _record_feedback(kind: StringName, from: Vector3, to: Vector3, radius: float,
		color: Color, duration: float, title: String) -> Array:
	_feedback_id += 1
	var event := [_feedback_id, kind, from, to, radius, color, duration, title, _feedback_clock + 0.28]
	feedback_events.append(event)
	if feedback_events.size() > FEEDBACK_LIMIT:
		feedback_events.pop_front()
	return event


func _draw_ring(point: Vector3, radius: float, color: Color, duration: float, kind := &"ring") -> Node3D:
	if DisplayServer.get_name() == "headless" or _effects.get_child_count() >= FEEDBACK_LIMIT:
		return null
	if kind in [&"frost_hit", &"frost_gold"]:
		visuals.impact(point, radius, true, kind == &"frost_gold")
		return null
	if kind in [&"solar", &"solar_gold"]:
		visuals.impact(point, radius, false, kind == &"solar_gold")
		solar_impact.emit(point)
		return null
	if kind in [&"volt_pulse", &"fusion_mist", &"fusion_whirl"]:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * radius * 2.08
		var pulse := Fx.surface(_effects, plane, PULSE_SHADER if kind == &"volt_pulse" else FUSION_SHADER)
		pulse.position = point + Vector3.UP * 0.065
		var mat := pulse.material_override as ShaderMaterial
		mat.set_shader_parameter("tint", color)
		if kind == &"fusion_mist":
			mat.set_shader_parameter("steam", true)
		var flash := pulse.create_tween()
		flash.tween_method(func(age: float): mat.set_shader_parameter("age", age), 0.0, 1.0, duration)
		flash.tween_callback(pulse.queue_free)
		return pulse
	if kind == LANTERN_WAVE:
		Fx.wave(_effects, point, radius, duration)
		return null
	if not _ring_meshes.has(color):
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.965
		mesh.outer_radius = 1.0
		mesh.rings = 36
		mesh.ring_segments = 6
		mesh.material = _glow_material(color)
		_ring_meshes[color] = mesh
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_meshes[color]
	ring.position = Vector3(point.x, 0.05, point.z)
	ring.scale = Vector3(radius * 0.6, 1.0, radius * 0.6)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects.add_child(ring)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(radius, 1.0, radius), duration)
	tween.tween_property(ring, "transparency", 1.0, duration)
	tween.chain().tween_callback(ring.queue_free)
	return ring


func _draw_lightning(from: Vector3, to: Vector3, color: Color, duration: float) -> Node3D:
	if DisplayServer.get_name() == "headless" or _effects.get_child_count() >= FEEDBACK_LIMIT:
		return null
	visuals.lightning(from, to, color)
	var horizontal := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var beam := Fx.arc(_effects, maxf(0.16, horizontal.length()), 0.43, color)
	beam.position = (from + to) * 0.5
	beam.position.y = 0.25
	beam.rotation.y = atan2(horizontal.x, horizontal.z)
	var mat := beam.material_override as ShaderMaterial
	var tween := beam.create_tween()
	tween.tween_method(func(t: float): mat.set_shader_parameter("power", t), 0.42, 0.0, duration)
	tween.tween_callback(beam.queue_free)
	return beam


func _show_text(value: String, point: Vector3, color: Color, size: int) -> void:
	if DisplayServer.get_name() == "headless" or _effects.get_child_count() >= FEEDBACK_LIMIT:
		return
	var label := Label3D.new()
	label.position = point + Vector3.UP * 0.56
	label.text = value
	label.modulate = color
	label.font_size = size
	label.outline_size = 6
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_effects.add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y + 0.62, 0.55)
	tween.tween_property(label, "modulate:a", 0.0, 0.55)
	tween.chain().tween_callback(label.queue_free)


func _glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
