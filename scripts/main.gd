## Root of the 3D game: world + player + camera + HUD. Turns world interactions into
## model calls (GameModel holds every rule) and plays the matching character animation.
extends Node

var world: Node3D
var player: CharacterBody3D
var rig: Node3D
var hud: CanvasLayer
var minimap: Minimap
var fade := ColorRect.new()
var seed := ""                 # last seed chosen: tapping empty plots re-plants it

func _ready() -> void:
	Toon.watch(get_tree())   # one art style for every mesh that enters the world
	if "--demo" in OS.get_cmdline_user_args():
		Game.set_model(demo_farm(Game.now()))
	world = preload("res://scripts/world/world.gd").new()
	world.main = self
	add_child(world)
	player = preload("res://scripts/world/player.gd").new()
	player.position = Vector3(0, 0, 1.5)
	world.add_child(player)
	world.player = player
	_dress_player()
	rig = preload("res://scripts/world/camera_rig.gd").new()
	rig.target = player
	world.add_child(rig)
	hud = preload("res://scripts/ui/hud.gd").new()
	hud.layer = 2
	add_child(hud)
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.root.add_child(fade)
	var tut := preload("res://scripts/ui/tutorial_card.gd").new()
	tut.hud = hud
	hud.root.add_child(tut)
	tut.offset_top = hud._safe_margins().x + 182   # below the goal ribbon
	world.action_changed.connect(hud.set_action)
	hud.joystick.rig = rig
	hud.joystick.tapped.connect(_on_tap)
	world.selection_changed.connect(func(sel: Array[int]):
		var ripe := sel.filter(func(i): return Game.model.s["plots"][i]["crop"] != "" and Game.model.plot_remaining(i, Game.now()) <= 0.0).size()
		hud.show_selection(sel.size(), ripe))
	hud.nav.connect(_on_nav)
	_build_minimap()
	hud.joystick.demo = not Game.model.tutorial_step().is_empty() and int(Game.model.s["parcels"]) == 0
	world.day.hour_changed.connect(_on_hour)
	Game.event.connect(_on_event)
	Net.cloud_conflict.connect(func(server): Screens.cloud_conflict(self, server))
	for a in OS.get_cmdline_user_args():   # dev: -- --at=x,z,yaw_degrees,dist puts player + camera there
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			player.global_position = Vector3(float(v[0]), 0, float(v[1]))
			rig.yaw = deg_to_rad(float(v[2])) if v.size() > 2 else 0.0
			if v.size() > 3: rig.dist = float(v[3])
			rig.global_position = player.global_position
	for a in OS.get_cmdline_user_args():   # dev: -- --inside=inn / mill / storehouse
		if a.begins_with("--inside="):
			world.interiors.enter(a.substr(9), Vector3(0, 0, -9))
	for a in OS.get_cmdline_user_args():   # dev: -- --select=0,1,2 selects plots (selection bar check)
		if a.begins_with("--select="):
			for i in a.substr(9).split(","): world.toggle_select.call_deferred(int(i))
	if "--levelup" in OS.get_cmdline_user_args():   # dev: level up after 1 s (popup check)
		get_tree().create_timer(1.0).timeout.connect(func(): Game.model.add_xp(GameModel.xp_to_next(int(Game.model.s["level"]))))
	if "--harvest" in OS.get_cmdline_user_args():   # dev: harvest plot 0 after 1 s (juice check)
		get_tree().create_timer(1.0).timeout.connect(func():
			for id in Game.model.s["inv"].keys(): if GameData.storage_kind(id) == "silo": Game.model.s["inv"].erase(id)
			Game.model.s["plots"][0]["ready_at"] = 0.0
			plot_action(0))
	if "--serve" in OS.get_cmdline_user_args():   # dev: serve the first inn guest after 1 s (eat/pay/leave)
		get_tree().create_timer(1.0).timeout.connect(func():
			Game.model.add_items(Game.model.inn()["guests"][0]["order"], true)
			serve_at_table(0))
	for a in OS.get_cmdline_user_args():   # dev aid for screenshots: -- --screen=shop / --screen=b:mill
		if a.begins_with("--screen="):
			var v := a.substr(9)
			if v.begins_with("b:"): Screens.open_building(self, v.substr(2))
			elif v == "seeds": Screens.seed_picker.call_deferred(self, 0)
			elif v.begins_with("j:"): Screens.journal.call_deferred(self, v.substr(2))
			elif v.begins_with("r:"): Screens.recipe_radial.call_deferred(self, v.substr(2), world.interiors.ORIGIN + Vector3(0, 1.2, -4.0))
			else: Screens.open(self, v)
	if "--fresh" in OS.get_cmdline_user_args():   # dev: a brand-new player who already made a farmer
		Game.set_model(GameModel.new_game(Game.now()))
		Game.model.s["avatar"]["model"] = "Rogue_Hooded"
		Game.welcome = {}
	for a in OS.get_cmdline_user_args():   # dev: -- --tut=3 jumps to a tutorial step (with the field bought)
		if a.begins_with("--tut="):
			if int(a.substr(6)) >= 2 and Game.model.s["plots"].is_empty(): Game.model.buy_parcel()
			Game.model.s["tutorial"] = int(a.substr(6))
			Game.model.event.emit("tutorial", {})
	var clean := "--clean" in OS.get_cmdline_user_args()   # dev: screenshots without popups
	if clean:
		Game.model.s["daily"] = {"last": GameModel.local_day(Game.now()), "streak": 1}
		Game.model.skip_tutorial()
		if str(Game.model.s["avatar"].get("model", "")) == "": Game.model.s["avatar"]["model"] = "Rogue_Hooded"
	# the title greets real launches; tests and dev flags go straight in (-- --title forces it)
	if "--title" in OS.get_cmdline_user_args() or DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().is_empty():
		title = preload("res://scripts/ui/title.gd").new()
		var layer := CanvasLayer.new()   # its own layer, so the HUD can stay hidden until play starts
		layer.layer = 5
		add_child(layer)
		title.theme = hud.root.theme
		layer.add_child(title)
		hud.visible = false
		title.started.connect(func():
			title = null
			hud.visible = true
			_greet(clean))
		title.tree_exited.connect(layer.queue_free)
	else: _greet(clean)

