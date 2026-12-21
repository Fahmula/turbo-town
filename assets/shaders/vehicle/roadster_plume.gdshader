shader_type spatial;
// The flying roadster's cold-gas plumes (RoadsterEffects): four soft white
// cones under the sills. Lit like mist (grey under clouds, dim at night),
// densest at the nozzle and fading toward the end and at the silhouette,
// with bands of denser gas rushing down them. UV.x runs round each cone,
// UV.y from the nozzle (0) to the end (1).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// 0..1: how hard the thrusters push (fades the plumes in and out).
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tint : source_color = vec3(0.93, 0.96, 1.0);

void fragment() {
	float v = UV.y;
	// Soft edges: thin where the view grazes the cone.
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float edge = smoothstep(0.05, 0.6, facing);
	// Densest just below the nozzle (a short clear gap at the bell first).
	float along = smoothstep(0.0, 0.06, v) * pow(1.0 - v, 1.6);
	// Bands of denser gas rushing away from the nozzle, a little ragged.
	float bands = 0.75 + 0.25 * sin((v * 9.0 - TIME * 14.0) + sin(UV.x * 6.2832 * 3.0) * 0.8);
	ALBEDO = tint;
	ALPHA = clamp(power * edge * along * bands * 0.85, 0.0, 1.0);
}
