shader_type spatial;
render_mode unshaded;

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec3 paper = texture(artwork, UV).rgb;
	vec3 n = normalize(NORMAL);
	float key = dot(n,normalize(vec3(-.48,.85,.53)));
	float edge = 1. - smoothstep(.06,.45,dot(n,VIEW));
	vec3 tint = mix(vec3(.67,.58,.74),vec3(1.06,1.04,1.),smoothstep(-.28,.39,key));
	float shine = smoothstep(.91, .983,dot(n,normalize(vec3(-.45,.36,.77))));
	ALBEDO = paper*tint + vec3(1.,.91,.8)*(.052*shine+.045*edge);
}
