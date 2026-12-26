## The 3D valley: sky, ground, village buildings, fields you buy, crops that grow, NPCs.
## Owns no rules: it draws Game.model and turns "player is near X" into context actions.
extends Node3D

signal action_changed(label: String, icon: String)

const PLOT := 2.2                       # metres per plot
const FIELD_ORIGIN := Vector3(-8.0, 0.0, 6.0)
const PARCEL_STEP := Vector3(8.4, 0.0, 6.0)

## id -> [model path, scale, position, yaw degrees]. Buildings appear once owned.
const BUILDINGS := {
	"inn": ["village/building_tavern_red.gltf", 6.0, Vector3(0, 0, -15), 0],
	"mill": ["farm/S_Windmill.glb", 0.9, Vector3(17, 0, -17), -20],
	"bakery": ["village/building_home_A_red.gltf", 6.0, Vector3(13, 0, -5), -90],
	"jam_kitchen": ["village/building_home_B_red.gltf", 5.0, Vector3(21, 0, -5), -90],
	"craft_table": ["village/building_blacksmith_red.gltf", 5.0, Vector3(-24, 0, -17), 30],
	"soap_maker": ["village/building_watermill_red.gltf", 4.5, Vector3(-27, 0, -2), 90],
	"loom": ["village/building_lumbermill_red.gltf", 4.5, Vector3(-27, 0, 10), 90],
	"dairy": ["farm/S_SmallBarn.glb", 0.8, Vector3(27, 0, 10), -90],
	"coop": ["farm/S_ChickenCoop.glb", 1.6, Vector3(18, 0, 22), 0],
	"barn_stall": ["farm/S_Barn.glb", 0.75, Vector3(29, 0, 23), -90],
	"goat_pen": ["farm/S_OpenBarn.glb", 0.75, Vector3(18, 0, 33), 0],
	"sheep_pen": ["farm/S_OpenBarn.glb", 0.75, Vector3(29, 0, 33), 0],
}
const MARKET := ["village/building_market_red.gltf", 5.0, Vector3(-15, 0, -8), 30]
## Ground features, shared with the minimap so the map always matches the valley.
const PATHS := [[Vector3(0, 0.01, -6), Vector2(34, 6)], [Vector3(0, 0.01, 18), Vector2(4.5, 30)], [Vector3(16, 0.013, 17), Vector2(28, 4)]]   # dirt: square, lane to the fields, lane to the pens
const POND := [Vector3(-24, 0, 3), 7.0]
const FOUNTAIN := Vector3(0, 0, -5.5)
## NPC id -> [model, tint, position, what interacting opens]
const NPCS := {
	"innkeeper": ["Mage", Color("#7CC35A"), Vector3(-2.5, 0, -9.5), "inn"],
	"chef": ["Barbarian", Color("#FFFFFF"), Vector3(3.5, 0, -10), "kitchen"],
	"merchant": ["Rogue", Color("#4A6FD8"), Vector3(-13, 0, -3.5), "market"],
	"craftsperson": ["Barbarian", Color("#C49A6C"), Vector3(13.5, 0, -12), "shop"],
	"vet": ["Knight", Color("#8FD3F4"), Vector3(23, 0, 17), "animals"],
}
const CROP_SCALE := 0.85

var main: Node
var player: CharacterBody3D
var day := preload("res://scripts/world/day_night.gd").new()
var _plots: Array[Node3D] = []
var _dynamic: Node3D                     # rebuilt when land/buildings change
var _interact: Array[Dictionary] = []     # {pos, radius, label(): String, act(), icon}
var _interact_in: Array[Dictionary] = []  # same, for the interior you're in
var interiors := preload("res://scripts/world/interiors.gd").new()
const STOREHOUSE := Vector3(-17, 0, 12)
var _current: Dictionary = {}
var _npcs := {}
var _clock := 0.0
var _inside_clock := 0.0
var _beacon_clock := 0.0

func _ready() -> void:
	_environment()
	_ground()
	_scenery()
	_dynamic = Node3D.new()
	add_child(_dynamic)
	interiors.w = self
	add_child(interiors)
	for id in NPCS:
		var n: Array = NPCS[id]
		var c := Character3D.make(n[0], n[1])
		c.position = n[2]
		add_child(c)
		var tag := Label3D.new()
		tag.text = short_name(id)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, 3.0, 0)
		tag.font_size = 48
		tag.outline_size = 12
		tag.modulate = Color.WHITE
		tag.outline_modulate = UI.INK
		c.add_child(tag)
		_npcs[id] = c
	Game.event.connect(_on_event)
	rebuild()
	_soundscape()
	var life := preload("res://scripts/world/villagers.gd").new()
	life.w = self
	add_child(life)

func _on_event(name: String, d: Dictionary) -> void:
	if name in ["reset", "land", "building", "animal", "guest", "served", "rep_tier"] or name == "collect" and d.has("housing"):
		rebuild.call_deferred()
	if name in ["inventory", "sold"]: _build_stall.call_deferred()
	if interiors.kind != "" and name in ["job", "collect", "guest", "served", "room", "inventory", "reputation", "purchase", "building", "storage", "coins"]:
		interiors.build.call_deferred()
	elif name in ["plot", "harvest"]:
		_refresh_plot(int(d.get("index", -1)))

# ------------------------------------------------------------------ look and feel

func _environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color("#FFF1D6")
	sun.light_energy = 1.45
	sun.shadow_opacity = 0.85
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS   # half the shadow draws of 4 splits
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("#5DB7F0")
	sky.sky_horizon_color = Color("#CDEBF7")
	sky.ground_horizon_color = Color("#CDEBF7")
	sky.ground_bottom_color = Color("#7CC35A")
	sky.sun_angle_max = 20.0
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color("#DDEFF8")
	env.fog_density = 0.0018
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	day.sun = sun
	day.env = env
	day.sky = sky
	day.start_fx(self)
	add_child(day)
	_night_sky()

## Stars (a dome of tiny unshaded dots) and fireflies drifting over the meadows: night only.
func _night_sky() -> void:
	var stars := CPUParticles3D.new()
	stars.amount = 400
	stars.lifetime = 9999.0
	stars.preprocess = 1.0
	stars.explosiveness = 1.0
	stars.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	stars.emission_sphere_radius = 160.0
	stars.gravity = Vector3.ZERO
	stars.initial_velocity_max = 0.0
	stars.mesh = ball(0.35, 4)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color("#FFF8E0")
	stars.material_override = smat
	stars.position.y = 20.0
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)
	day.night_fx.append(stars)
	var flies := CPUParticles3D.new()
	flies.amount = 70
	flies.lifetime = 6.0
	flies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flies.emission_box_extents = Vector3(38, 1.2, 38)
	flies.position = Vector3(0, 1.4, 5)
	flies.gravity = Vector3(0, 0.05, 0)
	flies.initial_velocity_min = 0.2
	flies.initial_velocity_max = 0.6
	flies.spread = 180.0
	flies.mesh = ball(0.05, 4)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color("#E8FF8A")
	fmat.emission_enabled = true
	fmat.emission = Color("#E8FF8A")
	fmat.emission_energy_multiplier = 3.0
	flies.material_override = fmat
	add_child(flies)
	day.night_fx.append(flies)

## Positional ambience: birds in the trees by day, crickets in the fields at night,
## water at the pond and fountain, chatter spilling out of the inn door.
var _day_sounds: Array[AudioStreamPlayer3D] = []
var _night_sounds: Array[AudioStreamPlayer3D] = []

