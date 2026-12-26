## The farmer: CharacterBody3D moved by the joystick (or WASD/arrows), camera-relative.
## Walks or runs with the stick's tilt, turns smoothly, plays footsteps and action anims.
extends CharacterBody3D

const WALK := 3.4
const RUN := 6.8
const TURN := 16.0
const SIZE := 0.8
const CANCEL_AFTER := 0.12         # an action pose shows at least this long before walking cuts it short

var body: Character3D
var stick := Vector2.ZERO          # set by the HUD joystick each frame (-1..1)
var cam_yaw := 0.0                 # set by the camera rig
var frozen := false                # true while a menu is open
var _step := 0.0
var _pace := 0.0                   # last frame's speed and heading: spot starts, stops and sharp turns
var _heading := Vector3.ZERO
var _stretch := 0.0                # >0 tall and thin, <0 squashed; springs back to 0
var _stretch_v := 0.0
var _acted := 0.0                  # seconds since the last action began
var _foot: AudioStreamPlayer3D

func setup(look: Dictionary) -> void:
	if body: body.queue_free()
	body = Character3D.make_look(look)
	body.scale = Vector3.ONE * SIZE
	add_child(body)

func _ready() -> void:
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_foot = AudioStreamPlayer3D.new()
	_foot.stream = load("res://assets/audio/kenney/walking.ogg")
	_foot.volume_db = -8.0
	add_child(_foot)

func _input_vector() -> Vector2:
	var v := stick
	var k := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	if k != Vector2.ZERO:
		v = k.normalized() * (0.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)   # keys run; Shift walks
	return v.limit_length(1.0)

## Metres per second for a stick tilt of 0..1: walk up to half tilt, full run from 90%, no jump between.
static func speed_for(tilt: float) -> float:
	return WALK * tilt / 0.5 if tilt < 0.5 else remap(minf(tilt, 0.9), 0.5, 0.9, WALK, RUN)

func _physics_process(dt: float) -> void:
	_acted += dt
	var v := Vector2.ZERO if frozen else _input_vector()
	if body and body.busy():   # moving cuts the action short, so the farmer never feels stuck
		if v.length() > 0.15 and _acted >= CANCEL_AFTER: body.current = ""
		else: v = Vector2.ZERO
	var dir := Vector3(v.x, 0, v.y).rotated(Vector3.UP, cam_yaw)
	var speed := speed_for(v.length())
	var heading := dir.normalized()
	velocity.x = heading.x * speed
	velocity.z = heading.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * dt
	move_and_slide()
	if dir.length() > 0.05 and body:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-TURN * dt))
	_weight(heading, speed, dt)
	if body and not body.busy():
		body.play("Idle" if speed < 0.2 else ("Running_A" if speed > WALK + 0.5 else "Walking_A"), 0.15)
	_step -= dt * speed
	if speed > 0.2 and _step <= 0.0:
		_step = 1.7
		if Sfx.sfx_on:
			_foot.pitch_scale = randf_range(0.9, 1.1)
			_foot.play()
		if speed > WALK + 0.5 and get_parent().has_method("dust"): get_parent().dust(global_position, 4, 0.1)   # running kicks up dust

## Weight: lean into the run, bank into turns, stretch on setting off, squash on stopping,
## and scuff up dust when doubling back. Only the model moves, never the collider.
func _weight(heading: Vector3, speed: float, dt: float) -> void:
	if body == null: return
	if speed > WALK and _pace < 1.0: _stretch_v += 1.6
	elif speed < 0.2 and _pace > WALK:
		_stretch_v -= 2.4
		_scuff(5)
	elif speed > WALK and _heading.dot(heading) < -0.2:
		_stretch_v -= 1.8
		_scuff(8)
	_pace = speed
	if speed > 0.2: _heading = heading
	var step := minf(dt, 0.033)   # a spring must not blow up on a slow frame
	_stretch_v += (-220.0 * _stretch - 18.0 * _stretch_v) * step
	_stretch = clampf(_stretch + _stretch_v * step, -0.15, 0.15)
	body.scale = Vector3(1.0 - _stretch * 0.5, 1.0 + _stretch, 1.0 - _stretch * 0.5) * SIZE
	var ease := 1.0 - exp(-10.0 * dt)
	var turn := angle_difference(body.rotation.y, atan2(-heading.x, -heading.z)) if speed > 0.2 else 0.0
	body.rotation.x = lerpf(body.rotation.x, -0.14 * speed / RUN, ease)
	body.rotation.z = lerpf(body.rotation.z, clampf(turn, -1.0, 1.0) * 0.2 * speed / RUN, ease)

func _scuff(amount: int) -> void:
	if get_parent().has_method("dust"): get_parent().dust(global_position, amount, 0.12)

## Face a world point and play a one-shot action (Interact, PickUp, Use_Item, Cheer...).
func do_action(anim: String, at: Vector3) -> void:
	if body == null: return
	var to := at - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		body.rotation.y = atan2(-to.x, -to.z)
	_acted = 0.0
	body.play(anim, 0.1)
