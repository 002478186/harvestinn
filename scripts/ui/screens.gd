## Builders for every sheet/popup. Each takes `main` (main.gd) for hud + helpers.
## Screens read the model and call its methods; they never change state directly.
class_name Screens
extends RefCounted

const LOCK := "<lock>"
const ERRORS := {
	"no_coins": "Not enough coins", "no_gems": "Not enough gems", "locked": "Unlocks at a higher level",
	"silo_full": "Silo is full: upgrade it in the Shop", "barn_full": "Barn is full: upgrade it in the Shop",
	"plot_busy": "Something is already growing here", "not_ready": "Not ready yet",
	"missing_items": "You don't have the ingredients", "queue_full": "All slots are busy",
	"offline": "Connect to the internet to trade", "not_owned": "Build it first in the Shop",
	"sell_cap": "The stall can't take more of that today", "max_level": "Already at the maximum",
	"no_merchant": "The traveling trader has moved on",
	"price_out_of_range": "That price is outside the allowed range", "listing_slots_full": "All listing slots are in use",
	"not_enough_items": "Not enough items in your trade storage", "not_enough_coins": "Not enough coins in your trade wallet",
	"already_sold": "Someone was quicker: that listing just sold", "expired": "That listing has expired",
	"own_listing": "That's your own listing", "deposit_cap": "Daily trading limit reached for that item",
	"rate_limited": "Slow down a little and try again", "unknown_code": "No farmer has that code",
	"own_code": "That's your own code", "not_friends": "You need to be friends first", "already_helped": "You already helped this friend today",
	"help_limit": "You've helped 5 friends today: come back tomorrow", "not_pending": "That offer was already answered",
	"empty_offer": "Add something to give", "housing_full": "No room: upgrade the building",
	"no_feed": "You need Animal Feed: make it at the Windmill", "not_hungry": "Already fed",
	"pet_cooldown": "They loved that! Pet again in a little while", "banned": "This account can't trade", "server_error": "The server had a hiccup, try again",
}

static func open(main, screen: String) -> void:
	match screen:
		"barn": barn(main)
		"settings": settings(main)
		"shop": shop(main)
		"market": market(main)
		"orders": deliveries(main)
		"friends": TradeScreens.friends(main)
		"gift": daily(main, true)
		"trophy": achievements(main)
		"event": events(main)
		"menu": menu(main)
		"inn": main.show_inn()
		_: main.hud.toast(tr_("Coming soon"))

static func open_building(main, id: String) -> void:
	var b: Dictionary = GameData.buildings().get(id, {})
	if id == "inn": open(main, "inn")
	elif b.get("kind", "") == "workshop": workshop(main, id)
	elif b.get("kind", "") == "housing": animals(main, id)
	else: main.hud.toast(tr_(b.get("name", id)))

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## A row: icon, title + subtitle, and an action button on the right.
static func row(tex: Texture2D, title: String, sub: String, btn_text: String, on_press: Callable, enabled := true, color := UI.RED) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color.WHITE if enabled else Color("#EFE6D6"), 20, 3))
	var h := HBoxContainer.new()
	p.add_child(h)
	h.add_child(UI.icon_rect(tex, 80))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.add_child(UI.label(title, 30))
	if sub != "":
		v.add_child(UI.label(sub, 22, UI.WOOD_DARK, 600))
	h.add_child(v)
	if btn_text != "":
		var b := UI.button("" if btn_text == LOCK else btn_text, on_press, color, UI.icon("lock") if btn_text == LOCK else null)
		b.disabled = not enabled
		b.custom_minimum_size.x = 150
		h.add_child(b)
	return p

# ------------------------------------------------------------------ journal

## The farm journal: the goal, how to play, what unlocks when, and strategy tips.
## Built from the game data, so it never goes stale.
static func journal(main, tab := "goal") -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Farm journal"), 0.88)
	var tabs := HBoxContainer.new()
	for t in [["goal", "Goal"], ["how", "How to play"], ["unlocks", "Unlocks"], ["tips", "Tips"]]:
		var b := UI.button(tr_(t[1]), func(): journal(main, t[0]), UI.MEADOW if t[0] == tab else UI.WOOD_DARK)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		tabs.add_child(b)
	body.add_child(tabs)
	match tab:
		"goal":
			body.add_child(UI.label(tr_("Make this little roadside inn the most loved in the valley: the Legendary Lodge."), 28))
			body.add_child(UI.label(tr_("Every meal you serve earns reputation. Reputation grows the inn: more tables, more guests, bigger tips."), 22, UI.WOOD_DARK, 600))
			var cur := int(m.rep_tier()["index"])
			var tiers: Array = GameData.economy()["inn"]["reputation_tiers"]
			for i in tiers.size():
				var t: Dictionary = tiers[i]
				var here := i == cur
				var sub := tr_("%d reputation · %d tables · +%d%% tips") % [int(t["reputation"]), int(t["tables"]), int(round(i * float(GameData.economy()["inn"]["tip_per_reputation_tier"]) * 100))]
				body.add_child(row(UI.icon("inn"), ("▶ " if here else "") + tr_(t["name"]), sub + (tr_("  · you are here") if here else ""), "", func(): pass, i <= cur))
		"how":
			for st in [["farm", "Grow", "Buy fields and plant seeds. Tap plots to select several, then Plant. Crops keep growing while the app is closed."],
				["inn", "Cook", "In the inn kitchen, turn crops into meals (Carrot Stew: 2 carrots + 2 wheat). Workshops turn crops into flour, bread, jam and more."],
				["rep", "Serve", "Guests order meals shown over their table. Serving pays 1.25x the meal's value plus tips, and earns reputation and XP."],
				["market", "Sell", "Sell spare produce at Wren's stall. Prices change every day: the price board shows today's +/- %."],
				["shop", "Expand", "Coins buy land, workshops and animals. XP raises your level, which unlocks new crops, recipes and buildings."]]:
				body.add_child(row(UI.icon(st[0]), tr_(st[1]), tr_(st[2]), "", func(): pass))
			body.add_child(UI.label(tr_("Controls: drag anywhere to walk. Tap a plot to select it. Two fingers: zoom and turn. The green button does what's in front of you; hold it and walk across a field to plant or harvest every plot."), 22, UI.WOOD_DARK, 600))
		"unlocks":
			var lv := int(m.s["level"])
			for L in range(lv + 1, mini(lv + 12, int(GameData.economy()["max_level"]) + 1)):
				var u: Array = GameData.unlocks_at(L)
				if u.is_empty(): continue
				body.add_child(row(UI.icon("xp"), tr_("Level %d") % L, ", ".join(u.map(func(x): return tr_(x["name"]))), "", func(): pass, L == lv + 1))
		"tips":
			for tip in ["Fast crops (wheat, carrots) while you play; slow, valuable crops before you close the app.",
				"A meal served to a guest is worth far more than its raw crops at the stall. Sell only your surplus.",
				"Guests only order meals you can make: keep the ingredients for your best meal in stock.",
				"Early on, more land and the windmill pay back fastest.",
				"Harvest quickly, one plot after another, to build a chain: 6, 12, 24 and 48 in a row pay bonus coins.",
				"Guests come faster at breakfast, lunch and dinner. Cook ahead in the quiet hours.",
				"Guests in a hurry pay half as much again, but leave after four minutes. Feasting guests order more and pay extra.",
				"Finish all three daily goals for bonus gems.",
				"Happy animals (fed and petted) give extra goods."]:
				body.add_child(UI.label("• " + tr_(tip), 24))
			body.add_child(UI.label(tr_("Your best harvest chain: %d") % int(m.s["stats"].get("best_chain", 0)), 24, UI.RED, 600))

