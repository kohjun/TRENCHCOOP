shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// A quiet frequency trace above the perimeter; no visible-world geometry.
varying vec2 uv;

void vertex() {
	uv = vec2(UV.x * 120.0, (MODEL_MATRIX * vec4(VERTEX,1.0)).y);
}

void fragment() {
	float u = uv.x * 0.6283185;
	float y = uv.y;
	float wave = 0.62*sin(2.0*u-TIME*0.68) + 0.52*sin(3.0*u+TIME*0.92);
	float band = 1.0 - smoothstep(0.0,0.064,abs(y-2.2-wave*0.62));
	float energy = 1.0-smoothstep(0.1,6.7,y-wave*0.43);
	vec3 bg = vec3(0.006,0.003,0.025) + vec3(0.051,0.027,0.14)*energy;
	vec2 cell = uv*1.34;
	vec2 p = abs(fract(cell)-0.5);
	float seed = fract(sin(dot(floor(cell),vec2(34.82,116.32)))*985.1);
	float sparkle = (1.0-smoothstep(0.003,0.007,p.x*p.y))*(1.0-smoothstep(0.03,0.23,length(p)));
	bg += vec3(0.23,0.36,0.93)*sparkle*step(0.92,seed)*(0.54+0.34*sin(TIME+seed*127.0));
	bg += vec3(0.18,0.16,0.5) * band * 0.41;
	ALBEDO = bg;
}
