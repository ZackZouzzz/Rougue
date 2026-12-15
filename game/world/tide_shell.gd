extends "res://game/world/chaser.gd"

const Lang = preload("res://game/ui/language.gd")
## A plated salt-flat pursuer. Crossing onto the causeway breaks this wave's protection.
const Salt = preload("res://game/world/salt_arena.gd")
enum State { REST, WARNING, ARMORED, OPEN }
var state := State.REST
var open_until := 0
var _last_phase := Salt.Phase.IDLE
var _broken := false
var _crest := Label3D.new()


func _ready() -> void:
	super._ready()
	damage_source = &"tide_shell"
	_crest.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_crest.position.y = 0.88
	_crest.pixel_size = 0.004
	_crest.outline_size = 8
	add_child(_crest)
	sync_state(State.REST)


func advance_tide(salt: Salt, tick: int) -> void:
	var high := Salt.basin(position) == Salt.WEST
	var phase := salt.phase
	if phase == Salt.Phase.WARNING and _last_phase != phase:
		_broken = false
	if phase == Salt.Phase.FLOOD:
		if high:
			_broken = true
		if _broken:
			open_until = tick + salt.ticks_left + 3 * Engine.physics_ticks_per_second
	elif _last_phase == Salt.Phase.FLOOD:
		open_until = tick + 3 * Engine.physics_ticks_per_second
	_last_phase = phase
	var next := State.REST
	if tick < open_until:
		next = State.OPEN
	elif phase == Salt.Phase.FLOOD:
		next = State.ARMORED
	elif phase == Salt.Phase.WARNING:
		next = State.WARNING
	if next != state:
		sync_state(next)


func sync_state(value: int) -> void:
	state = value
	_crest.modulate = Color("#ffd187") if state == State.OPEN else Color("#90f7ff")
	_crest.text = [Lang.t("潮壳兵"), Lang.t("≈ 涨潮护壳"), Lang.t("≈ 减伤 50%"), Lang.t("开壳")][state]


func effective_damage(damage: int) -> int:
	var amount := super.effective_damage(damage)
	return ceili(amount * 0.5) if state == State.ARMORED else amount