## Shown once when the tutorial ends: what the whole game is for.
static func goal_intro(main) -> void:
	main.hud.queue_popup(func():
		var v: VBoxContainer = main.hud.popup(tr_("Your goal"), UI.icon("inn"))
		v.add_child(UI.label(tr_("Turn this Roadside Rest into the Legendary Lodge!"), 30))
		v.add_child(UI.label(tr_("Serve guests to earn reputation. Each new tier adds a table, more guests and bigger tips. The ribbon at the top shows how close the next tier is."), 22, UI.WOOD_DARK, 600))
		v.add_child(UI.button(tr_("Open the journal"), func(): main.hud.close_popup(v); journal(main), UI.WOOD_DARK))
		v.add_child(UI.button(tr_("Let's go!"), func(): main.hud.close_popup(v), UI.MEADOW)))

# ------------------------------------------------------------------ farm

## Seeds pop out in a ring around the plot: unlocked crops plus a teaser of the next one.
static func seed_picker(main, plot: int) -> void:
	var m: GameModel = Game.model
	var items := []
	var teased := false
	for cid in GameData.crops():
		var c: Dictionary = GameData.crops()[cid]
		var ok := m.is_unlocked(c["unlock_level"])
		if not ok and teased: continue
		teased = teased or not ok
		var cost := int(c["seed_cost"])
		items.append({"tex": UI.item_tex(cid), "label": tr_(GameData.item_name(cid)),
			"sub": "%s · %d" % [UI.fmt_time(c["grow_seconds"]), cost] if ok else tr_("Level %d") % int(c["unlock_level"]),
			"enabled": ok and int(m.s["coins"]) >= cost, "act": func(): main.choose_seed(cid, plot),
			"why": tr_("Unlocks at level %d") % int(c["unlock_level"]) if not ok else tr_("Seeds cost %d coins") % cost})
	Radial.open(main.hud, main.world.plot_pos(plot) + Vector3(0, 0.6, 0), items, func(): seed_list(main, plot))

static func seed_list(main, plot: int) -> void:
	var body: VBoxContainer = main.hud.sheet(tr_("Plant a seed"))
	var m: GameModel = Game.model
	for cid in GameData.crops():
		var c: Dictionary = GameData.crops()[cid]
		var ok := m.is_unlocked(c["unlock_level"])
		var sub := ("%s · %d coins · sells %d" % [UI.fmt_time(c["grow_seconds"]), int(c["seed_cost"]), GameData.item_price(cid)]) if ok \
			else tr_("Unlocks at level %d") % int(c["unlock_level"])
		body.add_child(row(UI.item_tex(cid), tr_(GameData.item_name(cid)), sub, tr_("Plant") if ok else LOCK, func(): main.choose_seed(cid, plot), ok))

static func growing_plot(main, i: int) -> void:
	var m: GameModel = Game.model
	var p: Dictionary = m.s["plots"][i]
	var rem := m.plot_remaining(i, Game.now())
	var v: VBoxContainer = main.hud.popup(tr_(GameData.item_name(p["crop"])), UI.item_tex(p["crop"]))
	v.add_child(UI.label(tr_("Ready in %s") % UI.fmt_time(rem), 30))
	var cost := GameModel.speedup_cost(rem)
	v.add_child(UI.button(tr_("Finish now · %d gems") % cost, func():
		var err := m.speed_up_plot(i, Game.now())
		main.hud.close_popup(v)
		if err != "": main.say_error(err), UI.SKY, UI.icon("gem")))
	if Ads.can_show("speedup"):
		v.add_child(UI.button(tr_("Watch an ad to finish"), func():
			main.hud.close_popup(v)
			if await Ads.show_rewarded("speedup"): m.ad_finish_plot(i, Game.now()), UI.WHEAT))
	v.add_child(UI.button(tr_("Close"), func(): main.hud.close_popup(v), UI.WOOD_DARK))

# ------------------------------------------------------------------ barn

static func barn(main) -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Barn & Silo"))
	for kind in ["silo", "barn"]:
		body.add_child(UI.label("%s %d / %d" % [tr_(kind.capitalize()), m.storage_used(kind), m.storage_cap(kind)], 30, UI.RED, 600))
		var g := GridContainer.new()
		g.columns = 4
		var ids: Array = m.s["inv"].keys().filter(func(id): return GameData.storage_kind(id) == kind)
		ids.sort()
		for id in ids:
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 0)
			cell.add_child(UI.icon_rect(UI.item_tex(id), 96))
			var l := UI.label("%s\n×%d" % [tr_(GameData.item_name(id)), m.count(id)], 20)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.custom_minimum_size.x = 150
			cell.add_child(l)
			g.add_child(cell)
		if ids.is_empty():
			body.add_child(UI.label(tr_("Empty"), 24, UI.WOOD_DARK))
		body.add_child(g)

# ------------------------------------------------------------------ welcome back

