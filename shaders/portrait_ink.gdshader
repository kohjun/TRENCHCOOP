shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

// Orthographic, transparent portrait stage. Deposit only ink, retaining
// antialiasing on the underlying model and alpha outside the silhouette.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normals : hint_normal_roughness_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

void fragment() {
	float centre = texture(depth_tex, SCREEN_UV).r;
	vec3 n = texture(normals, SCREEN_UV).rgb;
	float diff = 0.;
	float outer = 0.;
	float crease = 0.;
	float cutout = 0.;
	for (int i=0; i<8; i++) {
		float a = float(i)*.785398;
		vec2 dir = vec2(cos(a),sin(a))/VIEWPORT_SIZE;
		float d = texture(depth_tex,SCREEN_UV+dir*2.).r;
		diff = max(diff, abs(centre-d));
		if (centre < .001) {
			outer = max(outer, texture(depth_tex,SCREEN_UV+dir*4.).r);
			cutout = max(cutout, texture(depth_tex,SCREEN_UV+dir*9.).r);
		} else {
			vec3 dn = texture(normals, SCREEN_UV + dir * 1.5).rgb - n;
			crease = max(crease, dot(dn,dn));
		}
	}
	float seam = max(smoothstep(.003, .006, diff), smoothstep(.15,.28,crease)*.86);
	float contour = centre < .001 ? step(.001,outer) : 0.;
	float ink = max(contour, seam*.986);
	float paper = step(.001,cutout);
	ALBEDO = mix(vec3(1.,.92,.76),vec3(.026,.011,.046),max(ink,1.-paper));
	ALPHA = max(paper, ink);
}
