extends TestCase

func test_mixer_buses_and_seamless_loops() -> bool:
	for bus in ["Music", "Ambience", "SFX", "UI"]:
		truthy(AudioServer.get_bus_index(bus) >= 0, bus + " bus exists")
	var sfx: Node = tree.root.get_node("Sfx")
	for track in ["music_day", "music_night"]:   # real CC0 recordings (MP3/OGG), looped by flag
		var st = sfx.loop_stream(track)
		truthy(st is AudioStreamMP3 or st is AudioStreamOggVorbis, track + " is a real recording")
		truthy(st != null and st.loop, track + " loops without a restart gap")
		truthy(st != null and st.get_length() > 120.0, track + " is a full track, not a short synth loop")
	var amb: AudioStreamWAV = sfx.loop_stream("ambience")
	eq(amb.loop_mode, AudioStreamWAV.LOOP_FORWARD, "WAV ambience still loops by sample range")
	for name in ["music_day", "birds", "water", "chatter", "crickets", "sell", "feed", "serve", "pop", "achieve", "cluck", "moo", "baa", "bleat"]:
		truthy(sfx._stream(name) != null, name + " exists")
	return true

func test_ducking_and_night_are_idempotent() -> bool:
	var sfx: Node = tree.root.get_node("Sfx")
	sfx.duck(true)
	sfx.duck(true)
	truthy(sfx._ducked, "ducked")
	sfx.duck(false)
	sfx.set_night(true)
	truthy(sfx._night_on, "night music on")
	sfx.set_night(false)
	return true
