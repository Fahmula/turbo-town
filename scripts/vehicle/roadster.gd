class_name Roadster
extends Vehicle
## The flying roadster (scenes/vehicles/roadster.tscn), asked for by the
## owner's son: an electric hypercar with a fan underneath that sucks it onto
## whatever it drives on, cold-gas thrusters that lift it off the ground and
## a row of them in the tail that push it along. It's a car in every other
## way (the car's controller and chase camera, the garage, damage, fuel), so
## only what's new lives here.
##
## * Grabbing a wall (thrust_input, LB / Shift). With a wall or a ceiling in
##   reach (grab_target: ahead, farther the faster it goes, either side, or
##   overhead; a wall as wide as the car and taller than it, never a post, a
##   kerb, a barrier, a car or a prop) the HUD says so, and pressing LB swoops
##   onto it: round onto a wall (from the ground, another wall or the air),
##   or rolling over onto a ceiling overhead. Nothing grabs by itself: driving
##   into a wall without LB is a bump, like any car.
## * Walls and ceilings. While the fan holds it on something steep (`stuck`),
##   the pull toward that surface replaces gravity, so a wall or a ceiling
##   drives like a road and it can park there. Once on one it drives round
##   corners by itself: at the top of a wall over the edge onto the roof, up
##   a wall into a ceiling onto the ceiling, and backing down onto the floor.
##   It lets go when its wheels have been off the surface for a moment
##   (driving off an edge too fast, a jump), when the thrusters fire, and on
##   the help button (Y / R): it drops off, turns itself upright on the way
##   down and the thrusters cushion the landing (LB on the way down flies).
## * Corners. A sharp inside corner (floor to wall, wall to ceiling) is
##   driven round on a set path, a "corner": the car swoops onto the new
##   surface along a quarter ellipse in a fraction of a second, keeping its
##   speed. An outside edge (over the top of a wall) pivots round the edge.
##   A grab is a corner too (a longer swoop), or a "flip" onto a ceiling.
##   Gentle curves (the loop, the bowl, a steep hill) need no corner: the
##   wheels follow them and the pull follows the wheels.
## * Thrusters. Press thrust_input with nothing to grab and it lifts off (off
##   a wall or a ceiling, it pushes away from it; in the air, it catches
##   itself) and hovers: hold it to go up, let go and it holds its height,
##   the brake comes down (softly near the ground) and lands it on its
##   wheels. The gas flies forward, steering turns it, leaning into the turn;
##   let go and it coasts to a stop. Handbrake + gas / brake flips it (front
##   / back), + steering rolls it, once round each (flight_trick says so, for
##   the stunt score). It never scrapes along the ground while hovering. An
##   empty battery only lets it sink gently.
## * Boost (boost_input, RB / Ctrl): the four thrusters in the tail push it
##   along its nose, on the ground, a wall or a ceiling, flying (faster than
##   the gas alone) or through the air off a jump.
##
## Inputs besides Vehicle's (PlayerVehicleController): thrust_input,
## boost_input.

## A trick in the air under thrust was finished ("BACKFLIP"...).
signal flight_trick(trick_name: String)

const G := 9.81
## The fan only clings to the world (buildings, terrain, bridges), never to
## vehicles or props.
const WORLD_MASK := 1

@export_group("Grip fan")
@export var grip_fan := true
## Wheels on something steeper than this (degrees from level): the fan's
## pull replaces gravity; under release_angle gravity is back.
@export var stick_angle := 42.0
@export var release_angle := 30.0
## Slowest it drives onto a wall at a corner (m/s), and fastest it follows
## an outside edge (faster, it flies off it).
@export var climb_min_speed := 5.0
@export var max_edge_speed := 70.0
## The fan's pull on a wall or ceiling, on top of the car's weight
## (fraction of it), so the tyres keep their grip over bumps.
@export var fan_pull := 0.15

@export_group("Thrusters")
## Climbing / sinking (m/s), and the push off the ground on lift-off.
@export var climb_rate := 7.0
@export var sink_rate := 6.0
@export var lift_off_speed := 5.5
## Flying forward: acceleration (m/s²) and top speed (m/s).
@export var fly_accel := 12.0
@export var fly_max_speed := 55.0
## Full-steer turn rate hovering and flying fast (rad/s).
@export var fly_turn_rate := 1.8
@export var fly_fast_turn_rate := 0.9
## Hovering never goes lower than this over the ground (m, under the
## wheels) unless it's landing.
@export var hover_clearance := 1.4
## Flips and rolls (rad/s), and the height they need (m).
@export var trick_rate := 6.5
@export var trick_height := 1.8

@export_group("Grab")
## How far past the body a wall can be and still be grabbed (m): beside it,
## ahead (plus grab_ahead_time seconds of its speed, to react in), overhead.
@export var grab_reach := 3.5
@export var grab_ahead_time := 0.45
@export var grab_reach_up := 6.0

