shader_type spatial;
render_mode unshaded;

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float roughness = .48;

void fragment() {
	// The orthographic inspection view is composited a second time. Keep its
	// fine print half a mip sharper, without introducing shimmer in the aisle.
	float bias = -.5 * PROJECTION_MATRIX[3][3];
	vec3 paper = texture(artwork, UV, bias).rgb;
	vec3 n = normalize(NORMAL);
	float key = dot(n,normalize(vec3(-.48,.85,.53)));
	float edge = 1. - smoothstep(.06,.45,dot(n,VIEW));
	vec3 tint = mix(vec3(.67,.58,.74),vec3(1.06,1.04,1.),smoothstep(-.28,.39,key));
	// A softbox in the same view space as the shell. Keep the dark outlines
	// and lot numbers legible as curved wrappers catch the reflection.
	float gloss = 1. - roughness;
	float light = dot(n,normalize(VIEW + normalize(vec3(-.91,.14,.39))));
	float width = .006 + .08 * roughness * roughness;
	float shine = smoothstep(1. - width - .5*fwidth(light),1. - width*.24,light);
	float ink = smoothstep(.04,.48,max(paper.r,max(paper.g,paper.b)));
	vec3 key_glint = vec3(1.,.91,.8) * shine * (.018+.13*gloss*gloss);
	vec3 rim = vec3(.58,.82,1.) * edge * (.04+.06*gloss);
	ALBEDO = paper*tint + (key_glint + rim)*(.14+.86*ink);
}
