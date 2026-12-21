extends RefCounted
## The --roadster=<dir> dev test (run from DevTools): the flying roadster
## driven through the player's own controls (Input actions, like a gamepad
## would), with pass/fail checks and screenshots. It builds a test tower and
## a canopy (a wall under an overhanging slab) on the Airfield's runway:
##   picking it in the garage, a standing start, driving at the tower (onto
##   the wall, up it, over the edge onto the roof), parked on a wall, a slow
##   bump into a wall (no climb), a lamp-post-thin pillar (no climb), the
##   canopy (up the wall onto the ceiling, along it upside down), the camera's
##   level on the wall and the ceiling, getting out on a wall (refused), the
##   help button on a wall, the thrusters (lift off, hover, climb, fly, turn,
##   a flip and a roll, the help button in the air, land), off a wall on the
##   thrusters, a real city building, and the stunts it scores.

const ACTIONS := ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "thrusters"]
## The test tower and canopy, on the runway (x east, the runway along x at z 300).
const TOWER_X := 380.0          # its west face
const TOWER := Vector3(24.0, 30.0, 26.0)
const CANOPY_X := 470.0         # the wall under the slab (west face)
const SLAB_LOW := 7.0           # underside of the slab
const SLAB := Vector3(50.0, 3.0, 26.0)
const PILLAR_X := 345.0

var tools: Node
var game: Game
var dir := ""
var fails := 0
var checks := 0
var _ground := 1.0
var _props: Array[Node] = []
var _tricks: Array[String] = []


func _init(t: Node, g: Game, d: String) -> void:
	tools = t
	game = g
	dir = d


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := tools.get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))
	print("shot: ", name)


func tick() -> void:
	await tools.get_tree().physics_frame


func dt() -> float:
	return tools.get_physics_process_delta_time()


func _axis(action: String, v: float) -> void:
	if v > 0.001:
		# Analog strength (< 1: the controller takes it as a stick, not a key).
		Input.action_press(action, minf(v, 0.98))
	else:
		Input.action_release(action)


## Gas, brake, steering (-1..1, + = right), handbrake, thrusters.
func pads(gas: float, brake := 0.0, steer := 0.0, hand := false, thrust := false) -> void:
	_axis("accelerate", gas)
	_axis("brake", brake)
	_axis("steer_right", maxf(steer, 0.0))
	_axis("steer_left", maxf(-steer, 0.0))
	if hand:
		Input.action_press("handbrake")
	else:
		Input.action_release("handbrake")
	if thrust:
		Input.action_press("thrusters")
	else:
		Input.action_release("thrusters")


func release() -> void:
	for a in ACTIONS:
		Input.action_release(a)


func car() -> Roadster:
	return game.vehicle as Roadster


func telemetry(label: String, r: Roadster) -> void:
	var b := r.global_basis
	print("  %s: %.0f km/h fwd %.1f  pos (%.1f, %.1f, %.1f)  up (%.2f, %.2f, %.2f)  g-up (%.2f, %.2f, %.2f)  stuck %s fly %s corner %s wheels %d alt %.1f" % [
		label, r.speed_kmh, r.forward_speed, r.global_position.x, r.global_position.y, r.global_position.z,
		b.y.x, b.y.y, b.y.z, r.gravity_up.x, r.gravity_up.y, r.gravity_up.z, r.stuck, r.flying, r.cornering(),
		r.grounded_wheels, r.altitude])


## Runs `seconds` with the given controls, printing telemetry every `every` s;
## stops early when `until` (a Callable on the car) returns true.
func drive(seconds: float, gas: float, brake := 0.0, steer := 0.0, hand := false, thrust := false,
		label := "", every := 0.5, until := Callable()) -> float:
	var t := 0.0
	var next := 0.0
	pads(gas, brake, steer, hand, thrust)
	while t < seconds:
		await tick()
		t += dt()
		if label != "" and t >= next:
			next += every
			telemetry("%s t=%.2f" % [label, t], car())
		if until.is_valid() and until.call(car()):
			break
	return t


