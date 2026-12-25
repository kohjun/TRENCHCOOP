shader_type spatial;

// Rubber checkout conveyor: world-space tread slats that really travel toward the scanner (+Z),
// with mustard safety edges and a soft sheen.

uniform float scroll_speed = 0.55;
uniform vec3 belt_base : source_color = vec3(0.17, 0.18, 0.23);
uniform vec3 tread_col : source_color = vec3(0.27, 0.29, 0.36);
uniform float center_x = 7.15;
uniform float half_width = 0.45;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float v = fract(wpos.z * 5.5 - TIME * scroll_speed * 1.9);
	float slat = smoothstep(0.0, 0.10, v) * (1.0 - smoothstep(0.52, 0.62, v));
	float side = abs(wpos.x - center_x) / half_width;
	float stripe = smoothstep(0.84, 0.87, side);
	vec3 col = mix(belt_base, tread_col, slat);
	// Fine raised rubber ribs move with the belt and fade at grazing angles.
	float t = (wpos.z * 5.5 - TIME * scroll_speed * 1.9) * 10.;
	float relief = 1. - smoothstep(.16,.27,abs(fract(t)-.5));
	col *= 1. + .23*relief*(1.-smoothstep(.18,.52,fwidth(t)));
	col = mix(col, vec3(0.97, 0.76, 0.22), stripe * 0.9);
	col *= 1.-.65*smoothstep(.94,1.,side);
	ALBEDO = col;
	ROUGHNESS = mix(0.75, 0.5, slat);
	SPECULAR = 0.3;
}