static func welcome_back(main, w: Dictionary) -> void:
	main.hud.queue_popup(func():
		var v: VBoxContainer = main.hud.popup(tr_("Welcome back!"), UI.tex("res://assets/art/characters/innkeeper.svg"))
		v.add_child(UI.label(tr_("You were away %s. While you were gone:") % UI.fmt_time(w["away"]), 28))
		var lines := {
			"crops": "%d crops ready to harvest", "jobs": "%d workshop goods finished",
			"animals": "%d animals have goods for you", "guests": "%d guests are waiting at the inn",
			"room_coins": "%d coins earned by guest rooms",
		}
		var any := false
		for k in lines:
			if int(w.get(k, 0)) > 0:
				v.add_child(UI.label("• " + tr_(lines[k]) % int(w[k]), 26, UI.MEADOW))
				any = true
		if not any:
			v.add_child(UI.label(tr_("• The farm rested peacefully"), 26))
		v.add_child(UI.button(tr_("Let's go!"), func(): main.hud.close_popup(v), UI.MEADOW)))

# ------------------------------------------------------------------ dialogue

## Shows character lines one after another as popups ({speaker, line} dicts).
static func talk(main, lines: Array) -> void:
	for l in lines:
		main.hud.queue_popup(func():
			var c: Dictionary = GameData.characters()[l["speaker"]]
			var v: VBoxContainer = main.hud.popup(c["name"])
			v.add_child(UI.label(tr_(c["role"]), 24, UI.WOOD_DARK, 600))
			v.move_child(v.get_child(v.get_child_count() - 1), 0)
			var por := Portrait.make(l["speaker"], 200)
			v.add_child(por)
			v.move_child(por, 0)
			v.add_child(UI.label(Dialogue.text(l["line"], Game.model.s["name"]), 28))
			v.add_child(UI.button(tr_("Continue"), func(): main.hud.close_popup(v), UI.MEADOW)))

# ------------------------------------------------------------------ settings, avatar, cast

static func settings(main) -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Settings"), 0.85)
	body.add_child(UI.label(tr_("Sound"), 32, UI.RED, 600))
	var on_off := func(on: bool) -> String: return tr_("On") if on else tr_("Off")
	body.add_child(UI.button(tr_("Sound effects · %s") % on_off.call(Sfx.sfx_on), func(): Sfx.set_audio(not Sfx.sfx_on, Sfx.music_on); settings(main), UI.MEADOW if Sfx.sfx_on else UI.WOOD_DARK))
	body.add_child(UI.button(tr_("Vibration · %s") % on_off.call(Sfx.haptics_on), func(): Sfx.set_haptics(not Sfx.haptics_on); settings(main), UI.MEADOW if Sfx.haptics_on else UI.WOOD_DARK))
	body.add_child(UI.button(tr_("Screen shake · %s") % on_off.call(Sfx.shake_on), func(): Sfx.set_shake(not Sfx.shake_on); settings(main), UI.MEADOW if Sfx.shake_on else UI.WOOD_DARK))
	body.add_child(UI.button(tr_("Music · %s") % on_off.call(Sfx.music_on), func(): Sfx.set_audio(Sfx.sfx_on, not Sfx.music_on); settings(main), UI.MEADOW if Sfx.music_on else UI.WOOD_DARK))
	account_section(main, body)
	body.add_child(UI.button(tr_("How to play"), func(): journal(main), UI.MEADOW))
	body.add_child(UI.button(tr_("My Farmer"), func(): character_creator(main), UI.MEADOW))
	body.add_child(UI.button(tr_("Villagers"), func(): cast(main), UI.WOOD_DARK))
	if not m.tutorial_step().is_empty():
		body.add_child(UI.button(tr_("Skip tutorial"), func(): m.skip_tutorial(); main.hud.close_sheet(), UI.WOOD_DARK))
	body.add_child(UI.label(tr_("HarvestInn v%s · Credits in CREDITS.md") % ProjectSettings.get_setting("application/config/version"), 20, UI.WOOD_DARK))

## "< Face 2 of 5 >": steps through `values`, calling `pick` with the new one.
static func _cycle(title: String, values: Array, current: String, pick: Callable) -> HBoxContainer:
	var i := maxi(values.find(current), 0)
	var row := HBoxContainer.new()
	row.add_child(UI.button("<", func(): pick.call(values[(i - 1 + values.size()) % values.size()]), UI.WOOD_DARK))
	var l := UI.label("%s %d / %d" % [title, i + 1, values.size()], 28, UI.WOOD_DARK, 600, false)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(l)
	row.add_child(UI.button(">", func(): pick.call(values[(i + 1) % values.size()]), UI.WOOD_DARK))
	return row

const OUTFIT_TINTS := ["#FFFFFF", "#F2B84B", "#7CC35A", "#8FD3F4", "#E07A5F", "#C97BB5", "#D8B67E", "#9AA0A6"]

