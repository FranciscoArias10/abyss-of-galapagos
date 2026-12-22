class_name Audio
extends Node
## Music + sound effects. Sounds are synthesised by tools/gen_audio.py into
## assets/audio. Two buses: Music and SFX (SFX gets an underwater low-pass and
## a touch of reverb). Music crossfades between the menu theme and the deep
## ambience, and a danger layer fades in while a Vent Wraith hunts you.

static var instance: Audio
static var _muffled := 0.0
static var _echo := 0.0

const DIR := "res://assets/audio/"
const VARIANTS := {"swim": 3, "bubbles": 2, "step": 4}

var _streams := {}
var _music: Array[AudioStreamPlayer] = []   # two decks for crossfades
var _deck := 0
var _current := ""
var _danger_player: AudioStreamPlayer
var _danger := 0.0
var _duck := 0.0
var _pool: Array[AudioStreamPlayer] = []
var _fades := {}   # player -> [from_db, to_db, t, dur, stop_at_end]


func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		_music.append(p)
	_danger_player = AudioStreamPlayer.new()
	_danger_player.bus = "Music"
	_danger_player.volume_db = -80.0
	add_child(_danger_player)
	for i in 12:
		var s := AudioStreamPlayer.new()
		s.bus = "SFX"
		add_child(s)
		_pool.append(s)
	apply_volumes()


## Stops all sound and quits once the audio thread has released the
## playbacks (quitting while sounds play leaks them at exit).
static func quit_game(tree: SceneTree) -> void:
	if instance:
		instance._exit_tree()
	for i in 3:
		await tree.process_frame
	tree.quit()


func _exit_tree() -> void:
	# stop everything so no playback outlives the players on quit / reload
	for p in _music + _pool + [_danger_player]:
		p.stop()
		p.stream = null
	_streams.clear()
	if instance == self:
		instance = null


static func _setup_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Music")
		AudioServer.set_bus_send(i, "Master")
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
		AudioServer.set_bus_effect_enabled(i, 0, false)
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "SFX")
		AudioServer.set_bus_send(i, "Master")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 4200.0
		AudioServer.add_bus_effect(i, lp)
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.55
		rv.damping = 0.6
		rv.wet = 0.18
		rv.dry = 0.95
		AudioServer.add_bus_effect(i, rv)


## The hearing going: 0 as usual .. 1 everything a far-off murmur (out of air, dying).
static func muffle(k: float) -> void:
	if is_equal_approx(k, _muffled):
		return
	_muffled = k
	for b in [["SFX", 4200.0], ["Music", 16000.0]]:
		var i := AudioServer.get_bus_index(b[0])
		if i >= 0:
			(AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter).cutoff_hz = float(b[1]) * pow(380.0 / float(b[1]), k)
			AudioServer.set_bus_effect_enabled(i, 0, k > 0.0 or b[0] == "SFX")


## The echo of a cave round the diver: 0 open water .. 1 deep inside.
static func cave(k: float) -> void:
	if absf(k - _echo) < 0.02 and not (is_zero_approx(k) and _echo > 0.0):
		return
	_echo = k
	var i := AudioServer.get_bus_index("SFX")
	if i >= 0 and AudioServer.get_bus_effect_count(i) > 1:
		var rv := AudioServer.get_bus_effect(i, 1) as AudioEffectReverb
		rv.wet = lerpf(0.18, 0.5, k)
		rv.room_size = lerpf(0.55, 0.86, k)


static func apply_volumes() -> void:
	for b in [["Music", Settings.music_volume], ["SFX", Settings.sfx_volume]]:
		var idx := AudioServer.get_bus_index(b[0])
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(float(b[1]), 0.0001)))
			AudioServer.set_bus_mute(idx, float(b[1]) <= 0.001)


func _stream(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var path := DIR + id + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if s is AudioStreamWAV and id.begins_with("music_"):
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate))
	_streams[id] = s
	return s


## One-shot UI / player sound. Name without variant suffix picks a random one.
static func play(id: String, db := 0.0, pitch_var := 0.06) -> void:
	if instance:
		instance._play(id, db, pitch_var)


func _play(id: String, db: float, pitch_var: float) -> void:
	if VARIANTS.has(id):
		id = "%s_%d" % [id, randi() % int(VARIANTS[id])]
	var s := _stream(id)
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for c in _pool:
		if not c.playing:
			p = c
			break
	if p == null:
		p = _pool[0]
	p.stream = s
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## Positional sound in the world (creatures), freed when done.
static func play_at(id: String, pos: Vector3, db := 0.0, max_dist := 90.0, pitch_var := 0.05) -> void:
	if instance == null or Game.instance == null:
		return
	var s := instance._stream(id)
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = db
	p.unit_size = 14.0
	p.max_distance = max_dist
	p.attenuation_filter_cutoff_hz = 2500.0
	p.attenuation_filter_db = -18.0
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	Game.instance.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.tree_exiting.connect(func(): p.stop())
	p.play()


## Crossfades the main music to another track ("" = silence).
static func music(id: String, fade := 2.5) -> void:
	if instance:
		instance._set_music(id, fade)


func _set_music(id: String, fade: float) -> void:
	if id == _current:
		return
	_current = id
	var old := _music[_deck]
	_fade(old, -80.0, fade, true)
	if id == "":
		return
	_deck = 1 - _deck
	var p := _music[_deck]
	p.stream = _stream(id)
	p.volume_db = -40.0
	p.play()
	_fade(p, _music_db(), fade, false)


func _music_db() -> float:
	return -4.0 - _duck * 8.0 - _danger * 7.0 * float(_current == "music_ambient")


func _fade(p: AudioStreamPlayer, to_db: float, dur: float, stop: bool) -> void:
	_fades[p] = [p.volume_db, to_db, 0.0, maxf(dur, 0.01), stop]


## Lower the music while the game is paused.
static func set_duck(on: bool) -> void:
	if instance:
		instance._duck = 1.0 if on else 0.0


func _process(delta: float) -> void:
	for p in _fades.keys():
		var f: Array = _fades[p]
		f[2] += delta
		var u := clampf(f[2] / f[3], 0.0, 1.0)
		p.volume_db = lerpf(f[0], f[1], u * u * (3.0 - 2.0 * u))
		if u >= 1.0:
			if f[4]:
				p.stop()
			_fades.erase(p)
	# danger layer follows the hunting wraiths
	var target := 0.0
	var g := Game.instance
	if g and g.player and _current == "music_ambient" and not get_tree().paused:
		for w in g.wraiths:
			var d := w.global_position.distance_to(g.player.global_position)
			if w.state == VentWraith.State.ATTACK and d < 90.0:
				target = 1.0
			elif w.state == VentWraith.State.STALK and d < 75.0:
				target = maxf(target, 0.75)
			elif w.state == VentWraith.State.RAM_BASE:
				target = maxf(target, 0.9)
		if g.player.dead:
			target = 0.0
	_danger = lerpf(_danger, target, 1.0 - exp(-(1.2 if target > _danger else 0.35) * delta))
	if _danger > 0.01:
		if not _danger_player.playing:
			_danger_player.stream = _stream("music_danger")
			_danger_player.play()
		_danger_player.volume_db = linear_to_db(maxf(_danger, 0.0001)) - 2.0 - _duck * 8.0
	elif _danger_player.playing:
		_danger_player.stop()
	# keep the main deck at its level (ducking / danger) when not fading
	var main := _music[_deck]
	if main.playing and not _fades.has(main):
		main.volume_db = lerpf(main.volume_db, _music_db(), 1.0 - exp(-3.0 * delta))
