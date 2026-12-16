extends Node
class_name SfxManager

## Procedural AudioStreamWAV SFX synthesizer with pooled players.

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _idx := 0


func _ready() -> void:
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

	_streams["bow"] = _make_tone(640.0, 230.0, 0.11, 0.24, "pluck")
	_streams["hit"] = _make_tone(340.0, 140.0, 0.08, 0.22, "noise")
	_streams["jump"] = _make_tone(280.0, 480.0, 0.10, 0.20, "sine")
	_streams["double_jump"] = _make_tone(420.0, 740.0, 0.11, 0.22, "sine")
	_streams["wall_bounce"] = _make_tone(520.0, 920.0, 0.13, 0.24, "pluck")
	_streams["dash"] = _make_tone(480.0, 180.0, 0.14, 0.22, "noise")
	_streams["parry"] = _make_tone(880.0, 1320.0, 0.15, 0.28, "pluck")
	_streams["spell"] = _make_tone(620.0, 980.0, 0.14, 0.24, "sine")
	_streams["storm"] = _make_tone(920.0, 320.0, 0.20, 0.26, "noise")
	_streams["blaze"] = _make_tone(240.0, 110.0, 0.22, 0.28, "boom")
	_streams["stone"] = _make_tone(170.0, 75.0, 0.22, 0.30, "boom")
	_streams["heal"] = _make_chord([523.25, 659.25, 783.99], 0.30, 0.24)
	_streams["overload"] = _make_tone(210.0, 90.0, 0.32, 0.32, "saw")
	_streams["ultimate"] = _make_chord([440.0, 554.37, 659.25, 880.0], 0.45, 0.30)
	_streams["hurt"] = _make_tone(190.0, 90.0, 0.16, 0.30, "saw")
	_streams["ui"] = _make_tone(720.0, 960.0, 0.06, 0.16, "sine")


func play_sfx(sfx_name: String, pitch_jitter: float = 0.05) -> void:
	if not _streams.has(sfx_name):
		return
	var p := _players[_idx]
	_idx = (_idx + 1) % _players.size()
	p.stream = _streams[sfx_name]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func _make_tone(f0: float, f1: float, dur: float, amp: float, kind: String) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(maxi(1, n - 1))
		phase += TAU * lerpf(f0, f1, t) / float(rate)
		var env := (1.0 - t) * (1.0 - t)
		var s := 0.0
		match kind:
			"pluck":
				s = (sin(phase) + 0.4 * sin(phase * 2.0)) * env
			"noise":
				s = (sin(phase) * 0.5 + randf_range(-0.5, 0.5)) * env
			"boom":
				s = (sin(phase) * 0.72 + randf_range(-0.28, 0.28) * (1.0 - t)) * env
			"saw":
				s = (fmod(phase / TAU, 1.0) * 2.0 - 1.0) * env
			_:
				s = sin(phase) * env
		data.encode_s16(i * 2, clampi(int(s * amp * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


func _make_chord(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(maxi(1, n - 1))
		var env := sin(minf(1.0, t * 8.0) * PI * 0.5) * (1.0 - t)
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * (float(i) / float(rate)))
		s = (s / float(freqs.size())) * env
		data.encode_s16(i * 2, clampi(int(s * amp * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
