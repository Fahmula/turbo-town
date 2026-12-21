class_name RoadsterEffects
extends Node3D
## The flying roadster's thrusters, seen and heard (the scene's "Thrusters"
## node, at the body's origin; Roadster drives it through thruster_power and
## thruster_puff):
##
## * Plumes: a soft white cone of cold gas under each of the four nozzles
##   (make_roadster.py NOZZLES), all one mesh (one draw call), longer the
##   harder they push (roadster_plume.gdshader). Hidden when off.
## * Mist: soft white puffs blown out of the nozzles that hang in the air
##   behind (one GPUParticles3D for all four), only near a camera (ART_BIBLE.md
##   §23). Graphics Low: none; Medium: 24; High and Ultra: 48.
## * Sound: a deep jet roar while they run, and a whoosh when they fire up
##   (lift-off, pushing off a wall, swooping round a corner), through the
##   car's own VehicleAudio (its buses, levels and split-screen fades).

const PLUME_SHADER := preload("res://assets/shaders/vehicle/roadster_plume.gdshader")
const LOOP := preload("res://assets/audio/body/thruster.wav")
const BURST := preload("res://assets/audio/body/thruster_burst.wav")
## The nozzles' bells (body space: Blender (x, y, z) -> (x, z, -y)).
const NOZZLES: Array[Vector3] = [Vector3(-0.80, -0.304, -0.74), Vector3(0.80, -0.304, -0.74),
		Vector3(-0.74, -0.304, 1.98), Vector3(0.74, -0.304, 1.98)]
## Particles run only this close to a camera (m).
const RANGE := 80.0
## Plume length (m): idling at hover power, flat out, and a burst's extra.
const PLUME_MIN := 0.35
const PLUME_MAX := 2.1
const PLUME_PUFF := 1.0

var _car: Roadster
var _plumes: MeshInstance3D
var _plume_mat: ShaderMaterial
var _mist: GPUParticles3D
var _loop: AudioStreamPlayer3D
var _burst: AudioStreamPlayer3D
var _puff_was := 0.0


func _ready() -> void:
	_car = get_parent() as Roadster
	if _car == null:
		set_process(false)
		return
	_make_plumes()
	if GraphicsQuality.current > GraphicsQuality.LOW:
		_make_mist(48 if GraphicsQuality.current >= GraphicsQuality.HIGH else 24)
	var audio := _car.get_node_or_null("Audio") as VehicleAudio
	if audio:
		_loop = audio._player(LOOP, true, VehicleAudio.ENGINE)
		_burst = audio._player(BURST, false, VehicleAudio.ENGINE)
	for gi in find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).layers = Vehicle.VISUAL_LAYER


## Four cones in one mesh: the bell at y 0 down to y -1 (the node is scaled
## to the plume's length), 0.035 m round at the bell, 0.17 m at the end.
func _make_plumes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	var rings := 4
	for c in NOZZLES:
		for r in rings:
			for k in sides:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var kk := k + corner.x
					var rr := r + corner.y
					var v := float(rr) / rings
					var a := TAU * kk / sides
					var radius := lerpf(0.035, 0.17, sqrt(v))
					var n := Vector3(cos(a), 0.18, sin(a)).normalized()
					st.set_normal(n)
					st.set_uv(Vector2(float(kk) / sides, v))
					st.add_vertex(Vector3(c.x + cos(a) * radius, -v, c.z + sin(a) * radius))
	_plumes = MeshInstance3D.new()
	_plumes.name = "Plumes"
	_plumes.mesh = st.commit()
	_plumes.position.y = NOZZLES[0].y
	_plumes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plumes.visibility_range_end = 300.0
	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = PLUME_SHADER
	_plume_mat.render_priority = 2
	_plumes.material_override = _plume_mat
	_plumes.visible = false
	add_child(_plumes)


## Soft white puffs from all four nozzles (emission points), blown down and
## slowing, growing and fading; left behind in the world as the car moves.
func _make_mist(amount: int) -> void:
	var img := Image.create(NOZZLES.size(), 1, false, Image.FORMAT_RGBF)
	for i in NOZZLES.size():
		var p := NOZZLES[i] + Vector3.DOWN * 0.05
		img.set_pixel(i, 0, Color(p.x, p.y, p.z))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = NOZZLES.size()
	pm.direction = Vector3.DOWN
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
	_mist = GPUParticles3D.new()
	_mist.name = "Mist"
	_mist.process_material = pm
	_mist.draw_pass_1 = quad
	_mist.amount = amount
	_mist.lifetime = 0.8
	_mist.emitting = false
	_mist.local_coords = false
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 24, 40))
	add_child(_mist)


func _process(_dt: float) -> void:
	var power := _car.thruster_power
	var puff := _car.thruster_puff
	var on := maxf(power, puff)
	_plumes.visible = on > 0.02
	if _plumes.visible:
		_plumes.scale.y = lerpf(PLUME_MIN, PLUME_MAX, power) + PLUME_PUFF * puff
		_plume_mat.set_shader_parameter("power", clampf(on * 1.4, 0.0, 1.0))
	if _mist:
		var cam := get_viewport().get_camera_3d()
		var near := cam != null and cam.global_position.distance_to(global_position) < RANGE
		_mist.emitting = near and on > 0.15
		_mist.amount_ratio = clampf(on * 1.3, 0.2, 1.0)
	if _loop:
		var level := clampf(power * 0.85 + puff * 0.4, 0.0, 1.0)
		if level > 0.01:
			_loop.volume_db = linear_to_db(level) - 5.0
			_loop.pitch_scale = 0.9 + 0.25 * power
			if not _loop.playing:
				_loop.play()
		elif _loop.playing:
			_loop.stop()
	if _burst and puff > 0.9 and _puff_was < 0.6:
		_burst.volume_db = -4.0
		_burst.play()
	_puff_was = puff
