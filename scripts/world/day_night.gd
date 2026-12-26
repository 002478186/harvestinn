## Day/night cycle: moves the sun, recolours sky/ambient/fog, and lights lamps, windows,
## stars and fireflies after dusk. Pure presentation: game timers stay real-time.
extends Node

signal hour_changed(hour: int)

var sun: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial
var lamps: Array[Dictionary] = []     # {mat: StandardMaterial3D, light: OmniLight3D}
var night_fx: Array[Node3D] = []      # stars, fireflies: visible at night only
var hour := 9.0
var forced := -1.0                    # dev: -- --hour=21
var indoor := false                   # inside a room: the lamps light it, not the sun
var _last_hour := -1
var waters: Array[ShaderMaterial] = []
var air: ShaderMaterial                # the screen pass: gaps and haze
var w: Node3D

## Colour keys through the day: hour -> [sky top, horizon, sun colour, sun energy, ambient energy]
const KEYS := [
	[0.0,  "#060C22", "#18224A", "#8FA8FF", 0.3, 0.16],
	[5.0,  "#1B2350", "#E0906A", "#FFB07A", 0.35, 0.3],
	[7.0,  "#6FB8EE", "#F7D6A8", "#FFE2B8", 1.1, 0.5],
	[12.0, "#5DB7F0", "#CDEBF7", "#FFF1D6", 1.45, 0.55],
	[17.0, "#5AA9E6", "#F4D0A0", "#FFD9A6", 1.2, 0.5],
	[19.0, "#3A3F78", "#F08A5C", "#FF9A5C", 0.55, 0.38],
	[21.0, "#0A1232", "#232A58", "#9FB2FF", 0.3, 0.18],
	[24.0, "#060C22", "#18224A", "#8FA8FF", 0.3, 0.16],
]

func _cfg() -> Dictionary:
	return GameData.economy()["day_night"]

func current_hour() -> float:
	if forced >= 0.0: return forced
	return GameModel.day_hour(Game.now())

func is_night() -> bool:
	return hour >= float(_cfg()["lamps_on"]) or hour < float(_cfg()["lamps_off"])

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hour="): forced = float(a.substr(7))

## One-time setup for the effects that live in the light, the air and the final picture.
func start_fx(world: Node3D) -> void:
	w = world
	if Fx.on(Fx.SUN):
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 60.0
		sun.directional_shadow_blend_splits = true
		sun.light_angular_distance = 1.2     # crisp where it touches, softer further away
		sun.shadow_blur = 1.4
		sun.shadow_opacity = 0.9
	if Fx.any([Fx.AO, Fx.FOG]):
		var q := MeshInstance3D.new()
		q.name = "Air"
		var m := QuadMesh.new()
		m.size = Vector2(2, 2)
		q.mesh = m
		air = Fx.material("air")
		air.render_priority = -100           # before labels, dust and flames
		q.material_override = air
		q.extra_cull_margin = 16384.0
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.layers = Fx.OVERLAY_LAYER
		world.add_child(q)
	if Fx.on(Fx.FOG): env.fog_enabled = false
	if Fx.on(Fx.FIRE):                       # bloom for the brightest things only
		env.glow_intensity = 0.9
		env.glow_bloom = 0.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		env.glow_hdr_threshold = 1.25
		env.glow_hdr_scale = 2.0
	if Fx.on(Fx.ACES):
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_white = 6.0
		env.tonemap_exposure = 1.0
		env.adjustment_saturation = 1.06
		env.adjustment_contrast = 1.0
		var g := Gradient.new()              # the grade: slightly cool shadows, warm highlights
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		g.colors = PackedColorArray([Color(0.0, 0.004, 0.02), Color(0.235, 0.25, 0.275), Color(0.615, 0.60, 0.58), Color(1.0, 0.985, 0.94)])
		var t := GradientTexture1D.new()
		t.gradient = g
		env.adjustment_color_correction = t

