shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

void fragment() {
	vec2 p = abs(UV * 2. - 1.);
	float radius = mix(length(p), max(p.x,p.y), .35);
	float contact = 1. - smoothstep(.45,.81,radius);
	float falloff = 1. - smoothstep(.42,1.,radius);
	ALBEDO = vec3(.046,.021,.069);
	ALPHA = .19 * contact + .18 * falloff;
}
