class_name ChaseCamera
extends Camera3D
## Smooth third-person driving camera.
##
## Follows the car's heading (not its pitch/roll, so crashes and flips don't spin
## the view), lags a little in yaw for a sense of motion, widens FOV with speed,
## avoids clipping into walls, and can be orbited with mouse / right stick.
##
## "Level" is the vehicle's surface_up(): the world's up for every vehicle but
## the flying roadster on a wall or a ceiling, where the view rolls round onto
## the wall with it (smoothly, over `up_follow`). All the framing is worked out
## in that frame (`_frame`, turned the short way each time the up changes, so
## the heading carries on through a corner).

enum Mode { CHASE, FAR, HOOD }

@export var target: Vehicle
@export var mode := Mode.CHASE

@export_group("Chase")
@export var distance := 6.2
@export var height := 1.9
@export var look_height := 1.0
@export var extra_distance_at_speed := 1.6
@export var yaw_follow := 4.5
@export var air_yaw_follow := 1.0
@export var vertical_follow := 7.0
## How fast the view's "up" swings round to a new surface (1/s).
@export var up_follow := 5.0

@export_group("Field of view")
@export var base_fov := 68.0
@export var max_fov := 84.0
@export var fov_full_speed := 55.0

@export_group("Orbit")
@export var mouse_sensitivity := 0.0035
@export var stick_speed := 2.6
@export var orbit_return_delay := 1.4
@export var orbit_return_speed := 2.5

@export_group("Collision")
@export_flags_3d_physics var collision_mask := 1
@export var collision_margin := 0.35

## Whose stick and buttons move it (split-screen: one player's devices).
var input := PlayerInput.shared()
## Riding along in the other player's vehicle: the close-up view is from
## the passenger seat.
var passenger := false

var _yaw := 0.0
var _fov := 68.0
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _orbit_idle := 99.0
## How far the pivot lags behind the car along the frame's up (m).
var _pivot_lag := 0.0
var _last_car := Vector3.ZERO
## The view's level frame: y = the (smoothed) surface up.
var _frame := Basis.IDENTITY
var _dist := 6.0
var _shake := 0.0
var _shake_time := 0.0
var _initialized := false
# Extra framing for vehicles bigger than the sports car the defaults are tuned for.
var _size_dist := 0.0
var _size_height := 0.0
var _size_look := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_fov = fov
	if target:
		set_target(target)


func set_target(v: Vehicle) -> void:
	if target and is_instance_valid(target):
		if target.impact.is_connected(_on_impact):
			target.impact.disconnect(_on_impact)
		if target != v and target.vehicle_reset.is_connected(snap):
			target.vehicle_reset.disconnect(snap)
	target = v
	if target:
		target.impact.connect(_on_impact)
		if not target.vehicle_reset.is_connected(snap):
			target.vehicle_reset.connect(snap)
		# Long/tall vehicles: pull back and look over the roof so the road
		# ahead stays visible.
		var tall := maxf(target.body_top - 1.0, 0.0)
		_size_dist = maxf(target.body_rear - 2.2, 0.0) + tall * 0.5
		_size_height = tall * 2.2
		_size_look = tall
	_initialized = false


## Jump straight to the default view (after teleports/resets).
func snap() -> void:
	_initialized = false


## Starts out looking the way `cam` looks (getting into a vehicle), then
## swings round behind the vehicle as usual.
func snap_view(cam: Camera3D) -> void:
	_initialized = false
	_orbit_pitch = 0.0
	if cam == null or target == null:
		_orbit_yaw = 0.0
		return
	var f := -cam.global_basis.z
	var fwd := -target.global_basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	var car_yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.15 else 0.0
	_orbit_yaw = wrapf(atan2(-f.x, -f.z) - car_yaw, -PI, PI)
	_orbit_idle = orbit_return_delay - 0.6


func add_shake(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 1.0)


func _on_impact(strength: float, _pos: Vector3, _normal: Vector3) -> void:
	add_shake(clampf(strength / 40000.0, 0.0, 0.6))


func _unhandled_input(event: InputEvent) -> void:
	handle_input(event)


## Mouse look and the camera button. (In split-screen the camera sits in its
## player's view, which gets no input of its own: LocalPlayer passes it on.)
func handle_input(event: InputEvent) -> void:
	if not current:
		return  # on foot, another camera is looking around
	if event is InputEventMouseMotion and input.keyboard and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = event.relative
		_orbit_yaw -= rel.x * mouse_sensitivity
		_orbit_pitch = clampf(_orbit_pitch - rel.y * mouse_sensitivity, -0.5, 1.1)
		_orbit_idle = 0.0
	elif input.event_pressed(event, "camera_cycle") and not (target is Roadster and event is InputEventJoypadButton):
		mode = ((mode + 1) % Mode.size()) as Mode
		_initialized = false
	elif target is Roadster and input.event_pressed(event, "regroup") and event is InputEventJoypadButton \
			and not input.is_split():
		# (The roadster's RB is its boost: R3 changes the view. In
		# split-screen R3 takes you to the other player.)
		mode = ((mode + 1) % Mode.size()) as Mode
		_initialized = false