var title: Control = null

## What meets you after the title: make a farmer, the daily gift, or what happened while you were away.
func _greet(clean: bool) -> void:
	if "--creator" in OS.get_cmdline_user_args(): Screens.character_creator(self)   # dev: screenshot the creator
	elif str(Game.model.s["avatar"].get("model", "")) == "" and not "--demo" in OS.get_cmdline_user_args():
		Screens.character_creator(self)
	elif Game.model.tutorial_step().is_empty() and Game.model.daily_index(Game.now()) >= 0:
		Screens.daily(self)
	var w := Game.welcome if not clean else {}
	if float(w.get("away", 0.0)) > 3600.0 or ["crops", "jobs", "animals", "guests", "room_coins"].any(func(k): return int(w.get(k, 0)) > 0) and float(w.get("away", 0.0)) > 60.0:
		Screens.welcome_back(self, w)
	Game.welcome = {}

## The corner map, top right under the Barn / Shop / More buttons, with the "next" line below it.
func _build_minimap() -> void:
	var top: float = hud._safe_margins().x + 392.0
	minimap = Minimap.new(world, rig)
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -Minimap.SIZE - 12.0
	minimap.offset_right = -12.0
	minimap.offset_top = top
	minimap.offset_bottom = top + Minimap.SIZE
	hud.root.add_child(minimap)
	var l := minimap.label
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.offset_left = -Minimap.SIZE - 52.0
	l.offset_right = -4.0
	l.offset_top = top + Minimap.SIZE + 4.0
	l.offset_bottom = top + Minimap.SIZE + 64.0
	hud.root.add_child(l)