@export_group("Boost")
## The rear thrusters' push (m/s²) and the speed it fades out at (m/s): on
## wheels or through the air, and flying.
@export var boost_accel := 14.0
@export var boost_max_speed := 80.0
@export var boost_fly_max_speed := 85.0

# --- Inputs besides Vehicle's (written by a controller) ---
var thrust_input := false
var boost_input := false

# --- Read-only state ---
## "Up" for gravity: the world's, or the wall's / ceiling's while stuck.
var gravity_up := Vector3.UP
## The fan holds it on something steep.
var stuck := false
## Flying on the thrusters.
var flying := false
## How hard the lift thrusters push (0..1, for the plumes and the sound),
## and a burst (lift-off, swooping round a corner) that fades by itself.
var thruster_power := 0.0
var thruster_puff := 0.0
## Which way the nose points on the map (radians, 0 = -Z), while flying.
var heading := 0.0
## Height of the wheels over the ground under it (m; flying only).
var altitude := 0.0
## Radians left in the flip or roll under way (0 = none).
var trick_left := 0.0
## The wall or ceiling LB would grab now ({} = none): "position", "normal",
## "what" ("wall" / "ceiling"). See _find_grab.
var grab_target := {}
## How hard the rear thrusters push (0..1, for their plumes and sound).
var boost_power := 0.0
## Let go of a wall with the help button and on the way down (it turns
## upright, and the thrusters cushion the landing).
var dropping := false

var _trick_axis := Vector3.ZERO
var _trick_name := ""
var _trick_latch := false
var _thrust_was := false
var _fly_time := 0.0
## Seconds the wheels have been off the surface it clings to.
var _off_surface := 0.0
## After a corner, a moment before the next one can start.
var _corner_cooldown := 0.0
## After a corner, a moment in which bumps don't count as crashes.
var _quiet := 0.0
var _ride_h := 0.5
## The corner being driven round (see _begin_corner); empty = none.
var _corner := {}
## Physics ticks until the next look round for something to grab.
var _scan_wait := 0
## The surface it last let go of (its normal and a point on it), not offered
## to grab again for _left_time seconds (so LB right after letting go flies).
var _left_n := Vector3.ZERO
var _left_p := Vector3.ZERO
var _left_time := 0.0
## Dropping: the thrusters are braking the fall.
var _cushion := false


func _ready() -> void:
	super._ready()
	_ride_h = ride_height()
	heading = _yaw_of(global_basis)


func surface_up() -> Vector3:
	return gravity_up


func exit_block_reason() -> String:
	if flying and altitude > 0.6:
		return "Come down and land first!"
	if stuck or not _corner.is_empty() or dropping:
		return "Drive back down to the ground first!"
	return ""


## Is it driving round a corner right now?
func cornering() -> bool:
	return not _corner.is_empty()


func _physics_process(dt: float) -> void:
	_corner_cooldown = maxf(_corner_cooldown - dt, 0.0)
	_quiet = maxf(_quiet - dt, 0.0)
	_left_time = maxf(_left_time - dt, 0.0)
	thruster_puff = maxf(thruster_puff - dt * 2.0, 0.0)
	if not _corner.is_empty():
		_corner_tick(dt)
		boost_power = move_toward(boost_power, 0.0, dt * 3.0)
		_thrust_was = thrust_input
		return
	if stuck:
		gravity_scale = 0.0
		push_central(-gravity_up * mass * G * (1.0 + fan_pull))
	else:
		gravity_scale = 1.0
	if _quiet > 0.0:
		_pending_impact = 0.0
	# (Boosting from a standstill without the gas: no holding it still.)
	auto_hold = not boost_input
	super._physics_process(dt)
	if stuck or flying:
		upside_down_time = 0.0
	var pressed := thrust_input and not _thrust_was
	_thrust_was = thrust_input
	_scan_wait -= 1
	if _scan_wait <= 0 or pressed:
		_scan_wait = 3
		grab_target = _find_grab()
	if pressed and not grab_target.is_empty():
		_grab(grab_target)
		return
	if pressed and not flying:
		_take_off()
	elif not flying:
		_track_surface(dt)
	if not flying:
		thruster_power = move_toward(thruster_power, 0.0, dt * 3.0)
	if dropping:
		_drop(dt)
	_boost(dt)


# --- Walls, ceilings and corners ---------------------------------------------

