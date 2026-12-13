shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = textureLod(scene, uv, 1.9).rgb;
	c = mix(c, vec3(1., .84, .61), .15);
	float side = 1. - smoothstep(.0,.66,uv.x);
	float glow = max(0.,1.-length((uv - vec2(.70,.5))*vec2(2.,1.3)));
	c = mix(c, vec3(1.,.87,.63), glow * .68);
	c = mix(c, vec3(1.,.80,.41), side * .65);
	vec2 grid = fract(FRAGCOORD.xy / 9.) - .5;
	c += (1.-smoothstep(.14,.24,length(grid))) * side * .081;
	c *= 1.-.25*smoothstep(.45,.8,length(uv-.5));
	COLOR = vec4(c, 1.);
}
