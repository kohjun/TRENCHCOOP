shader_type canvas_item;

// Trenchcoat placket peephole for TORSO [2] (and, opened wide + darkened, the coat hem for LEGS [3]).
// A soft rounded gap between two buttons with stitched edges, fold shading and a breathing sway.
// `frost` / `heat` paint the rim when the hands sense a cold / warm item.

uniform sampler2D fabric_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(0.62, 0.50, 0.40, 1.0);
uniform float open_x : hint_range(0.25, 1.4) = 0.69;
uniform float open_y : hint_range(0.25, 1.4) = 0.72;
uniform float pulse = 0.;
uniform float roundness : hint_range(2.0, 6.0) = 2.05;
uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float buttons : hint_range(0.0, 1.0) = 1.0;
uniform float darkness : hint_range(0.0, 1.0) = 0.0;
uniform bool custom_dye = false;
uniform vec4 coat : source_color;
uniform vec4 trim : source_color;
uniform vec4 hem : source_color;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

const vec3 INK = vec3(0.146, 0.078, 0.206);
const vec3 THREAD = vec3(1.0, 0.924, 0.720);

float fill(float sdf, float aa) {
	return 1.0 - smoothstep(-aa, aa, sdf);
}

// Brass rim, recessed four-hole centre and two strands of cream thread.
vec3 sew_button(vec3 cloth, vec2 p, float aa) {
	float r = length(p);
	if (r > 31.0) {
		return cloth;
	}
	cloth = mix(cloth, INK, 0.60 * fill(length(p - vec2(1.5, 4.0)) - 25.5, aa));
	vec3 brass = mix(vec3(0.96, 0.51, 0.16), vec3(1.0, 0.79, 0.30), fill(p.y + p.x * 0.5 - 5.0, aa));
	brass = mix(brass, THREAD, fill(abs(r - 19.0) - 1.5, aa) * fill(p.x + p.y + 17.0, aa));
	vec3 face = mix(INK, brass, fill(r - 21.5, aa));
	face = mix(face, INK, fill(r - 15.5, aa));
	face = mix(face, vec3(0.87, 0.405, 0.165), fill(r - 13.4, aa));
	vec2 q = abs(mat2(vec2(0.940, 0.342), vec2(-0.342, 0.940)) * p);
	face = mix(face, INK, fill(length(q - 6.5) - 4.0, aa));
	float stitch = length(q - clamp((q.x + q.y) * 0.5, 0.0, 6.5));
	face = mix(face, INK, fill(stitch - 2.7, aa));
	face = mix(face, THREAD, fill(stitch - 1.45, aa));
	return mix(cloth, face, fill(r - 25.0, aa));
}

float snowflake(vec2 p) {
	// Fold to one of six identical branches and draw a fork near the tip.
	float a = mod(atan(p.y, p.x + 0.00001) + 0.523599, 1.047198) - 0.523599;
	vec2 q = length(p) * vec2(cos(a), abs(sin(a)));
	float stem = max(q.y, q.x - 0.26);
	float fork = max(abs(q.y - (q.x - 0.137)), q.y - 0.068);
	return 1.0 - smoothstep(0.008, 0.026, min(stem, fork));
}