## Follows the surface under the wheels: clings to it when it's steep, lets
## go off it, and starts a corner when there's a wall ahead or an edge.
func _track_surface(dt: float) -> void:
	var n := Vector3.ZERO
	var c := Vector3.ZERO
	var count := 0
	var front := 0
	var rear_n := Vector3.ZERO
	var rear_c := Vector3.ZERO
	var rear := 0
	for w in wheels:
		if not w.grounded:
			continue
		n += w.contact_normal
		c += w.contact_point
		count += 1
		if w.is_front:
			front += 1
		else:
			rear += 1
			rear_n += w.contact_normal
			rear_c += w.contact_point
	if stuck and front == 0 and rear > 0 and _corner_cooldown <= 0.0 and forward_speed > 0.8:
		if _try_edge(rear_n.normalized(), rear_c / rear):
			return
	if count < 2:
		_off_surface += dt
		if stuck and _off_surface > 0.35:
			_release()
		return
	_off_surface = 0.0
	n = n.normalized()
	c /= count
	var steep := rad_to_deg(n.angle_to(Vector3.UP))
	if stuck:
		gravity_up = toward(gravity_up, n, 1.0 - exp(-14.0 * dt))
		if steep < release_angle:
			_release()
	elif grip_fan and steep > stick_angle and not dropping:
		stuck = true
		gravity_up = n
	elif count >= 3 and steep < release_angle:
		_left_time = 0.0   # (back on the ground: every wall can be grabbed again)
	# Round the corners of what it clings to by itself; off the ground only
	# with LB (_grab).
	if stuck:
		_try_climb(n, c)


## Lets go of the wall or ceiling: gravity is the world's again.
func _release() -> void:
	stuck = false
	gravity_up = Vector3.UP
	gravity_scale = 1.0
	_off_surface = 0.0


## Clinging to a wall: the next face right ahead (a ceiling, the wall at the
## end of a ceiling), gas on: drive onto it. Back down onto something
## flatter (a wall's foot, a ceiling's wall) needs no gas. Reversing works
## too (the brake is the gas then).
func _try_climb(n0: Vector3, c: Vector3) -> bool:
	if not grip_fan or _corner_cooldown > 0.0:
		return false
	var dir := 1.0 if forward_speed >= 0.0 else -1.0
	var speed := absf(forward_speed)
	if speed < 2.0:
		return false
	var f := -global_basis.z * dir
	f = (f - n0 * f.dot(n0)).normalized()
	var right := f.cross(n0)
	var reach := (body_front if dir > 0.0 else body_rear) + clampf(speed * 0.08, 0.35, 2.0)
	var base := c + n0 * 0.45
	var hit := _ray(base, base + f * reach)
	if hit.is_empty() or not _climbable(hit):
		return false
	var n1: Vector3 = hit["normal"]
	var ang := n0.angle_to(n1)
	if ang < deg_to_rad(35.0) or ang > deg_to_rad(150.0) or n1.dot(f) > -0.35:
		return false
	var pushing := (throttle_input if dir > 0.0 else brake_input) > 0.25
	var down := n1.y > n0.y + 0.3
	if not down and (speed < climb_min_speed or not pushing):
		return false
	# A wall, not a post, a kerb or a barrier: as wide as the car (both
	# sides) and taller than it.
	var dist := ((hit["position"] as Vector3) - base).dot(f)
	for off: Vector3 in [right * (body_half_width - 0.1), -right * (body_half_width - 0.1), n0 * 1.6]:
		var h2 := _ray(base + off, base + off + f * (dist + 1.2))
		if h2.is_empty() or (h2["normal"] as Vector3).dot(n1) < 0.8:
			return false
	_begin_corner(n0, c, hit["position"], n1, true, f)
	return true


## The front wheels ran off the end of the wall it clings to: if there's a
## face round the edge (the roof over a wall), drive over onto it.
func _try_edge(n0: Vector3, rear_c: Vector3) -> bool:
	if forward_speed > max_edge_speed:
		return false
	var f := -global_basis.z
	var t := (f - n0 * f.dot(n0)).normalized()
	var h := (global_position - rear_c).dot(n0)
	var o := global_position - n0 * h
	var ahead := absf(_front_pair[0].position.z) if _front_pair.size() == 2 else body_front * 0.6
	var probe := o + t * (ahead + 0.4) - n0 * 0.5
	var hit := _ray(probe, probe - t * (ahead + 2.2))
	if hit.is_empty() or not _climbable(hit):
		return false
	var n2: Vector3 = hit["normal"]
	var ang := n0.angle_to(n2)
	if ang < deg_to_rad(25.0) or ang > deg_to_rad(120.0) or n2.dot(t) < 0.15:
		return false
	_begin_corner(n0, o, hit["position"], n2, false, t)
	return true