## Choose your farmer: body model, outfit colour and name, previewed live on the 3D character.
static func character_creator(main) -> void:
	var m: GameModel = Game.model
	var a: Dictionary = m.s["avatar"]
	if str(a.get("model", "")) == "":
		m.set_avatar("model", Character3D.MODELS[0])
	main.rig.dist = 7.0
	main.rig.pitch = deg_to_rad(-38.0)       # raised, but in front: see your farmer's face
	main.rig.ahead = 0.0
	main.rig.yaw = PI
	main.rig.look_offset = Vector3(0, -2.3, 0)   # farmer framed above the sheet
	main.player.body.rotation.y = 0.0
	var body: VBoxContainer = main.hud.sheet(tr_("Your farmer"), 0.6)
	var redo := func(): character_creator(main)
	var models := Character3D.MODELS
	var i := models.find(str(a["model"]))
	var row1 := HBoxContainer.new()
	row1.add_child(UI.button("<", func(): m.set_avatar("model", models[(i - 1 + models.size()) % models.size()]); main.player.do_action("Cheer", main.rig.cam.global_position); redo.call(), UI.WOOD_DARK))
	var name_l := UI.label(tr_("Look %d of %d") % [i + 1, models.size()], 30, UI.RED, 600, false)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row1.add_child(name_l)
	row1.add_child(UI.button(">", func(): m.set_avatar("model", models[(i + 1) % models.size()]); main.player.do_action("Cheer", main.rig.cam.global_position); redo.call(), UI.WOOD_DARK))
	body.add_child(row1)
	var faces: Array = [""] + Character3D.HEADS
	var wears: Array = ["default"] + Character3D.HEADWEAR
	body.add_child(_cycle(tr_("Face"), faces, str(a.get("head", "")), func(v): m.set_avatar("head", v); redo.call()))
	body.add_child(_cycle(tr_("Hat"), wears, str(a.get("headwear", "default")), func(v): m.set_avatar("headwear", v); redo.call()))
	body.add_child(UI.label(tr_("Outfit colour"), 26, UI.WOOD_DARK, 600))
	var sw := HFlowContainer.new()
	for c in OUTFIT_TINTS:
		var b := UI.button("", func(): m.set_avatar("tint", c); redo.call(), Color(c))
		b.custom_minimum_size = Vector2(66, 66)
		if str(a.get("tint", "#ffffff")).to_lower() == c.to_lower():
			b.add_theme_stylebox_override("normal", UI.box(Color(c), 22, 8, UI.RED))
		sw.add_child(b)
	body.add_child(sw)
	var nrow := HBoxContainer.new()
	var name_edit := LineEdit.new()
	name_edit.text = m.s["name"]
	name_edit.placeholder_text = tr_("Your name")
	name_edit.max_length = 16
	name_edit.custom_minimum_size.y = UI.MIN_TAP
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nrow.add_child(name_edit)
	nrow.add_child(UI.button(tr_("Start farming!"), func():
		var err := m.set_player_name(name_edit.text if name_edit.text.strip_edges() != "" else "Farmer")
		if err == "name_blocked":
			main.say_error("Please choose a kinder name")
			return
		Net.call_rpc("set_display_name", {"p_name": m.s["name"]})
		main.rig.top_view()
		main.rig.yaw = 0.0
		main.hud.close_sheet()
		Sfx.play("level_up")
		main.player.do_action("Cheer", main.rig.cam.global_position), UI.MEADOW))
	body.add_child(nrow)

static func animal_guide(main) -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Animal homes"), 0.6)
	for h in ["coop", "barn_stall", "goat_pen", "sheep_pen"]:
		var b: Dictionary = GameData.buildings()[h]
		var owned := m.owns_building(h)
		body.add_child(row(UI.tex("res://assets/art/animals/%s.svg" % b["animal"]), tr_(b["name"]),
			tr_("%d animals · %d ready") % [m.s["animals"].get(h, []).size(), m.animals_ready(h, Game.now())] if owned else (tr_("Build it east of the fields") if m.is_unlocked(b["unlock_level"]) else tr_("Unlocks at level %d") % int(b["unlock_level"])),
			tr_("Open") if owned else "", func(): animals(main, h), owned, UI.MEADOW))

static func cast(main) -> void:
	var body: VBoxContainer = main.hud.sheet(tr_("Villagers & Guests"), 0.9)
	for cid in GameData.characters():
		var c: Dictionary = GameData.characters()[cid]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 20, 3))
		var h := HBoxContainer.new()
		p.add_child(h)
		h.add_child(Portrait.make(cid, 120))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		v.add_child(UI.label("%s · %s" % [c["name"], tr_(c["role"])], 26, UI.RED, 600))
		v.add_child(UI.label(tr_(c["backstory"]), 22))
		v.add_child(UI.label(tr_(c["personality"]), 20, UI.WOOD_DARK))
		h.add_child(v)
		body.add_child(p)

# ------------------------------------------------------------------ workshops

static func workshop(main, bid: String) -> void:
	var m: GameModel = Game.model
	var b: Dictionary = GameData.buildings()[bid]
	var body: VBoxContainer = main.hud.sheet("%s · %s %d" % [tr_(b["name"]), tr_("Lv"), m.building_level(bid) + 1], 0.85)
	var redo := func(): workshop(main, bid)
	var levels: Array = b["levels"]
	var next := m.building_level(bid) + 1
	if next < levels.size():
		body.add_child(UI.button(tr_("Upgrade to %d slots · %d coins") % [int(levels[next]["slots"]), int(levels[next]["cost"])], func():
			var err := m.upgrade_building(bid)
			if err != "": main.say_error(err)
			else: Sfx.play("build"); redo.call(), UI.WOOD_DARK, UI.icon("coin")))
	var qbox := VBoxContainer.new()
	body.add_child(qbox)
	var fill := func():
		for c in qbox.get_children(): c.queue_free()
		_queue_rows(main, qbox, bid, redo)
	fill.call()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(fill)
	qbox.add_child.call_deferred(t)
	qbox.set_meta("timer", t)
	body.add_child(UI.label(tr_("Recipes"), 32, UI.RED, 600))
	for rid in GameData.recipes_for(bid):
		var r: Dictionary = GameData.recipes()[rid]
		var out_id: String = r["outputs"].keys()[0]
		var ok := m.is_unlocked(r["unlock_level"])
		var parts := []
		for i in r["inputs"]:
			parts.append("%s %d/%d" % [tr_(GameData.item_name(i)), m.count(i), int(r["inputs"][i])])
		var sub := ("%s · %s" % [", ".join(parts), UI.fmt_time(r["seconds"])]) if ok else tr_("Unlocks at level %d") % int(r["unlock_level"])
		body.add_child(row(UI.item_tex(out_id), "%s ×%d · %d" % [tr_(GameData.item_name(out_id)), int(r["outputs"][out_id]), GameData.item_price(out_id)], sub,
			tr_("Make") if ok else LOCK, func():
				var err := m.queue_recipe(bid, rid, Game.now())
				if err != "": main.say_error(err)
				else: Sfx.play("craft"); redo.call(), ok and m.has_items(r["inputs"])))

