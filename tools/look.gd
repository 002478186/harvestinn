## Before/after pictures of the rendering effects, always from the same spot and hour.
##   tools/look.sh <out.png> <view> [on=1,2,3]      (on= turns every effect off, leave it out for all on)
extends SceneTree

## view -> [position, hour, camera distance (0 = default), interior]
const VIEWS := {
	"square": [Vector3(1.5, 0, -1.5), 16.5, 0.0, ""],
	"fields": [Vector3(-3, 0, 9), 10.0, 0.0, ""],
	"pond": [Vector3(-19, 0, 9.5), 16.5, 0.0, ""],
	"rocks": [Vector3(-9, 0, 4.5), 16.5, 9.0, ""],
	"trees": [Vector3(-14, 0, 15), 17.0, 0.0, ""],
	"night": [Vector3(1.5, 0, -1.5), 21.5, 0.0, ""],
	"inn": [Vector3(0.4, 0, 2.4), 12.5, 0.0, "inn"],
}

func _initialize() -> void:
	await process_frame
	seed(1)
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2: a[kv[0]] = kv[1]
	var v: Array = VIEWS[a["view"]]
	var game: Node = root.get_node("Game")
	var now: float = game.now()
	var m = load("res://scripts/main.gd").demo_farm(now)
	m.s["daily"] = {"last": m.get_script().local_day(now), "streak": 1}
	m.s["stats"]["harvests"] = 400
	game.set_model(m)
	game.welcome = {}
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.hud.visible = false
	main.world.day.forced = float(a.get("hour", str(v[1])))
	var at: Vector3 = v[0]
	if v[3] != "":
		main.world.interiors.enter(v[3], Vector3.ZERO)
		at += main.world.interiors.ORIGIN
	main.player.global_position = at
	main.rig.global_position = at
	if v[2] > 0.0: main.rig.dist = v[2]
	for i in 150: await process_frame
	if a.has("perf"):   # average frame time with the 3D view at phone resolution (twice the window), vsync off
		root.scaling_3d_scale = float(a.get("scale", "2"))
		for i in 60: await process_frame
		var t := Time.get_ticks_usec()
		for i in 400: await process_frame
		var ms := (Time.get_ticks_usec() - t) / 400000.0
		print("PERF %s on=%s %.2f ms = %d fps, draws %d" % [a["view"], a.get("on", "all"), ms, 1000.0 / ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		root.scaling_3d_scale = 1.0
	if a.has("burst"):  # consecutive frames while walking slowly: shows flicker and crawling edges
		for i in 6:
			main.player.global_position.x += 0.02 * float(a["burst"])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s.%d.png" % [a["out"], i])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a["out"])
	quit()
