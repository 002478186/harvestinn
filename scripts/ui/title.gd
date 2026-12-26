## Title over the live valley: the logo settles in, "Tap to play" breathes, any tap or key starts.
extends Control

signal started

var _going := false

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(UI.CREAM, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var logo := TextureRect.new()
	logo.texture = preload("res://branding/wordmark.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_preset(Control.PRESET_TOP_WIDE)
	logo.offset_left = 50
	logo.offset_right = -50
	logo.offset_top = 330
	logo.offset_bottom = 540
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	var m: GameModel = Game.model
	if int(m.s["parcels"]) > 0: _line(tr("Level %d · %s") % [int(m.s["level"]), tr(m.rep_tier()["name"])], 560, 30)
	var go := _line(tr("Tap to play"), 860, 44)
	logo.pivot_offset = Vector2(310, 105)
	logo.scale = Vector2(0.8, 0.8)
	logo.create_tween().tween_property(logo, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := go.create_tween().set_loops()
	tw.tween_property(go, "modulate:a", 0.45, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(go, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)

func _line(text: String, y: float, size: int) -> Label:
	var l := UI.label(text, size, UI.INK, 700)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = y
	l.offset_bottom = y + size * 2.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _gui_input(e: InputEvent) -> void:
	if (e is InputEventScreenTouch or e is InputEventMouseButton) and e.pressed: start()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed: start()

func start() -> void:
	if _going: return
	_going = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # play begins at once; the title just fades behind it
	Sfx.play("click")
	started.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)