## Starts driving round the corner between the surface it's on (normal n0,
## through `c`) and the next one (n1, through `p1`), going `travel` (along
## the old surface): `concave` = an inside corner (a wall ahead), else an
## outside edge. The corner's line is where
## the two planes meet; the car turns about it by the angle between them.
##
## Inside: the car's origin goes along a quarter ellipse from where it is to
## where it'll stand on the wall (its tail clear of the floor), so the body
## stays out of both; outside: the car pivots round the edge, sliding along
## its own length from where it is to just past the edge (the rear wheels on
## the new face). Either way it turns at a steady rate and leaves at the speed
## it came, plus whatever it had along the corner's line. A grab (`grab`,
## from up to ~20 m off) is an inside corner taken at least `min_speed`, in
## up to `t_max` s, that leaves along its nose (no skid sideways).
func _begin_corner(n0: Vector3, c: Vector3, p1: Vector3, n1: Vector3, concave: bool, travel: Vector3,
		grab := false, min_speed := 2.0, t_max := 0.55) -> void:
	var d := n0.dot(n1)
	var den := 1.0 - d * d
	if den < 0.03:
		return
	var bb := n1.dot(p1 - c) / den
	var k := c - n0 * (d * bb) + n1 * bb
	var e := n0.cross(n1).normalized()
	var beta := n0.angle_to(n1)
	var turn := Basis(e, beta)
	var b0 := global_basis.orthonormalized()
	var t0 := n0.cross(e).normalized()
	if t0.dot(travel) < 0.0:
		t0 = -t0   # along the old surface, the way it's going
	var t1 := turn * t0
	var h := clampf((global_position - c).dot(n0), 0.25, 1.2)
	var v := linear_velocity
	var v_e := v.dot(e)
	var across := (v - e * v_e).length()
	var speed := maxf(across, min_speed)
	var rel := global_position - k
	var a_e := rel.dot(e)
	var a_perp := rel - e * a_e
	var cn := {
		"kind": "inside" if concave else "edge", "k": k, "e": e, "beta": beta, "a_e": a_e, "v_e": v_e,
		"n0": n0, "n1": n1, "t0": t0, "q0": Quaternion(b0), "q1": Quaternion(turn * b0), "t": 0.0,
		"exit_v": t1 * speed + e * v_e,
	}
	if grab:
		var nose1 := -(turn * b0).z
		var out := t1 * maxf(across, 2.0) + e * v_e
		cn["exit_v"] = nose1 * maxf(out.dot(nose1), 0.0)
	if concave:
		var b_perp := n1 * h + t1 * (_reach_behind(b0, t0) + 0.3)
		cn["a"] = a_perp
		cn["b"] = b_perp
		var path := PI * 0.5 * sqrt((a_perp.length_squared() + b_perp.length_squared()) * 0.5)
		cn["T"] = clampf(path / speed, 0.14, t_max)
	else:
		var w2 := (absf(_rear_pair[0].position.z) if _rear_pair.size() == 2 else body_rear * 0.6) + 0.3
		cn["h0"] = a_perp.dot(n0)
		cn["h"] = h
		cn["s0"] = a_perp.dot(t0)
		cn["s1"] = w2
		var path := absf(w2 - float(cn["s0"])) + h * beta
		cn["T"] = clampf(path / speed, 0.1, 0.45)
	_start(cn)


## Rolls over onto the ceiling (or the wall across) `p1`, `n1` straight
## overhead: up to it in a moment, turning over round its nose on the way,
## keeping its speed along.
func _begin_flip(p1: Vector3, n1: Vector3) -> void:
	var b0 := global_basis.orthonormalized()
	var nose := -b0.z
	var axis := nose - n1 * nose.dot(n1)
	axis = axis.normalized() if axis.length() > 0.1 else b0.x
	var rolled := Basis(axis, PI) * b0
	var q1 := Quaternion(rolled.y, n1) * Quaternion(rolled)
	var rise := (p1 - global_position).dot(-n1) - _ride_h
	var v := linear_velocity
	var along := v - n1 * v.dot(n1)
	_start({
		"kind": "flip", "p0": global_position, "rise": -n1 * rise, "drift": along, "axis": axis,
		"n1": n1, "q0": Quaternion(b0), "q1": q1.normalized(), "t": 0.0, "T": clampf(rise / 8.0, 0.35, 0.9),
		"exit_v": along,
	})


func _start(cn: Dictionary) -> void:
	_corner = cn
	gravity_scale = 0.0
	thruster_puff = 1.0
	grab_target = {}


## Where the origin is `s` (0..1) of the way round the corner.
func _corner_pos(s: float) -> Vector3:
	var cn := _corner
	if cn["kind"] == "flip":
		return (cn["p0"] as Vector3) + (cn["rise"] as Vector3) * smoothstep(0.0, 1.0, s) \
			+ (cn["drift"] as Vector3) * float(cn["T"]) * s
	var e: Vector3 = cn["e"]
	var along: Vector3 = cn["k"] + e * (float(cn["a_e"]) + float(cn["v_e"]) * float(cn["T"]) * s)
	if cn["kind"] == "inside":
		var phi := s * PI * 0.5
		return along + (cn["a"] as Vector3) * cos(phi) + (cn["b"] as Vector3) * sin(phi)
	var turn := Basis(e, float(cn["beta"]) * s)
	var local: Vector3 = (cn["n0"] as Vector3) * lerpf(float(cn["h0"]), float(cn["h"]), s) \
		+ (cn["t0"] as Vector3) * lerpf(float(cn["s0"]), float(cn["s1"]), s)
	return along + turn * local


