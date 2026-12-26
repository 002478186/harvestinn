## Draws the valley a second time from under the pond, for the water to use as its mirror.
## Runs only while the pond is on screen, at half size.
extends VisibleOnScreenNotifier3D

var _y := 0.0
var _water: ShaderMaterial
var _view := SubViewport.new()
var _cam := Camera3D.new()

func setup(level: float, water: ShaderMaterial, at: Vector3, radius: float) -> void:
	_y = level
	_water = water
	position = at
	aabb = AABB(Vector3(-radius, 0, -radius), Vector3(radius * 2.0, 0.3, radius * 2.0))

func _ready() -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.positional_shadow_atlas_size = 0
	add_child(_view)
	_cam.cull_mask = 1                      # no water, no screen passes, no flames
	var env := Environment.new()            # plain picture: the main view does the tone mapping
	env.background_mode = Environment.BG_SKY
	env.sky = get_parent().day.env.sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_cam.environment = env
	_view.add_child(_cam)
	_water.set_shader_parameter("mirror", _view.get_texture())
	_water.set_shader_parameter("has_mirror", 1.0)
	process_priority = 100                  # after the camera has moved

func _process(_dt: float) -> void:
	var on := is_on_screen()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on: return
	var main := get_viewport().get_camera_3d()
	var size := Vector2i(get_viewport().get_visible_rect().size) / 2
	if _view.size != size: _view.size = size
	_cam.fov = main.fov
	_cam.far = 140.0
	_cam.environment.ambient_light_energy = get_parent().day.env.ambient_light_energy
	# reflect the camera in the water plane; flipping x keeps it a proper rotation (the shader flips back)
	var t := main.global_transform
	var flip := Vector3(1, -1, 1)
	_cam.global_transform = Transform3D(Basis(-t.basis.x * flip, t.basis.y * flip, t.basis.z * flip), Vector3(t.origin.x, 2.0 * _y - t.origin.y, t.origin.z))
