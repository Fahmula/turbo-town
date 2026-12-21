class_name RoadsterEffects
extends Node3D
## The flying roadster's thrusters, seen and heard (the scene's "Thrusters"
## node, at the body's origin; Roadster drives it through thruster_power,
## thruster_puff and boost_power):
##
## * Plumes: a soft white cone of cold gas under each of the four lift
##   nozzles and out of each of the four in the tail (make_roadster.py
##   NOZZLES, REAR_NOZZLES), all one mesh (one draw call), longer the harder
##   they push (roadster_plume.gdshader stretches them). Hidden when off.
## * Mist: soft white puffs blown out of the nozzles that hang in the air
##   behind (one GPUParticles3D for the lift nozzles, one for the tail), only
##   near a camera (ART_BIBLE.md §23). Graphics Low: none; Medium: 24 + 16;
##   High and Ultra: 48 + 32.
## * Sound: a deep jet roar while they run, a higher one for the boost, and
##   a whoosh when they fire up (lift-off, pushing off a wall, a grab, a
##   corner, a boost), through the car's own VehicleAudio (its buses, levels
##   and split-screen fades).

const PLUME_SHADER := preload("res://assets/shaders/vehicle/roadster_plume.gdshader")
const LOOP := preload("res://assets/audio/body/thruster.wav")
const BURST := preload("res://assets/audio/body/thruster_burst.wav")
## The nozzles' bells (body space: Blender (x, y, z) -> (x, z, -y)): the lift
## nozzles under the sills (blowing down), the boost nozzles in the tail
## (blowing back).
const NOZZLES: Array[Vector3] = [Vector3(-0.80, -0.304, -0.74), Vector3(0.80, -0.304, -0.74),
		Vector3(-0.74, -0.304, 1.98), Vector3(0.74, -0.304, 1.98)]
const REAR_NOZZLES: Array[Vector3] = [Vector3(-0.48, 0.0, 2.17), Vector3(-0.16, 0.0, 2.17),
		Vector3(0.16, 0.0, 2.17), Vector3(0.48, 0.0, 2.17)]
## Particles run only this close to a camera (m).
const RANGE := 80.0
## Plume length (m): idling at hover power, flat out, and a burst's extra;
## the boost's, gentle and flat out.
const PLUME_MIN := 0.35
const PLUME_MAX := 2.1
const PLUME_PUFF := 1.0
const BOOST_MIN := 0.6
const BOOST_MAX := 3.2

var _car: Roadster
var _plumes: MeshInstance3D
var _plume_mat: ShaderMaterial
var _mist: GPUParticles3D
var _boost_mist: GPUParticles3D
var _loop: AudioStreamPlayer3D
var _burst: AudioStreamPlayer3D
var _boost_loop: AudioStreamPlayer3D
var _boost_burst: AudioStreamPlayer3D
var _puff_was := 0.0
var _boost_was := 0.0


func _ready() -> void:
	_car = get_parent() as Roadster
	if _car == null:
		set_process(false)
		return
	_make_plumes()
	if GraphicsQuality.current > GraphicsQuality.LOW:
		var high := GraphicsQuality.current >= GraphicsQuality.HIGH
		_mist = _make_mist("Mist", NOZZLES, Vector3.DOWN, 48 if high else 24, 0.8)
		_boost_mist = _make_mist("BoostMist", REAR_NOZZLES, Vector3.BACK, 32 if high else 16, 0.6)
	var audio := _car.get_node_or_null("Audio") as VehicleAudio
	if audio:
		_loop = audio._player(LOOP, true, VehicleAudio.ENGINE)
		_burst = audio._player(BURST, false, VehicleAudio.ENGINE)
		_boost_loop = audio._player(LOOP, true, VehicleAudio.ENGINE)
		_boost_burst = audio._player(BURST, false, VehicleAudio.ENGINE)
	for gi in find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).layers = Vehicle.VISUAL_LAYER