## Steers the body along the corner's path: each tick the velocities that
## put it exactly on the path's next point and turn (gravity off).
func _corner_tick(dt: float) -> void:
	var cn := _corner
	cn["t"] = float(cn["t"]) + dt
	var s := minf(float(cn["t"]) / float(cn["T"]), 1.0)
	gravity_scale = 0.0
	linear_velocity = (_corner_pos(s) - global_position) / dt
	var q: Quaternion
	if cn["kind"] == "flip":
		q = Quaternion(cn["axis"] as Vector3, PI * smoothstep(0.0, 1.0, s)) * (cn["q0"] as Quaternion)
		if s >= 1.0:
			q = cn["q1"]
	else:
		q = (cn["q0"] as Quaternion).slerp(cn["q1"], s)
	var dq := q * Quaternion(global_basis.orthonormalized()).inverse()
	if dq.w < 0.0:
		dq = -dq
	var ang := dq.get_angle()
	angular_velocity = dq.get_axis() * (ang / dt) if ang > 1e-5 else Vector3.ZERO
	airtime = 0.0
	upside_down_time = 0.0
	_pending_impact = 0.0
	# (The speedometer shows the speed it swings round at, not this tick's
	# small corrections back onto the path.)
	var v: Vector3 = cn["exit_v"]
	forward_speed = v.dot(-(Basis(cn["q1"] as Quaternion)).z)
	speed_kmh = v.length() * 3.6
	if s >= 1.0:
		_end_corner()


func _end_corner() -> void:
	var n1: Vector3 = _corner["n1"]
	# Exactly onto the path's end (a bump on the way can leave it a little
	# off, its wheels short of the new surface).
	global_transform = Transform3D(Basis(_corner["q1"] as Quaternion), _corner_pos(1.0))
	linear_velocity = _corner["exit_v"]
	angular_velocity = Vector3.ZERO
	_corner = {}
	_corner_cooldown = 0.05   # (a short wall: straight on into the ceiling's corner)
	_quiet = 0.3
	_off_surface = 0.0
	if rad_to_deg(n1.angle_to(Vector3.UP)) > release_angle and grip_fan:
		stuck = true
		gravity_up = n1
		gravity_scale = 0.0
	else:
		_release()


## How far the body reaches behind its origin along `dir` (oriented by `b`).
func _reach_behind(b: Basis, dir: Vector3) -> float:
	var most := 0.0
	var bottom := -_ride_h
	for x: float in [-body_half_width, body_half_width]:
		for y: float in [bottom, body_top]:
			for z: float in [-body_front, body_rear]:
				most = maxf(most, -(b * Vector3(x, y, z)).dot(dir))
	return most


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## Something the fan may cling to: solid world (not a vehicle, prop or
## character), unless it's marked "no_climb".
static func _climbable(hit: Dictionary) -> bool:
	var col: Object = hit.get("collider")
	if col == null or not (col is StaticBody3D) or col.has_meta("no_climb"):
		return false
	return true


## `from` turned toward `to` by `k` (0..1) of the angle between them, the
## short way round (any way round when they're opposite).
static func toward(from: Vector3, to: Vector3, k: float) -> Vector3:
	var axis := from.cross(to)
	var s := axis.length()
	var c := from.dot(to)
	if s < 1e-5:
		if c > 0.0:
			return to
		axis = from.cross(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.FORWARD)
		s = axis.length()
	return (Basis(axis / s, atan2(s, c) * k) * from).normalized()


# --- Grabbing walls (LB) -----------------------------------------------------

## The nearest wall or ceiling LB would grab ({} if none): ahead (farther the
## faster it goes), either side, or overhead; never the floor, the surface it
## clings to now, or the one it just let go of.
func _find_grab() -> Dictionary:
	if not grip_fan or not _corner.is_empty() or trick_left > 0.0:
		return {}
	var b := global_basis.orthonormalized()
	var up := b.y
	var nose := -b.z
	var o := global_position + up * 0.2
	var ahead := grab_reach + clampf(forward_speed * grab_ahead_time, 0.0, 16.0)
	var best := {}
	var best_gap := INF
	# (Each way: how far to look, and the two ways a wall must go on past
	# the car, to be a wall and not a post: across it, and up / along it.)
	for probe: Array in [[nose, body_front + ahead, b.x, up], [b.x, body_half_width + grab_reach, nose, up],
			[-b.x, body_half_width + grab_reach, nose, up], [up, body_top + grab_reach_up, nose, b.x]]:
		var d: Vector3 = probe[0]
		var hit := _ray(o, o + d * float(probe[1]))
		if hit.is_empty() or not _climbable(hit):
			continue
		var n: Vector3 = hit["normal"]
		var p: Vector3 = hit["position"]
		var gap := (p - o).dot(d)
		# (Driving at a wall, it's as near as it'll be in a moment: under a
		# ceiling, the wall it's about to reach wins.)
		var near := gap - (maxf(forward_speed, 0.0) * grab_ahead_time if d == nose else 0.0)
		if near >= best_gap or n.y > 0.82 or n.dot(d) > -0.35 or n.angle_to(up) < deg_to_rad(35.0):
			continue
		if _left_time > 0.0 and n.dot(_left_n) > 0.95 and absf((p - _left_p).dot(n)) < 1.0:
			continue
		if not _wide_enough(o, d, gap, n, probe[2], probe[3]):
			continue
		best_gap = near
		best = {"position": p, "normal": n, "what": "ceiling" if n.y < -0.5 else "wall"}
	return best


