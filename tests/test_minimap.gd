extends TestCase

const MID := Vector2(100, 100)

# With the camera at yaw 0 the view looks toward -z, so -z must be "up" on the map.
func test_map_up_is_screen_up() -> bool:
	var me := Vector3(5, 0, 5)
	var ahead := Minimap.project(me + Vector3(0, 0, -10), me, 0.0, 2.0, MID)
	eq(ahead, MID + Vector2(0, -20), "ahead of the camera is up")
	var right := Minimap.project(me + Vector3(10, 0, 0), me, 0.0, 2.0, MID)
	eq(right, MID + Vector2(20, 0), "screen-right is map-right")
	eq(Minimap.project(me, me, 0.0, 2.0, MID), MID, "the farmer sits in the middle")
	return true

# Orbit the camera a quarter turn: whatever is now in front of the camera must still be "up".
func test_map_turns_with_the_camera() -> bool:
	var yaw := PI / 2.0
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, yaw)   # camera_rig: view direction at this yaw
	var p := Minimap.project(forward * 10.0, Vector3.ZERO, yaw, 1.0, MID)
	truthy(p.distance_to(MID + Vector2(0, -10)) < 0.01, "camera-forward stays up after orbiting (got %s)" % str(p))
	return true

func test_off_map_targets_pin_to_the_edge() -> bool:
	var half := 90.0
	eq(Minimap.pin(MID + Vector2(30, -40), MID, half), MID + Vector2(30, -40), "on the map: unchanged")
	var far := Minimap.pin(MID + Vector2(0, -400), MID, half)
	eq(far, MID + Vector2(0, -90), "far ahead: pinned to the top edge")
	var diag := Minimap.pin(MID + Vector2(300, 150), MID, half)
	truthy(is_equal_approx(maxf(absf(diag.x - MID.x), absf(diag.y - MID.y)), half), "diagonal: on the edge")
	truthy(is_equal_approx((diag - MID).angle(), Vector2(300, 150).angle()), "keeps the direction")
	return true

func test_minimap_runs_in_the_game() -> bool:
	var game: Node = tree.root.get_node("Game")
	game.set_model(load("res://scripts/main.gd").demo_farm(game.now()))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	main.hud.close_sheet()
	truthy(main.minimap != null and main.minimap.is_inside_tree(), "the minimap is on screen")
	eq(main.minimap.size, Vector2(Minimap.SIZE, Minimap.SIZE), "fixed square size")
	main.minimap.visible = true          # the demo opens a popup, which (rightly) hides the map
	main.minimap._process(0.016)
	truthy(main.minimap.label.text != "", "the next-step line has text")
	main.minimap.zoom = 0
	main.minimap._gui_input(_tap())
	eq(main.minimap.zoom, 1, "a tap zooms out to the valley")
	main.minimap._gui_input(_tap())
	eq(main.minimap.zoom, 0, "and back")
	main.queue_free()
	await tree.process_frame
	return true

func _tap() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e
