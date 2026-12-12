extends "res://game/world/charger.gd"

const PHASE_SHIFT_FORCE := 6.0
const SLAM_APPROACH := 0.6

@onready var _circle: MeshInstance3D = $CircleWarning

var enraged := false
var slam_radius := 0.0
var _boss_rule: Dictionary
var _skills: Array
var _slam: Dictionary
var _charge_skill: Dictionary
var _nova: Dictionary
var _ready_in: Dictionary[StringName, float] = {}
var _skill_index := 0
var _prefer_nova := false
var _circle_left := 0.0
var _rage_material := StandardMaterial3D.new()


func configure(id: StringName, rule: Dictionary, health_multiplier: float) -> void:
	super.configure(id, rule, health_multiplier)
	_boss_rule = rule
	_skills = rule.skills
	for skill: Dictionary in _skills:
		match skill.type:
			"CIRCLE_AOE": _slam = skill
			"LINEAR_CHARGE": _charge_skill = skill
			"RADIAL_PROJECTILE_AND_SUMMON": _nova = skill
	slam_radius = float(_slam.radius)
	hit_radius = float(_charge_skill.width) * 0.5
	_charge_rule = {
		"telegraphDuration": _charge_skill.telegraphDuration,
		"chargeSpeed": _charge_skill.chargeSpeed,
		"chargeDistance": _charge_skill.length,
	}
	_charge_damage = int(_charge_skill.damage)


func _ready() -> void:
	super._ready()
	(_circle.mesh as PlaneMesh).size = Vector2.ONE * slam_radius * 2.0
	_rage_material.albedo_color = Color("#b42c39")
	_rage_material.emission_enabled = true
	_rage_material.emission = Color("#5c121d")


func set_enraged(value: bool) -> void:
	if enraged != value:
		enraged = value
		if enraged:
			_body.material_override = _rage_material


func advance_control(delta: float) -> bool:
	if not enraged and float(health) < max_health * float(_boss_rule.phase2HpThreshold):
		_enter_phase_two()
	for id in _ready_in:
		_ready_in[id] = maxf(0.0, _ready_in[id] - delta)
	return super.advance_control(delta)


func chase(target: Vector3, delta: float) -> bool:
	if _circle_left > 0.0:
		_advance_hit_flash(delta)
		_circle_left = maxf(0.0, _circle_left - delta)
		if _circle_left <= 0.000001:
			_circle_left = 0.0
			_circle.hide()
			begin_area_attack()
			var point := _circle.global_position
			area_attack_requested.emit(self, point, point, slam_radius, int(_slam.damage), 0.0)
			attack_feedback.emit(point, slam_radius, Color("#ff7b70"), "重锤砸地")
			_end_charge()
		return false
	if phase != Phase.PURSUE:
		_advance_charge(delta)
		return false
	if _prefer_nova and _can_cast(_nova, target):
		_prefer_nova = false
		_cast(_nova, target)
		return false
	for offset in _skills.size():
		var index := (_skill_index + offset) % _skills.size()
		var skill: Dictionary = _skills[index]
		if _can_cast(skill, target):
			_skill_index = (index + 1) % _skills.size()
			_cast(skill, target)
			return false
	return _pursue(target, delta)


func interrupt_attack() -> void:
	super.interrupt_attack()
	if _circle_left > 0.0:
		_circle_left = 0.0
		_circle.hide()
		_end_charge()


func _can_cast(skill: Dictionary, target: Vector3) -> bool:
	var stage := 2 if enraged else 1
	if int(skill.minPhase) > stage or float(_ready_in.get(StringName(skill.id), 0.0)) > 0.0:
		return false
	var gap := Vector2(target.x - position.x, target.z - position.z).length_squared()
	if navigation_waypoint.is_finite() and skill.type in ["CIRCLE_AOE", "LINEAR_CHARGE"]:
		return false
	match skill.type:
		"CIRCLE_AOE": return gap <= pow(slam_radius + SLAM_APPROACH, 2.0)
		"LINEAR_CHARGE": return gap <= pow(float(skill.length), 2.0)
		_: return true


func _cast(skill: Dictionary, target: Vector3) -> void:
	var multiplier := float(_boss_rule.phase2CooldownMultiplier) if enraged else 1.0
	_ready_in[StringName(skill.id)] = float(skill.cooldown) * multiplier
	match skill.type:
		"CIRCLE_AOE":
			_circle_left = float(skill.telegraphDuration)
			_circle.global_position = position + Vector3.UP * 0.058
			_circle.show()
		"LINEAR_CHARGE":
			var toward := target - position
			toward.y = 0.0
			_begin_warning(toward)
		"RADIAL_PROJECTILE_AND_SUMMON":
			var count := int(skill.projectileCount)
			for index in count:
				var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * index / count)
				hostile_shot_requested.emit(position, heading, float(skill.projectileSpeed),
					int(skill.projectileDamage), &"gatekeeper")
			summons_requested.emit(StringName(skill.summonEnemyId), int(skill.summonCount))
			attack_feedback.emit(position, 1.1, Color("#ba7fff"), "暗影新星")
			_end_charge()


func _enter_phase_two() -> void:
	set_enraged(true)
	interrupt_attack()
	_end_charge()
	for id in _ready_in:
		_ready_in[id] *= float(_boss_rule.phase2CooldownMultiplier)
	_prefer_nova = true
	begin_area_attack()
	area_attack_requested.emit(self, position, position, slam_radius, 0, PHASE_SHIFT_FORCE)
	attack_feedback.emit(position, slam_radius, Color("#fa475c"), "狂暴")