## Eight cones in one mesh, each 0.035 m round at the bell, 0.17 m at the
## end (the tail's 0.045 m to 0.2 m), drawn at the nozzle and stretched out
## by the shader (UV.y: along the cone; COLOR.r: 0 lift, 1 boost).
func _make_plumes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	var rings := 4
	for kind in 2:
		for c: Vector3 in (NOZZLES if kind == 0 else REAR_NOZZLES):
			for r in rings:
				for k in sides:
					for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var kk := k + corner.x
						var rr := r + corner.y
						var v := float(rr) / rings
						var a := TAU * kk / sides
						var radius := lerpf(0.035, 0.17, sqrt(v)) if kind == 0 else lerpf(0.045, 0.2, sqrt(v))
						var ring := Vector3(cos(a), 0.0, sin(a)) if kind == 0 else Vector3(cos(a), sin(a), 0.0)
						st.set_color(Color(kind, 0, 0))
						st.set_normal((ring + (Vector3(0, 0.18, 0) if kind == 0 else Vector3(0, 0, -0.18))).normalized())
						st.set_uv(Vector2(float(kk) / sides, v))
						st.add_vertex(c + ring * radius)
	_plumes = MeshInstance3D.new()
	_plumes.name = "Plumes"
	_plumes.mesh = st.commit()
	# (The shader stretches the cones: room for them at their longest.)
	_plumes.custom_aabb = AABB(Vector3(-1.2, -3.8, -1.2), Vector3(2.4, 4.4, 7.0))
	_plumes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plumes.visibility_range_end = 300.0
	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = PLUME_SHADER
	_plume_mat.render_priority = 2
	_plumes.material_override = _plume_mat
	_plumes.visible = false
	add_child(_plumes)


## Soft white puffs from `points` (the nozzles), blown out along `dir` and
## slowing, growing and fading; left behind in the world as the car moves.
func _make_mist(node_name: String, points: Array[Vector3], dir: Vector3, amount: int, lifetime: float) -> GPUParticles3D:
	var img := Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	for i in points.size():
		var p := points[i] + dir * 0.05
		img.set_pixel(i, 0, Color(p.x, p.y, p.z))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = points.size()
	pm.direction = dir
	pm.spread = 10.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 10.0
	pm.damping_min = 9.0
	pm.damping_max = 12.0
	pm.gravity = Vector3(0, 0.6, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 1.8))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.8))
	ramp.set_color(1, Color(1, 1, 1, 0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = Color(0.95, 0.97, 1.0, 0.55)
	m.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.7)
	quad.material = m
	var mist := GPUParticles3D.new()
	mist.name = node_name
	mist.process_material = pm
	mist.draw_pass_1 = quad
	mist.amount = amount
	mist.lifetime = lifetime
	mist.emitting = false
	mist.local_coords = false
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 24, 40))
	add_child(mist)
	return mist


func _process(_dt: float) -> void:
	var power := _car.thruster_power
	var puff := _car.thruster_puff
	var boost := _car.boost_power
	var on := maxf(power, puff)
	_plumes.visible = on > 0.02 or boost > 0.02
	if _plumes.visible:
		_plume_mat.set_shader_parameter("power", clampf(on * 1.4, 0.0, 1.0))
		_plume_mat.set_shader_parameter("lift_len", lerpf(PLUME_MIN, PLUME_MAX, power) + PLUME_PUFF * puff)
		_plume_mat.set_shader_parameter("boost", clampf(boost * 1.3, 0.0, 1.0))
		_plume_mat.set_shader_parameter("boost_len", lerpf(BOOST_MIN, BOOST_MAX, boost) * randf_range(0.92, 1.08))
	if _mist:
		var cam := get_viewport().get_camera_3d()
		var near := cam != null and cam.global_position.distance_to(global_position) < RANGE
		_mist.emitting = near and on > 0.15
		_mist.amount_ratio = clampf(on * 1.3, 0.2, 1.0)
		_boost_mist.emitting = near and boost > 0.3
	if _loop:
		var level := clampf(power * 0.85 + puff * 0.4, 0.0, 1.0)
		_run_loop(_loop, level, linear_to_db(level) - 5.0, 0.9 + 0.25 * power)
		_run_loop(_boost_loop, boost, linear_to_db(boost) - 3.0, 1.2 + 0.15 * boost)
	if _burst and puff > 0.9 and _puff_was < 0.6:
		_burst.volume_db = -4.0
		_burst.play()
	if _boost_burst and boost > 0.15 and _boost_was <= 0.15 and _car.boost_input:
		_boost_burst.volume_db = -3.0
		_boost_burst.pitch_scale = 1.2
		_boost_burst.play()
	_puff_was = puff
	_boost_was = boost


func _run_loop(player: AudioStreamPlayer3D, level: float, db: float, pitch: float) -> void:
	if level > 0.01:
		player.volume_db = db
		player.pitch_scale = pitch
		if not player.playing:
			player.play()
	elif player.playing:
		player.stop()