void fragment() {
	vec2 uv = UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 sway = vec2(sin(TIME * 1.7) * 0.004, cos(TIME * 2.1) * 0.004);
	vec2 d = (uv - vec2(0.5, 0.52) - sway) / vec2(open_x * 0.5, open_y * 0.5);
	if (buttons > 0.5) {
		d.x += .055 * sin(3.0*d.y);
		d.x *= 1. + .48*d.y*d.y;
	}
	float ang = atan(d.y, d.x);
	float dist = pow(pow(abs(d.x), roundness) + pow(abs(d.y), roundness), 1.0 / roundness);
	dist += sin(ang * 7.0 + 1.3) * 0.010 + sin(ang * 13.0) * 0.006;

	// Measure the binding in 768-high design pixels, so the width is constant
	// around the superellipse and on both widescreen and 4:3 displays.
	float px = SCREEN_PIXEL_SIZE.y * 768.0;
	float aa = px * 0.78;
	float edge = (dist - 1.0) * px / max(0.00001, length(vec2(dFdx(dist), dFdy(dist))));
	float cloth_mask = smoothstep(0.985, 1.015, dist);
	vec3 lining = texture(fabric_tex, uv * vec2(3.6 * aspect / 1.78, 3.6)).rgb * tint_color.rgb;
	float folds = 0.82 + 0.18 * sin(uv.x * 22.0 + sin(uv.y * 5.0) * 1.6);
	vec3 cloth = lining * folds * mix(1.0, 0.55, smoothstep(1.0, 2.2, dist)) * (1.0 - darkness);
	if (buttons > 0.5) {
		cloth_mask = 1.0 - fill(edge, aa);
		float pleat = sin(ang*9.0 + dist*2.7) + 0.35*sin(ang*17.0 - dist*1.9);
		vec3 leather = mix(vec3(0.47, 0.19, 0.18), vec3(0.63, 0.29, 0.17), smoothstep(-0.54, -0.49, pleat));
		leather += lining * 0.055;
		leather = mix(leather, vec3(0.34, 0.13, 0.17), fill(edge - 42.0, aa));
		leather = mix(leather, INK, fill(edge - 37.0, aa));
		leather = mix(leather, vec3(0.82, 0.39, 0.16), fill(edge - 34.5, aa));
		leather = mix(leather, vec3(0.98, 0.62, 0.32), fill(edge - 16.0, aa));
		leather = mix(leather, vec3(1.0, 0.81, 0.53), fill(edge - 9.0, aa));
		leather = mix(leather, INK, fill(edge - 4.5, aa));
		if (custom_dye) {
			leather = mix(hem.rgb,coat.rgb,smoothstep(-0.54,-0.49,pleat));
			leather = mix(leather,INK,fill(edge-37.0,aa));
			leather = mix(leather,hem.rgb,fill(edge-34.5,aa));
			leather = mix(leather,trim.rgb,fill(edge-16.0,aa));
			leather = mix(leather,INK,fill(edge-4.5,aa));
		}

		float phase = ang * (104.0 / 6.2831853);
		vec2 gradient = abs(vec2(dFdx(phase), dFdy(phase)));
		// atan wraps by a whole turn along the left edge.
		float phase_width = max(0.001, length(min(gradient, 104.0 - gradient)));
		float along = max(0.0, abs(fract(phase) - 0.5) - 0.21) * px / phase_width;
		float seam = length(vec2(along, edge - 24.0));
		leather = mix(leather, vec3(0.33, 0.12, 0.14), fill(seam - 3.0, aa));
		cloth = mix(leather, THREAD, fill(seam - 1.85, aa));

		// Keep both buttons away from the mission timer and control legends.
		vec2 center = uv.x < 0.5 ? vec2(0.135, 0.428) : vec2(0.875, 0.607);
		vec2 p = (uv - center - sway * 0.4) * vec2(aspect, 1.0) * 768.0;
		cloth = sew_button(cloth, p / min(1.0, aspect / 1.48), aa);
	} else {
		// Indigo underside with ridged folds and a turned, stitched hem.
		cloth_mask = 1.0 - fill(edge, aa);
		float pleat = sin(ang*12.0 + dist*1.9) + 0.42*cos(ang*24.0 - dist*1.3);
		vec3 velvet = mix(vec3(0.10,0.075,0.20), vec3(0.20,0.16,0.36), smoothstep(-0.4,-0.28,pleat));
		velvet += smoothstep(0.69,0.81,pleat) * vec3(0.05,0.04,0.09) + lining*0.024;
		velvet = mix(velvet, INK, fill(edge-27.0,aa));
		velvet = mix(velvet, vec3(0.31,0.26,0.53), fill(edge-24.0,aa));
		velvet = mix(velvet, vec3(0.44,0.72,0.91), fill(edge-9.0,aa));
		velvet = mix(velvet, INK, fill(edge-4.5,aa));
		float stitch = abs(fract(ang*(112.0/6.2831853))-0.5);
		float thread = fill(abs(edge-16.5)-1.55,aa)*(1.0-smoothstep(0.21,0.31,stitch));
		cloth = mix(velvet, vec3(1.0,0.78,0.39),thread);
		if (custom_dye) {
			cloth = mix(cloth,coat.rgb,0.42*smoothstep(19.0,43.0,edge));
			cloth = mix(cloth,trim.rgb,thread);
		}
	}

	float inner_shadow = smoothstep(0.62, 1.0, dist) * (1.0 - cloth_mask);
	vec3 rgb = mix(vec3(0.05, 0.03, 0.03), cloth, cloth_mask);
	float alpha = max(cloth_mask, inner_shadow * 0.55);
	if (buttons < .5) {
		// Closed hem. Echoes travel across the lining, never the shop floor.
		vec2 q = (uv - vec2(.50,.49))*vec2(aspect,1.);
		float r = length(q);
		float wave = 1.-pulse;
		float band = abs(fract((r-wave*.94)*7.5)-.5);
		float vibrations = (1.-smoothstep(.015,.044,band))*pulse*smoothstep(.0,.16,wave)*(1.-smoothstep(.0,.20,r-wave));
		float shine = (1.-smoothstep(.08,.5,r))*.21;
		float light = (1.-cloth_mask)*max(vibrations*.8,shine);
		rgb = mix(rgb,vec3(.15,.8,1.),light/max(.001,light+alpha));
		alpha = max(alpha,light);
	}

	// frost creeping in from the rim
	if (frost > 0.001) {
		vec2 cell = (uv - sway) * vec2(aspect, 1.0) * 10.0;
		float h = hash(floor(cell));
		float layer = smoothstep(0.71, 1.0, dist + sin(ang*21.0 + TIME*0.8)*0.028);
		float flakes = snowflake((fract(cell) - 0.50) * (1.1 + h)) * smoothstep(0.41, 0.56, h);
		flakes *= smoothstep(0.70, 0.90, dist) * (0.72 + 0.28 * cos(TIME * 2.0 + h*14.0));
		float rim = (1.0 - smoothstep(0.0, 0.038, abs(dist - 0.985)));
		vec3 ice = mix(vec3(0.44, 0.84, 1.0), vec3(1.0), flakes);
		float fm = (1.0 - cloth_mask) * frost;
		rgb = mix(rgb, ice, clamp(layer + flakes + rim, 0.0, 1.0) * fm);
		alpha = max(alpha, clamp(0.46 * layer + 0.7 * flakes + 0.39 * rim, 0.0, 0.94) * fm);
		rgb += vec3(0.08, 0.17, 0.25) * cloth_mask * frost * (1.0 - smoothstep(1.0, 1.17, dist));
	}
	// warm glow licking the rim
	if (heat > 0.001) {
		float wav = noise(vec2(ang * 3.0, TIME * 1.2)) * 0.12;
		float hm = smoothstep(0.80 - wav, 1.0, dist) * (1.0 - cloth_mask);
		rgb = mix(rgb, vec3(1.0, 0.55, 0.18), hm * 0.8 * heat);
		alpha = max(alpha, hm * 0.42 * heat * (0.8 + 0.2 * sin(TIME * 5.0)));
		rgb += vec3(0.30, 0.12, 0.02) * cloth_mask * heat * smoothstep(1.35, 1.0, dist);
	}

	COLOR = vec4(rgb, alpha * tint_color.a);
}