## Recipes in a ring around the station: tap to start one; the centre opens the full workshop.
static func recipe_radial(main, bid: String, at: Vector3) -> void:
	var m: GameModel = Game.model
	var items := []
	var teased := false
	for rid in GameData.recipes_for(bid):
		var r: Dictionary = GameData.recipes()[rid]
		var ok := m.is_unlocked(r["unlock_level"])
		if not ok and teased: continue
		teased = teased or not ok
		var out_id: String = r["outputs"].keys()[0]
		var missing: Array = r["inputs"].keys().filter(func(i): return m.count(i) < int(r["inputs"][i]))
		var why := tr_("Unlocks at level %d") % int(r["unlock_level"]) if not ok else tr_("Need %s") % ", ".join(missing.map(func(i): return "%d %s" % [int(r["inputs"][i]) - m.count(i), tr_(GameData.item_name(i))]))
		items.append({"tex": UI.item_tex(out_id), "label": tr_(GameData.item_name(out_id)), "sub": UI.fmt_time(r["seconds"]) if ok else tr_("Level %d") % int(r["unlock_level"]),
			"enabled": ok and missing.is_empty(), "why": why, "act": func():
				var err := m.queue_recipe(bid, rid, Game.now())
				if err != "": main.say_error(err)
				else:
					Sfx.play("craft")
					main.hud.toast(tr_("%s is on the way!") % tr_(GameData.item_name(out_id)))})
	Radial.open(main.hud, at, items, func(): workshop(main, bid))

static func _queue_rows(main, box: VBoxContainer, bid: String, redo: Callable) -> void:
	var m: GameModel = Game.model
	var now := Game.now()
	var q: Array = m.s["buildings"][bid]["queue"]
	box.add_child(UI.label(tr_("Working: %d / %d slots") % [q.size(), m.slots(bid)], 26, UI.WOOD_DARK, 600))
	var first_running := true
	for j in q:
		var r: Dictionary = GameData.recipes()[j["recipe"]]
		var out_id: String = r["outputs"].keys()[0]
		var done := float(j["end"]) <= now
		var h := HBoxContainer.new()
		h.add_child(UI.icon_rect(UI.item_tex(out_id), 64))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 28)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var running := float(j["start"]) <= now
		bar.value = 100.0 if done else (100.0 * (now - float(j["start"])) / (float(j["end"]) - float(j["start"])) if running else 0.0)
		h.add_child(bar)
		if done:
			h.add_child(UI.button(tr_("Collect"), func():
				var err := m.collect_building(bid, Game.now())
				if err != "": main.say_error(err)
				else:
					Sfx.play("collect")
					main.hud.fly(UI.item_tex(out_id), main.hud.root.get_viewport_rect().size / 2, "barn")
					redo.call(), UI.MEADOW))
		elif first_running:
			first_running = false
			h.add_child(UI.label(UI.fmt_time(float(j["end"]) - now), 24, UI.INK, 700, false))
			h.add_child(UI.button("%d" % GameModel.speedup_cost(float(j["end"]) - now), func():
				var err := m.speed_up_job(bid, Game.now())
				if err != "": main.say_error(err)
				else: redo.call(), UI.SKY, UI.icon("gem")))
		else:
			h.add_child(UI.label(tr_("Waiting"), 24, UI.WOOD_DARK, 700, false))
		box.add_child(h)

# ------------------------------------------------------------------ shop

static func shop(main, tab := "buildings") -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Shop"), 0.85)
	var tabs := HBoxContainer.new()
	var tab_list := [["buildings", "Buildings"], ["farm", "Farm"], ["style", "Style"]]
	if IAP.enabled: tab_list.append(["gems", "Gems"])
	for t in tab_list:
		var b := UI.button(tr_(t[1]), func(): shop(main, t[0]), UI.MEADOW if t[0] == tab else UI.WOOD_DARK)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	body.add_child(tabs)
	if tab == "buildings":
		for bid in GameData.buildings():
			var b: Dictionary = GameData.buildings()[bid]
			if bid == "inn" or b.get("internal", false): continue
			var owned := m.owns_building(bid)
			var ok := m.is_unlocked(b["unlock_level"]) and not owned
			var sub := tr_("Owned") if owned else (("%d coins" % int(b["levels"][0]["cost"])) if m.is_unlocked(b["unlock_level"]) else tr_("Unlocks at level %d") % int(b["unlock_level"]))
			body.add_child(row(UI.tex("res://assets/art/buildings/%s.svg" % bid), tr_(b["name"]), sub, tr_("Build") if not owned else tr_("Owned"), func():
				var err := m.build(bid)
				if err != "": main.say_error(err)
				else:
					Sfx.play("build")
					main.hud.close_sheet()
					main.hud.toast(tr_("%s built! Long-press to move it.") % tr_(b["name"])), ok, UI.MEADOW))
	else:
		shop_extra(main, body, tab)

static func shop_extra(main, body: VBoxContainer, tab: String) -> void:
	var m: GameModel = Game.model
	if tab == "gems":
		body.add_child(UI.label(tr_("Totally optional: everything in HarvestInn can be earned by playing."), 22, UI.WOOD_DARK))
		for pid in IAP.products():
			var p: Dictionary = IAP.products()[pid]
			var once: bool = p.get("once", false) and IAP.owned(pid)
			body.add_child(row(UI.icon("gem"), tr_(p["name"]), "$%.2f" % float(p["price_usd"]), tr_("Owned") if once else tr_("Buy"), func():
				var err: String = await IAP.purchase(pid)
				if err != "": main.say_error(err)
				else: Sfx.play("coins"); shop(main, "gems"), not once, UI.SKY))
		return
	var again := func(): shop(main, tab)
	var act := func(err: String):
		if err != "": main.say_error(err)
		else: Sfx.play("coins"); again.call()
	if tab == "farm":
		for kind in ["silo", "barn"]:
			var levels: Array = GameData.economy()["storage"][kind]
			var next := int(m.s["storage"][kind]) + 1
			if next < levels.size():
				body.add_child(row(UI.icon("barn"), tr_("%s: %d → %d") % [tr_(kind.capitalize()), m.storage_cap(kind), int(levels[next]["capacity"])],
					tr_("%d coins") % int(levels[next]["cost"]), tr_("Upgrade"), func(): act.call(m.upgrade_storage(kind)), true, UI.MEADOW))
	for cid in GameData.cosmetics():
		var c: Dictionary = GameData.cosmetics()[cid]
		var slot: String = c["slot"]
		if (tab == "farm") != (slot == "decor"): continue
		var ok := m.is_unlocked(c["unlock_level"])
		var owned := slot != "decor" and m.owns(cid)
		var price := (tr_("%d gems") % int(c["cost_gems"])) if c.has("cost_gems") else (tr_("%d coins") % int(c["cost"]))
		var sub := tr_("Owned") if owned else (price if ok else tr_("Unlocks at level %d") % int(c["unlock_level"]))
		if slot == "furniture": sub += " · +%d %s" % [int(c["reputation"]), tr_("reputation")]
		var tex: Texture2D = UI.tex("res://assets/art/decor/%s.svg" % cid) if slot == "decor" else (UI.tex("res://assets/art/avatar/hat_%s.svg" % cid) if slot == "hat" else UI.item_tex("blanket" if slot == "furniture" else "sweater"))
		body.add_child(row(tex, tr_(c["name"]), sub, tr_("Buy") if ok and not owned else (LOCK if not ok else tr_("Owned")), func():
			act.call(m.buy_cosmetic(cid, randi_range(-30, 30), randi_range(-30, 30))), ok and not owned, UI.MEADOW))

