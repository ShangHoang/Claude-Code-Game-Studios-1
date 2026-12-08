# PROTOTYPE - NOT FOR PRODUCTION
# Question: Is shooting a sea of zombies from the wall, with turrets and real destruction, satisfying for 10 waves?
# Date: 2026-12-08
extends Node
## Every sound is synthesised at startup (no audio files): noise bursts, filtered rumble, saw-wave groans.

const RATE := 22050

var players := {}
var loops := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 7
	_add("mg", _gun(0.24, 95.0, 34.0, 0.95), 10)
	_add("gatling", _gun(0.14, 140.0, 50.0, 0.7), 10)
	_add("launch", _thump(0.3), 4)
	_add("mortar", _thump(0.45, 70.0), 4)
	_add("explosion", _boom(2.4, 1.0), 6)
	_add("explosion_small", _boom(1.1, 0.6), 6)
	_add("splat", _splat(), 8)
	_add("crumble", _crumble(1.4), 5)
	_add("horn", _horn(3.0), 1)
	_add("whistle", _whistle(1.2), 6)
	_add("coin", _coin(), 6)
	_add("overheat", _hiss(0.8), 1)
	_add("build", _clank(), 2)
	_add("roar", _roar(2.6), 2)
	_add("click", _coin(0.03, 400.0), 2)
	_add("ignite", _boom(1.6, 0.4, true), 1)
	for i in 3:
		_add("groan%d" % i, _groan(1.5, 62.0 + i * 17.0), 4)
	_loop("flame", _flame_loop(1.0), -8.0)
	_loop("wind", _wind(5.0), -14.0)
	_loop("fire_amb", _crackle(4.0), -12.0)
	loops["wind"].play()
	loops["fire_amb"].play()


func play(snd: String, vol_db: float = 0.0, pitch_var: float = 0.0) -> void:
	var p: AudioStreamPlayer = players.get(snd)
	if p == null:
		return
	p.volume_db = vol_db
	p.pitch_scale = 1.0 + rng.randf_range(-pitch_var, pitch_var)
	p.play()


func set_loop(snd: String, on: bool, vol_db: float = -6.0) -> void:
	var p: AudioStreamPlayer = loops.get(snd)
	if p == null:
		return
	p.volume_db = vol_db
	if on and not p.playing:
		p.play()
	elif not on and p.playing:
		p.stop()


func _add(snd: String, stream: AudioStreamWAV, poly: int) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.max_polyphony = poly
	add_child(p)
	players[snd] = p


func _loop(snd: String, stream: AudioStreamWAV, vol: float) -> void:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol
	add_child(p)
	loops[snd] = p


func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	var peak := 0.0001
	for v in s:
		peak = maxf(peak, absf(v))
	var g := 0.95 / peak
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i] * g, -1.0, 1.0) * 32000.0))
	w.data = data
	return w


func _n() -> float:
	return rng.randf() * 2.0 - 1.0


func _gun(dur: float, thump_hz: float, decay: float, crack: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := _n()
		lp += (nz - lp) * 0.35
		var v := lp * exp(-t * decay) * 0.9
		v += nz * crack * exp(-t * 400.0)
		v += sin(TAU * thump_hz * t * (1.0 - t * 2.0)) * exp(-t * 28.0) * 0.9
		s[i] = tanh(v * 1.6)
	return _wav(s)


func _thump(dur: float, hz: float = 110.0) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_n() - lp) * 0.1
		s[i] = sin(TAU * hz * t * (1.0 - t)) * exp(-t * 12.0) + lp * exp(-t * 20.0) * 0.6
	return _wav(s)


func _boom(dur: float, size: float, soft: bool = false) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var brown := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := _n()
		brown = clampf(brown + nz * 0.08, -1.0, 1.0) * 0.995
		lp += (nz - lp) * (0.25 - t / dur * 0.2)
		lp2 += (lp - lp2) * 0.2
		var env := minf(t / 0.004, 1.0) * exp(-t * (2.2 / size))
		var v := brown * 1.4 * env + lp2 * 1.2 * env
		if not soft:
			v += nz * exp(-t * 60.0) * 0.8
			v += sin(TAU * (48.0 - t * 12.0) * t) * exp(-t * 2.8) * 1.2
		s[i] = tanh(v * 1.8)
	return _wav(s)


