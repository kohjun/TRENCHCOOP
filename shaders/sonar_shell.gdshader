shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Rounded relief. The shell is continuous enough to navigate in silence.
// Each pulse brings its contour and waveform back into high contrast.
uniform vec3 player;
uniform vec4 echo;
uniform int guide = -1;
instance uniform vec4 shape;
varying vec3 p;
varying vec3 world;

void vertex() {
	p = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	int zone = int(shape.w);
	vec3 col = vec3(0.21,0.24,0.96);
	if (zone == 0) { col = vec3(0.03,0.42,1.25); }
	if (zone == 1) { col = vec3(0.015,1.04,0.76); }
	if (zone == 2) { col = vec3(0.57,0.17,1.15); }
	if (zone == 3) { col = vec3(1.3,0.64,0.04); }
	if (zone == 4) { col = vec3(0.13,1.16,0.23); }
	bool wall = zone == -2;
	float dist = distance(world.xz,player.xz);
	float wave = echo.z - distance(world.xz,echo.xy);
	float wake = smoothstep(-0.3,0.0,wave) * echo.w;
	float front = (1.0-smoothstep(0.0,0.55,abs(wave))) * echo.w;
	float near = 1.0-smoothstep(3.5,17.0,dist);
	float light = (wall ? 0.31 : 0.69) + 0.23*near + 0.78*wake + 1.2*front;
	if (zone == guide && guide >= 0) { light += 0.39; }
	vec3 edge = shape.xyz - abs(p);
	float y = (p.y / shape.y + 1.0) * 0.5;
	float h = min(edge.x,edge.z);
	float u = edge.x < edge.z ? p.z : p.x;
	float aa = clamp(fwidth(u),0.001,0.055);
	float ay = clamp(fwidth(y),0.002,0.11);
	float top = smoothstep(0.97-ay,1.0,y);
	// Graphic top hatch, display bars and two inked cyan piping strips.
	float hatch = 1.0-smoothstep(0.11,0.19+aa,abs(fract((p.x+p.z)*2.25)-0.5));
	float outer = 1.0-smoothstep(0.044,0.067+aa,h);
	float trim = smoothstep(0.84-ay,0.84+ay,y)*outer;
	float seam = 1.0-smoothstep(0.021,0.027+ay,abs(y-0.71));
	float base = 1.0-smoothstep(0.03,0.045+ay,abs(y-0.09));
	float corners = 1.0-smoothstep(0.05,0.078+aa,max(edge.x,edge.z));
	float bars = u * 4.75;
	float bar_mask = 1.0-smoothstep(0.20,0.30+aa,abs(fract(bars)-0.5));
	float phase = floor(bars)*0.43 + TIME*2.7;
	float amp = 0.078+0.10*sin(phase)*sin(phase*2.7)+0.084*wake;
	float level = abs(y - 0.425);
	float equalizer = bar_mask*(1.0-smoothstep(amp,amp+ay,level));
	vec3 ink = vec3(0.012,0.009,0.046);
	vec3 body = ink + col * (0.022+0.042*y);
	body = mix(body, ink + col * (0.092 + 0.079*hatch), top);
	body += col * (0.21+0.20*wake)*equalizer;
	body += col*(0.31*seam + 0.8*trim + 0.44*base + 0.62*corners);
	body += col*front*(0.16 + 0.3*hatch);
	ALBEDO = body*light;
}
