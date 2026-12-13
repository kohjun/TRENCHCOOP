extends "res://tests/PracticeFlow.gd"

func run() -> void:
	film = true
	GameProfile.temporary = true
	SoundFX.muted = false
	SoundFX.set_gain("master",1.)
	SoundFX.set_gain("music",.63)
	SoundFX.set_gain("effects",.78)
	await super.run()
