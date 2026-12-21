class_name PlayerVehicleController
extends Node
## Feeds player input into a Vehicle and plays gamepad rumble for crashes and
## landings. The vehicle itself doesn't know or care who is driving (traffic
## uses a TrafficDriver instead). The Possession gives it the vehicle the
## player sits in (control()); on foot it has none.

## Swapping this moves input and rumble to the new vehicle.
@export var vehicle: Vehicle:
	set(v):
		_feel(vehicle, false)
		vehicle = v
		_feel(vehicle, true)
## The vehicle the player rides in as a passenger (split-screen): its crashes
## and landings rumble their gamepad too, but they don't drive it.
var riding: Vehicle:
	set(v):
		_feel(riding, false)
		riding = v
		_feel(riding, true)
## Keyboard steering is digital; this smooths it into a ramp (per second).
@export var keyboard_steer_speed := 5.0
## Air tricks. Plain steering spins the car gently (to aim a landing); with
## the handbrake held, gas/brake flip it and steering barrel-rolls it. Holding
## the gas through a jump does nothing, so normal jumps stay safe. Holding a
## trick turns at a steady rate (rad/s); letting go turns the car back to
## level for the rest of the jump so it lands on its wheels.
@export var air_spin_rate := 2.2
@export var air_flip_rate := 6.5
@export var air_roll_rate := 8.0
## Most angular acceleration the air controls can apply (rad/s²).
@export var air_max_accel := 24.0
## Off while menus are open: the car just sits there (auto-hold keeps it still).
var enabled := true
## Whose controls drive it (split-screen: one player's devices).
var input := PlayerInput.shared()

var _steer := 0.0
## Set after a trick in this jump: keep turning the car back to level.
var _righting := false


func _ready() -> void:
	# Run before the vehicle so it sees this tick's input.
	process_physics_priority = -10


## Takes control of `pawn` (a Vehicle), or lets go with null (the player is
## on foot). Called by the Possession.
func control(pawn: Node3D) -> void:
	if vehicle != pawn:
		vehicle = pawn as Vehicle
	_steer = 0.0
	_righting = false


func _physics_process(dt: float) -> void:
	if vehicle == null:
		return
	if not enabled:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.0
		vehicle.handbrake_input = false
		vehicle.steer_input = 0.0
		vehicle.horn_input = false
		vehicle.air_assist_scale = 1.0
		if vehicle is Roadster:
			(vehicle as Roadster).thrust_input = false
			(vehicle as Roadster).boost_input = false
		_steer = 0.0
		return
	vehicle.throttle_input = input.strength("accelerate")
	vehicle.brake_input = input.strength("brake")
	vehicle.handbrake_input = input.pressed("handbrake")
	vehicle.horn_input = input.pressed("horn")
	if vehicle is Roadster:
		(vehicle as Roadster).thrust_input = input.pressed("thrusters")
		(vehicle as Roadster).boost_input = input.pressed("boost")
	var raw := input.axis("steer_left", "steer_right")
	if absf(raw) > 0.0 and absf(raw) < 0.99:
		_steer = raw  # analog stick: use directly
	else:
		_steer = move_toward(_steer, raw, keyboard_steer_speed * dt)
	vehicle.steer_input = _steer
	_air_control(dt)


func _air_control(dt: float) -> void:
	vehicle.air_assist_scale = 1.0
	if vehicle.airtime < 0.15:
		_righting = false
		return
	var tricks := input.pressed("handbrake")
	var pitch := (input.strength("accelerate") - input.strength("brake")) if tricks else 0.0
	var amount := maxf(absf(pitch), absf(_steer))
	var b := vehicle.global_basis
	# Angular velocity in the car's frame: x = pitch (+ = nose up), y = yaw
	# (+ = left), z = roll.
	var av := b.inverse() * vehicle.angular_velocity
	var want := av
	if amount >= 0.05:
		# The leveling assist steps aside while the player is doing tricks.
		vehicle.air_assist_scale = 1.0 - amount if tricks else 1.0 - amount * 0.5
		if tricks:
			want.x = -pitch * air_flip_rate  # brake = nose up = backflip
			want.z = -_steer * air_roll_rate
			_righting = true
		elif vehicle.airtime > 0.5:
			# Only on proper jumps, so steering over small bumps stays normal.
			want.y = -_steer * air_spin_rate
	elif _righting:
		# Let go of a flip/roll: swing back to level (the short way round),
		# leaving any spin alone, so it lands on its wheels.
		vehicle.air_assist_scale = 0.0
		var axis := b.y.cross(Vector3.UP)
		var err := asin(clampf(axis.length(), 0.0, 1.0))
		if b.y.y < 0.0:
			err = PI - err
		var world_want := axis.normalized() * minf(err * 5.0, 7.0) if axis.length() > 0.001 else b.x * 7.0
		want = b.inverse() * world_want
		want.y = av.y
	else:
		return
	var acc := (want - av) * 6.0
	acc = Vector3(clampf(acc.x, -air_max_accel, air_max_accel), clampf(acc.y, -air_max_accel, air_max_accel),
		clampf(acc.z, -air_max_accel, air_max_accel))
	var inertia := vehicle.inertia if vehicle.inertia != Vector3.ZERO else Vector3(2100, 2300, 700)
	vehicle.apply_torque(b * Vector3(acc.x * inertia.x, acc.y * inertia.y, acc.z * inertia.z))


func _unhandled_input(event: InputEvent) -> void:
	if vehicle == null or not enabled:
		return
	if input.event_pressed(event, "reset_vehicle"):
		vehicle.reset_upright()


# --- Rumble ---------------------------------------------------------------

## Rumble for `v`'s crashes and landings (`on`) or not.
func _feel(v: Vehicle, on: bool) -> void:
	if v == null or not is_instance_valid(v):
		return
	if on and not v.impact.is_connected(_on_impact):
		v.impact.connect(_on_impact)
		v.landed.connect(_on_landed)
	elif not on and v.impact.is_connected(_on_impact):
		v.impact.disconnect(_on_impact)
		v.landed.disconnect(_on_landed)


func _on_impact(strength: float, _pos: Vector3, _normal: Vector3) -> void:
	var v := vehicle if vehicle else riding
	if v == null:
		return
	# Bigger vehicles shrug off bumps that would rattle a small car.
	var s := clampf(strength / (14000.0 * maxf(v.mass / 1300.0, 1.0)), 0.0, 1.0)
	if s > 0.08:
		rumble(s * 0.6, s, 0.15 + s * 0.35)


func _on_landed(airtime: float) -> void:
	if airtime > 0.4:
		var s := clampf(airtime / 2.5, 0.2, 1.0)
		rumble(s * 0.5, s * 0.9, 0.12 + s * 0.2)


## Vibrates the player's gamepad (if vibration is on in the settings; with
## one player every connected gamepad).
func rumble(weak: float, strong: float, duration: float) -> void:
	if not enabled or not Settings.get_value("vibration"):
		return
	input.rumble(weak, strong, duration)
