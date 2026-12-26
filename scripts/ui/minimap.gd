## Corner minimap: the valley around the farmer, turned with the camera so "up" on the map is
## always "up" on screen (a small N keeps your bearings). Shows the paths and pond, your fields
## (soil / growing / ready), the inn, the market and the buildings you own (a gold ring means
## something to collect), and a pulsing marker on the next thing to do, pinned to the edge with
## an arrow when it's off the map. A line underneath names it and how far it is.
## Tap the map to zoom out to the whole valley and back. Draw only; never changes the game.
class_name Minimap
extends Control

const World := preload("res://scripts/world/world.gd")

const SIZE := 210.0
const RANGES := [26.0, 40.0]          # metres from the centre to the edge: near, whole valley
const GRASS := Color("#8DC456")
const PATH := Color("#D8B67E")
const WATER := Color("#5FA8D3")
const SOIL := Color("#8A5A3B")
const GROWING := Color("#3F7A2C")
const READY := Color("#FFD54A")
## What World.next_kind() means, in words for the line under the map.
const NEXT_TEXT := {"parcel": "Buy the field for sale", "plot_empty": "Plant seeds in your field",
	"plot_ready": "Harvest your crops", "animal_ready": "Collect from your animals",
	"guest": "Serve a guest at the inn", "building_ready": "Collect from a workshop",
	"kitchen": "Cook with Basil at the inn", "stall": "Sell at Wren's stall"}

var world: Node3D
var rig: Node3D
var zoom := 0
var label: Label
var _t := 0.0

func _init(w: Node3D, r: Node3D) -> void:
	world = w
	rig = r
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP     # a tap zooms; it doesn't start the joystick
	label = UI.label("", 20, Color.WHITE, 700, true)
	label.add_theme_color_override("font_outline_color", UI.INK)
	label.add_theme_constant_override("outline_size", 7)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

## World point -> map pixel: relative to the farmer, turned by the camera yaw, in px per metre.
static func project(p: Vector3, center: Vector3, yaw: float, px_per_m: float, mid: Vector2) -> Vector2:
	return mid + Vector2(p.x - center.x, p.z - center.z).rotated(yaw) * px_per_m

## Where an off-map point gets pinned: on the map's edge (inset), along the line from the middle.
static func pin(p: Vector2, mid: Vector2, half: float) -> Vector2:
	var d := p - mid
	var m := maxf(absf(d.x), absf(d.y))
	return p if m <= half else mid + d * (half / m)

func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		zoom = 1 - zoom
		Sfx.play("click")
		accept_event()

func _process(dt: float) -> void:
	if not is_visible_in_tree() or world == null or world.player == null: return
	_t += dt
	queue_redraw()
	var kind: String = World.next_kind(Game.model, Game.now())
	var txt: String = tr(NEXT_TEXT.get(kind, "Everything's growing: explore!"))
	if kind != "" and world.beacon_at != Vector3.INF:
		var me: Vector3 = world.player.global_position
		var dist := Vector2(world.beacon_at.x - me.x, world.beacon_at.z - me.z).length()
		if dist >= 3.0: txt += " · %d m" % int(round(dist))
	label.text = txt

func _p(at: Vector3) -> Vector2:
	return project(at, world.player.global_position, rig.yaw, (SIZE / 2.0) / RANGES[zoom], size / 2.0)

func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out

