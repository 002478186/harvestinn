## Controls and feedback that only exist in the running game.
extends TestCase

const Player := preload("res://scripts/world/player.gd")

func _main() -> Node:
	var game: Node = tree.root.get_node("Game")
	game.set_model(load("res://scripts/main.gd").demo_farm(game.now()))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	return main

func test_stick_speed_has_no_jumps() -> bool:
	var last := 0.0
	for k in 101:
		var v := Player.speed_for(k / 100.0)
		truthy(v >= last and v - last < 0.15, "smooth at %d%%" % k)
		last = v
	eq(last, Player.RUN, "full tilt runs")
	return true

func test_walking_cuts_an_action_short() -> bool:
	var main := _main()
	await tree.process_frame
	main.player.do_action("PickUp", main.player.global_position + Vector3(0, 0, -1))
	truthy(main.player.body.busy(), "acting")
	main.player.set_physics_process(false)
	main.player.frozen = false   # a welcome popup may be open
	main.player.stick = Vector2(1, 0)
	main.player._physics_process(0.05)
	truthy(main.player.body.busy(), "the pose shows for a moment")
	main.player._physics_process(0.1)
	truthy(not main.player.body.busy() and main.player.velocity.length() > 6.0, "then straight into a run")
	main.queue_free()
	await tree.process_frame
	return true

func test_reversing_the_stick_is_instant() -> bool:
	var j: Control = preload("res://scripts/ui/joystick.gd").new()
	tree.root.add_child(j)
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.position = Vector2(300, 300)
	j._gui_input(t)
	var d := InputEventScreenDrag.new()
	d.position = Vector2(800, 300)   # far past the edge
	j._gui_input(d)
	eq(j.value.x, 1.0, "full right")
	d.position = Vector2(800 - 150, 300)
	j._gui_input(d)
	truthy(j.value.x < -0.3, "150 px back already walks left (got %.2f)" % j.value.x)
	j.queue_free()
	return true

func test_action_stays_for_a_moment_after_stepping_away() -> bool:
	var main := _main()
	await tree.process_frame
	var w: Node3D = main.world
	w.set_process(false)
	main.player.global_position = w.plot_pos(0)
	w._process(0.01)
	truthy(w._current.has("plot"), "on a plot")
	main.player.global_position = Vector3(500, 0, 500)
	w._process(0.1)
	truthy(w._current.has("plot"), "0.1 s later the button still works")
	w._process(0.15)
	w._process(0.01)
	truthy(not w._current.has("plot"), "then it goes")
	w.act()   # nothing in reach: does nothing
	main.queue_free()
	await tree.process_frame
	return true

func test_press_just_before_arriving_counts() -> bool:
	var main := _main()
	await tree.process_frame
	var w: Node3D = main.world
	w.set_process(false)
	main.player.global_position = Vector3(500, 0, 500)
	w._process(0.3)
	var hits := [0]
	w._interact.append({"label": "Test", "pos": Vector3(400, 0, 400), "radius": 2.0, "act": func(): hits[0] += 1, "icon": ""})
	w.act()
	main.player.global_position = Vector3(400, 0, 400)
	w._process(0.05)
	eq(hits[0], 1, "pressed 0.05 s early: still happens, once")
	main.player.global_position = Vector3(500, 0, 500)
	w._process(0.3)
	w._process(0.01)
	w.act()
	w._process(0.2)
	main.player.global_position = Vector3(400, 0, 400)
	w._process(0.01)
	eq(hits[0], 1, "too early: forgotten")
	main.queue_free()
	await tree.process_frame
	return true

func test_body_leans_and_settles() -> bool:
	var main := _main()
	await tree.process_frame
	var p: Node = main.player
	p.set_physics_process(false)
	for k in 30: p._weight(Vector3(0, 0, -1), Player.RUN, 1.0 / 60.0)
	truthy(p.body.rotation.x < -0.1, "leans into the run")
	for k in 120: p._weight(Vector3.ZERO, 0.0, 1.0 / 60.0)
	truthy(absf(p.body.rotation.x) < 0.01 and absf(p.body.scale.y - 0.8) < 0.005, "stands straight again")
	for k in 60: p._weight(Vector3(0, 0, -1), Player.RUN * (k % 2), 0.5)   # awful frame rate
	truthy(absf(p.body.scale.y - 0.8) < 0.13, "never explodes on slow frames")
	main.queue_free()
	await tree.process_frame
	return true

func test_title_waits_then_starts_once() -> bool:
	var t: Control = preload("res://scripts/ui/title.gd").new()
	var starts := [0]
	t.started.connect(func(): starts[0] += 1)
	tree.root.add_child(t)
	t.start()
	t.start()
	eq(starts[0], 1, "a double tap starts once")
	t.queue_free()
	await tree.process_frame
	return true

func test_hit_stop_always_ends() -> bool:
	var main := _main()
	await tree.process_frame
	main.rig.hit_stop(0.03)
	main.rig.hit_stop(0.06)
	truthy(Engine.time_scale < 1.0, "frozen")
	await tree.create_timer(0.15, true, false, true).timeout
	eq(Engine.time_scale, 1.0, "back to normal")
	main.rig.hit_stop(5.0)
	main.queue_free()
	await tree.process_frame
	await tree.process_frame
	eq(Engine.time_scale, 1.0, "leaving the scene restores time too")
	return true

func test_hurried_guest_walks_out_of_the_inn() -> bool:
	var main := _main()
	await tree.process_frame
	var game: Node = tree.root.get_node("Game")
	var guests: Array = game.model.inn()["guests"]
	truthy(not guests.is_empty(), "someone is seated")
	guests[0]["kind"] = "hurry"
	guests[0]["leaves_at"] = game.now() + 100.0
	var gid: String = guests[0]["char"]
	main.world.interiors.enter("inn", Vector3.ZERO)
	await tree.process_frame
	truthy(main.world.interiors._guests.has(gid), "at the table")
	var who: Node = main.world.interiors._guests[gid]
	game.model.tick_inn(game.now() + 101.0)
	await tree.process_frame
	await tree.process_frame
	truthy(not main.world.interiors._guests.has(gid) and is_instance_valid(who) and who.walking(), "gets up and walks out")
	main.serve_inside(gid)   # pressing Serve too late does nothing
	main.queue_free()
	await tree.process_frame
	return true