func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var t := target.get_global_transform_interpolated()
	var car_pos := t.origin
	if not _initialized:
		_frame = transported(Basis.IDENTITY, target.surface_up())
	else:
		var up := target.surface_up()
		if not up.is_equal_approx(_frame.y):
			_frame = transported(_frame, Roadster.toward(_frame.y, up, 1.0 - exp(-up_follow * dt)))
	# The car's heading, seen in the level frame.
	var fwd := _frame.transposed() * -t.basis.z

	# Right stick orbit.
	var stick := Vector2(input.axis("camera_left", "camera_right"), input.axis("camera_down", "camera_up"))
	if stick.length() > 0.1 and current:
		_orbit_yaw -= stick.x * stick_speed * dt
		_orbit_pitch = clampf(_orbit_pitch + stick.y * stick_speed * 0.6 * dt, -0.5, 1.1)
		_orbit_idle = 0.0
	_orbit_idle += dt
	if _orbit_idle > orbit_return_delay:
		var k := 1.0 - exp(-orbit_return_speed * dt)
		_orbit_yaw = lerp_angle(_orbit_yaw, 0.0, k)
		_orbit_pitch = lerpf(_orbit_pitch, 0.0, k)

	var flat := Vector3(fwd.x, 0.0, fwd.z)
	var target_yaw := _yaw
	if flat.length() > 0.15:
		target_yaw = atan2(-flat.x, -flat.z)
	elif not _initialized:
		target_yaw = 0.0

	if not _initialized:
		_yaw = target_yaw
		_pivot_lag = 0.0
		_last_car = car_pos
		_dist = distance
		_initialized = true

	var speed := target.linear_velocity.length()
	var follow := yaw_follow if target.grounded_wheels > 0 else air_yaw_follow
	# Follow faster at speed so the camera stays behind in long high-speed curves.
	follow *= lerpf(0.8, 1.4, clampf(speed / 40.0, 0.0, 1.0))
	_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-follow * dt))
	# The pivot follows the car up and down with a little lag, never far.
	_pivot_lag -= (car_pos - _last_car).dot(_frame.y)
	_last_car = car_pos
	_pivot_lag = clampf(lerpf(_pivot_lag, 0.0, 1.0 - exp(-vertical_follow * dt)), -1.5, 1.5)

	# (The roadster's thrusters are on LB, the look-back button.)
	var look_back := input.pressed("look_back") and not (target is Roadster and input.pressed("thrusters"))
	_fov = lerpf(_fov, lerpf(base_fov, max_fov, clampf(speed / fov_full_speed, 0.0, 1.0)), 1.0 - exp(-3.0 * dt))
	fov = Views.fit_fov(self, _fov)

	if mode == Mode.HOOD:
		_process_hood(t, look_back)
	else:
		_process_chase(car_pos, speed, look_back, dt)

	_apply_shake(dt)


## `f` turned the short way so its y axis points along `up`.
static func transported(f: Basis, up: Vector3) -> Basis:
	var axis := f.y.cross(up)
	var s := axis.length()
	var c := f.y.dot(up)
	if s < 1e-6:
		return f if c > 0.0 else Basis(f.x, PI) * f
	return (Basis(axis / s, atan2(s, c)) * f).orthonormalized()


func _process_chase(car_pos: Vector3, speed: float, look_back: bool, dt: float) -> void:
	var dist := distance + _size_dist
	var h := height + _size_height
	var look_h := look_height + _size_look
	if mode == Mode.FAR:
		dist *= 1.6
		h *= 1.7
	dist += extra_distance_at_speed * clampf(speed / 50.0, 0.0, 1.0)

	var up := _frame.y
	var pivot := car_pos + up * (_pivot_lag + look_h)
	var yaw := _yaw + _orbit_yaw + (PI if look_back else 0.0)
	var pitch := atan2(h - look_h, dist) + _orbit_pitch
	var dir := _frame * Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))

	# Pull in when something is between the car and the camera.
	var wanted := dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pivot, pivot + dir * (dist + collision_margin), collision_mask)
	q.exclude = [target.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		wanted = maxf(pivot.distance_to(hit.position) - collision_margin, 1.2)
	if wanted < _dist:
		_dist = wanted
	else:
		_dist = lerpf(_dist, wanted, 1.0 - exp(-3.0 * dt))

	var cam_pos := pivot + dir * _dist
	# Never under the sea (a boat, looking up at it from low down).
	cam_pos.y = maxf(cam_pos.y, MapLayout.SEA_LEVEL + 0.35)
	global_position = cam_pos
	look_at(pivot + up * 0.1, up)


func _process_hood(t: Transform3D, look_back: bool) -> void:
	var b := t.basis.orthonormalized()
	global_position = t * (target.passenger_eye() if passenger else target.driver_eye)
	var look_dir := (-b.z if not look_back else b.z)
	look_at(global_position + look_dir * 10.0 + Vector3.UP * 0.2, b.y)


func _apply_shake(dt: float) -> void:
	if _shake <= 0.001:
		return
	_shake_time += dt * 30.0
	var s := _shake * _shake
	var off := Vector3(sin(_shake_time * 1.1), sin(_shake_time * 1.7 + 1.3), 0.0) * s * 0.25
	global_position += global_basis * off
	rotate_object_local(Vector3.FORWARD, sin(_shake_time * 1.3) * s * 0.04)
	_shake = move_toward(_shake, 0.0, dt * 1.8)
