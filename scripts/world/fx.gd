## The twelve rendering effects, each with its own switch.
##   godot --path . -- --on=1,2,3   only those     --on=   none     (no flag)   all
## Every shader is compiled with only the effects that are on, so a switched-off effect costs nothing.
## With everything off no shader here is used at all: the game draws exactly as it did before.
class_name Fx
extends RefCounted

const NOISE := 1        # surfaces with grain, stones, tracks
const NORMALS := 2      # relief without geometry
const ROUGH := 3        # each material reflects differently
const AO := 4           # gaps and contact darken
const SUN := 5          # low golden sun ahead of the camera, long soft shadows
const SSS := 6          # sunlight comes through leaves
const MIRROR := 7       # the pond mirrors the valley
const CAUSTICS := 8     # light web on the pond bottom
const RIM := 9          # thin warm edge against the sun
const FOG := 10         # drifting haze with light shafts
const FIRE := 11        # flames, and bloom for the brightest things only
const ACES := 12        # filmic tone mapping and a light grade

const OVERLAY_LAYER := 1 << 1   # water and screen passes: hidden from the mirror camera

static var _on := {}
static var _shaders := {}
static var _mats := {}
static var _tex := {}

static func on(n: int) -> bool:
	if _on.is_empty():
		for k in range(1, 13): _on[k] = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--on="):
				var want := a.substr(5).split(",", false)
				for k in _on: _on[k] = str(k) in want
	return _on[n]

static func any(list: Array) -> bool:
	return list.any(func(n): return on(n))

## The shader file with a #define per active effect (FX1..FX12) plus `extra` ones.
static func shader(file: String, extra: Array = []) -> Shader:
	var key := file + str(extra)
	if not _shaders.has(key):
		var defs := ""
		for k in range(1, 13):
			if on(k): defs += "#define FX%d\n" % k
		if any([SSS, RIM]): defs += "#define OWN_LIGHT\n"
		for e in extra: defs += "#define %s\n" % e
		var s := Shader.new()
		s.code = (load("res://assets/shaders/%s.gdshader" % file) as Shader).code.replace("//DEFINES", defs)
		_shaders[key] = s
	return _shaders[key]

static func material(file: String, params := {}, extra: Array = []) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(file, extra)
	m.set_shader_parameter("noise_tex", noise("value"))
	m.set_shader_parameter("cell_tex", noise("cell"))
	m.set_shader_parameter("bump_tex", noise("bump"))
	for p in params: m.set_shader_parameter(p, params[p])
	return m

## Tiling noise with mipmaps (they are what stops fine detail shimmering far away).
static func noise(kind: String) -> Texture2D:
	if not _tex.has(kind):
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = 0.02
		n.fractal_octaves = 5
		if kind != "value":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB if kind == "cell" else FastNoiseLite.RETURN_DISTANCE
			n.frequency = 0.035
			n.fractal_octaves = 1 if kind == "cell" else 4
		var img := n.get_seamless_image(256, 256)
		if kind == "bump":
			img.convert(Image.FORMAT_RGBA8)
			img.bump_map_to_normal_map(5.0)
		img.generate_mipmaps(kind == "bump")
		_tex[kind] = ImageTexture.create_from_image(img)
	return _tex[kind]

## Swaps the opaque model materials of `mi` for the shared surface shader (one per source
## material, so batching is kept). Emissive, see-through and code-driven materials stay as they are.
static func surface(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.material_override: return
	var skinned := mi.skin != null or mi.get_parent() is BoneAttachment3D
	for i in mi.mesh.get_surface_count():
		var own := mi.get_surface_override_material(i)
		var m := upgraded(own if own else mi.mesh.surface_get_material(i), skinned)
		if m: mi.set_surface_override_material(i, m)

static func upgraded(m: Material, skinned := false) -> ShaderMaterial:
	if not m is StandardMaterial3D or not any([NOISE, NORMALS, ROUGH, AO, SSS, RIM]): return null
	var s := m as StandardMaterial3D
	if s.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
		or s.emission_enabled or s.vertex_color_use_as_albedo or s.cull_mode == BaseMaterial3D.CULL_DISABLED: return null
	var key := [s, skinned]
	if not _mats.has(key):
		var p := {"tint": s.albedo_color, "base_rough": s.roughness}
		var extra := ["SKINNED"] if skinned else []
		if s.albedo_texture:
			p["tex"] = s.albedo_texture
			if s.albedo_texture.resource_path.contains("restaurant") or s.albedo_texture.resource_path.contains("furniture"): p["wild"] = 0.0
			extra.append("TEXTURED")
		_mats[key] = material("surface", p, extra)
	return _mats[key]

## A tapered flame made of two crossed cards; the shader does the rest.
static func flame(size: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, size.y * 0.5, 0)
	mi.mesh = q
	mi.material_override = material("flame")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = OVERLAY_LAYER
	return mi
