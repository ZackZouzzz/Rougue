extends Node
## One voice per event. Monotonic counters also survive dropped LAN snapshots.

const Preferences = preload("res://game/ui/local_preferences.gd")
const SAMPLE_RATE := 22050
const COOLDOWN_TICKS := [7, 9, 8, 12]

var _voices: Array[AudioStreamPlayer] = []
var _seen := [0, 0, 0, 0]
var _ready_at := [0, 0, 0, 0]
var _bell: AudioStreamPlayer
var _beat := 0


func _ready() -> void:
	# Pickup, damage, refraction, beacon. Generate the four short sounds once.
	_add_voice([1046.5, 1318.5], 0.12, 0.035, -17.0)
	_add_voice([155.0, 98.0], 0.17, 0.013, -10.0, true)
	_add_voice([659.3, 987.8, 1318.5], 0.26, 0.045, -14.0)
	_add_voice([392.0, 493.9, 587.3, 784.0], 0.62, 0.095, -12.0)
	_bell = _make_voice([329.63, 659.26, 987.77], 0.56, 0.015, -13.0, false)


func update_bell(beat: int) -> void:
	if beat != _beat and beat > 0 and AudioServer.get_driver_name() != "Dummy":
		_bell.play()
	_beat = beat


func reset() -> void:
	if _bell != null:
		_bell.stop()
	_beat = 0
	for voice in _voices:
		voice.stop()
	_seen.fill(0)
	_ready_at.fill(0)


func _exit_tree() -> void:
	reset()


func update_events(tick: int, pickups: int, hits: int, refractions: int, lit: int) -> void:
	_observe(0, pickups, tick)
	_observe(1, hits, tick)
	_observe(2, refractions, tick)
	_observe(3, lit, tick)


func _observe(index: int, count: int, tick: int) -> void:
	if count <= _seen[index]:
		return
	_seen[index] = count
	if tick >= _ready_at[index]:
		_ready_at[index] = tick + COOLDOWN_TICKS[index]
		if AudioServer.get_driver_name() != "Dummy":
			_voices[index].play()


func _add_voice(notes: Array, duration: float, spacing: float, volume: float, falling := false) -> void:
	_voices.append(_make_voice(notes, duration, spacing, volume, falling))


func _make_voice(notes: Array, duration: float, spacing: float, volume: float, falling: bool) -> AudioStreamPlayer:
	var data := PackedByteArray()
	data.resize(2 * ceili(duration * SAMPLE_RATE))
	for i in data.size() / 2:
		var sample := 0.0
		for j in notes.size():
			var t := float(i) / SAMPLE_RATE - j * spacing
			if t < 0.0:
				break
			var phase: float = TAU * notes[j] * t * (1.0 - 2.1 * t if falling else 1.0)
			var envelope := minf(t * 250.0, 1.0) * exp(-6.0 * t / (duration - j * spacing))
			sample += (sin(phase) + 0.18 * sin(phase * 2.0)) * envelope
		data.encode_s16(i * 2, clampi(roundi(sample * 15500.0), -32767, 32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = SAMPLE_RATE
	clip.data = data
	var voice := AudioStreamPlayer.new()
	voice.bus = Preferences.EFFECTS
	voice.stream = clip
	voice.volume_db = volume
	add_child(voice)
	return voice
