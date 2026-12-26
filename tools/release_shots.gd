## Gameplay screenshots for the README and release pages, staged on the demo farm.
##   godot --path . --resolution 720x1280 --script res://tools/release_shots.gd -- --out=<dir> --view=<name>
## Run with a temporary HOME so your own save is never touched. Names: title harvest inn fields market night
extends SceneTree

var main: Node
var out := ""

func _arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key): return a.substr(key.length() + 3)
	return ""

func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func _initialize() -> void:
	await process_frame
	var name := _arg("view")
	var game: Node = root.get_node("Game")
	var now: float = game.now()
	var m = load("res://scripts/main.gd").demo_farm(now)
	m.s["coins"] = 4250
	m.s["daily"] = {"last": m.get_script().local_day(now), "streak": 1}
	m.s["stats"]["harvests"] = 400   # past the first achievements: no pop-ups mid-shot
	game.set_model(m)
	game.welcome = {}
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.world.day.forced = {"inn": 12.5, "night": 20.0, "fields": 10.0}.get(name, 11.0)
	await _wait(0.5)
	match name:
		"title":
			var t: Control = load("res://scripts/ui/title.gd").new()
			t.theme = main.hud.root.theme
			main.hud.visible = false
			var layer := CanvasLayer.new()
			root.add_child(layer)
			layer.add_child(t)
			await _wait(1.6)
		"harvest":
			for i in 18: m.s["plots"][i] = {"crop": ["wheat", "carrot", "tomato"][i / 6], "planted_at": 0.0, "ready_at": 1.0}
			m.s["inv"].clear()
			_put(main.world.plot_pos(4) + Vector3(0, 0, 2.6))
			await _wait(2.0)
			for i in 12: main.world.toggle_select(i)
			await _wait(0.4)
			main.harvest_selected()
			await _wait(1.0)
		"inn":
			var g: Array = m.inn()["guests"]
			g[0]["kind"] = "hurry"
			g[0]["leaves_at"] = now + 190.0
			if g.size() > 1: g[1]["kind"] = "feast"
			for x in g: m.add_items(x["order"], true)
			main.world.interiors.enter("inn", Vector3.ZERO)
			_put(main.world.interiors.ORIGIN + Vector3(0.4, 0, 2.4))
			await _wait(2.0)
		"fields":
			_put(main.world.plot_pos(8) + Vector3(-3.0, 0, 0))
			main.rig.dist = 21.0
			await _wait(2.5)
		"market":
			_put(main.world.MARKET[2] + Vector3(3.0, 0, 6.5))
			await _wait(2.5)
		"night":
			_put(Vector3(1.5, 0, -2.5))
			await _wait(2.5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_arg("out"), name])
	quit()

func _put(at: Vector3) -> void:
	main.player.global_position = Vector3(at.x, 0, at.z)
	main.rig.global_position = main.player.global_position