func _soundscape() -> void:
	for e in [["birds", Vector3(-20, 5, -20), -6.0, 0], ["birds", Vector3(24, 5, -18), -6.0, 0], ["birds", Vector3(-26, 5, 24), -6.0, 0], ["birds", Vector3(30, 5, 6), -6.0, 0],
			["crickets", Vector3(-4, 0.5, 14), -4.0, 1], ["crickets", Vector3(12, 0.5, 26), -4.0, 1], ["crickets", Vector3(-16, 0.5, -20), -4.0, 1],
			["water", Vector3(-24, 0.5, 3), -2.0, 2], ["water", Vector3(0, 1, -5.5), -10.0, 2], ["chatter", Vector3(0, 1.5, -11), -2.0, 2]]:
		var p := AudioStreamPlayer3D.new()
		p.stream = Sfx.loop_stream(e[0])
		p.bus = "Ambience"
		p.volume_db = e[2]
		p.unit_size = 7.0
		p.max_distance = 45.0
		p.position = e[1]
		add_child(p)
		p.play(randf() * 5.0)
		if e[3] == 0: _day_sounds.append(p)
		elif e[3] == 1: _night_sounds.append(p)

func _soundscape_tick() -> void:
	var night := day.is_night()
	for p in _day_sounds: p.stream_paused = night or interiors.kind != ""
	for p in _night_sounds: p.stream_paused = not night or interiors.kind != ""

## Low-poly sphere: the default SphereMesh is 64x32 segments (~4k triangles), far too many
## for 400 stars, fireflies, flowers and particles on a phone.
static func ball(radius: float, segments := 8) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = segments / 2
	return m

func _mat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

## Tilled earth: the plain colour, or the shared surface shader when its effects are on.
func _soil(color: Color) -> Material:
	var m := _mat(color)
	if not Fx.any([Fx.NOISE, Fx.NORMALS]): return m
	m.albedo_color = Toon.grade(color)
	if not _soils.has(color):
		_soils[color] = Fx.upgraded(m)
		_soils[color].set_shader_parameter("earth", 1.0)
	return _soils[color]
var _soils := {}

func _ground() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.noise = noise
	tex.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color("#3F7A2C"))
	ramp.set_color(1, Color("#86BF55"))
	tex.color_ramp = ramp
	var m := _mat(Color.WHITE)
	m.albedo_texture = tex
	m.uv1_scale = Vector3(30, 30, 1)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(180, 180)
	plane.mesh = pm
	plane.material_override = m
	add_child(plane)
	var fancy := Fx.any([Fx.NOISE, Fx.NORMALS, Fx.ROUGH])
	if fancy:   # paths are painted into the ground itself, so their edges can be ragged
		var rects := PackedVector4Array()
		for p in PATHS: rects.append(Vector4(p[0].x, p[0].z, p[1].x / 2.0, p[1].y / 2.0))
		plane.material_override = Fx.material("ground", {"grass_tex": tex, "rects": rects, "path_color": Toon.grade(Color("#D8B67E"))})
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(180, 1, 180)
	shape.shape = box
	shape.position.y = -0.5
	floor.add_child(shape)
	add_child(floor)
	# dirt paths: village square and the lane down to the fields
	for p in ([] if fancy else PATHS):
		var path := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = p[1]
		path.mesh = q
		path.position = p[0]
		path.material_override = _mat(Color("#D8B67E"))
		add_child(path)
	# invisible walls keep the player in the valley
	for w in [[Vector3(0, 2, -45), Vector3(100, 4, 1)], [Vector3(0, 2, 50), Vector3(100, 4, 1)], [Vector3(-42, 2, 0), Vector3(1, 4, 100)], [Vector3(42, 2, 0), Vector3(1, 4, 100)]]:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = w[1]
		cs.shape = b
		body.position = w[0]
		body.add_child(cs)
		add_child(body)

## Trees, hills, rocks, clouds and a well: deterministic, so the valley always looks the same.
func _scenery() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var trees := ["village/tree_single_A.gltf", "village/tree_single_B.gltf", "village/trees_A_medium.gltf", "village/trees_B_large.gltf"]
	for i in 70:
		var a := r.randf() * TAU
		var d := r.randf_range(38.0, 58.0)
		_place(trees[i % trees.size()], r.randf_range(5.0, 8.0), Vector3(cos(a) * d, 0, sin(a) * d), r.randf() * 360.0, i % 3 == 0)
	var placed := 0
	while placed < 55:   # inner belt: gives every view depth without blocking anything
		var a := r.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * r.randf_range(20.0, 36.0)
		if not _free_spot(p, 2.0): continue
		_place(trees[placed % trees.size()], r.randf_range(4.5, 7.0), p, r.randf() * 360.0, true)
		placed += 1
	for i in 10:
		var a2 := TAU * i / 10.0
		_place(["village/hills_A_trees.gltf", "village/hills_B_trees.gltf", "village/mountain_A_grass_trees.gltf"][i % 3], 22.0, Vector3(cos(a2) * 80, -1, sin(a2) * 80), r.randf() * 360.0)
	for p in [Vector3(-9, 0, 2), Vector3(11, 0, 3), Vector3(-20, 0, 22), Vector3(34, 0, -8), Vector3(-33, 0, -25), Vector3(-30, 0, 8)]:
		_place(["village/rock_single_A.gltf", "village/rock_single_C.gltf", "village/rock_single_E.gltf"][r.randi() % 3], 5.0, p, r.randf() * 360.0, true)
	_scatter_mesh(_tuft_mesh(), 4500, 1.0, r)
	var fr := RandomNumberGenerator.new()
	fr.seed = 19
	for col in ["#E8647C", "#F4F4F4", "#C38BE8", "#FF9E3D"]:   # wildflowers dotted through the grass
		_scatter_mesh(_flower_mesh(Color(col)), 150, 1.5, fr)
	_square()
	_pond(POND[0], POND[1])
	_place("farm/S_Well.glb", 1.3, Vector3(7, 0, -9), 0, true)
	for p in [Vector3(-5.5, 0, -10.5), Vector3(5.8, 0, -9.0)]:
		_place("village/barrel.gltf", 6.0, p, 0, true)
	_place("village/wheelbarrow.gltf", 6.0, Vector3(4, 0, 4), 40)
	for i in 8:
		var c := _place(["village/cloud_big.gltf", "village/cloud_small.gltf"][i % 2], 6.0, Vector3(r.randf_range(-60, 60), 28 + r.randf() * 8, r.randf_range(-60, 40)), r.randf() * 360.0)
		_no_shadow(c)
		var tw := c.create_tween().set_loops()
		tw.tween_property(c, "position:x", c.position.x + 40, 60 + r.randf() * 40).set_trans(Tween.TRANS_SINE)
		tw.tween_property(c, "position:x", c.position.x, 60 + r.randf() * 40).set_trans(Tween.TRANS_SINE)

## A pond with gently moving water (tiny shader: two scrolling sine ripples + fresnel tint).
func _pond(at: Vector3, radius: float) -> void:
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.05
	disc.radial_segments = 48
	water.mesh = disc
	water.position = at + Vector3(0, 0.03, 0)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 deep : source_color = vec4(0.20, 0.55, 0.78, 1.0);