func _rect(center: Vector3, w: float, d: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for c in [Vector3(-w, 0, -d), Vector3(w, 0, -d), Vector3(w, 0, d), Vector3(-w, 0, d)]:
		pts.append(_p(center + c * 0.5))
	draw_colored_polygon(pts, color)

func _icon(ic: String, at: Vector3, ready: bool) -> void:
	var s := 26.0 if zoom == 0 else 20.0
	var pt := _p(at)
	draw_circle(pt, s * 0.62, Color(1, 0.97, 0.88, 0.95))
	draw_texture_rect(UI.icon(ic), Rect2(pt - Vector2(s, s) / 2.0, Vector2(s, s)), false)
	if ready:
		draw_arc(pt, s * 0.72, 0.0, TAU, 28, READY, 3.5 + sin(_t * 6.0))

func _draw() -> void:
	if world == null or world.player == null: return
	var m: GameModel = Game.model
	var now := Game.now()
	var mid := size / 2.0
	var k: float = (SIZE / 2.0) / RANGES[zoom]
	draw_style_box(UI.box(GRASS, 22, 0), Rect2(Vector2.ZERO, size))
	for p in World.PATHS:
		_rect(p[0], p[1].x, p[1].y, PATH)
	draw_circle(_p(World.POND[0]), float(World.POND[1]) * k, WATER)
	draw_circle(_p(World.FOUNTAIN), 1.8 * k, WATER.lightened(0.3))
	# your fields, plot by plot
	for i in m.s["plots"].size():
		var pl: Dictionary = m.s["plots"][i]
		var col := SOIL
		if pl["crop"] != "":
			col = READY if m.plot_remaining(i, now) <= 0.0 else GROWING
		_rect(world.plot_pos(i), World.PLOT * 0.86, World.PLOT * 0.86, col)
	if world._parcel_sign != Vector3.INF:
		_icon("lock", world._parcel_sign, false)
	# places: the inn and market always, other buildings once you own them
	_icon("inn", World.BUILDINGS["inn"][2], m.building_has_ready("inn", now) or m.inn()["guests"].any(func(g): return m.has_items(g["order"])))
	_icon("market", World.MARKET[2], m.merchant_offer(now).size() > 0)
	for id in World.BUILDINGS:
		if id == "inn" or not m.s["buildings"].has(id): continue
		var housing: bool = GameData.buildings()[id].get("kind", "") == "housing"
		_icon("barn" if housing else "shop", World.BUILDINGS[id][2], m.building_has_ready(id, now))
	# the next thing to do: a pulsing marker, or an arrow on the edge when it's off the map
	if world.beacon_at != Vector3.INF:
		var tp := _p(world.beacon_at)
		var half := SIZE / 2.0 - 14.0
		var at := pin(tp, mid, half)
		if at == tp:
			var r := 8.0 + 2.5 * sin(_t * 5.0)
			draw_circle(at, r + 2.5, UI.INK)
			draw_circle(at, r, READY)
		else:
			var dir := (tp - mid).normalized()
			var tri := PackedVector2Array([at + dir * 12.0, at + dir.rotated(2.4) * 10.0, at + dir.rotated(-2.4) * 10.0])
			draw_colored_polygon(tri, READY)
			draw_polyline(_closed(tri), UI.INK, 2.5)
	# north, so you always know which way the valley lies
	var n := mid + Vector2(0, -1).rotated(rig.yaw) * (SIZE / 2.0 - 13.0)
	draw_circle(n, 11.0, Color(1, 1, 1, 0.85))
	var font := get_theme_font("font", "Label")
	draw_string(font, n + Vector2(-6.5, 6.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.INK)
	# the farmer, pointing the way they face
	var r_y: float = world.player.body.global_rotation.y if world.player.body else 0.0
	var f := Vector2(-sin(r_y), -cos(r_y)).rotated(rig.yaw)
	draw_circle(mid, 16.0, Color(1, 1, 1, 0.75))            # a halo so "you" pops out of the fields
	var arrow := PackedVector2Array([mid + f * 15.0, mid + f.rotated(2.5) * 11.0, mid - f * 4.0, mid + f.rotated(-2.5) * 11.0])
	draw_colored_polygon(arrow, UI.RED)
	draw_polyline(_closed(arrow), UI.INK, 3.0)
	draw_style_box(UI.box(Color(0, 0, 0, 0), 22, 4), Rect2(Vector2.ZERO, size))   # frame on top
