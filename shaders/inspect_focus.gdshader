shader_type canvas_item;
render_mode unshaded;
uniform sampler2D shop : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec2 p = SCREEN_UV - vec2(.5);
	vec3 bg = textureLod(shop, SCREEN_UV, 3.5).rgb;
	float rim = smoothstep(.12,.69,length(p));
	COLOR = vec4(mix(bg, vec3(.108,.062,.18), .34+.42*rim),1.);
}
