shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float focus = 0.0;
uniform float landing = 0.0;
uniform float offset = 0.0;

void fragment() {
	vec2 p = UV*2.-1.;
	float radius = length(p);
	float aa = max(fwidth(radius)*.68,.003);
	float t = TIME + offset;
	float ring = .71 + .04*focus + .02*sin(t*3.);
	float theta = atan(p.y,p.x+.00001);
	float sweep = smoothstep(-.36,.18,cos(theta*5.-t*1.65));
	float stripe = 1.-smoothstep(.039-aa,.043+aa,abs(radius-ring));
	float rim = 1.-smoothstep(.064-aa,.066+aa,abs(radius-ring));
	float outside = 1.-smoothstep(.022-aa,.022+aa,abs(radius-ring-.132));
	float flash = (1.-smoothstep(.02-aa,.025+aa,abs(radius-(1.-landing))))*landing;
	float orbit = max(flash, outside*sweep*focus);
	vec3 hue = mix(vec3(1.,.64,.07), vec3(.07,1.,.58),focus);
	ALBEDO = mix(vec3(.048,.017,.078),hue,max(stripe,orbit));
	ALPHA = max(max(rim*.95,orbit), .36*(1.-smoothstep(.36,.71,radius)));
}
