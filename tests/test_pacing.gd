## Harvest chains, meal rushes and special guests.
extends TestCase

var m: GameModel

func setup() -> void:
	m = new_farm(0.0)

func _ripe_field() -> void:
	for i in 6: m.s["plots"][i] = {"crop": "wheat", "planted_at": 0.0, "ready_at": 1.0}

func test_chain_grows_pays_and_breaks() -> bool:
	_ripe_field()
	var got: Array = []
	m.event.connect(func(n, d): if n == "harvest": got.append([d["chain"], d["bonus"]]))
	var coins: int = m.s["coins"]
	for i in 6: m.harvest(i, 100.0 + i * 3.0)
	eq(got, [[1, 0], [2, 0], [3, 0], [4, 0], [5, 0], [6, 2]], "three seconds apart keeps the chain; a full field pays")
	eq(m.s["coins"] - coins, 2, "paid once")
	eq(m.end_chain(118.0), {}, "still alive inside the window")
	eq(m.end_chain(120.0), {"n": 6, "best": true}, "ends, and is the best yet")
	eq(m.end_chain(121.0), {}, "reported once")
	_ripe_field()
	m.harvest(0, 130.0)
	m.harvest(1, 140.0)
	eq(got[7], [1, 0], "a late harvest starts again")
	return true

func test_rushes_bring_guests_faster_then_go_quiet() -> bool:
	eq(GameModel.rush_at(12.5), "Lunch", "lunch")
	eq(GameModel.rush_at(14.0), "", "over at two")
	truthy(GameModel.guest_interval(240.0) < GameModel.guest_interval(0.0), "13:00 is busier than 9:00")
	return true

func _find(kind: String) -> Dictionary:
	m.s["stats"]["served"] = 5
	m.s["reputation"] = 10
	for k in 300:
		m.inn()["guests"].clear()
		m._spawn_guest(1000.0)
		var g: Dictionary = m.inn()["guests"][0]
		if g.get("kind", "") == kind: return g
	return {}

func test_hurried_guest_pays_more_but_leaves() -> bool:
	var g := _find("hurry")
	truthy(not g.is_empty(), "hurried guests turn up")
	eq(m.guest_value(g), int(round(m.order_value(g["order"]) * 1.5)), "pays half as much again")
	m.inn()["next_guest"] = 1e9
	m.tick_inn(1239.0)
	eq(m.inn()["guests"].size(), 1, "still waiting")
	m.tick_inn(1240.0)
	eq(m.inn()["guests"].size(), 0, "gone after four minutes")
	return true

func test_feast_guest_orders_more_and_waits() -> bool:
	var g := _find("feast")
	truthy(not g.is_empty(), "feasting guests turn up")
	truthy(g["order"].values().max() >= 2, "a big order")
	truthy(m.guest_value(g) > m.order_value(g["order"]), "pays extra")
	m.inn()["next_guest"] = 1e9
	m.tick_inn(900000.0)
	eq(m.inn()["guests"].size(), 1, "never storms off")
	return true

func test_nobody_hurries_while_you_are_away_or_new() -> bool:
	m.s["stats"]["served"] = 5
	for k in 200:
		m.inn()["guests"].clear()
		m._spawn_guest(1000.0)
		truthy(not m.inn()["guests"][0].has("kind"), "first tier: ordinary guests only")
	m.s["reputation"] = 10
	for k in 200:
		m.inn()["guests"].clear()
		m._spawn_guest(1000.0, false)
		truthy(m.inn()["guests"][0].get("kind", "") != "hurry", "offline arrivals never hurry")
	return true