func _splat() -> AudioStreamWAV:
	var n := int(0.2 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_n() - lp) * 0.2
		s[i] = lp * exp(-t * 25.0) + sin(TAU * 80.0 * t) * exp(-t * 30.0) * 0.5
	return _wav(s)


func _crumble(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var hit := 0.0
	for i in n:
		var t := float(i) / RATE
		if rng.randf() < 0.0012:
			hit = 1.0
		hit *= 0.9993
		lp += (_n() - lp) * 0.12
		s[i] = lp * (hit * 0.8 + 0.3) * exp(-t * 2.0) + sin(TAU * 55.0 * t) * exp(-t * 6.0) * 0.4
	return _wav(s)


func _horn(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var ph1 := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 140.0 + 70.0 * sin(minf(t / dur, 1.0) * PI)
		ph1 += f / RATE
		ph2 += f * 1.007 / RATE
		var sq := (1.0 if fmod(ph1, 1.0) < 0.5 else -1.0) + (1.0 if fmod(ph2, 1.0) < 0.5 else -1.0)
		lp += (sq - lp) * 0.08
		var env := minf(t / 0.4, 1.0) * minf((dur - t) / 0.6, 1.0)
		s[i] = lp * env * 0.6
	return _wav(s)


func _whistle(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 1700.0 - 1100.0 * (t / dur) + sin(t * 40.0) * 20.0
		ph += f / RATE
		s[i] = sin(TAU * ph) * minf(t / 0.2, 1.0) * (0.3 + 0.7 * t / dur) * 0.5
	return _wav(s)


func _coin(dur: float = 0.09, hz: float = 1650.0) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = (sin(TAU * hz * t) + sin(TAU * hz * 1.5 * t) * 0.6) * exp(-t * 45.0)
	return _wav(s)


func _hiss(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := _n()
		s[i] = (nz - prev) * exp(-t * 3.0) * 0.6
		prev = nz
	return _wav(s)


func _clank() -> AudioStreamWAV:
	var n := int(0.6 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * 310.0 * t) * 0.6 + sin(TAU * 847.0 * t) * 0.4 + sin(TAU * 1290.0 * t) * 0.25
		s[i] = v * exp(-t * 9.0) + _n() * exp(-t * 80.0) * 0.5
	return _wav(s)


func _groan(dur: float, base: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := base * (1.0 + 0.15 * sin(t * 3.0) + 0.04 * sin(t * 23.0)) * (1.0 - t / dur * 0.25)
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var v := saw + _n() * 0.35
		lp += (v - lp) * 0.09
		lp2 += (lp - lp2) * 0.15
		var env := sin(minf(t / dur, 1.0) * PI)
		s[i] = lp2 * env
	return _wav(s)


func _roar(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 48.0 + 20.0 * sin(minf(t / dur, 1.0) * PI) + _n() * 4.0
		ph += f / RATE
		var v := (fmod(ph, 1.0) * 2.0 - 1.0) * 1.2 + _n() * 0.6
		lp += (v - lp) * 0.12
		s[i] = tanh(lp * 2.5) * sin(minf(t / dur, 1.0) * PI)
	return _wav(s)


func _flame_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_n() - lp) * 0.18
		s[i] = lp * (0.75 + 0.25 * sin(TAU * 6.0 * t))
	return _wav(s)


func _wind(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_n() - lp) * 0.02
		lp2 += (lp - lp2) * 0.05
		s[i] = lp2 * (0.6 + 0.4 * sin(TAU * t / dur))
	return _wav(s)


func _crackle(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var pop := 0.0
	for i in n:
		lp += (_n() - lp) * 0.04
		if rng.randf() < 0.0009:
			pop = 1.0
		pop *= 0.985
		s[i] = lp * 0.5 + _n() * pop * 0.6
	return _wav(s)
