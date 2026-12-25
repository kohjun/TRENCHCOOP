extends "res://tests/UIFlow.gd"

## Use the game's audio mixer and the story UI with an isolated profile.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"),"use --profile-test")
	GameProfile.temporary = true
	GameProfile.set_option("dialogue",0)
	GameProfile.set_option("reduce_motion",false)
	SoundFX.muted = false
	SoundFX.set_gain("master",1.)
	SoundFX.set_gain("music",.8)
	SoundFX.set_gain("effects",.9)
	await wait(.3)
	NetworkManager.start_solo(0)
	main._begin_match_with_seed(84736)
	var story = main.hud.story
	var voice = SoundFX.blip
	if OS.get_cmdline_user_args().has("--demo"):
		# Three opening lines and a greeting from the final scene.
		story._start(story.OPENINGS[0] + [story.ENDINGS[3][0]],true,false)
		for who in 4:
			await wait(.55)
			check(story._voice==story.SPEAKERS[who] and story._line.visible_ratio>0. and story._line.visible_ratio<1.,"reveal in progress")
			while story._line.visible_characters < story._line.text.length():
				await get_tree().process_frame
			await wait(.72)
			press(KEY_SPACE)
		await wait(.35)
		finish()
		return
	await shot("typewriter")
	check(story._line.visible_ratio>0. and story._line.visible_ratio<1.,"partial reveal")
	check(voice._letters>0 and SoundFX._speaking and SoundFX._duck_db < -4.,"letters and speech mix")
	check(story._line.text==tr(story.OPENINGS[0][0][1]),"typing translated string")
	var cursor: int = story._line.visible_characters
	press(KEY_ESCAPE)
	await wait(.22)
	check(not voice.playing and not SoundFX._dialogue and not story._active and story._line.visible_characters==cursor,"pause freezes cursor and voice")
	press(KEY_ESCAPE)
	await wait(.2)
	check(story._line.visible_characters>cursor,"resume")
	var progress: float = story._line.visible_ratio
	GameProfile.set_language("ko" if GameProfile.language=="en" else "en",false)
	await wait(.08)
	check(story._line.text==tr(story.OPENINGS[0][0][1]) and absf(story._line.visible_ratio-progress)<.2,"language change keeps progress")
	await shot("translated")
	check(story._next.text.begins_with("Space"),"dialogue key prompt")
	press(KEY_T)
	check(story._index==0,"old T shortcut is inactive")
	edge(KEY_SPACE,true)
	check(story._index==1 and voice._letters==0 and not voice.playing,"advance cuts voice, no replay")
	await wait(.2)
	check(story._index==1 and rig.height_stance=="mid","holding skip does not reach high")
	edge(KEY_SPACE,false)
	press(KEY_SPACE)
	edge(KEY_SPACE,true)
	await wait(.2)
	check(not story._active and rig.height_stance=="mid","last skip consumed until release")
	edge(KEY_SPACE,false)
	edge(KEY_SPACE,true)
	await wait(.2)
	check(rig.height_stance=="high","fresh Space still reaches the top shelf")
	edge(KEY_SPACE,false)
	# Test all generated buffers, including silence at both ends of each one.
	for speaker in story.SPEAKERS:
		for sample: AudioStreamWAV in voice._bank[speaker]:
			var pcm := sample.data
			check(is_equal_approx(sample.get_length(),.04) and pcm.size()==1920,"40 ms PCM")
			check(pcm.decode_s16(0)==0 and pcm.decode_s16(1918)==0,"envelope")
			var peak := 0
			for i in 960:
				peak = maxi(peak,absi(pcm.decode_s16(i*2)))
			check(peak>8000 and peak<32000,"audible unclipped buffer")
	await wait(.12)
	for mark in " \t\n\r.,!?~…—:;“”‘’()。？！　、♥🐤":
		check(not voice.reveal("누리",mark,true),"non-letter "+mark)
	check(voice._letters==0 and not voice.playing,"marks do not advance cadence")
	var pitches := {}
	for speaker in story.SPEAKERS:
		voice.reset_line()
		for letter in ["A","가","2","é"]:
			check(voice.reveal(speaker,letter,true),"voiced character "+letter)
			check(voice.stream in voice._bank[speaker] and voice.playing and voice.max_polyphony==1,"own voice")
			check(voice.pitch_scale>=.9299 and voice.pitch_scale<=1.0701,"pitch range")
			pitches[voice.pitch_scale]=true
			check(not voice.reveal(speaker,"b",true) and not voice.reveal(speaker,"c",true),"spacing and cooldown")
			check(not voice.reveal(speaker,"d",true) and not voice.reveal(speaker,"e",true),"three-character interval")
			await wait(.072)
	check(pitches.size()>8,"varied intonation")
	for key in ["effects","master","mute"]:
		story.begin(0,17)
		await wait(.21)
		if key=="mute":
			SoundFX.toggle_mute()
		else:
			SoundFX.set_gain(key,0.)
		var last: int = voice._next_usec
		await wait(.32)
		check(not voice.playing and voice._next_usec==last and voice._letters>0,"silent typing "+key)
		if key=="mute":
			SoundFX.toggle_mute()
		else:
			SoundFX.set_gain(key,.9)
		await wait(.25)
		check(voice._next_usec>last,"resumed sound "+key)
	GameProfile.set_option("dialogue",1)
	await wait(.18)
	check(story._subtitle.visible and not voice.playing and not SoundFX._speaking,"instant subtitle")
	GameProfile.set_option("dialogue",2)
	await wait(.1)
	check(not story._active and not voice.playing and not SoundFX._dialogue,"disabled")
	GameProfile.set_option("dialogue",0)
	GameProfile.set_option("reduce_motion",true)
	story.finish(3,true,false)
	await wait(.3)
	check(story._line.visible_ratio==1. and not voice.playing and not SoundFX._speaking,"instant text on reduced motion")
	story.clear()
	await wait(.55)
	check(is_zero_approx(SoundFX._duck_db),"release music")
	finish()