# ------------------------------------------------------------------ market + deliveries

static func market(main, tab := "village") -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Market"), 0.85)
	var tabs := HBoxContainer.new()
	for t in [["village", "Village stall"], ["online", "Online market"]]:
		var b := UI.button(tr_(t[1]), func(): market(main, t[0]), UI.MEADOW if t[0] == tab else UI.WOOD_DARK)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	body.add_child(tabs)
	if tab == "online":
		online_market(main, body)
		return
	var head := HBoxContainer.new()
	head.add_child(Portrait.make("merchant", 110))
	head.add_child(UI.label(Dialogue.text(GameData.characters()["merchant"]["lines"]["greet"].pick_random(), m.s["name"]), 24))
	head.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(head)
	var now := Game.now()
	var offer := m.merchant_offer(now)
	if not offer.is_empty():
		body.add_child(_merchant_card(main, offer))
	var ids: Array = m.s["inv"].keys()
	ids.sort()
	if ids.is_empty():
		body.add_child(UI.label(tr_("Nothing to sell yet. Harvest something!"), 26))
	for id in ids:
		var price := GameModel.market_price(id, now)
		var pct := int(round((GameModel.demand(id, GameModel.day_of(now)) - 1.0) * 100))
		var trend := ("+%d%%" % pct) if pct >= 0 else ("%d%%" % pct)
		var n := m.count(id)
		var p := row(UI.item_tex(id), "%s ×%d" % [tr_(GameData.item_name(id)), n], tr_("%d coins each · today %s") % [price, trend], tr_("Sell 1"),
			func(): _sell(main, id, 1, tab), true, UI.MEADOW)
		var all := UI.button(tr_("All"), func(): _sell(main, id, mini(m.count(id), 200 - m.sold_today(id, Game.now())), tab), UI.WOOD_DARK)
		p.get_child(0).add_child(all)
		body.add_child(p)

## The traveling trader's windfall card, pinned to the top of the village stall while
## they're here: one good, a big premium, a live countdown, and a one-tap "sell all".
static func _merchant_card(main, offer: Dictionary) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color("#FFE7A3"), 20, 4, UI.WOOD_DARK))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UI.label(tr_("Traveling trader — today only!"), 26, UI.WOOD_DARK))
	var r := HBoxContainer.new()
	r.add_child(UI.icon_rect(UI.item_tex(offer["item"]), 72))
	var info := UI.label(tr_("Wants %s · %d coins each (×%.1f) · %s left") % [tr_(offer["name"]),
		int(offer["price"]), float(offer["mult"]), UI.fmt_time(float(offer["remaining"]))], 22, UI.INK, 700, false)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(info)
	v.add_child(r)
	var sellable := mini(Game.model.count(offer["item"]), int(offer["qty_left"]))
	var btn := UI.button(tr_("Sell %d for %d coins") % [sellable, sellable * int(offer["price"])] if sellable > 0 else tr_("Make some %s to sell") % tr_(offer["name"]),
		func(): _sell_merchant(main), UI.MEADOW if sellable > 0 else UI.WOOD_DARK)
	btn.disabled = sellable <= 0
	v.add_child(btn)
	return p

static func _sell_merchant(main) -> void:
	var err: String = Game.model.sell_to_merchant(9999, Game.now())
	if err != "":
		main.say_error(err)
		return
	Sfx.play("coins")
	main.hud.fly(UI.icon("coin"), main.hud.root.get_viewport_rect().size / 2, "coins")
	market(main, "village")

static func _sell(main, id: String, qty: int, tab: String) -> void:
	var err: String = Game.model.sell(id, qty, Game.now())
	if err != "":
		main.say_error(err)
		return
	Sfx.play("coins")
	main.hud.fly(UI.icon("coin"), main.hud.root.get_viewport_rect().size / 2, "coins")
	market(main, tab)

static func online_market(main, body: VBoxContainer) -> void:
	TradeScreens.market(main, body)

static func deliveries(main) -> void:
	var m: GameModel = Game.model
	if not m.is_unlocked(GameData.economy()["features"]["delivery_board"]):
		main.say_error("locked")
		return
	var body: VBoxContainer = main.hud.sheet(tr_("Village orders"), 0.8)
	var now := Game.now()
	m.refresh_deliveries(now)
	for i in m.s["deliveries"].size():
		var d: Dictionary = m.s["deliveries"][i]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 20, 3))
		var v := VBoxContainer.new()
		p.add_child(v)
		if d["items"].is_empty():
			v.add_child(UI.label(tr_("New order in %s") % UI.fmt_time(float(d["ready_at"]) - now), 26, UI.WOOD_DARK))
			body.add_child(p)
			continue
		var flow := HFlowContainer.new()
		for it in d["items"]:
			var have := m.count(it)
			var need := int(d["items"][it])
			var h := HBoxContainer.new()
			h.add_child(UI.icon_rect(UI.item_tex(it), 64))
			h.add_child(UI.label("%d/%d" % [mini(have, need), need], 26, UI.MEADOW if have >= need else UI.RED, 700, false))
			flow.add_child(h)
		v.add_child(flow)
		var r := HBoxContainer.new()
		var go := UI.button(tr_("Deliver · %d coins · %d XP") % [int(d["coins"]), int(d["xp"])], func():
			var err := m.fulfill_delivery(i, Game.now())
			if err != "": main.say_error(err)
			else:
				Sfx.play("coins")
				main.hud.fly(UI.icon("coin"), main.hud.root.get_viewport_rect().size / 2, "coins")
				deliveries(main), UI.MEADOW)
		go.disabled = not m.has_items(d["items"])
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(go)
		if Ads.can_show("double_order") and m.has_items(d["items"]):
			r.add_child(UI.button(tr_("Ad: ×2"), func():
				if await Ads.show_rewarded("double_order") and m.fulfill_delivery_doubled(i, Game.now()) == "": Sfx.play("coins")
				deliveries(main), UI.WHEAT))
		r.add_child(UI.button(tr_("Skip"), func(): m.skip_delivery(i, Game.now()); deliveries(main), UI.WOOD_DARK))
		v.add_child(r)
		body.add_child(p)