func _process(_dt: float) -> void:
	hud.clock.text = world.day.clock_text()
	player.stick = hud.joystick.value
	if hud.joystick.demo and Vector2(player.velocity.x, player.velocity.z).length() > 1.0:   # they've got it
		hud.joystick.demo = false
		hud.joystick.queue_redraw()
	_watch_clock()
	player.frozen = hud.sheet_open() or hud._popup_open or title != null
	hud.joystick.visible = not player.frozen
	minimap.visible = not player.frozen and world.interiors.kind == ""   # outdoors only
	minimap.label.visible = minimap.visible
	if hud.sel_bar: hud.sel_bar.visible = not player.frozen
	Sfx.set_night(world.day.is_night())
	if not hud.sheet_open() and world.interiors.kind == "" and rig.pitch > deg_to_rad(rig.PITCH_RANGE.y) + 0.01:
		rig.top_view()   # e.g. the creator closed with ✕: back to the top view
	var cam := get_viewport().get_camera_3d()
	if cam and world.beacon_at != Vector3.INF and not player.frozen:
		var at: Vector3 = world.beacon_at + Vector3(0, 2.5, 0)
		hud.point_to(cam.unproject_position(at), cam.is_position_behind(at))
	else: hud.point_to(Vector2(INF, INF), false)
	Sfx.duck(player.frozen)
	hud.action_btn.visible = hud.action_btn.visible and not player.frozen and hud.action_btn.text != ""
	hud.set_seed(seed if hud.action_btn.visible and world._current.has("plot") and Game.model.s["plots"][world._current["plot"]]["crop"] == "" else "")

func _dress_player() -> void:
	var a: Dictionary = Game.model.s["avatar"]
	var model := str(a.get("model", ""))
	player.setup({"body": model if model != "" else "Rogue_Hooded", "head": str(a.get("head", "")),
		"headwear": str(a.get("headwear", "default")), "tint": Color(str(a.get("tint", "#ffffff")))})

func _on_event(name: String, d: Dictionary) -> void:
	match name:
		"harvest":
			var frame := Engine.get_process_frames()   # several in one frame (a selection): ripple across the field
			_ripple = _ripple + 1 if frame == _ripple_frame else 0
			_ripple_frame = frame
			if _ripple == 0: _harvest_feedback(d)
			else: get_tree().create_timer(_ripple * 0.07).timeout.connect(_harvest_feedback.bind(d))
		"plot":
			if Game.model.s["plots"][int(d.get("index", 0))]["crop"] != "":
				world.dust(world.plot_pos(int(d.get("index", 0))))
				Sfx.buzz("light")
		"sold", "served", "collect": Sfx.buzz("medium")
		"building":
			rig.punch(0.35)
			rig.hit_stop(0.05)
			Sfx.buzz("heavy")
		"avatar", "reset": _dress_player()
		"achievement":
			Sfx.play("achieve")
			hud.toast(tr("Achievement: %s!") % tr(GameData.achievements()[d["id"]]["name"]))
		"tutorial":
			if Game.model.tutorial_step().is_empty() and not "--clean" in OS.get_cmdline_user_args():
				Screens.goal_intro(self)
				Screens.daily(self)
		"helped": hud.toast(tr("%s watered one of your crops!") % d["name"])
		"level_up":
			rig.punch(0.5)
			rig.hit_stop(0.08)
			hud.edge_flash(Color("#FFD54A"))
			Sfx.buzz("heavy")
			player.do_action("Cheer", player.global_position + Vector3(0, 0, -1))
			Screens.talk(self, Dialogue.for_level_up(d["level"], d["unlocks"]))

var _ripple := 0
var _ripple_frame := -1

## One harvest's sound, burst and bump. In a chain the note climbs and the count pops up.
func _harvest_feedback(d: Dictionary) -> void:
	var n := int(d["chain"])
	world.harvest_fx(d["index"], d["crop"])
	Sfx.play("harvest", 0.03, Sfx.scale_pitch(n - 1))
	rig.punch(0.12 if n > 1 else 0.22)   # a chain already shakes by adding up
	Sfx.buzz("medium")
	var at: Vector3 = world.plot_pos(d["index"]) + Vector3(0, 2.0, 0)
	if int(d["bonus"]) > 0:
		world.pop_text(tr("×%d\n+%d coins") % [n, d["bonus"]], at, Color("#FFD54A"), 120)
		Sfx.play("coins")
		rig.hit_stop(0.05)
		hud.edge_flash(UI.WHEAT)
	elif n >= 3: world.pop_text("×%d" % n, at, Color.WHITE, 104)

## Fair warning before things change: the meal rush, and the trader packing up.
func _on_hour(hour: int) -> void:
	if not Game.model.tutorial_step().is_empty(): return
	var soon := GameModel.rush_at(hour + 1.0)
	if soon != "" and GameModel.rush_at(hour) == "":
		hud.toast(tr("%s rush in a minute: get meals ready!") % tr(soon))
	elif GameModel.rush_at(hour) != "" and GameModel.rush_at(hour - 1.0) == "":
		Sfx.play("serve")
		hud.toast(tr("%s rush! Guests are arriving faster.") % tr(GameModel.rush_at(hour)))