## The wall hit `gap` m off along `d` (normal `n`) goes on past the car both
## ways along `across` and 1.4 m along `along`: a wall or a ceiling, not a
## post, a sign or a barrier.
func _wide_enough(o: Vector3, d: Vector3, gap: float, n: Vector3, across: Vector3, along: Vector3) -> bool:
	var half := body_half_width - 0.1 if absf(across.dot(global_basis.x)) > 0.5 else 1.2
	for off: Vector3 in [across * half, -across * half, along * 1.4]:
		var h := _ray(o + off, o + off + d * (gap + 1.2))
		if h.is_empty() or (h["normal"] as Vector3).dot(n) < 0.8:
			return false
	return true


## The words for the HUD's LB prompt ("" = nothing to grab).
func grab_prompt() -> String:
	if grab_target.is_empty():
		return ""
	return "Onto the ceiling" if grab_target["what"] == "ceiling" else "Grab the wall"


## LB with `target` (from _find_grab) in reach: swoops onto it, round a
## corner onto a wall (from the ground, a wall or the air) or rolling over
## onto a ceiling overhead.
func _grab(target: Dictionary) -> void:
	var n1: Vector3 = target["normal"]
	var p1: Vector3 = target["position"]
	var n0 := global_basis.orthonormalized().y
	flying = false
	dropping = false
	trick_left = 0.0
	_left_time = 0.0
	_release()
	if n0.dot(n1) < -0.8:
		_begin_flip(p1, n1)
	else:
		var to_wall := -n1 - n0 * (-n1).dot(n0)
		_begin_corner(n0, global_position - n0 * _ride_h, p1, n1, true, to_wall.normalized(), true, 7.0, 0.9)
	if _corner.is_empty():
		_take_off()   # (couldn't work out a way onto it: the thrusters, as without a wall)


## Y / R on a wall or a ceiling: lets go and drops off, pushed clear by a
## puff (see _drop); LB on the way down flies.
func _let_go() -> void:
	var away := gravity_up
	_left_n = gravity_up
	_left_p = global_position - gravity_up * _ride_h
	_left_time = 5.0
	_release()
	dropping = true
	linear_velocity += away * 3.0
	thruster_puff = 0.8


## On the way down after letting go: turns upright, and near the ground the
## thrusters brake the fall, just enough to touch down at a walk.
func _drop(_dt: float) -> void:
	# (Down on its wheels on something flat-ish; sliding down the wall it
	# let go of doesn't count.)
	if flying or stuck or (grounded_wheels >= 3 and global_basis.y.y > 0.8):
		dropping = false
		_cushion = false
		return
	_level_toward(Vector3.UP, 0.0)
	altitude = _clearance()
	var down := -linear_velocity.y
	if down < 3.0 or altitude < 0.05:
		return
	# The braking it takes to be down to 3 m/s at the ground: once that's
	# over half a g it brakes (and keeps on braking until it's done).
	var need := (down * down - 9.0) / (2.0 * altitude)
	if need > 0.5 * G:
		_cushion = true
	if _cushion and need > 0.1 * G:
		var a := clampf(G + need * 1.2, 0.0, 2.8 * G)
		push_central(Vector3.UP * mass * a)
		thruster_power = maxf(thruster_power, clampf(a / (2.8 * G) + 0.2, 0.0, 1.0))


# --- Boost (RB) --------------------------------------------------------------

## The rear thrusters: along the nose (along the surface on wheels), fading
## out near boost_max_speed. Flying, _fly pushes.
func _boost(dt: float) -> void:
	var on := boost_input and fuel_power > 0.5 and _corner.is_empty()
	boost_power = move_toward(boost_power, 1.0 if on else 0.0, dt * (6.0 if on else 3.0))
	if not on or flying:
		return
	var f := -global_basis.z
	var n := gravity_up if stuck else (global_basis.y if grounded_wheels >= 2 else Vector3.ZERO)
	if n != Vector3.ZERO:
		f = (f - n * f.dot(n)).normalized()
	var v_f := linear_velocity.dot(f)
	push_central(f * mass * boost_accel * (1.0 - smoothstep(0.85, 1.0, v_f / boost_max_speed)))