## Puts the roadster on the runway at `x`, nose east (+X), standing.
func place(x: float, z := 300.0) -> void:
	var r := car()
	var p := Vector3(x, _ground + r.ride_height() + 0.05, z)
	r.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), p))
	game.camera.snap()
	release()
	await tools._wait(30)


func _block(name: String, center: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mesh.material = mat
	mi.mesh = mesh
	body.add_child(mi)
	game.world.add_child(body)
	body.global_position = center
	_props.append(body)
	return body


func _build_course() -> void:
	var q := PhysicsRayQueryParameters3D.create(Vector3(TOWER_X - 60.0, 50.0, 300.0), Vector3(TOWER_X - 60.0, -20.0, 300.0), 1)
	var hit := game.world.get_world_3d().direct_space_state.intersect_ray(q)
	_ground = (hit["position"] as Vector3).y if not hit.is_empty() else 1.0
	print("  runway at y %.2f" % _ground)
	var g := _ground
	_block("TestTower", Vector3(TOWER_X + TOWER.x * 0.5, g + TOWER.y * 0.5, 300.0), TOWER, Color(0.62, 0.6, 0.56))
	_block("TestCanopyWall", Vector3(CANOPY_X + 5.0, g + SLAB_LOW * 0.5, 300.0), Vector3(10.0, SLAB_LOW, SLAB.z), Color(0.55, 0.57, 0.6))
	_block("TestCanopySlab", Vector3(CANOPY_X + 10.0 - SLAB.x * 0.5, g + SLAB_LOW + SLAB.y * 0.5, 300.0), SLAB, Color(0.5, 0.52, 0.55))
	_block("TestPillar", Vector3(PILLAR_X, g + 3.0, 286.0), Vector3(0.4, 6.0, 0.4), Color(0.3, 0.3, 0.32))
	await tools._wait(5)


func run() -> void:
	game.teleport_to(6)   # the Airfield
	await tools._wait(30)
	if game.possession.driving():
		game.possession.exit()
		await tools._wait(240)
	await _build_course()
	var index := VehicleCatalog.index_of_id("roadster")
	check(index >= 0, "the flying roadster is in the garage's list")
	game.change_vehicle(index)
	await tools._wait(5)
	var r := car()
	check(r != null, "the garage's roadster is the player's vehicle")
	if r == null:
		return
	r.flight_trick.connect(func(n: String) -> void: _tricks.append(n))
	check(game.possession.driving() and game.controller.vehicle == r, "driving it, with the car controls")
	check(game.camera.current, "the chase camera is showing")
	for section: Callable in [_launch, _tower, _roof_and_off, _parked_on_wall, _down_the_wall, _no_climb, _ceiling,
			_exit_and_help, _thrusters, _off_wall_thrusters, _city_building]:
		await section.call(r)
		r = await _still_driving()
	release()
	game.menu.show_page("controls_roadster")
	await tools._wait(5)
	check(game.menu.page == "controls_roadster" and game.menu.visible, "the menu has a page of roadster controls")
	await shot("10_controls_roadster")
	game.menu.close()
	for p in _props:
		p.queue_free()
	print("ROADSTER: %d checks, %d failed" % [checks, fails])


## Back in the driver's seat if a failed check left the player on foot, so
## one failure doesn't spoil the rest.
func _still_driving() -> Roadster:
	if not game.possession.driving():
		print("  (back into the car)")
		game.ensure_driving()
		await tools._wait(10)
	return car()


func _launch(r: Roadster) -> void:
	print("-- standing start")
	await place(TOWER_X - 300.0)
	var t := 0.0
	var t100 := -1.0
	pads(1.0)
	while t < 6.0:
		await tick()
		t += dt()
		if t100 < 0.0 and r.speed_kmh >= 100.0:
			t100 = t
	telemetry("after 6 s", r)
	check(t100 > 0.0 and t100 < 3.2, "0-100 km/h in %.2f s" % t100)
	check(not r.stuck and not r.flying and r.gravity_up.is_equal_approx(Vector3.UP), "an ordinary car on the flat")
	pads(0.0, 1.0)
	await drive(4.0, 0.0, 1.0)
	release()


func _tower(r: Roadster) -> void:
	print("-- at the tower: onto the wall and up")
	await place(TOWER_X - 70.0)
	var t := await drive(8.0, 1.0, 0.0, 0.0, false, false, "approach", 0.5, func(c: Roadster) -> bool: return c.cornering())
	check(r.cornering(), "drives onto the wall at the corner (after %.1f s, %.0f km/h)" % [t, r.speed_kmh])
	var speed_in := r.speed_kmh
	t = await drive(1.0, 1.0, 0.0, 0.0, false, false, "corner", 0.05, func(c: Roadster) -> bool: return not c.cornering())
	telemetry("after the corner", r)
	check(r.stuck and r.gravity_up.dot(Vector3.LEFT) > 0.95, "on the wall, the fan holding it (gravity up (%.2f, %.2f, %.2f))" % [r.gravity_up.x, r.gravity_up.y, r.gravity_up.z])
	check(r.global_basis.y.dot(Vector3.LEFT) > 0.9 and (-r.global_basis.z).y > 0.9, "standing on the wall, nose up")
	check(r.speed_kmh > speed_in * 0.8, "kept its speed round the corner (%.0f -> %.0f km/h)" % [speed_in, r.speed_kmh])
	await drive(0.3, 1.0, 0.0, 0.0, false, false, "up the wall", 0.1)
	await shot("01_up_the_wall")
	check(r.grounded_wheels >= 3 and absf(r.global_position.x - (TOWER_X - r.ride_height())) < 0.6,
		"wheels on the wall (%d), body beside it (x %.2f)" % [r.grounded_wheels, r.global_position.x])


func _roof_and_off(r: Roadster) -> void:
	print("-- over the top onto the roof")
	var top := _ground + TOWER.y
	var t := await drive(4.0, 1.0, 0.0, 0.0, false, false, "to the top", 0.25, func(c: Roadster) -> bool: return c.cornering())
	check(r.cornering(), "drives over the edge at the top (%.1f s)" % t)
	await drive(1.0, 0.6, 0.0, 0.0, false, false, "edge", 0.05, func(c: Roadster) -> bool: return not c.cornering())
	await drive(0.5, 0.3, 0.0, 0.0, false, false, "on the roof", 0.1)
	telemetry("roof", r)
	check(not r.stuck and r.global_basis.y.y > 0.95 and r.global_position.y > top and r.global_position.y < top + 1.5,
		"on the roof, upright, gravity back to normal (y %.1f, roof %.1f)" % [r.global_position.y, top])
	await shot("02_on_the_roof")
	await drive(3.0, 0.0, 1.0)
	release()


func _parked_on_wall(r: Roadster) -> void:
	print("-- parked on the wall")
	await place(TOWER_X - 15.0)
	await drive(8.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return c.cornering())
	await drive(1.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return not c.cornering())
	await drive(3.0, 0.0, 1.0, 0.0, false, false, "braking on the wall", 0.5, func(c: Roadster) -> bool: return absf(c.forward_speed) < 0.3)
	release()
	await tools._wait(30)
	var p0 := r.global_position
	await drive(3.0, 0.0)
	telemetry("parked", r)
	check(r.stuck and r.global_position.distance_to(p0) < 0.3, "stays put on the wall with nothing pressed (moved %.2f m)" % r.global_position.distance_to(p0))
	check(r.upside_down_time == 0.0 and not game.hud._hint.visible, "no 'flip your car' hint on a wall")
	await shot("03_parked_on_wall")
	game.possession.exit()
	await tools._wait(10)
	check(game.possession.driving() and game.hud._toast.visible, "can't get out on the wall ('%s')" % game.hud._toast.text)
	await shot("04_no_getting_out")
	print("-- the help button on the wall")
	r.reset_upright()
	await tools._wait(60)
	telemetry("after help", r)
	check(not r.stuck and r.global_basis.y.y > 0.95 and r.global_position.y < _ground + 2.0, "back on the ground below, upright")


func _down_the_wall(r: Roadster) -> void:
	print("-- backing down the wall, coasting the last bit")
	await place(TOWER_X - 15.0)
	await drive(8.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return c.cornering())
	await drive(1.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return not c.cornering())
	await drive(3.0, 0.0, 1.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return absf(c.forward_speed) < 0.3)
	check(r.stuck, "stopped on the wall")
	await drive(1.0, 0.0, 1.0, 0.0, false, false, "reversing down", 0.25)
	var t := await drive(6.0, 0.0, 0.0, 0.0, false, false, "coasting down", 0.25, func(c: Roadster) -> bool: return c.cornering())
	check(r.cornering(), "back round the corner onto the ground without the gas (%.1f s)" % t)
	await drive(1.0, 0.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return not c.cornering())
	await drive(1.5, 0.0, 1.0, 0.0, false, false, "on the ground", 0.5)
	telemetry("down", r)
	check(not r.stuck and r.global_basis.y.y > 0.95 and r.global_position.y < _ground + 1.0 and (-r.global_basis.z).x > 0.9,
		"on the ground at the foot of the wall, facing it")
	release()


func _no_climb(r: Roadster) -> void:
	print("-- slow bump into the wall: no climb")
	await place(TOWER_X - 5.0)
	await drive(4.0, 0.25, 0.0, 0.0, false, false, "creep", 0.5)
	telemetry("creep", r)
	check(not r.stuck and r.global_basis.y.y > 0.95, "a slow bump stays on the ground")
	await drive(2.0, 0.0, 1.0)
	print("-- a thin pillar: no climb")
	await place(PILLAR_X - 40.0, 286.0)
	var climbed := false
	var t := 0.0
	pads(0.7)
	while t < 5.0:
		await tick()
		t += dt()
		climbed = climbed or r.cornering() or r.stuck
		if r.global_position.x > PILLAR_X + 3.0:
			break
	telemetry("pillar", r)
	check(not climbed, "doesn't try to climb a post")
	await drive(3.0, 0.0, 1.0)


func _ceiling(r: Roadster) -> void:
	print("-- the canopy: up the wall onto the ceiling")
	await place(CANOPY_X - 30.0)
	await drive(8.0, 0.8, 0.0, 0.0, false, false, "approach", 0.5, func(c: Roadster) -> bool: return c.cornering())
	await drive(1.0, 0.8, 0.0, 0.0, false, false, "corner 1", 0.05, func(c: Roadster) -> bool: return not c.cornering())
	var t := await drive(3.0, 0.8, 0.0, 0.0, false, false, "up", 0.1, func(c: Roadster) -> bool: return c.cornering())
	check(r.cornering(), "turns onto the ceiling at the top of the wall")
	await drive(1.0, 0.8, 0.0, 0.0, false, false, "corner 2", 0.05, func(c: Roadster) -> bool: return not c.cornering())
	await drive(0.3, 0.6, 0.0, 0.0, false, false, "ceiling", 0.1)
	telemetry("on the ceiling", r)
	check(r.stuck and r.gravity_up.y < -0.95 and r.global_basis.y.y < -0.9, "upside down on the ceiling, held by the fan")
	check(absf(r.global_position.y - (_ground + SLAB_LOW - r.ride_height())) < 0.6, "just under the slab (y %.1f)" % r.global_position.y)
	await drive(0.4, 0.0, 1.0)
	var cam := game.camera
	check(cam.global_basis.y.y < -0.5, "the camera has rolled round with it (cam up y %.2f)" % cam.global_basis.y.y)
	await shot("05_on_the_ceiling")
	await drive(1.5, 0.0, 1.0, 0.0, false, false, "stop", 0.5)
	release()
	await drive(2.0, 0.0)
	check(r.stuck and r.global_basis.y.y < -0.9, "stays on the ceiling standing still")


func _exit_and_help(r: Roadster) -> void:
	print("-- off the ceiling: help button")
	r.reset_upright()
	await tools._wait(90)
	telemetry("after help", r)
	check(not r.stuck and r.global_basis.y.y > 0.95, "help puts it back on the ground, upright")
	await tools._wait(30)
	check(game.camera.global_basis.y.y > 0.8, "the camera is level again")


func _thrusters(r: Roadster) -> void:
	print("-- thrusters: lift off and hover")
	await place(TOWER_X - 150.0)
	await drive(0.1, 0.0, 0.0, 0.0, false, true)
	check(r.flying, "LB / Shift fires the thrusters")
	await drive(1.0, 0.0, 0.0, 0.0, false, true, "lift-off", 0.25)
	var fx := r.get_node_or_null("Thrusters") as RoadsterEffects
	check(fx != null and (fx.get_node("Plumes") as Node3D).visible, "white plumes under the nozzles while it climbs")
	await shot("06_lift_off")
	release()
	await drive(2.0, 0.0)
	check(r.flying and r.altitude > 4.0, "up in the air (%.1f m)" % r.altitude)
	var y0 := r.global_position.y
	var p0 := r.global_position
	await drive(3.0, 0.0, 0.0, 0.0, false, false, "hover", 1.0)
	check(absf(r.global_position.y - y0) < 0.6, "holds its height with nothing pressed (%.2f m)" % absf(r.global_position.y - y0))
	check(r.global_position.distance_to(p0) < 1.5 and r.global_basis.y.y > 0.98, "stays put, level")
	await shot("06_hover")
	check(game.hud._help_text.text.begins_with("[b]FLYING ROADSTER"), "the help shows the roadster's controls")
	print("-- climb")
	var alt0 := r.altitude
	await drive(2.0, 0.0, 0.0, 0.0, false, true, "climb", 0.5)
	check(r.altitude > alt0 + 9.0, "holding the thrusters climbs (%.1f -> %.1f m)" % [alt0, r.altitude])
	print("-- fly forward and turn")
	await drive(4.0, 1.0, 0.0, 0.0, false, false, "forward", 1.0)
	check(r.speed_kmh > 120.0 and r.flying, "the gas flies it forward (%.0f km/h)" % r.speed_kmh)
	var h0 := r.heading
	await drive(2.0, 0.6, 0.0, 1.0, false, false, "turn right", 0.5)
	var turned := rad_to_deg(wrapf(h0 - r.heading, -PI, PI))
	check(turned > 60.0, "steering turns it right (%.0f°)" % turned)
	check(r.global_basis.x.y < -0.1, "leaning into the turn")
	await shot("07_flying_turn")
	await drive(3.0, 0.0, 0.0, 0.0, false, false, "coast", 1.0)
	print("-- flip and roll")
	_tricks.clear()
	await drive(0.2, 1.0, 0.0, 0.0, true)
	await drive(2.0, 0.0, 0.0, 0.0, true, false, "flip", 0.25, func(c: Roadster) -> bool: return c.trick_left <= 0.0)
	release()
	await drive(1.0, 0.0)
	check(_tricks.has("FRONTFLIP"), "handbrake + gas: a front flip (%s)" % str(_tricks))
	await drive(0.2, 0.0, 0.0, 1.0, true)
	await drive(2.0, 0.0, 0.0, 0.0, true, false, "roll", 0.25, func(c: Roadster) -> bool: return c.trick_left <= 0.0)
	release()
	await drive(1.0, 0.0)
	check(_tricks.has("BARREL ROLL"), "handbrake + steering: a barrel roll (%s)" % str(_tricks))
	check(r.global_basis.y.y > 0.95 and r.flying, "level again afterwards, still flying")
	print("-- getting out in the air, the help button")
	game.possession.exit()
	await tools._wait(10)
	check(game.possession.driving(), "can't get out in the air")
	r.angular_velocity = Vector3(1.0, 0.5, 2.0)
	r.reset_upright()
	await tools._wait(20)
	check(r.flying and r.global_basis.y.y > 0.99 and r.linear_velocity.length() < 1.0, "help in the air: level, hovering")
	print("-- come down and land")
	var t := await drive(20.0, 0.0, 1.0, 0.0, false, false, "down", 1.0, func(c: Roadster) -> bool: return not c.flying)
	check(not r.flying and r.grounded_wheels >= 3, "the brake brings it down and it lands (%.1f s)" % t)
	check(r.linear_velocity.length() < 4.0, "a soft landing")
	await drive(1.0, 0.0)


func _off_wall_thrusters(r: Roadster) -> void:
	print("-- off a wall on the thrusters")
	await place(TOWER_X - 60.0)
	await drive(8.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return c.cornering())
	await drive(1.0, 1.0, 0.0, 0.0, false, false, "", 0.5, func(c: Roadster) -> bool: return not c.cornering())
	await drive(0.3, 0.5)
	check(r.stuck, "on the wall")
	await drive(0.1, 0.0, 0.0, 0.0, false, true)
	release()
	await drive(2.5, 0.0, 0.0, 0.0, false, false, "pushed off", 0.5)
	check(r.flying and not r.stuck and r.global_position.x < TOWER_X - 2.0, "pushes away from the wall and hovers (x %.1f)" % r.global_position.x)
	check(r.global_basis.y.y > 0.95, "levelled out")
	await shot("08_off_the_wall")
	await drive(20.0, 0.0, 1.0, 0.0, false, false, "", 1.0, func(c: Roadster) -> bool: return not c.flying)


func _city_building(r: Roadster) -> void:
	print("-- a real building in the city")
	var space := game.world.get_world_3d().direct_space_state
	var g := MapLayout.CITY_GRID
	var start := Vector3.ZERO
	var wall_x := 0.0
	for i in range(1, g.size() - 1):
		for j in g.size() - 1:
			for dz: float in [0.0, -12.0, 12.0]:
				var z := (g[j] + g[j + 1]) * 0.5 + dz
				var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(g[i], 60.0, z), Vector3(g[i], -20.0, z), 1))
				if down.is_empty():
					continue
				var y: float = (down["position"] as Vector3).y
				var low := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(g[i], y + 1.0, z), Vector3(g[i] + 30.0, y + 1.0, z), 1))
				var high := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(g[i], y + 9.0, z), Vector3(g[i] + 30.0, y + 9.0, z), 1))
				if low.is_empty() or high.is_empty() or (low["collider"] as Node).name != "Buildings":
					continue
				if absf((low["position"] as Vector3).x - (high["position"] as Vector3).x) > 0.2 or (low["normal"] as Vector3).x > -0.95:
					continue
				start = Vector3(g[i] - 4.0, y + r.ride_height() + 0.05, z)
				wall_x = (low["position"] as Vector3).x
				break
			if start != Vector3.ZERO:
				break
		if start != Vector3.ZERO:
			break
	check(start != Vector3.ZERO, "found a building wall facing a street")
	if start == Vector3.ZERO:
		return
	r.teleport(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), start))
	game.camera.snap()
	release()
	await tools._wait(30)
	await drive(6.0, 1.0, 0.0, 0.0, false, false, "to the building", 0.5, func(c: Roadster) -> bool: return c.stuck and not c.cornering())
	check(r.stuck and r.gravity_up.x < -0.9, "drives up the building's wall (gravity up (%.2f, %.2f, %.2f))" % [r.gravity_up.x, r.gravity_up.y, r.gravity_up.z])
	await drive(0.6, 0.6, 0.0, 0.0, false, false, "up the building", 0.2)
	await shot("09_city_wall")
	check((r.stuck and absf(r.global_position.x - wall_x) < 1.2) or (not r.stuck and r.global_basis.y.y > 0.9 and r.global_position.y > start.y + 5.0),
		"on the wall or up on the roof (x %.1f, wall %.1f, y %.1f)" % [r.global_position.x, wall_x, r.global_position.y])
	r.reset_upright()
	await tools._wait(60)
	telemetry("after help", r)
	check(r.global_basis.y.y > 0.95 and r.global_position.y < start.y + 2.0 and r.global_position.x < wall_x - 2.0,
		"help: back on the street, clear of the wall")