func _process(_dt: float) -> void:
	if sun == null: return
	hour = current_hour()
	var a: Array = KEYS[0]
	var b: Array = KEYS[1]
	for i in KEYS.size() - 1:
		if hour >= KEYS[i][0] and hour <= KEYS[i + 1][0]:
			a = KEYS[i]
			b = KEYS[i + 1]
	var t: float = (hour - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
	sky.sky_top_color = Color(a[1]).lerp(Color(b[1]), t)
	sky.sky_horizon_color = Color(a[2]).lerp(Color(b[2]), t)
	sky.ground_horizon_color = sky.sky_horizon_color
	sun.light_color = Color(a[3]).lerp(Color(b[3]), t)
	sun.light_energy = lerpf(a[4], b[4], t)
	env.ambient_light_energy = lerpf(a[5], b[5], t)
	env.fog_light_color = sky.sky_horizon_color
	if indoor:
		sun.light_energy *= 0.3
		env.ambient_light_energy *= 0.6
	# sun arc: rises east (hour 6), highest at noon, sets west (18); a cool moon light at night
	var day_t := (hour - 6.0) / 12.0
	var elev: float = sin(clampf(day_t, 0.0, 1.0) * PI) * 62.0 + 8.0 if day_t > 0.0 and day_t < 1.0 else 35.0
	sun.rotation_degrees = Vector3(-elev, -90.0 + day_t * 180.0 if day_t > 0.0 and day_t < 1.0 else 150.0, 0)
	if Fx.on(Fx.SUN) and day_t > 0.0 and day_t < 1.0:
		# low and ahead of the camera, so shadows fall long and towards you
		var arc := sin(day_t * PI)
		sun.rotation_degrees = Vector3(-(20.0 + arc * 20.0), 115.0 + day_t * 130.0, 0)
		var gold := 0.45 + 0.4 * smoothstep(13.0, 17.0, hour)
		sun.light_color = sun.light_color.lerp(Color("#FFC06A"), gold)
		if not indoor: sun.light_energy *= 1.35
		sky.sky_horizon_color = sky.sky_horizon_color.lerp(Color("#FFCF8A"), gold)
		sky.sky_top_color = sky.sky_top_color.lerp(Color("#8FA9C8"), gold * 0.6)
		env.ambient_light_energy *= 1.4
	if Fx.on(Fx.ACES): env.tonemap_exposure = 1.25 if is_night() else 1.0
	_guard(_dt)
	if air:
		air.set_shader_parameter("sun_dir", sun.global_basis.z)
		air.set_shader_parameter("haze", sky.sky_horizon_color.lerp(sun.light_color, 0.35) * (0.25 if is_night() else 0.8))
		air.set_shader_parameter("amount", 0.0 if indoor else 1.0)
		var pl: CharacterBody3D = w.player
		if pl: air.set_shader_parameter("stir", Vector3(pl.global_position.x, clampf(pl.velocity.length() * 0.12, 0.0, 0.7), pl.global_position.z))
	for m in waters:
		m.set_shader_parameter("daylight", clampf(sun.light_energy - 0.3, 0.0, 1.0) if not is_night() else 0.12)
		m.set_shader_parameter("sky_color", sky.sky_horizon_color.lerp(sky.sky_top_color, 0.6) * (0.35 if is_night() else 1.0))
	var night := is_night()
	for l in lamps:
		if l.has("mat"): l["mat"].emission_energy_multiplier = 2.5 if night else 0.2
		l["light"].visible = night and not indoor
	for n in night_fx: n.visible = night
	if int(hour) != _last_hour:
		_last_hour = int(hour)
		hour_changed.emit(_last_hour)

## Phones: draw the 3D view a little smaller (the HUD stays sharp), and if it still can't hold
## 50 fps for four seconds, step down: smaller again, then no screen pass.
var _slow := 0.0
var _step := 0
func _guard(dt: float) -> void:
	if not OS.has_feature("mobile") or not Fx.any(range(1, 13)): return
	var vp := get_viewport()
	if _step == 0:
		_step = 1
		vp.scaling_3d_scale = 0.8
	_slow = _slow + dt if Engine.get_frames_per_second() < 50 and Engine.time_scale == 1.0 else 0.0
	if _slow < 4.0 or _step > 2 or Time.get_ticks_msec() < 15000: return
	_slow = 0.0
	_step += 1
	if _step == 2: vp.scaling_3d_scale = 0.65
	elif w.has_node("Air"): w.get_node("Air").visible = false

## "8:15 pm" style clock for the HUD.
func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0) / 15 * 15
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, m, "am" if h < 12 else "pm"]
