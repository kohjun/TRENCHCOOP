shader_type spatial;
render_mode unshaded;

// Fresnel "sonar ghost" material: dark translucent-looking core with a hot glowing rim.
// Used for LEGS' own feet in the dark vibration void (Layer 2).

uniform vec3 col : source_color = vec3(0.3, 1.0, 0.62);
uniform float power = 1.0;

void fragment() {
	float f = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.7);
	float pulse = 0.92 + 0.08 * sin(TIME * 3.0);
	ALBEDO = col * (0.07 + f * 2.2) * power * pulse;
}
