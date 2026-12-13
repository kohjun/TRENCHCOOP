shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

// The floor carries only audible events. Faces, product shapes and shelf
// contents never enter the sonar data. Palette values are in linear space.
uniform vec3 player_pos;
uniform vec2 player_fwd;
uniform float stance;
uniform float doors_open;
uniform int guide = -1;
uniform vec4 echo; // x, z, radius, strength
uniform vec4 pulse_pos_age[16];
uniform vec4 pulse_col_rad[16];
uniform vec4 print_pos[24];
uniform vec4 print_col[24];
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float band(float d, float w, float aa) {
	return 1.0 - smoothstep(max(0.0, w - aa), w + aa, abs(d));
}

float box_dist(vec2 p, vec2 size) {
	vec2 q = abs(p) - size;
	return length(max(q, 0.0)) + min(max(q.x,q.y), 0.0);
}

vec3 landmark(vec2 center, vec3 color, int id, float aa, float wake) {
	vec2 v = world-center;
	float d = length(v);
	float r = id == guide ? 1.62 : 1.06;
	float power = id == guide ? 1.0 : 0.43;
	float p = fract(TIME*0.63 + float(id)*0.3);
	float dot_a = abs(fract(atan(v.y, v.x+0.00001)*2.54648 + TIME*0.26) - 0.5);
	float dash = 1.0 - smoothstep(0.31,0.38,dot_a);
	float ring = band(d-r,0.048,aa) * dash;
	ring += band(d-r*0.80,0.024,aa)*0.58;
	ring += band(d-p*r*1.3,0.060,aa)*(1.0-p);
	float fill = 1.0 - smoothstep(0.0,r,d);
	return color*(ring+0.21*fill+0.34*fill*fill) * (power + 0.29*wake);
}

float sole(vec2 p, float aa) {
	float d = box_dist(p-vec2(0,0.064),vec2(0.053,0.063)) - 0.057;
	float heel = box_dist(p+vec2(0,0.151),vec2(0.052,0.011))-0.038;
	return 1.0 - smoothstep(-aa,aa,min(d,heel));
}

float toes(vec2 p, float aa) {
	float d = length((p + vec2(0,0.05))*vec2(1.17,0.92))-0.118;
	d = min(d,length(p-vec2(0,0.129))-0.048);
	d = min(d,length(vec2(abs(p.x),p.y)-vec2(0.098,0.086))-0.043);
	return 1.0-smoothstep(-aa,aa,d);
}