var _trader_warned := 0.0

func _watch_clock() -> void:
	var now := Game.now()
	var ended := Game.model.end_chain(now)
	if ended.get("best", false) and int(ended["n"]) >= 6: hud.toast(tr("New best harvest chain: %d!") % ended["n"])
	var o := Game.model.merchant_offer(now)
	if not o.is_empty() and float(o["remaining"]) <= 60.0 and _trader_warned != float(Game.model.s["merchant"]["expires_at"]):
		_trader_warned = float(Game.model.s["merchant"]["expires_at"])
		Sfx.play("pop")
		hud.toast(tr("The traveling trader leaves in a minute!"))

func say_error(code: String) -> void:
	hud.edge_flash(Color("#E2574C"), 0.45)
	Sfx.play("error")
	hud.toast(tr(Screens.ERRORS.get(code, code)))

func _on_nav(screen: String) -> void:
	if screen == "action":
		world.act()
		world._last_swept = world._current.get("plot", -1)
	elif screen == "seed" and world._current.has("plot"): Screens.seed_picker(self, world._current["plot"])
	elif screen == "journal": Screens.journal(self)
	elif screen == "sel_plant": Screens.seed_picker(self, world.selected[0])
	elif screen == "sel_all": world.select_all_empty()
	elif screen == "sel_clear": world.clear_selection()
	elif screen == "sel_harvest": harvest_selected()
	elif screen == "sweep_on": world.sweeping = true
	elif screen == "sweep_off":
		world.sweeping = false
		world._last_swept = -1
		world._last_tended = null
	else: Screens.open(self, screen)

# ------------------------------------------------------------------ farming verbs

func buy_field() -> void:
	var err := Game.model.buy_parcel()
	if err != "":
		say_error(err)
		return
	Sfx.play("build")
	player.do_action("Cheer", world.current_target())
	hud.toast(tr("A new field is yours! Walk onto the soil to plant."))

## Empty plot: plant (asks for a seed the first time). Growing: details. Ready: harvest.
func plot_action(i: int) -> void:
	var m: GameModel = Game.model
	var now := Game.now()
	var p: Dictionary = m.s["plots"][i]
	if p["crop"] == "":
		if seed == "" or not m.is_unlocked(GameData.crops()[seed]["unlock_level"]):
			Screens.seed_picker(self, i)
			return
		var err := m.plant(i, seed, now)
		if err == "no_coins":
			Screens.seed_picker(self, i)
			return
		if err != "":
			say_error(err)
			return
		Sfx.play("plant")
		player.do_action("Use_Item", world.plot_pos(i))
	elif m.plot_remaining(i, now) <= 0.0:
		var err := m.harvest(i, now)
		if err != "":
			say_error(err)
			return
		player.do_action("PickUp", world.plot_pos(i))
	else:
		Screens.growing_plot(self, i)

## Pens: collect, feed or pet whichever animal you walked up to, with a pop for each.
func tend_animal(h: String, i: int, node: Node3D) -> void:
	var m: GameModel = Game.model
	var now := Game.now()
	var kind: Dictionary = GameData.animals()[m.s["animals"][h][i]["type"]]
	var at := node.global_position
	match m.animal_state(h, i, now):
		"ready":
			var got := m.animal_products(h, i, now)
			var err := m.collect_animal(h, i, now)
			if err != "":
				say_error(err)
				return
			Sfx.play("collect")
			player.do_action("PickUp", at)
			for item in got: world.pop_icon(UI.item_tex(item), at + Vector3(0, 1, 0), "barn")
			world.pop_icon(UI.icon("xp"), at + Vector3(0, 1, 0), "xp")
		"hungry":
			var err := m.feed_animal(h, i, now)
			if err != "":
				say_error(err)
				return
			Sfx.play("feed")
			player.do_action("Interact", at)
			world.hop(node)
		_:
			if m.pet_animal(h, i, now) != "":
				hud.toast(tr("The %s is already happy!") % tr(kind["name"]))
				return
			Sfx.play(world.VOICES.get(m.s["animals"][h][i]["type"], "pet"))
			Sfx.play("pet")
			player.do_action("Interact", at)
			world.hop(node)
			world.pop_icon(UI.icon("heart_hand"), at + Vector3(0, 1.2, 0), "")