# ------------------------------------------------------------------ account + cloud

static func account_section(main, body: VBoxContainer) -> void:
	body.add_child(UI.label(tr_("Account"), 32, UI.RED, 600))
	if not Net.configured():
		body.add_child(UI.label(tr_("Playing offline. Your farm saves on this phone; online trading arrives in a later update."), 22, UI.WOOD_DARK))
		return
	if not Net.online:
		body.add_child(UI.label(tr_("You're offline. Your farm keeps working; we'll sync when you're back."), 22, UI.WOOD_DARK))
		body.add_child(UI.button(tr_("Try to connect"), func():
			await Net.connect_now()
			settings(main), UI.SKY))
		return
	var guest := Net.is_guest()
	body.add_child(UI.label(tr_("Signed in as a guest. Link an account so you never lose your farm.") if guest else tr_("Your account is linked. Progress is saved to the cloud."), 22))
	if guest:
		var h := HBoxContainer.new()
		for prov in [["apple", "Sign in with Apple"], ["google", "Sign in with Google"]]:
			var b := UI.button(tr_(prov[1]), func():
				if await Net.link_identity(prov[0]) != "": main.say_error("Could not reach the sign-in page")
				else: main.hud.toast(tr_("Finish signing in, then come back and tap Check")), UI.INK if prov[0] == "apple" else UI.SKY)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 22)
			h.add_child(b)
		body.add_child(h)
		body.add_child(UI.button(tr_("Check sign-in"), func():
			await Net.refresh_user()
			settings(main), UI.WOOD_DARK))
	body.add_child(UI.button(tr_("Sync now"), func():
		await Net.sync()
		main.hud.toast(tr_("Synced")), UI.MEADOW))

static func cloud_conflict(main, server: Dictionary) -> void:
	main.hud.queue_popup(func():
		var v: VBoxContainer = main.hud.popup(tr_("Two saves found"), UI.icon("settings"))
		v.add_child(UI.label(tr_("This farm was played on another device. Which progress do you want to keep?"), 26))
		v.add_child(UI.button(tr_("This device: %s") % CloudSync.summary(Game.model.s), func():
			main.hud.close_popup(v)
			Net.keep_local(server), UI.MEADOW))
		v.add_child(UI.button(tr_("Cloud: %s") % CloudSync.summary(server.get("data", {})), func():
			main.hud.close_popup(v)
			Net.adopt(server), UI.SKY)))

# ------------------------------------------------------------------ animals

static func animals(main, h: String) -> void:
	var m: GameModel = Game.model
	var b: Dictionary = GameData.buildings()[h]
	var kind: String = b["animal"]
	var info: Dictionary = GameData.animals()[kind]
	var now := Game.now()
	var body: VBoxContainer = main.hud.sheet("%s · %d/%d" % [tr_(b["name"]), m.s["animals"][h].size(), m.housing_capacity(h)], 0.85)
	var redo := func(): animals(main, h)
	var act := func(err: String, sfx: String):
		if err != "": main.say_error(err)
		else: Sfx.play(sfx); redo.call()
	var vet := HBoxContainer.new()
	vet.add_child(Portrait.make("vet", 100))
	var feed_name := ", ".join(info["feed"].keys().map(func(k): return "%d %s" % [int(info["feed"][k]), tr_(GameData.item_name(k))]))
	var tip := UI.label(tr_("Each %s eats %s and gives goods every %s. Happy animals (75+) give a bonus!") % [tr_(info["name"]), feed_name, UI.fmt_time(info["cycle_seconds"])], 22)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vet.add_child(tip)
	body.add_child(vet)
	var top := HBoxContainer.new()
	var tend := UI.button(tr_("Tend all"), func():
		var r := m.tend_all(h, Game.now())
		if r["collected"] + r["fed"] == 0 and r["error"] != "": main.say_error(r["error"])
		else:
			Sfx.play("collect")
			main.hud.toast(tr_("Collected %d · fed %d") % [r["collected"], r["fed"]])
			redo.call(), UI.MEADOW)
	tend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tend)
	top.add_child(UI.label(tr_("Feed: %d") % m.count("animal_feed"), 24, UI.WOOD_DARK, 700, false))
	body.add_child(top)
	for i in m.s["animals"][h].size():
		var st := m.animal_state(h, i, now)
		var hap := m.happiness(h, i, now)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 20, 3))
		var line := HBoxContainer.new()
		p.add_child(line)
		var pic := UI.icon_rect(UI.tex("res://assets/art/animals/%s.svg" % kind), 96)
		line.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		var status: String = {"hungry": tr_("Hungry"), "producing": tr_("Making goods: %s") % UI.fmt_time(float(m.s["animals"][h][i]["cycle_end"]) - now), "ready": tr_("Goods ready!")}[st]
		v.add_child(UI.label("%s %d · %s" % [tr_(info["name"]), i + 1, status], 24, UI.RED if st == "ready" else UI.INK, 600))
		var bar := ProgressBar.new()
		bar.value = hap
		bar.show_percentage = false
		bar.custom_minimum_size.y = 22
		bar.tooltip_text = tr_("Happiness %d") % hap
		v.add_child(bar)
		v.add_child(UI.label(tr_("Happiness %d%s") % [hap, tr_(" · happy bonus!") if hap >= 75 else ""], 20, UI.WOOD_DARK, 700, false))
		line.add_child(v)
		var btns := VBoxContainer.new()
		if st == "ready":
			btns.add_child(UI.button(tr_("Collect"), func(): act.call(m.collect_animal(h, i, Game.now()), "collect"), UI.MEADOW))
		elif st == "hungry":
			btns.add_child(UI.button(tr_("Feed"), func(): act.call(m.feed_animal(h, i, Game.now()), "plant"), UI.WHEAT))
		btns.add_child(UI.button(tr_("Pet"), func():
			act.call(m.pet_animal(h, i, Game.now()), "pet")
			main.hud.toast(tr_("So happy!")), UI.SKY, UI.icon("heart_hand")))
		line.add_child(btns)
		body.add_child(p)
	var ok := m.is_unlocked(info["unlock_level"])
	if m.s["animals"][h].size() < m.housing_capacity(h):
		body.add_child(row(UI.tex("res://assets/art/animals/%s.svg" % kind), tr_("Adopt a %s") % tr_(info["name"]), tr_("%d coins") % int(info["cost"]) if ok else tr_("Unlocks at level %d") % int(info["unlock_level"]),
			tr_("Adopt") if ok else LOCK, func(): act.call(m.buy_animal(h, Game.now()), "pet"), ok, UI.MEADOW))
	var levels: Array = b["levels"]
	var next := m.building_level(h) + 1
	if next < levels.size():
		body.add_child(UI.button(tr_("Bigger home: %d animals · %d coins") % [int(levels[next]["capacity"]), int(levels[next]["cost"])], func(): act.call(m.upgrade_building(h), "build"), UI.WOOD_DARK, UI.icon("coin")))

