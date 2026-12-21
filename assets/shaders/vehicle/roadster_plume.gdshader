shader_type spatial;
// The flying roadster's cold-gas plumes (RoadsterEffects): soft white cones
// under the four lift nozzles and out of the four boost nozzles in the tail,
// all one mesh. Lit like mist (grey under clouds, dim at night), densest at
// the nozzle and fading toward the end and at the silhouette, with bands of
// denser gas rushing down them. The mesh holds each cone at its nozzle; this
// stretches it out (UV.y: from the nozzle (0) to the end (1); UV.x round
// it; COLOR.r: 0 a lift cone, down, 1 a boost cone, back).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// 0..1: how hard the lift / boost thrusters push (fades their plumes in and
// out), and how long their plumes are (m).
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float boost : hint_range(0.0, 1.0) = 0.0;
uniform float lift_len = 1.0;
uniform float boost_len = 1.0;
uniform vec3 tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 boost_tint : source_color = vec3(0.86, 0.93, 1.0);

varying float kind;

void vertex() {
	kind = COLOR.r;
	vec3 axis = mix(vec3(0.0, -1.0, 0.0), vec3(0.0, 0.0, 1.0), kind);
	VERTEX += axis * UV.y * mix(lift_len, boost_len, kind);
}

void fragment() {
	float v = UV.y;
	// Soft edges: thin where the view grazes the cone.
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float edge = smoothstep(0.05, 0.6, facing);
	// Densest just past the nozzle (a short clear gap at the bell first).
	float along = smoothstep(0.0, 0.06, v) * pow(1.0 - v, 1.6);
	// Bands of denser gas rushing away from the nozzle, a little ragged.
	float bands = 0.75 + 0.25 * sin((v * 9.0 - TIME * mix(14.0, 22.0, kind)) + sin(UV.x * 6.2832 * 3.0) * 0.8);
	ALBEDO = mix(tint, boost_tint, kind);
	ALPHA = clamp(mix(power, boost, kind) * edge * along * bands * 0.85, 0.0, 1.0);
}
