shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;

// Soft volumetric sun shaft (skylights + storefront windows). Additive, view-angle softened,
// with slow drifting dust streaks so the light feels alive.

uniform vec3 beam_color : source_color = vec3(1.0, 0.90, 0.62);
uniform float intensity : hint_range(0.0, 1.0) = 0.10;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.y: 0 at the skylight, 1 at the floor
	float v_fade = smoothstep(0.0, 0.06, UV.y) * (1.0 - smoothstep(0.35, 1.0, UV.y));
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = pow(facing, 1.8);
	float streak = 0.72 + 0.28 * sin(UV.x * 38.0 + sin(TIME * 0.35 + UV.x * 9.0) * 1.5);
	float drift = 0.88 + 0.12 * sin(TIME * 0.6 + wpos.y * 1.7 + wpos.x);
	float a = v_fade * edge_fade * streak * drift * intensity;
	ALBEDO = beam_color * a;
	ALPHA = a;
}