# --- Thrusters ---------------------------------------------------------------

## Lifts off: straight up off the ground, or away from the wall / ceiling.
## In the air (off a jump, after letting go of a wall) it just starts flying,
## and the hover catches it.
func _take_off() -> void:
	var lift := Vector3.UP
	var nose := -global_basis.z
	var on_wheels := grounded_wheels >= 2 or stuck
	dropping = false
	if stuck:
		lift = gravity_up
		_left_n = gravity_up
		_left_p = global_position - gravity_up * _ride_h
		_left_time = 1.5
		_release()
	flying = true
	_fly_time = 0.0
	trick_left = 0.0
	_trick_latch = handbrake_input
	if absf(nose.y) < 0.9:
		heading = _yaw_of(global_basis)
	elif Vector2(lift.x, lift.z).length() > 0.3:
		heading = atan2(lift.x, lift.z)   # (levelling out turns the nose toward the wall it left)
	var along := linear_velocity.dot(lift)
	if on_wheels and along < lift_off_speed:
		linear_velocity += lift * (lift_off_speed - along)
	thruster_puff = 1.0
	gravity_scale = 1.0


func _update_air(dt: float, was_airborne: bool) -> void:
	if flying:
		airtime = 0.0
		_fly(dt)
		return
	if stuck:
		airtime = 0.0   # (a hop along a wall isn't a jump)
		return
	super._update_air(dt, was_airborne)


func _fly(dt: float) -> void:
	_fly_time += dt
	var b := global_basis.orthonormalized()
	var up := b.y
	var nose := -b.z
	var v := linear_velocity
	altitude = _clearance()
	var empty := fuel_power < 0.999
	if trick_left <= 0.0 and up.y > 0.3 and absf(nose.y) < 0.9:
		heading = _yaw_of(b)
	var hd := heading_dir()
	var hr := hd.cross(Vector3.UP)
	var v_h := Vector3(v.x, 0.0, v.z)
	var v_f := v_h.dot(hd)
	var v_s := v_h.dot(hr)

	# Tricks: handbrake + gas / brake = front / back flip, + steering = roll.
	var pitch_cmd := throttle_input - brake_input
	if not handbrake_input or (absf(pitch_cmd) < 0.3 and absf(steer_input) < 0.3):
		_trick_latch = false
	if handbrake_input and not _trick_latch and trick_left <= 0.0 and altitude > trick_height and not empty:
		if absf(pitch_cmd) > 0.5 or absf(steer_input) > 0.5:
			_trick_latch = true
			trick_left = TAU - 0.3
			if absf(pitch_cmd) >= absf(steer_input):
				_trick_axis = Vector3(-signf(pitch_cmd), 0.0, 0.0)   # gas = nose down = front flip
				_trick_name = "FRONTFLIP" if pitch_cmd > 0.0 else "BACKFLIP"
			else:
				_trick_axis = Vector3(0.0, 0.0, -signf(steer_input))
				_trick_name = "BARREL ROLL"
	var tricking := trick_left > 0.0
	var fwd_in := 0.0 if (tricking or handbrake_input) else throttle_input
	var brake_in := 0.0 if (tricking or handbrake_input) else brake_input

	# Height: hold to climb, the brake sinks (softly near the ground), let
	# go and it holds its height; never scraping along the ground.
	var vs_want := 0.0
	if thrust_input and not tricking:
		vs_want = climb_rate
	elif brake_in > 0.1:
		vs_want = -sink_rate * brake_in
	if empty:
		vs_want = minf(vs_want, -1.2)
	if vs_want < 0.0 and altitude < 6.0:
		vs_want = maxf(vs_want, -lerpf(1.6, sink_rate, altitude / 6.0))
	if altitude < hover_clearance and brake_in < 0.1 and not empty:
		vs_want = maxf(vs_want, (hover_clearance - altitude) * 3.0)
	# (Falling fast, it catches itself harder.)
	var a_up := clampf((vs_want - v.y) * 3.0, -0.8 * G, (2.2 if v.y < -3.0 else 1.6) * G)

	# Along: the gas pushes forward, the brake slows it, let go and it
	# coasts down; sideways drift dies away (it goes where it points). The
	# boost pushes harder and faster, gas or not.
	var boosting := boost_input and not tricking and not empty
	var push := maxf(fwd_in, 1.0 if boosting else 0.0)
	var top := boost_fly_max_speed if boosting else fly_max_speed
	var a_f := push * (fly_accel + (boost_accel if boosting else 0.0)) \
		* (1.0 - smoothstep(0.85, 1.0, v_f / top)) * fuel_power
	if brake_in > 0.1:
		a_f -= clampf(v_f * 4.0, -10.0 * brake_in, 10.0 * brake_in)
	elif push < 0.05:
		a_f -= v_f * 0.35
	var a_s := -v_s * 3.0
	push_central(Vector3.UP * mass * (G + a_up) + (hd * a_f + hr * a_s) * mass)
	var lift_frac := clampf((G + a_up) / (2.2 * G), 0.0, 1.0)
	thruster_power = move_toward(thruster_power, maxf(lift_frac, absf(a_f) / (fly_accel * 2.0)), dt * 4.0)
	engine_load = maxf(engine_load, thruster_power)

	# Attitude: level, leaning into turns and a little with the push; the
	# steering turns it; a trick spins it round its axis once.
	var rate := lerpf(fly_turn_rate, fly_fast_turn_rate, clampf(absf(v_f) / 40.0, 0.0, 1.0))
	var yaw_w := -clampf(steer_input, -1.0, 1.0) * rate
	var bank := clampf(steer_input, -1.0, 1.0) * lerpf(0.12, 0.42, clampf(absf(v_f) / 30.0, 0.0, 1.0))
	var lean := clampf(a_f / G * 0.6, -0.25, 0.25)
	var want_up := (Vector3.UP + hd * tan(lean) + hr * tan(bank)).normalized()
	if tricking:
		var axis := b * _trick_axis
		_spin_toward(axis * trick_rate)
		trick_left -= absf(angular_velocity.dot(axis)) * dt
		if trick_left <= 0.0:
			trick_left = 0.0
			flight_trick.emit(_trick_name)
	else:
		_level_toward(want_up, yaw_w)

	# Down on its wheels (coming down, not climbing): landed.
	if _fly_time > 0.6 and grounded_wheels >= 3 and not thrust_input and v.y < 1.5 and not tricking:
		flying = false
		trick_left = 0.0


