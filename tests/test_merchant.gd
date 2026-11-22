extends TestCase

var m: GameModel

func setup() -> void:
	m = new_farm(1000.0)
	m.s["level"] = 6               # past the traveling_merchant unlock (4)

func test_merchant_offer_overpays_and_sells() -> bool:
	m._spawn_merchant(1000.0)
	var o := m.merchant_offer(1000.0)
	truthy(not o.is_empty(), "a merchant arrived")
	var base := GameData.item_price(o["item"])
	eq(o["price"], int(round(base * float(o["mult"]))), "price is base x mult")
	truthy(o["mult"] >= 2.0 and o["mult"] <= 3.0, "mult in range")
	# give the player plenty of the wanted good and sell 5
	m.add_items({o["item"]: 50}, true)
	var coins0 := int(m.s["coins"])
	eq(m.sell_to_merchant(5, 1000.0), "", "sold 5")
	eq(m.s["coins"], coins0 + o["price"] * 5, "paid the premium price")
	eq(m.merchant_offer(1000.0)["qty_left"], int(o["qty_left"]) - 5, "stock drops")
	return true

func test_merchant_sales_skip_the_daily_market_cap() -> bool:
	m._spawn_merchant(1000.0)
	var o := m.merchant_offer(1000.0)
	m.add_items({o["item"]: 50}, true)
	m.s["market"]["day"] = GameModel.day_of(1000.0)
	m.s["market"]["sold"] = {o["item"]: 199}      # ordinary market almost capped
	eq(m.sell_to_merchant(10, 1000.0), "", "merchant buys past the market cap")
	return true

func test_merchant_leaves_when_bought_out_or_expired() -> bool:
	m._spawn_merchant(1000.0)
	var o := m.merchant_offer(1000.0)
	m.add_items({o["item"]: 999}, true)
	m.sell_to_merchant(int(o["qty_left"]), 1000.0)
	truthy(m.merchant_offer(1000.0).is_empty(), "bought out: gone")
	m._spawn_merchant(2000.0)
	var dur := float(GameData.economy()["merchant"]["duration_seconds"])
	truthy(not m.merchant_offer(2000.0).is_empty(), "present during window")
	truthy(m.merchant_offer(2000.0 + dur + 1.0).is_empty(), "expired after the window")
	return true

func test_no_merchant_before_unlock() -> bool:
	m.s["level"] = 1
	m.s["merchant"] = {}
	m.s["merchant_check"] = 0.0
	for t in 20:
		m.merchant_tick(1000.0 + t * 100.0)
	truthy(m.s.get("merchant", {}).is_empty(), "locked until level 4")
	return true
