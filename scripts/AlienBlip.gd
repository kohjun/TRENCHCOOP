extends AudioStreamPlayer

## Local, monophonic alien syllables. Speaker keys are untranslated story IDs.
const RATE := 24000
const FRAMES := 960 # 40 ms of mono PCM
const COOLDOWN_USEC := 46000
const DETUNE := .07
# Fundamental in Hz, second and third harmonics, upward or downward inflection.
const VOICES := {
	"누리": [520., .19, .10, .08],
	"모아": [320., .32, .07, -.07],
	"두리": [180., .44, .26, .05],
	"마왕님": [136., .62, .39, -.11],
}

var _letter := RegEx.create_from_string(r"^[\p{L}\p{N}]$")
var _rng := RandomNumberGenerator.new()
var _bank := {}
var _next_usec := 0
var _letters := 0


func _ready() -> void:
	max_polyphony = 1
	_rng.randomize()
	for speaker in VOICES:
		_bank[speaker] = [_render(VOICES[speaker],false), _render(VOICES[speaker],true)]


static func _render(voice: Array, bright: bool) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(FRAMES*2)
	var phase := 0.
	var bend: float = voice[3]
	var second: float = voice[1] * (.65 if bright else 1.)
	var third: float = voice[2] + (.19 if bright else 0.)
	for i in FRAMES:
		var t := float(i)/(FRAMES-1)
		# Smooth 3 ms attack and 12 ms release. Both endpoints are silent.
		var env := smoothstep(0.,.075,t) * (1.-smoothstep(.7,1.,t))
		var wave := sin(phase) + second*sin(phase*2.) + third*sin(phase*3.)
		pcm.encode_s16(2*i,roundi(15500.*env*wave))
		phase += TAU * float(voice[0]) * (1. + bend*(t-.5)) / RATE
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.stereo = false
	sound.data = pcm
	return sound


func reset_line() -> void:
	stop()
	_letters = 0


func reveal(speaker: String, character: String, audible: bool) -> bool:
	# A positive Unicode allowlist excludes spaces, punctuation, emoji and marks.
	if not _letter.search(character):
		return false
	_letters += 1
	# Alternate two- and three-character syllables without counting punctuation.
	if not audible or _letters % 5 not in [1,3]:
		return false
	var now := Time.get_ticks_usec()
	if now < _next_usec:
		return false
	_next_usec = now + COOLDOWN_USEC
	stop()
	stream = _bank.get(speaker,_bank["모아"])[_rng.randi_range(0,1)]
	pitch_scale = _rng.randf_range(1.-DETUNE,1.+DETUNE)
	play()
	return true