uniform vec4 shallow : source_color = vec4(0.45, 0.80, 0.92, 1.0);
void fragment() {
	vec2 p = UV * 18.0;
	float w = sin(p.x + TIME * 1.3) * cos(p.y * 0.8 + TIME * 0.9) * 0.5 + 0.5;
	ALBEDO = mix(deep.rgb, shallow.rgb, w * 0.6 + 0.2);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	water.material_override = mat
	if Fx.any([Fx.MIRROR, Fx.CAUSTICS]):
		var wm := Fx.material("water", {"radius": radius, "centre": at})
		water.material_override = wm
		water.layers = Fx.OVERLAY_LAYER
		day.waters.append(wm)
		if Fx.on(Fx.MIRROR) and radius > 3.0:
			var mirror := preload("res://scripts/world/mirror.gd").new()
			mirror.setup(water.position.y + 0.025, wm, at, radius)
			add_child(mirror)
	add_child(water)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.2
	torus.outer_radius = radius + 0.6
	rim.mesh = torus
	rim.scale = Vector3(1, 0.25, 1)
	rim.position = at
	rim.material_override = _mat(Color("#B8A27A"))
	add_child(rim)
	for k in 7:
		var a := TAU * k / 7.0
		_place("village/rock_single_%s.gltf" % ["A", "C", "E"][k % 3], 2.5, at + Vector3(cos(a), 0, sin(a)) * (radius + 0.5), k * 50.0)

## Hide small details beyond `dist` metres from the camera (phones draw fewer triangles).
func _cull(n: Node, dist: float) -> void:
	for ch in n.get_children():
		if ch is GeometryInstance3D: ch.visibility_range_end = dist
		_cull(ch, dist)

func _no_shadow(n: Node) -> void:
	for ch in n.get_children():
		if ch is GeometryInstance3D: ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_no_shadow(ch)

## True where scenery may go (not on paths, fields, the square, buildings or the pond).
func _free_spot(p: Vector3, pad := 0.0) -> bool:
	if absf(p.x) < 3.5 + pad and p.z > -2 and p.z < 34: return false              # lane to the fields
	if p.z > -10 - pad and p.z < -1.5 + pad and absf(p.x) < 18 + pad: return false  # village square
	if p.x > -10 - pad and p.x < 9.5 + pad and p.z > 4 - pad and p.z < 36 + pad: return false
	if Vector2(p.x, p.z + 14).length() < 10 + pad: return false                     # inn
	if Vector2(p.x + 24, p.z - 3).length() < 8 + pad: return false                  # pond
	if p.x > 12 - pad and p.x < 36 + pad and p.z > 14 - pad and p.z < 40 + pad: return false   # animal paddock
	if absf(p.z - 17) < 3 + pad and p.x > 0 and p.x < 32: return false              # lane to the animals
	for id in BUILDINGS:
		var b: Vector3 = BUILDINGS[id][2]
		if Vector2(p.x - b.x, p.z - b.z).length() < 7 + pad: return false
	if Vector2(p.x - MARKET[2].x, p.z - MARKET[2].z).length() < 7 + pad: return false
	return true

## A grass tuft: 5 tapered blades, vertex-coloured dark at the root and sunlit at the tip.
## A tiny six-petal wildflower (petals + a golden eye), lying flat so the top-down camera
## reads the colour. Scattered sparsely in a few colours to break up the flat green.
func _flower_mesh(petal: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.16
	var eye := Color("#FFD54A")
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		var p0 := Vector3(cos(a0), 0, sin(a0)) * 0.13 + Vector3(0, y, 0)
		var p1 := Vector3(cos(a1), 0, sin(a1)) * 0.13 + Vector3(0, y, 0)
		for v in [[Vector3(0, y, 0), eye], [p0, petal], [p1, petal]]:
			st.set_color(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	st.set_material(mat)
	return st.commit()

func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for k in 5:
		var a := TAU * k / 5.0 + r.randf() * 0.6
		var base := Vector3(cos(a), 0, sin(a)) * 0.06
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		var tip := base * 3.0 + Vector3(0, r.randf_range(0.35, 0.6), 0)
		for v in [[base - side, Color("#3E7A2A")], [base + side, Color("#3E7A2A")], [tip, Color("#8DC456")]]:
			st.set_color(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var sh := Shader.new()   # wind: tips sway, roots stay put; phase drifts across the valley
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 1.6 + w.x * 0.3 + w.z * 0.2) * 0.6 + sin(TIME * 2.7 + w.z * 0.5) * 0.4;
	VERTEX.x += gust * 0.09 * VERTEX.y;
	VERTEX.z += cos(TIME * 1.2 + w.x * 0.25) * 0.05 * VERTEX.y;
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 1.0; }"""
	if Fx.on(Fx.SSS):   # blades glow when the sun is behind them
		sh.code = sh.code.replace("ROUGHNESS = 1.0;", "ROUGHNESS = 1.0; BACKLIGHT = COLOR.rgb * vec3(1.3, 1.2, 0.4);")
	var mat := ShaderMaterial.new()
	mat.shader = sh
	st.set_material(mat)
	return st.commit()

func _scatter_mesh(mesh: Mesh, count: int, scale: float, r: RandomNumberGenerator) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var xf: Array[Transform3D] = []
	while xf.size() < count:
		var p := Vector3(r.randf_range(-40, 40), 0, r.randf_range(-40, 46))
		if _free_spot(p): xf.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * scale * r.randf_range(0.6, 1.4)), p))
	mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 32.0        # grass far from the camera isn't drawn
	inst.visibility_range_end_margin = 4.0
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(inst)

## The village square: fountain, lamp posts, flower beds, market clutter.
func _square() -> void:
	var f := MeshInstance3D.new()
	var basin := CylinderMesh.new()
	basin.top_radius = 1.8
	basin.bottom_radius = 2.0
	basin.height = 0.6
	f.mesh = basin
	f.position = Vector3(0, 0.3, -5.5)
	f.material_override = _mat(Color("#C9C2B4"))
	add_child(f)
	_pond(Vector3(0, 0.55, -5.5), 1.55)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.35
	cm.height = 1.8
	col.mesh = cm
	col.position = Vector3(0, 1.2, -5.5)
	col.material_override = _mat(Color("#B5AC9C"))
	add_child(col)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.0
	shape.height = 1.2
	cs.shape = shape
	body.add_child(cs)
	body.position = Vector3(0, 0.6, -5.5)
	add_child(body)
	for p in [Vector3(-4, 0, -2), Vector3(4, 0, -2), Vector3(-12, 0, -2), Vector3(12, 0, -2), Vector3(-11, 0, 4.5), Vector3(11, 0, 4.5)]:
		_lamp(p)
	for p in [Vector3(-8, 0, -1.2), Vector3(8, 0, -1.2), Vector3(-4.5, 0, -12.5), Vector3(4.5, 0, -12.5)]:
		_flowerbed(p)

func _lamp(at: Vector3) -> void:
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.07
	pm.bottom_radius = 0.1
	pm.height = 2.6
	post.mesh = pm
	post.position = at + Vector3(0, 1.3, 0)
	post.material_override = _mat(Color("#4A2F1F"))
	add_child(post)
	var bulb := MeshInstance3D.new()
	bulb.mesh = ball(0.22, 12)
	bulb.position = at + Vector3(0, 2.7, 0)
	var glow := _mat(Color("#FFE29A"))
	glow.emission_enabled = true
	glow.emission = Color("#FFD27A")
	glow.emission_energy_multiplier = 1.5
	bulb.material_override = glow
	add_child(bulb)
	if Fx.on(Fx.FIRE):   # a real flame in the lantern after dusk
		bulb.scale = Vector3.ONE * 0.55
		var fl := Fx.flame(Vector2(0.7, 1.05))
		fl.position = at + Vector3(0, 2.6, 0)
		add_child(fl)
		day.night_fx.append(fl)
	var light := OmniLight3D.new()
	light.light_color = Color("#FFC870")
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.position = at + Vector3(0, 2.6, 0)
	add_child(light)
	day.lamps.append({"mat": glow, "light": light})

func _flowerbed(at: Vector3) -> void:
	var bed := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 0.3, 1.0)
	bed.mesh = bm
	bed.position = at + Vector3(0, 0.15, 0)
	bed.material_override = _mat(Color("#7A4E2D"))
	add_child(bed)
	var colors := [Color("#E83A5F"), Color("#F2B84B"), Color("#C97BB5"), Color("#FFFFFF"), Color("#F07F1E")]
	for k in 10:
		var fl := MeshInstance3D.new()
		fl.mesh = ball(0.13, 8)
		fl.scale.y = 0.77
		fl.position = at + Vector3(-1.0 + (k % 5) * 0.5, 0.42, -0.25 + (k / 5) * 0.5)
		fl.material_override = _mat(colors[k % colors.size()], 0.6)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fl)

## Instances a model; `solid` adds a box collider from its bounds so you can't walk through it.
func _place(path: String, scale: float, pos: Vector3, yaw: float, solid := false, parent: Node3D = null) -> Node3D:
	var ps: PackedScene = load("res://assets/3d/" + path) if ResourceLoader.exists("res://assets/3d/" + path) else null
	if ps == null: push_warning("missing model " + path)
	var n: Node3D = ps.instantiate() if ps else Node3D.new()
	n.scale = Vector3.ONE * scale
	n.position = pos
	n.rotation_degrees.y = yaw
	(parent if parent else self).add_child(n)
	if solid:   # box collider from the (scaled) bounds, same position/rotation as the model
		var box := _bounds(n)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(box.size.x * 0.85, 0.4), maxf(box.size.y, 1.0), maxf(box.size.z * 0.85, 0.4))
		cs.shape = shape
		cs.position = box.get_center()
		body.add_child(cs)
		body.position = pos
		body.rotation_degrees.y = yaw
		(parent if parent else self).add_child(body)
	return n

## Local-space AABB of every mesh under `n` (in n's parent scale).
func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack := [[n, Transform3D.IDENTITY.scaled(n.scale)]]
	while not stack.is_empty():
		var cur = stack.pop_back()
		var node: Node = cur[0]
		var t: Transform3D = cur[1]
		if node != n and node is Node3D: t = t * (node as Node3D).transform
		if node is MeshInstance3D and node.mesh:
			var b: AABB = t * node.mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
		for c in node.get_children(): stack.append([c, t])
	return out

# ------------------------------------------------------------------ dynamic world

func rebuild() -> void:
	for c in _dynamic.get_children(): c.queue_free()
	day.lamps = day.lamps.filter(func(l): return l.has("mat"))   # building lights are rebuilt below
	_plots.clear()
	_interact.clear()
	_parcel_sign = Vector3.INF
	var m: GameModel = Game.model
	# the inn + market are always there
	_building("inn", true)
	_place(MARKET[0], MARKET[1], MARKET[2], MARKET[3], true, _dynamic)
	_add("Open market", MARKET[2] + Vector3(2, 0, 4), 4.0, func(): Screens.market(main), "market")
	_build_stall()
	for id in BUILDINGS:
		if id != "inn": _building(id, m.owns_building(id))
	_terrace(m)
	_animals(m)
	_place("farm/S_Silo.glb", 0.55, STOREHOUSE, 0, true, _dynamic)
	_place("village/crate_A_big.gltf", 6.0, STOREHOUSE + Vector3(2.2, 0, 1.6), 20, false, _dynamic)
	_place("village/sack.gltf", 6.0, STOREHOUSE + Vector3(-2.0, 0, 1.8), 0, false, _dynamic)
	_add("Enter the storehouse", STOREHOUSE + Vector3(0, 0, 3.2), 2.8, func(): main.enter_interior("storehouse", STOREHOUSE + Vector3(0, 0, 3.5)), "barn")
	# fields
	for p in int(m.s["parcels"]):
		_parcel(p, true)
	for i in m.s["plots"].size():
		var n := Node3D.new()
		n.position = plot_pos(i)
		var soil := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(PLOT - 0.25, 0.18, PLOT - 0.25)
		soil.mesh = bm
		soil.position.y = 0.05
		soil.material_override = _soil(Color("#7A4E2D"))
		n.add_child(soil)
		for k in 3:   # furrows
			var f := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(PLOT - 0.5, 0.05, 0.12)
			f.mesh = fm
			f.position = Vector3(0, 0.16, -0.6 + k * 0.6)
			f.material_override = _soil(Color("#5E3A20"))
			n.add_child(f)
		var tl := Label3D.new()
		tl.name = "Timer"
		tl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tl.position.y = 2.2
		tl.font_size = 28
		tl.pixel_size = 0.004
		tl.no_depth_test = true
		tl.outline_size = 8
		tl.outline_modulate = UI.INK
		n.add_child(tl)
		_dynamic.add_child(n)
		_plots.append(n)
		var idx: int = i
		_add(func(): return _plot_label(idx), n.position, PLOT * 0.75, func(): main.plot_action(idx), "farm")
		_interact[-1]["plot"] = idx
		_refresh_plot(i)
	_mark_selection.call_deferred()   # keep the selection across rebuilds
	var next := m.next_parcel()
	if not next.is_empty():
		_parcel(int(m.s["parcels"]), false)
		var sign_pos := parcel_origin(int(m.s["parcels"])) + Vector3(PLOT * 1.5, 0, -0.8)
		_parcel_sign = sign_pos
		_add(func(): return ("Buy this field · %d" % int(next["cost"])) if m.is_unlocked(next["unlock_level"]) else "Field unlocks at level %d" % int(next["unlock_level"]),
			sign_pos, 3.5, func(): main.buy_field(), "coin")
	# NPC chats
	for id in NPCS:
		var who := short_name(id)
		var opens: String = NPCS[id][3]
		_add("Talk to " + who, NPCS[id][2], 2.6, func(): main.talk_to(id, opens), "friends")

const TABLES := [Vector3(-6, 0, -6.5), Vector3(6, 0, -6.5), Vector3(-9.5, 0, -10.5), Vector3(9.5, 0, -10.5), Vector3(-3, 0, -3.5), Vector3(3, 0, -3.5)]

const ANIMAL_MODELS := {"cow": ["animals/SK_Cow.glb", 0.22], "sheep": ["animals/SK_Sheep.glb", 0.3], "goat": ["animals/SK_Goat.glb", 0.25], "chicken": ["animals/SK_Chicken.glb", 0.27]}

## Every adopted animal wanders in front of its home; a "!" floats over ones with goods ready.
func _animals(m: GameModel) -> void:
	var now := Game.now()
	for h in m.s["animals"]:
		var home: Vector3 = BUILDINGS[h][2] + Vector3(0, 0, 5.5).rotated(Vector3.UP, deg_to_rad(BUILDINGS[h][3]))
		for i in m.s["animals"][h].size():
			var kind: String = m.s["animals"][h][i]["type"]
			var a: Node3D = _place(ANIMAL_MODELS[kind][0], ANIMAL_MODELS[kind][1], Vector3.ZERO, 0, false, _dynamic)
			if kind == "goat": a.scale.y *= 0.82   # the deer-based goat is leggy: stockier reads as goat
			var start := home + Vector3(-2.0 + (i % 3) * 2.0, 0, (i / 3) * 1.8)
			a.position = start
			_wander(a, start)
			_voice(a, kind)
			var st := m.animal_state(h, i, now)
			if st != "producing":   # what it wants floats above it: its goods, or a feed bag
				var want := Sprite3D.new()
				want.texture = UI.item_tex(GameData.animals()[kind]["products"][0]["item"] if st == "ready" else GameData.animals()[kind]["feed"].keys()[0])
				want.pixel_size = 0.006 / a.scale.x
				want.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				want.no_depth_test = true
				want.position = Vector3(0, 1.9 / a.scale.y, 0)
				a.add_child(want)
				var bob := want.create_tween().set_loops()
				bob.tween_property(want, "position:y", want.position.y + 0.25 / a.scale.y, 0.5).set_trans(Tween.TRANS_SINE)
				bob.tween_property(want, "position:y", want.position.y, 0.5).set_trans(Tween.TRANS_SINE)
			var hh: String = h
			var ii: int = i
			var an: Node3D = a
			_add(func(): return _animal_label(hh, ii), start, 1.9, func(): main.tend_animal(hh, ii, an), "heart_hand")
			_interact[-1]["node"] = a
			_interact[-1]["animal"] = [h, i]
		_pen_fence(home)

const VOICES := {"chicken": "cluck", "cow": "moo", "sheep": "baa", "goat": "bleat"}

## Every so often an animal speaks up (positional, so the paddock sounds alive as you pass).
func _voice(a: Node3D, kind: String) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx._stream(VOICES.get(kind, "pet"))
	p.bus = "SFX"
	p.volume_db = -6.0
	p.unit_size = 5.0
	p.max_distance = 30.0
	a.add_child(p)
	var t := Timer.new()
	t.wait_time = randf_range(7.0, 18.0)
	t.autostart = true
	t.timeout.connect(func():
		t.wait_time = randf_range(9.0, 22.0)
		if Sfx.sfx_on:
			p.pitch_scale = randf_range(0.9, 1.1)
			p.play())
	a.add_child(t)

## Walk-up care: collect when ready, feed when hungry, otherwise a pat on the head.
func _animal_label(h: String, i: int) -> String:
	var m: GameModel = Game.model
	var kind: Dictionary = GameData.animals()[m.s["animals"][h][i]["type"]]
	match m.animal_state(h, i, Game.now()):
		"ready": return tr("Collect %s") % GameData.item_name(kind["products"][0]["item"])
		"hungry":
			var f: String = kind["feed"].keys()[0]
			return tr("Feed %s · %d %s") % [tr(kind["name"]), int(kind["feed"][f]), GameData.item_name(f)]
	return tr("Pet the %s") % tr(kind["name"])

## A low fence around each yard, open at the front so you can walk in.
func _pen_fence(home: Vector3) -> void:
	var c := home + Vector3(0, 0, 0.9)
	var half := Vector2(3.6, 2.5)
	for k in 3:
		_no_shadow(_place("village/fence_wood_straight.gltf", 2.0, c + Vector3(-half.x + 1.2 + k * 2.4, 0, -half.y), 90, false, _dynamic))
	for sx in [-1, 1]:
		for k in 2:
			_no_shadow(_place("village/fence_wood_straight.gltf", 2.0, c + Vector3(sx * half.x, 0, -half.y + 1.25 + k * 2.5), 0, false, _dynamic))
		_no_shadow(_place("village/fence_wood_straight.gltf", 2.0, c + Vector3(sx * (half.x - 1.2), 0, half.y), 90, false, _dynamic))

func _wander(a: Node3D, start: Vector3) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(start.x * 100 + start.z)
	var hen := a.scale.x > 0.26
	var tw := a.create_tween().set_loops()
	var from := start
	for k in 4:
		var to := start + Vector3(r.randf_range(-1.6, 1.6), 0, r.randf_range(-1.2, 1.2))
		var f := from
		tw.tween_callback(func(): a.rotation.y = atan2(to.x - f.x, to.z - f.z))   # models face +Z
		tw.tween_method(func(t: float):
			a.position = f.lerp(to, t)
			a.rotation.z = sin(t * TAU * 4.0) * 0.07, 0.0, 1.0, r.randf_range(2.5, 4.5))
		if hen:
			tw.tween_property(a, "rotation:x", 0.5, 0.15)
			tw.tween_property(a, "rotation:x", 0.0, 0.2)
		tw.tween_interval(r.randf_range(1.0, 3.0))
		from = to
	tw.tween_method(func(t: float): a.position = from.lerp(start, t), 0.0, 1.0, 2.0)

## Café tables in front of the inn: one per unlocked table, with the waiting guests seated.
func _terrace(m: GameModel) -> void:
	for t in mini(int(m.rep_tier()["tables"]), 2):
		var at: Vector3 = TABLES[t]
		_place("restaurant/table_round_A.gltf", 0.55, at, 0, true, _dynamic)
		_place("restaurant/chair_A.gltf", 1.0, at + Vector3(0, 0, 1.2), 180, false, _dynamic)


func _building(id: String, owned: bool) -> void:
	var b: Array = BUILDINGS[id]
	var info: Dictionary = GameData.buildings().get(id, {})
	if owned:
		var n := _place(b[0], b[1], b[2], b[3], true, _dynamic)
		var door: Vector3 = b[2] + Vector3(0, 0, 5).rotated(Vector3.UP, deg_to_rad(b[3]))
		var label := "Enter the inn" if id == "inn" else ("Enter the %s" % info.get("name", id) if info.get("kind") == "workshop" else "Visit the %s" % info.get("name", id))
		_add(label, door, 3.5, func(): main.open_building(id, door), "inn" if id == "inn" else "shop")
		var warm := OmniLight3D.new()          # windows glow after dusk
		warm.light_color = Color("#FFB860")
		warm.light_energy = 2.2
		warm.omni_range = 8.0
		warm.position = b[2] + Vector3(0, 2.2, 3.2).rotated(Vector3.UP, deg_to_rad(b[3]))
		_dynamic.add_child(warm)
		day.lamps.append({"light": warm})
		_ready_marker(n, id)
	elif Game.model.is_unlocked(info.get("unlock_level", 99)):
		var site := Node3D.new()
		site.position = b[2]
		_dynamic.add_child(site)
		_place("village/crate_open.gltf", 6.0, Vector3(-1, 0, 0), 20, false, site)
		_place("village/sack.gltf", 6.0, Vector3(1, 0, 0.5), 0, false, site)
		var tag := Label3D.new()
		tag.text = "%s\n%d coins" % [info.get("name", id), int(info["levels"][0]["cost"])]
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position.y = 2.5
		tag.font_size = 40
		tag.outline_size = 10
		tag.outline_modulate = UI.INK
		site.add_child(tag)
		_add("Build %s · %d" % [info.get("name", id), int(info["levels"][0]["cost"])], b[2], 3.5, func(): main.build_here(id), "shop")

## A bouncing star over buildings with finished goods.
func _ready_marker(n: Node3D, id: String) -> void:
	var star := Label3D.new()
	star.text = "★"
	star.font_size = 120
	star.modulate = UI.WHEAT
	star.outline_size = 16
	star.outline_modulate = UI.INK
	star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	star.position = Vector3(0, 9, 0) / n.scale.x
	star.name = "Ready"
	star.visible = false
	star.set_meta("building", id)
	n.add_child(star)
	var tw := star.create_tween().set_loops()
	tw.tween_property(star, "position:y", star.position.y + 0.3 / n.scale.x * 3, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(star, "position:y", star.position.y, 0.6).set_trans(Tween.TRANS_SINE)

func _parcel(p: int, owned: bool) -> void:
	var o := parcel_origin(p)
	var size := Vector3(PLOT * 3, 0, PLOT * 2)
	if not owned:
		var meadow := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(size.x, size.z)
		meadow.mesh = pm
		meadow.position = o + size / 2 + Vector3(0, 0.02, 0)
		meadow.material_override = _mat(Color("#A8D673"))
		_dynamic.add_child(meadow)
		var sign := Label3D.new()
		sign.text = "FOR SALE"
		sign.font_size = 72
		sign.outline_size = 16
		sign.modulate = UI.WHEAT
		sign.outline_modulate = UI.INK
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position = o + Vector3(size.x / 2, 2.2, -0.8)
		_dynamic.add_child(sign)
		_place("village/crate_A_big.gltf", 6.0, o + Vector3(size.x / 2, 0, -0.8), 0, false, _dynamic)
	# wooden fence around the field (gap at the front for the gate)
	var seg := 2.3
	for side in 2:
		for k in int(size.x / seg):
			_no_shadow(_place("village/fence_wood_straight.gltf", 2.0, o + Vector3(seg * (k + 0.5), 0, -0.4 if side == 0 else size.z + 0.4), 90, false, _dynamic))
	for k in int(size.z / seg):
		_no_shadow(_place("village/fence_wood_straight.gltf", 2.0, o + Vector3(-0.4, 0, seg * (k + 0.5)), 0, false, _dynamic))

func parcel_origin(p: int) -> Vector3:
	return FIELD_ORIGIN + Vector3((p % 2) * PARCEL_STEP.x, 0, (p / 2) * PARCEL_STEP.z)

func plot_pos(i: int) -> Vector3:
	var per := GameModel.plots_per_parcel()
	var k := i % per
	return parcel_origin(i / per) + Vector3(PLOT * (0.5 + k % 3), 0, PLOT * (0.5 + k / 3))

# ------------------------------------------------------------------ plot selection

## Tap plots to select several, then plant or harvest them all at once (mix crops by
## planting one selection, then another). Selected plots get a golden frame.
var selected: Array[int] = []
signal selection_changed(selected: Array[int])

## The plot under a screen point (ray onto the ground), or -1.
func plot_at_screen(pos: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null or interiors.kind != "": return -1
	var o := cam.project_ray_origin(pos)
	var n := cam.project_ray_normal(pos)
	if n.y >= -0.01: return -1
	var hit := o + n * (-o.y / n.y)
	for i in _plots.size():
		var p := _plots[i].position
		if absf(hit.x - p.x) < PLOT / 2.0 and absf(hit.z - p.z) < PLOT / 2.0: return i
	return -1

func toggle_select(i: int) -> void:
	if i in selected: selected.erase(i)
	else: selected.append(i)
	_mark_selection()

func select_all_empty() -> void:
	selected.clear()
	for i in Game.model.s["plots"].size():
		if Game.model.s["plots"][i]["crop"] == "": selected.append(i)
	_mark_selection()

func clear_selection() -> void:
	selected.clear()
	_mark_selection()

func _mark_selection() -> void:
	selected = selected.filter(func(i): return i < _plots.size())
	for i in _plots.size():
		var old := _plots[i].get_node_or_null("Sel")
		if i in selected and old == null:
			var f := MeshInstance3D.new()
			f.name = "Sel"
			var bm := BoxMesh.new()
			bm.size = Vector3(PLOT - 0.05, 0.16, PLOT - 0.05)   # peeks out around the soil as a frame
			f.mesh = bm
			f.position.y = 0.03
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color("#FFD54A")
			f.material_override = m
			_plots[i].add_child(f)
			f.scale = Vector3(0.8, 1, 0.8)
			f.create_tween().tween_property(f, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif not i in selected and old:
			old.queue_free()
	selection_changed.emit(selected)

# ------------------------------------------------------------------ next-thing beacon

var _parcel_sign := Vector3.INF
var _beacon: Node3D
var beacon_at := Vector3.INF          # where the beacon points (INF = nothing to do right now)

## What the player should do next, as a kind: the tutorial step decides, then a priority list.
static func next_kind(m: GameModel, now: float) -> String:
	var st := m.tutorial_step()
	if not st.is_empty():
		if st["goal"] is String: return ""
		return {"parcels": "parcel", "planted": "plot_empty", "cooked": "kitchen", "harvests": "plot_ready", "served": "guest", "sold": "stall"}.get(st["goal"]["stat"], "")
	for i in m.s["plots"].size():
		if m.s["plots"][i]["crop"] != "" and m.plot_remaining(i, now) <= 0.0: return "plot_ready"
	for h in m.s["animals"]:
		if m.animals_ready(h, now) > 0: return "animal_ready"
	for g in m.inn()["guests"]:
		if m.has_items(g["order"]): return "guest"
	for b in m.s["buildings"]:
		if m.building_has_ready(b, now) and b != "kitchen": return "building_ready"
	for i in m.s["plots"].size():
		if m.s["plots"][i]["crop"] == "": return "plot_empty"
	return ""

func _beacon_target() -> Vector3:
	var m: GameModel = Game.model
	var now := Game.now()
	var kind := next_kind(m, now)
	if kind == "": return Vector3.INF
	var inn_door: Vector3 = BUILDINGS["inn"][2] + Vector3(0, 0, 5)
	if kind in ["kitchen", "guest"]:
		if interiors.kind == "inn":
			if kind == "kitchen": return interiors.ORIGIN + Vector3(-3.1, 0, -5.2)
			for g in m.inn()["guests"]:
				if kind == "guest" and (m.has_items(g["order"]) or not m.tutorial_step().is_empty()): return interiors.table_pos(g["char"]) + Vector3(0, 0, 1.9)
			return Vector3.INF
		if interiors.kind != "": return interiors.exit_spot() if not m.tutorial_step().is_empty() else Vector3.INF
		return inn_door
	if interiors.kind != "":   # outdoor target while inside: only nudge to the door during the tutorial
		return interiors.exit_spot() if not m.tutorial_step().is_empty() else Vector3.INF
	var pp := player.global_position
	match kind:
		"parcel": return _parcel_sign
		"stall":
			for it in _interact:
				if it.has("stall"): return it["pos"]
			return MARKET[2] + Vector3(2, 0, 4)
		"plot_ready", "plot_empty":
			var best := Vector3.INF
			for i in _plots.size():
				var p: Dictionary = m.s["plots"][i]
				var ok: bool = p["crop"] == "" if kind == "plot_empty" else p["crop"] != "" and (m.plot_remaining(i, now) <= 0.0 or not m.tutorial_step().is_empty())
				if ok and pp.distance_to(_plots[i].position) < pp.distance_to(best): best = _plots[i].position
			return best
		"animal_ready":
			for it in _interact:
				if it.has("animal") and is_instance_valid(it["node"]) and m.animal_state(it["animal"][0], it["animal"][1], now) == "ready": return it["node"].global_position
		"building_ready":
			for id in BUILDINGS:
				if m.owns_building(id) and m.building_has_ready(id, now): return BUILDINGS[id][2] + Vector3(0, 0, 5).rotated(Vector3.UP, deg_to_rad(BUILDINGS[id][3]))
	return Vector3.INF

## A golden arrow bobbing over the target with a pulsing ring on the ground.
func _make_beacon() -> void:
	_beacon = Node3D.new()
	add_child(_beacon)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#FFD54A")
	glow.no_depth_test = true
	glow.render_priority = 10
	var arrow := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.32
	cone.bottom_radius = 0.0
	cone.height = 0.55
	arrow.mesh = cone
	arrow.material_override = glow
	arrow.position.y = 2.6
	arrow.name = "Arrow"
	_beacon.add_child(arrow)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.68
	ring.mesh = tm
	var rm := glow.duplicate()
	rm.no_depth_test = false
	ring.material_override = rm
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.1
	_beacon.add_child(ring)
	var tw := arrow.create_tween().set_loops()
	tw.tween_property(arrow, "position:y", 3.1, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_property(arrow, "position:y", 2.6, 0.45).set_trans(Tween.TRANS_SINE)
	var rt := ring.create_tween().set_loops()
	rt.tween_property(ring, "scale", Vector3(1.25, 0.15, 1.25), 0.7).set_trans(Tween.TRANS_SINE)
	rt.tween_property(ring, "scale", Vector3(1, 0.15, 1), 0.7).set_trans(Tween.TRANS_SINE)

func _beacon_tick() -> void:
	if _beacon == null: _make_beacon()
	beacon_at = _beacon_target() if not "--clean" in OS.get_cmdline_user_args() else Vector3.INF   # dev screenshots: no marker
	var near := beacon_at != Vector3.INF and Vector2(player.global_position.x - beacon_at.x, player.global_position.z - beacon_at.z).length() < 1.6
	_beacon.visible = beacon_at != Vector3.INF and not near   # standing on it: the action button takes over
	if _beacon.visible: _beacon.global_position = beacon_at

# ------------------------------------------------------------------ market stall

## Pre-filled crate models for produce that has one; everything else gets a crate + its icon.
const CRATES := {"carrot": "crate_carrots", "tomato": "crate_tomatoes", "potato": "crate_potatoes", "lettuce": "crate_lettuce",
	"onion": "crate_onions", "cheese": "crate_cheese", "bread": "crate_buns", "corn_bread": "crate_buns"}
const STALL_SLOTS := [-4.4, -2.9, 1.7, 3.2, 4.7]   # metres along the stall front (the merchant stands at 0)
const SELL_BATCH := 10
var _stall: Node3D

## The five things you have most of stand in crates at Wren's stall; walk up to sell a batch.
## A price board shows today's prices and how demand moved.
func _build_stall() -> void:
	if _stall: _stall.queue_free()
	_interact = _interact.filter(func(it): return not it.has("stall"))
	_stall = Node3D.new()
	add_child(_stall)
	var m: GameModel = Game.model
	var now := Game.now()
	var yaw := deg_to_rad(MARKET[3])
	var front: Vector3 = MARKET[2] + Vector3(0, 0, 5.0).rotated(Vector3.UP, yaw)
	var side := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
	var ids := stall_items(m.s["inv"])
	var board := ["Today at Wren's"]
	for k in ids.size():
		var id: String = ids[k]
		var at: Vector3 = front + side * STALL_SLOTS[k]
		_no_shadow(_place("restaurant/%s.gltf" % CRATES.get(id, "crate"), 0.55, at, MARKET[3], false, _stall))
		var icon := Sprite3D.new()
		icon.texture = UI.item_tex(id)
		icon.pixel_size = 0.006
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.position = at + Vector3(0, 1.15, 0)
		_stall.add_child(icon)
		var price := GameModel.market_price(id, now)
		var tag := Label3D.new()
		tag.text = "×%d · %d each" % [m.count(id), price]
		tag.font_size = 48
		tag.outline_size = 8
		tag.outline_modulate = UI.INK
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = at + Vector3(0, 1.7, 0)
		_stall.add_child(tag)
		var pct := int(round((GameModel.demand(id, GameModel.day_of(now)) - 1.0) * 100))
		board.append("%s %d  %s%d%%" % [GameData.item_name(id), price, "+" if pct >= 0 else "", pct])
		var iid := id
		_add(func():
			var q := mini(Game.model.count(iid), SELL_BATCH)
			return tr("Sell %d %s · %d") % [q, GameData.item_name(iid), q * GameModel.market_price(iid, Game.now())], at, 1.3, func(): main.sell_crate(iid, at), "coin")
		_interact[-1]["stall"] = true
	var post := front + side * -5.2 + Vector3(0, 0, -2.5).rotated(Vector3.UP, yaw)   # beside the stall, clear of the pond
	var sign := _place("village/fence_wood_straight.gltf", 2.0, post, MARKET[3] + 90, false, _stall)
	sign.scale.y = 2.4
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 1.9, 0.12)
	b.mesh = bm
	b.material_override = _mat(Color("#8A5A3B"))
	b.position = post + Vector3(0, 2.4, 0)
	b.rotation.y = yaw
	_stall.add_child(b)
	var txt := Label3D.new()
	txt.text = "\n".join(board) if ids.size() > 0 else "Today at Wren's\nBring produce to sell!"
	txt.font_size = 34
	txt.pixel_size = 0.0055
	txt.modulate = UI.CREAM
	txt.outline_size = 0
	txt.position = post + Vector3(0, 2.4, 0) + Vector3(0, 0, 0.08).rotated(Vector3.UP, yaw)
	txt.rotation.y = yaw
	_stall.add_child(txt)

## What goes in the stall's crates: sellable stock, most first (ties by name), at most five.
static func stall_items(inv: Dictionary) -> Array:
	var ids: Array = inv.keys().filter(func(id): return int(inv[id]) > 0 and GameData.item_price(id) > 0 and id != "animal_feed")
	ids.sort_custom(func(a, b): return int(inv[a]) > int(inv[b]) or int(inv[a]) == int(inv[b]) and a < b)
	return ids.slice(0, STALL_SLOTS.size())

## "+120" floats up from a world point and fades.
func pop_text(text: String, at: Vector3, color := UI.WHEAT, size := 64) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = size / 4
	l.render_priority = 20      # in front of the flying produce
	l.outline_render_priority = 19
	l.modulate = color
	l.outline_modulate = UI.INK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", at.y + 1.2, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.tween_callback(l.queue_free)

# ------------------------------------------------------------------ crops

func _plot_label(i: int) -> String:
	var m: GameModel = Game.model
	var p: Dictionary = m.s["plots"][i]
	if p["crop"] == "":
		return "Plant %s" % GameData.item_name(main.seed) if main.seed != "" else "Plant seeds"
	if m.plot_remaining(i, Game.now()) <= 0.0:
		return "Harvest %s" % GameData.item_name(p["crop"])
	return "%s · %s left" % [GameData.item_name(p["crop"]), UI.fmt_time(m.plot_remaining(i, Game.now()))]

var _crop_mesh_cache := {}

## The crop model's single mesh + its in-model transform, cached per growth stage, so the
## four plants in a plot render as ONE MultiMesh batch instead of four separate scene
## instances — roughly a 4x cut in crop draw calls, which dominate a full late-game farm.
func _crop_mesh(stage: String) -> Dictionary:
	if not _crop_mesh_cache.has(stage):
		var out := {"mesh": null, "xform": Transform3D.IDENTITY}
		var path := "res://assets/3d/crops/S_%s.glb" % stage
		if ResourceLoader.exists(path):
			var sc: Node = load(path).instantiate()
			var mi := _first_mesh(sc)
			if mi != null:
				out["mesh"] = mi.mesh
				out["xform"] = _rel_xform(sc, mi)
			sc.free()
		_crop_mesh_cache[stage] = out
	return _crop_mesh_cache[stage]

func _first_mesh(root: Node) -> MeshInstance3D:
	var stack: Array = [root]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null: return nd
		for c in nd.get_children(): stack.append(c)
	return null

func _rel_xform(root: Node, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D: t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

func _refresh_plot(i: int) -> void:
	if i < 0 or i >= _plots.size(): return
	var n := _plots[i]
	var old := n.get_node_or_null("Crop")
	var m: GameModel = Game.model
	var p: Dictionary = m.s["plots"][i]
	var stage := ""
	if p["crop"] != "":
		var prog := m.plot_progress(i, Game.now())
		var st := 4 if prog >= 1.0 else clampi(int(prog * 3.0) + 1, 1, 3)
		stage = "%s_%d" % [GameData.crops()[p["crop"]]["model"], st]
	if old and old.get_meta("stage", "") == stage: return
	if old: old.queue_free()
	(n.get_node("Timer") as Label3D).text = ""
	if stage == "": return
	var crop := Node3D.new()
	crop.name = "Crop"
	crop.set_meta("stage", stage)
	n.add_child(crop)
	var sc := CROP_SCALE * (0.55 if stage.begins_with("BushBerries") or stage.begins_with("Pumpkin") or stage.begins_with("Watermelon") else 1.0)
	var cm := _crop_mesh(stage)
	if cm["mesh"] != null:   # four plants as one MultiMesh batch
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cm["mesh"]
		mm.instance_count = 4
		for k in 4:
			var outer := Transform3D(Basis(Vector3.UP, deg_to_rad(k * 90.0)).scaled(Vector3.ONE * sc),
				Vector3(-0.5 + (k % 2), 0.12, -0.5 + (k / 2)))
			mm.set_instance_transform(k, outer * cm["xform"])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		crop.add_child(mmi)
	else:
		for k in 4:   # fallback: four plant scenes if the mesh could not be extracted
			_place("crops/S_%s.glb" % stage, sc, Vector3(-0.5 + (k % 2), 0.12, -0.5 + (k / 2)), k * 90.0, false, crop)
	_cull(crop, 45.0)
	_no_shadow(crop)   # small and many: shadows cost more draws than they add
	crop.scale = Vector3(0.3, 0.3, 0.3)
	crop.create_tween().tween_property(crop, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if stage.ends_with("_4"):
		var glow := OmniLight3D.new()
		glow.light_color = UI.WHEAT
		glow.light_energy = 0.6
		glow.omni_range = 2.0
		glow.position.y = 1.0
		crop.add_child(glow)

func harvest_fx(i: int, crop: String) -> void:
	var at := plot_pos(i) + Vector3(0, 1, 0)
	_pop_produce(plot_pos(i), crop)
	dust(plot_pos(i))
	if i < _plots.size():   # the soil squashes and springs back
		var n := _plots[i]
		n.scale = Vector3(1.18, 0.6, 1.18)
		n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var p := CPUParticles3D.new()
	p.position = at
	p.one_shot = true
	p.amount = 24
	p.lifetime = 0.8
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0
	p.mesh = ball(0.08, 6)
	var mat := _mat(Color(GameData.items()[crop]["color"]))
	mat.emission_enabled = true
	mat.emission = Color(GameData.items()[crop]["color"]) * 0.5
	p.material_override = mat
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var screen := cam.unproject_position(at)
		for k in 3: main.hud.fly(UI.item_tex(crop), screen, "barn")
		main.hud.fly(UI.icon("xp"), screen, "xp")

## A soft puff of soil dust at a world point (planting, harvesting, running).
func dust(at: Vector3, amount := 12, size := 0.16) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.6
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -1.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()   # puffs grow, then shrink away
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.mesh = ball(size, 6)
	var mat := _mat(Color("#C9A57A"))
	p.material_override = mat
	if Fx.on(Fx.NOISE):   # soft see-through dust instead of little balls
		var q := QuadMesh.new()
		q.size = Vector2.ONE * size * 5.0
		p.mesh = q
		p.material_override = _puff_mat()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at + Vector3(0, 0.2, 0)
	p.emitting = true
	p.finished.connect(p.queue_free)

var _puff: ShaderMaterial
func _puff_mat() -> ShaderMaterial:
	if _puff == null: _puff = Fx.material("puff")
	return _puff

## A sprite pops up from `at`; with a HUD `target` it then flies there, else it just fades.
func pop_icon(tex: Texture2D, at: Vector3, target: String) -> void:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 0.008
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	add_child(s)
	s.global_position = at
	var tw := s.create_tween()
	tw.tween_property(s, "position:y", at.y + 1.3, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(s, "modulate:a", 0.0, 0.3).set_delay(0.5)
	tw.tween_callback(s.queue_free)
	var cam := get_viewport().get_camera_3d()
	if target != "" and cam: main.hud.fly(tex, cam.unproject_position(at + Vector3(0, 1.3, 0)), target)

## A happy squash-and-stretch (fed or petted); scale, so it never fights the wander tween.
func hop(n: Node3D) -> void:
	var base := n.scale
	var tw := n.create_tween()
	tw.tween_property(n, "scale", base * Vector3(0.85, 1.3, 0.85), 0.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", base * Vector3(1.15, 0.85, 1.15), 0.1)
	tw.tween_property(n, "scale", base, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## The harvested produce jumps out of the soil, spins, and arcs into the farmer's arms.
func _pop_produce(at: Vector3, crop: String) -> void:
	var fam: String = GameData.crops()[crop]["model"]
	var path := "crops/S_%sCrop.glb" % fam
	if not ResourceLoader.exists("res://assets/3d/" + path): path = "crops/S_%s_4.glb" % fam
	for k in 3:
		var n := _place(path, 1.2, at + Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6)), randf() * 360.0)
		var up := n.position + Vector3(0, 1.8 + k * 0.3, 0)
		var tw := n.create_tween()
		tw.tween_property(n, "position", up, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(k * 0.06)
		tw.parallel().tween_property(n, "rotation:y", n.rotation.y + TAU, 0.5)
		tw.tween_method(func(t: float): n.position = up.lerp(player.global_position + Vector3(0, 1.2, 0), t); n.scale = Vector3.ONE * 1.2 * (1.0 - t * 0.8), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(n.queue_free)

# ------------------------------------------------------------------ interaction

func _add(label, pos: Vector3, radius: float, act: Callable, icon: String) -> void:
	_interact.append({"label": label, "pos": pos, "radius": radius, "act": act, "icon": icon})

func _process(dt: float) -> void:
	if player == null: return
	_clock += dt
	if _clock > 0.5:
		_clock = 0.0
		for i in _plots.size(): _refresh_plot(i)
		_timers()
		_ready_markers()
		_soundscape_tick()
	_beacon_clock += dt
	if _beacon_clock > 0.25:
		_beacon_clock = 0.0
		_beacon_tick()
	var t := Time.get_ticks_msec() / 1000.0   # wind through the crops
	for i in _plots.size():
		var crop := _plots[i].get_node_or_null("Crop")
		if crop:
			var p := _plots[i].position
			crop.rotation.z = sin(t * 1.6 + p.x * 0.3 + p.z * 0.2) * 0.05
			crop.rotation.x = cos(t * 1.2 + p.x * 0.25) * 0.03
			var left := Game.model.plot_remaining(i, Game.now())
			if left > 0.0 and left < RIPEN_WARN: crop.rotation.z += sin(t * 28.0) * 0.12 * (1.0 - left / RIPEN_WARN)   # trembles: about to ripen
	# nearest interactable in range
	var best := {}
	var best_d := INF
	var pp := player.global_position
	_inside_clock += dt
	if interiors.kind != "" and _inside_clock > 5.0:   # refresh timers on interior signs
		_inside_clock = 0.0
		interiors.build()
	for it in (_interact_in if interiors.kind != "" else _interact):
		var at: Vector3 = it["node"].global_position if it.has("node") and is_instance_valid(it["node"]) else it["pos"]
		var d := Vector2(pp.x - at.x, pp.z - at.z).length()
		if d < it["radius"] and d < best_d:
			best = it
			best_d = d
	if not best.is_empty():
		_grace = REACH_GRACE
		_grace_kind = interiors.kind
	elif _grace > 0.0 and _grace_kind == interiors.kind and _current.has("act") and not _current.has("node"):
		_grace -= dt
		best = _current
	var label := ""
	if not best.is_empty():
		label = best["label"].call() if best["label"] is Callable else best["label"]
	if best.get("pos") != _current.get("pos") or label != _current.get("_last", ""):
		_current = best
		_current["_last"] = label
		action_changed.emit(label, best.get("icon", ""))
	if _pressed > 0.0:
		_pressed -= dt
		if _current.has("act"):
			_pressed = 0.0
			act()
	_sweep()
	# NPCs turn to face you when you're close
	for id in _npcs:
		var c: Node3D = _npcs[id]
		if c.global_position.distance_to(pp) < 6.0:
			var to := pp - c.global_position
			c.rotation.y = lerp_angle(c.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-5.0 * dt))

## Target grace: the action stays available this long after you step out of reach.
const REACH_GRACE := 0.2
const RIPEN_WARN := 3.0
const PRESS_BUFFER := 0.1      # a press this long before you reach something still counts
var _pressed := 0.0
var _grace := 0.0
var _grace_kind := ""

func act() -> void:
	if _current.has("act"):
		_current["act"].call()
	else: _pressed = PRESS_BUFFER

## Desktop: Space or E does what the green button does.
func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and e.physical_keycode in [KEY_SPACE, KEY_E] and not player.frozen: act()

## While the action button is held, act on each new plot you walk onto (sweep planting/harvesting).
var sweeping := false
var _last_swept := -1

var _last_tended: Node = null

func _sweep() -> void:
	if not sweeping or not _current.has("act"): return
	if _current.has("node"):   # walk through a pen holding the button: tend every animal you pass
		if _current["node"] != _last_tended:
			_last_tended = _current["node"]
			_current["act"].call()
		return
	if not _current.has("plot"): return
	var i: int = _current["plot"]
	if i == _last_swept: return
	var p: Dictionary = Game.model.s["plots"][i]
	var ready: bool = p["crop"] != "" and Game.model.plot_remaining(i, Game.now()) <= 0.0
	if p["crop"] == "" and main.seed != "" or ready:
		_last_swept = i
		main.plot_action(i)

func current_target() -> Vector3:
	return _current.get("pos", player.global_position)

func _timers() -> void:
	var m: GameModel = Game.model
	var now := Game.now()
	for i in _plots.size():
		var lbl: Label3D = _plots[i].get_node("Timer")
		var rem := m.plot_remaining(i, now)
		lbl.text = UI.fmt_time(rem) if m.s["plots"][i]["crop"] != "" and rem > 0.0 and player.global_position.distance_to(_plots[i].position) < 14.0 else ""

func _ready_markers() -> void:
	var now := Game.now()
	for n in _dynamic.get_children():
		var star := n.get_node_or_null("Ready")
		if star: star.visible = Game.model.building_has_ready(star.get_meta("building"), now)

## "Dr. Juniper Hale" -> "Juniper", "Basil Okafor" -> "Basil".
static func short_name(id: String) -> String:
	var parts: PackedStringArray = GameData.characters()[id]["name"].split(" ")
	return parts[1] if parts[0].ends_with(".") and parts.size() > 1 else parts[0]

func npc(id: String) -> Character3D:
	return _npcs.get(id)