## Turns the body's up toward `want_up`, spinning at `yaw_w` (rad/s) round
## the world's up, the way the thrusters would (upside down: rolls over).
func _level_toward(want_up: Vector3, yaw_w: float) -> void:
	var b := global_basis.orthonormalized()
	var up := b.y
	var w_want := Vector3.ZERO
	var axis := up.cross(want_up)
	var s := axis.length()
	if s > 1e-4:
		w_want = axis / s * atan2(s, up.dot(want_up)) * 5.0
	elif up.dot(want_up) < 0.0:
		w_want = b.z * 6.0   # upside down: roll back over
	_spin_toward(w_want + Vector3.UP * yaw_w)


## Torque toward spinning at `w_want` (rad/s), no harder than the thrusters
## can.
func _spin_toward(w_want: Vector3) -> void:
	var b := global_basis.orthonormalized()
	var dw := (w_want - angular_velocity) * 9.0
	if dw.length() > 16.0:
		dw = dw.normalized() * 16.0
	var I := inertia if inertia != Vector3.ZERO else Vector3(2400, 2700, 800)
	var local := b.transposed() * dw
	push_torque(b * Vector3(local.x * I.x, local.y * I.y, local.z * I.z))


## Height of the wheels over whatever is under the car (the sea counts).
func _clearance() -> float:
	var p := global_position
	var hit := _ray(p, p + Vector3.DOWN * 40.0)
	var ground := MapLayout.SEA_LEVEL
	if not hit.is_empty():
		ground = maxf((hit["position"] as Vector3).y, ground)
	return maxf(p.y - ground - _ride_h, 0.0)


static func _yaw_of(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)


## The nose's direction on the map (unit, horizontal), while flying.
func heading_dir() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


# --- Help, teleports ---------------------------------------------------------

## R / gamepad Y. Flying: stop and hover level where it is. On a wall or a
## ceiling (or swooping onto one): let go and drop off it (_let_go).
## Otherwise upright on the ground below, like any car.
func reset_upright() -> void:
	trick_left = 0.0
	if not _corner.is_empty():
		_corner = {}
		gravity_up = global_basis.orthonormalized().y
		if gravity_up.y >= 0.9:
			_release()
	if flying and altitude > 2.0:
		var pos := global_position
		teleport(Transform3D(Basis.looking_at(heading_dir(), Vector3.UP), pos))
		flying = true
		_fly_time = 1.0
		return
	if stuck or gravity_up.y < 0.9:
		_let_go()
		return
	super.reset_upright()


func teleport(xform: Transform3D) -> void:
	_corner = {}
	_release()
	flying = false
	dropping = false
	grab_target = {}
	_left_time = 0.0
	trick_left = 0.0
	thruster_power = 0.0
	thruster_puff = 0.0
	_quiet = 0.2
	super.teleport(xform)
	heading = _yaw_of(xform.basis)