void fragment() {
	vec2 rel = world-player_pos.xz;
	float dp = length(rel);
	float aa = clamp(length(fwidth(world))*0.40,0.001,0.09);
	float wave = echo.z - length(world-echo.xy);
	float wake = smoothstep(-0.18,0.0,wave) * echo.w;
	float near = 1.0 - smoothstep(3.0,16.0,dp);
	vec3 mint = vec3(0.026,0.89,0.725);
	vec3 danger = vec3(1.16,0.035,0.083);
	vec3 ink = vec3(0.010,0.006,0.034);
	vec3 electric = vec3(0.13,0.46,1.3);

	// Quarter-rounded survey tiles and punched plus registration marks.
	vec2 tile = abs(fract(world)-0.5);
	float edge = length(max(tile-0.414,vec2(0))) - 0.068;
	float grid = band(edge,0.008,aa);
	vec2 c = 0.5-tile;
	float cross_mark = band(min(c.x,c.y),0.014,aa)*band(max(c.x,c.y),0.070,aa);
	vec3 paint = ink + vec3(0.009,0.011,0.038)*near;
	paint += vec3(0.14,0.17,0.53) * (grid*0.14+cross_mark*0.55) * (near+0.12);
	paint += electric*(grid*0.33+cross_mark*0.72+0.032)*wake;
	paint += landmark(vec2(-4.5,-8.8), vec3(0.035,0.46,1.1),0,aa,wake);
	paint += landmark(vec2(-1.3,-4.1), mint,1,aa,wake);
	paint += landmark(vec2(4.5,-4.1),vec3(0.46,0.14,1.0),2,aa,wake);
	paint += landmark(vec2(5.8,5.0),vec3(1.1,0.57,0.035),3,aa,wake);
	paint += landmark(vec2(0,10.6),vec3(0.11,0.97,0.13),4,aa,wake)*(0.5+doors_open);
	// Scatter outward from the stomp before fading through the ink.
	float front = band(wave,0.095,aa) + 0.63*band(wave-0.24,0.029,aa);
	paint += vec3(0.32,0.91,1.13) * front * echo.w;
	paint += electric * echo.w * 0.16 * exp(-abs(wave)*2.45);

	// A bootfall is a red two-beat signal. Quiet steps are deliberately
	// smaller so that running doesn't drown out nearby staff.
	float staff_ring = 0.0;
	for (int i=0; i<16; i++) {
		float age = pulse_pos_age[i].w;
		if (age<0.0 || age>=1.0) { continue; }
		float d = length(world-pulse_pos_age[i].xz);
		float radius = pulse_col_rad[i].a;
		if (d>radius+0.35) { continue; }
		vec3 hue = pulse_col_rad[i].rgb;
		bool boot = hue.r > 0.90 && hue.g < 0.35;
		float x = d - radius*(1.0-(1.0-age)*(1.0-age));
		float fade = 1.0 - smoothstep(0.05,0.91,age);
		if (boot) {
			float ring = band(x,0.040,aa) + band(x+0.195,0.018,aa)*0.48;
			staff_ring = max(staff_ring, (ring+0.21*exp(-abs(x)*6.0))*fade);
		} else {
			float strength = hue.b > 0.85 ? 0.72 : 0.26;
			paint += hue * (strength*band(x,0.029,aa) + 0.029*exp(-abs(x)*5.0))*fade;
		}
	}
	paint = mix(paint,danger*(0.88+0.46*wake),min(1.0,staff_ring));

	// Grounded direction of travel. A short double arrow rises or spreads
	// with posture, leaving the center open for reading footfall direction.
	float up = max(stance,0.0);
	float down = max(-stance,0.0);
	float r = 1.26 + 0.17*up + 0.16*down;
	vec3 accent = mix(mint,vec3(0.06,0.58,1.15),up);
	accent = mix(accent,vec3(1.1,0.58,0.06),down);
	float drift = fract(TIME*0.84);
	vec2 local = vec2(abs(dot(rel,vec2(-player_fwd.y, player_fwd.x))), dot(rel,player_fwd));
	float arc = smoothstep(0.23,0.34,local.x);
	float outline = arc*(band(dp-r,0.021,aa)+0.42*band(dp-r+0.081,0.009,aa));
	outline += 0.19*band(dp-r-0.36*drift,0.021,aa)*(1.0-drift);
	float chevron = local.y + local.x*0.63-r-0.135;
	float tip = band(chevron,0.044,aa) + 0.5*band(chevron-0.16,0.024,aa);
	paint += accent*(0.78*outline+tip*band(local.x,0.181,aa));

	for (int i=0; i<24; i++) {
		float age = print_pos[i].w;
		vec2 off = world-print_pos[i].xy;
		if (age < 0.0 || age >= 1.0 || dot(off,off)>0.14) { continue; }
		float cs = cos(print_pos[i].z);
		float sn = sin(print_pos[i].z);
		vec2 foot = vec2(dot(off,vec2(cs,-sn)),dot(off,vec2(-sn,-cs)));
		bool boot = print_col[i].w > 0.5;
		float shape = boot ? sole(foot,aa) : toes(foot,aa);
		float fade = 1.0 - smoothstep(0.15,1.0,age);
		vec3 pigment = boot ? danger : mint;
		vec3 fill = pigment*(0.7+0.42*wake+0.4*exp(-age*7.0));
		if (boot) {
			paint += danger*0.11*fade*(1.0-smoothstep(0.08,0.35,length(foot)));
			fill += vec3(0.40,0.16,0.05)*band(foot.y-0.085,0.017,aa);
		}
		paint = mix(paint,fill,shape*fade);
	}
	ALBEDO = paint;
}
