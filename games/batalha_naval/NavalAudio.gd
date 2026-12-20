extends Node

## Sons curtos, sintetizados uma vez por efeito, com vozes ligadas à cena.
## Um gerador local evita mudar a sequência aleatória da frota ou da IA.
enum Cue { PLACE, SONAR, CANNON, WATER, HIT, SINK }
const LENGTHS := [0.19, 0.56, 0.27, 0.44, 0.48, 0.92]
const RATE := 22050
static var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _render := Thread.new()


func _ready() -> void:
	for i in 4:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	set_process(false)
	if AudioManager.sound_enabled and _sounds.size() < LENGTHS.size():
		set_process(_render.start(_build_bank) == OK)


## Prepara o áudio enquanto o jogador organiza a frota. A thread nunca
## acessa nós nem o cache, que continua exclusivo da linha principal.
static func _build_bank() -> Dictionary:
	var bank := {}
	for cue in Cue.values():
		bank[cue] = _synthesize(cue)
	return bank


func _process(_delta: float) -> void:
	if not _render.is_alive():
		_collect()
		set_process(false)


func _exit_tree() -> void:
	_collect()


func _collect() -> void:
	if _render.is_started():
		_sounds.merge(_render.wait_to_finish())


func play(cue: Cue, incoming := false) -> void:
	if not AudioManager.sound_enabled:
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = sound(cue)
	voice.volume_db = -5.0 if incoming else -3.0
	voice.pitch_scale = 0.84 if incoming else 1.0
	voice.play()


func stop() -> void:
	for voice in _voices:
		voice.stop()


static func sound(cue: Cue) -> AudioStreamWAV:
	if not _sounds.has(cue):
		_sounds[cue] = _synthesize(cue)
	return _sounds[cue]


static func _synthesize(cue: Cue) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1887 + cue
	var length: float = LENGTHS[cue]
	var samples := int(length * RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var low := 0.0
	var mid := 0.0
	for i in samples:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.085
		mid += (noise - mid) * 0.57
		var value := 0.0
		match cue:
			Cue.PLACE:
				value = (sin(TAU * 184.0 * t) * 0.45 + 0.62 * mid) * exp(-36.0 * t)
				value += 0.13 * sin(TAU * 1140.0 * t) * exp(-32.0 * t)
				value += 0.09 * sin(TAU * 1716.0 * t) * exp(-24.0 * t)
			Cue.SONAR:
				value = _ping(t, 820.0) + 0.55 * _ping(t - 0.17, 1230.0)
			Cue.CANNON:
				value = (low * 1.25 + 0.38 * mid) * exp(-19.0 * t)
				value += 0.46 * sin(TAU * (150.0 - 245.0 * t) * t) * exp(-13.0 * t)
			Cue.WATER:
				# Onda curta de ruído filtrado, seguida por bolhas ascendentes.
				var wash := 0.86 + 0.16 * sin(93.0 * t) + 0.14 * sin(212.0 * t)
				value = (mid - low) * wash * exp(-7.4 * t) * minf(1.0, t * 29.0)
				value += 0.19 * _bubble(t, 248.0) + 0.11 * _bubble(t - 0.049, 490.0)
				value += 0.08 * _bubble(t - 0.127, 810.0) + 0.05 * _bubble(t - 0.23, 565.0)
			Cue.HIT, Cue.SINK:
				# Ataque metálico, corpo grave e segunda ruptura ao afundar.
				value = (0.42 * mid + 1.65 * low) * exp(-8.0 * t)
				value += sin(TAU * (114.0 - 89.0 * t) * t) * 0.46 * exp(-7.8 * t)
				value += (sin(1550.0 * TAU * t) + sin(971.0 * TAU * t)) * 0.13 * exp(-19.0 * t)
				if cue == Cue.SINK and t > 0.17:
					var u := t - 0.17
					value += (2.0 * low + 0.43 * sin(TAU * 78.0 * u)) * exp(-5.2 * u)
					value += _bubble(u - 0.21, 200.0) * 0.21
		var fade := clampf(minf(t / 0.003, (length - t) / 0.032), 0, 1)
		data.encode_s16(i * 2, int(30000 * tanh(value) * fade))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


static func _bubble(t: float, hz: float) -> float:
	return 0.0 if t < 0 else sin(TAU * hz * t * (1.0 + t * 3.0)) * exp(-28.0 * t)


static func _ping(t: float, hz: float) -> float:
	if t < 0.0:
		return 0.0
	return 0.28 * sin(TAU * t * hz) * exp(-10.0 * t) * minf(t * 100.0, 1.0)