## Market stall: sell a batch from the crate you walked up to; coins pop out of the crate.
func sell_crate(id: String, at: Vector3) -> void:
	var m: GameModel = Game.model
	var qty := mini(m.count(id), world.SELL_BATCH)
	var coins := qty * GameModel.market_price(id, Game.now())
	var err := m.sell(id, qty, Game.now())
	if err != "":
		say_error(err)
		return
	Sfx.play("sell")
	player.do_action("Interact", at)
	world.npc("merchant").play("Cheer")
	world.pop_text("+%d" % coins, at + Vector3(0, 1.4, 0))
	var cam := get_viewport().get_camera_3d()
	for k in 4: hud.fly(UI.icon("coin"), cam.unproject_position(at + Vector3(0, 1.4, 0)), "coins")

func choose_seed(crop: String, plot: int) -> void:
	seed = crop
	hud.close_sheet()
	if world.selected.is_empty():
		plot_action(plot)
		return
	var planted := 0   # plant every selected empty plot with this seed, then clear the selection
	for i in world.selected:
		if Game.model.s["plots"][i]["crop"] != "": continue
		var err := Game.model.plant(i, crop, Game.now())
		if err == "no_coins":
			hud.toast(tr("Out of coins after %d plots") % planted)
			break
		if err == "": planted += 1
	if planted > 0:
		Sfx.play("plant")
		player.do_action("Use_Item", world.plot_pos(world.selected[0]))
	world.clear_selection()

## Harvest every ripe plot in the selection.
func harvest_selected() -> void:
	var n := 0
	for i in world.selected:
		if Game.model.s["plots"][i]["crop"] != "" and Game.model.plot_remaining(i, Game.now()) <= 0.0:
			var err := Game.model.harvest(i, Game.now())
			if err != "":
				say_error(err)
				break
			n += 1
	if n > 0:
		player.do_action("PickUp", world.plot_pos(world.selected[0]))
	world.clear_selection()

## A quick tap on the world: tapping a plot adds it to (or removes it from) the selection.
func _on_tap(pos: Vector2) -> void:
	var i: int = world.plot_at_screen(pos)
	if i < 0: return
	world.toggle_select(i)
	Sfx.play("pop")
	Sfx.buzz("light")

func build_here(id: String) -> void:
	var err := Game.model.build(id)
	if err != "":
		say_error(err)
		return
	Sfx.play("build")
	player.do_action("Cheer", world.current_target())
	hud.toast(tr("%s built!") % tr(GameData.buildings()[id]["name"]))

func open_building(id: String, door := Vector3.ZERO) -> void:
	player.do_action("Interact", world.current_target())
	var kind: String = GameData.buildings().get(id, {}).get("kind", "")
	if id == "inn" or kind == "workshop": enter_interior(id, door if door != Vector3.ZERO else player.global_position)
	else: Screens.open_building(self, id)

## Fade to black, swap the scene to (or from) an interior, fade back in.
func enter_interior(id: String, door: Vector3) -> void:
	await _fade(1.0)
	world.interiors.enter(id, door)
	Sfx.play("door")
	_fade(0.0)

func leave_interior() -> void:
	await _fade(1.0)
	world.interiors.leave()
	Sfx.play("door")
	_fade(0.0)

func _fade(to: float) -> void:
	var tw := fade.create_tween()
	tw.tween_property(fade, "color:a", to, 0.22)
	await tw.finished

func act_result(err: String, sfx: String) -> void:
	if err != "": say_error(err)
	else: Sfx.play(sfx)