# ------------------------------------------------------------------ daily, achievements, events

static func _reward_text(r: Dictionary) -> String:
	var parts := []
	if r.has("coins"): parts.append("%d coins" % int(r["coins"]))
	if r.has("gems"): parts.append("%d gems" % int(r["gems"]))
	for it in r.get("items", {}): parts.append("%d %s" % [int(r["items"][it]), tr_(GameData.item_name(it))])
	if r.has("decor"): parts.append(tr_(GameData.cosmetics()[r["decor"]]["name"]))
	return ", ".join(parts)

static func daily(main, from_button := false) -> void:
	var m: GameModel = Game.model
	var today := m.daily_index(Game.now())
	if today < 0:
		if from_button: main.hud.toast(tr_("Come back tomorrow for your next gift!"))
		return
	main.hud.queue_popup(func():
		var v: VBoxContainer = main.hud.popup(tr_("Daily gift: day %d") % (today + 1), UI.icon("gift"))
		var g := GridContainer.new()
		g.columns = 4
		var rewards := GameData.daily_rewards()
		for i in rewards.size():
			var cell := PanelContainer.new()
			cell.add_theme_stylebox_override("panel", UI.box(UI.MEADOW.lightened(0.5) if i < today else (UI.WHEAT if i == today else Color.WHITE), 14, 3))
			cell.add_child(UI.label(tr_("Day %d\n%s") % [i + 1, _reward_text(rewards[i])], 18))
			cell.custom_minimum_size = Vector2(130, 110)
			g.add_child(cell)
		v.add_child(g)
		v.add_child(UI.button(tr_("Claim %s") % _reward_text(rewards[today]), func():
			m.claim_daily(Game.now())
			Sfx.play("coins")
			main.hud.fly(UI.icon("gift"), main.hud.root.get_viewport_rect().size / 2, "coins")
			main.hud.close_popup(v), UI.MEADOW)))

static func achievements(main) -> void:
	var m: GameModel = Game.model
	var body: VBoxContainer = main.hud.sheet(tr_("Achievements"), 0.85)
	for id in GameData.achievements():
		var a: Dictionary = GameData.achievements()[id]
		var have := mini(int(m.s["stats"].get(a["stat"], 0)), int(a["goal"]))
		var claimed: bool = id in m.s["achievements"]
		var done := m.achievement_done(id)
		body.add_child(row(UI.icon("trophy"), tr_(a["name"]), "%s · %d/%d · %s" % [tr_(a["desc"]), have, int(a["goal"]), _reward_text(a["reward"])],
			tr_("Claimed") if claimed else tr_("Claim"), func():
				if m.claim_achievement(id) == "": Sfx.play("coins")
				achievements(main), done and not claimed, UI.MEADOW))

static func events(main) -> void:
	var m: GameModel = Game.model
	var now := Game.now()
	var body: VBoxContainer = main.hud.sheet(tr_("Seasonal events"), 0.85)
	var list := GameModel.active_events(now)
	if list.is_empty():
		body.add_child(UI.label(tr_("No event right now. Check back soon!"), 26))
	for e in list:
		var head := HBoxContainer.new()
		head.add_child(Portrait.make(e["host"], 110))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label(tr_(e["name"]), 30, UI.RED, 600))
		v.add_child(UI.label(tr_(e["text"]), 22))
		v.add_child(UI.label(tr_("Until %s · featured items sell for ×%.1f at the stall") % [e["end"], float(e["sell_mult"])], 20, UI.WOOD_DARK))
		head.add_child(v)
		body.add_child(head)
		var p := m.event_progress(e["id"], now)
		var goal: Dictionary = e["goal"]["items"]
		for it in goal:
			var given := int(p["given"].get(it, 0))
			body.add_child(row(UI.item_tex(it), "%s %d/%d" % [tr_(GameData.item_name(it)), given, int(goal[it])], tr_("You have %d") % m.count(it), tr_("Give"),
				func():
					var err := m.contribute_event(e["id"], it, m.count(it), Game.now())
					if err != "": main.say_error(err)
					else: Sfx.play("collect")
					events(main), given < int(goal[it]) and m.count(it) > 0, UI.MEADOW))
		body.add_child(UI.button(tr_("Claim reward: %s") % _reward_text(e["reward"]) if not p["claimed"] else tr_("Reward claimed"), func():
			var err := m.claim_event(e["id"], Game.now())
			if err != "": main.say_error(err)
			else: Sfx.play("level_up"); events(main), UI.WHEAT))

## Everything that isn't part of walking around the valley, in one tidy grid.
static func menu(main) -> void:
	var body: VBoxContainer = main.hud.sheet(tr_("Menu"), 0.62)
	var g := GridContainer.new()
	g.columns = 3
	var items := [["orders", "Village orders"], ["gift", "Daily gift"], ["trophy", "Achievements"], ["friends", "Friends"],
		["market", "Market"], ["settings", "Settings"]]
	if not GameModel.active_events(Game.now()).is_empty(): items.insert(0, ["event", "Event!"])
	for it in items:
		var b := UI.button(tr_(it[1]), func(): open(main, it[0]), UI.CREAM, UI.icon({"event": "xp"}.get(it[0], it[0])))
		b.add_theme_color_override("font_color", UI.INK)
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size = Vector2(200, 170)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 72)
		g.add_child(b)
	body.add_child(g)