func talk_to(id: String, opens: String) -> void:
	player.do_action("Interact", world.npc(id).global_position)
	world.npc(id).play("Interact")
	var c: Dictionary = GameData.characters()[id]
	var line: String = c["lines"]["greet"].pick_random()
	hud.queue_popup(func():
		var v: VBoxContainer = hud.popup(c["name"])
		var por := Portrait.make(id, 180)
		v.add_child(por)
		v.move_child(por, 0)
		v.add_child(UI.label(tr(c["role"]), 24, UI.WOOD_DARK, 600))
		v.add_child(UI.label(Dialogue.text(line, Game.model.s["name"]), 28))
		var labels := {"inn": "Show me the inn", "kitchen": "Let's cook", "market": "Let's trade", "shop": "What can I build?", "animals": "Tell me about animals"}
		var go := {"inn": show_inn, "kitchen": func(): Screens.workshop(self, "kitchen"), "market": func(): Screens.market(self),
			"shop": func(): Screens.shop(self), "animals": func(): Screens.animal_guide(self)}
		v.add_child(UI.button(tr(labels[opens]), func(): hud.close_popup(v); go[opens].call(), UI.MEADOW))
		v.add_child(UI.button(tr("Bye!"), func(): hud.close_popup(v), UI.WOOD_DARK)))

## Terrace service: serve straight from your basket, or go cook the missing meal.
func serve_at_table(t: int) -> void:
	var m: GameModel = Game.model
	var g: Dictionary = m.inn()["guests"][t]
	if not m.has_items(g["order"]):
		Screens.workshop(self, "kitchen")
		hud.toast(tr("%s would love: %s") % [GameData.characters()[g["char"]]["name"].split(" ")[0],
			", ".join(g["order"].keys().map(func(k): return "%s ×%d" % [GameData.item_name(k), int(g["order"][k])]))])
		return
	var at: Vector3 = world.interiors.table_pos(g["char"])
	var coins := m.guest_value(g)
	var err := m.serve_guest(t)
	if err != "":
		say_error(err)
		return
	world.interiors.serve_guest(g["char"], coins)   # eats, then pays with a coin pop and leaves
	player.do_action("Interact", at)
	Sfx.play("serve")
	var lines: Array = GameData.characters()[g["char"]]["lines"].get("served", [])
	if not lines.is_empty(): hud.toast("“%s”" % Dialogue.text(lines[0]))

## `gid` because table numbers shift when a hurried guest leaves.
func serve_inside(gid: String) -> void:
	var guests: Array = Game.model.inn()["guests"]
	for t in guests.size():
		if guests[t]["char"] == gid: return serve_at_table(t)

func show_inn() -> void:
	hud.close_sheet()
	if world.interiors.kind != "inn":
		var door: Vector3 = world.BUILDINGS["inn"][2] + Vector3(0, 0, 5)
		if world.interiors.kind == "": enter_interior("inn", door)
		else: world.interiors.enter("inn", door)

func show_farm() -> void:
	if world.interiors.kind != "": leave_interior()

## Dev aid (-- --demo): a mid-game farm for screenshots and manual testing.
static func demo_farm(now: float) -> GameModel:
	var m := GameModel.new_game(now)
	m.s["level"] = 22
	m.s["coins"] = 200_000
	m.s["gems"] = 50
	m.skip_tutorial()
	m.s["avatar"]["model"] = "Rogue_Hooded"
	for i in 6: m.buy_parcel()
	for b in ["mill", "bakery", "jam_kitchen", "coop", "barn_stall", "goat_pen", "sheep_pen", "dairy"]:
		m.build(b)
	m.add_items({"animal_feed": 40, "wheat": 30, "carrot": 20, "potato": 20, "tomato": 12, "strawberry": 12}, true)
	for h in ["coop", "barn_stall", "goat_pen", "sheep_pen"]:
		for k in 2:
			m.buy_animal(h, now)
			m.feed_animal(h, k, now - (3000.0 if k == 0 else 0.0))
	var crops := ["wheat", "carrot", "potato", "tomato", "corn", "strawberry", "sunflower", "pumpkin"]
	for i in m.s["plots"].size():
		m.plant(i, crops[i % crops.size()], now - 900.0 * (i % 5))
	m.queue_recipe("mill", "flour", now - 200.0)
	m.queue_recipe("mill", "flour", now)
	m.s["reputation"] = 60
	m.s["owned"].append_array(["furn_rug", "furn_bookshelf", "furn_plant"])
	m.build_room(now)
	m.add_items({"blanket": 1, "pillow": 2}, true)
	m.furnish_room(0, now - 7200.0)
	m.tick(now - 600.0)
	m.tick(now)
	m.s["coins"] = 200_000
	m.s["name"] = "Hazel"
	return m
