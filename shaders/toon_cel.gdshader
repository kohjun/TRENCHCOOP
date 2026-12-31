shader_type spatial;
render_mode diffuse_toon, specular_toon;

// Warm sunlit storybook cel shader.
// - 2.5-band ramp: lit / half-tone / lavender shadow (never muddy gray, never blown-out white)
// - Optional per-instance colour (MultiMesh stock products) + object-space label band
// - Golden fresnel rim only where the sun reaches
// - Optional vertical gradient + gentle wind sway (foliage, bunting)

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_tex : hint_range(0.0, 1.0) = 0.0;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float triplanar : hint_range(0.0, 1.0) = 0.0;
uniform float use_vcol : hint_range(0.0, 1.0) = 0.0;
uniform vec3 shadow_tint : source_color = vec3(0.60, 0.56, 0.78);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.50;
uniform vec3 rim_color : source_color = vec3(1.0, 0.95, 0.80);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.22;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.48;
uniform vec3 emission_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_str : hint_range(0.0, 8.0) = 0.0;
// label band (object space Y range) painted in band_color
uniform float band_lo = 0.0;
uniform float band_hi = 0.0;
uniform vec3 band_color : source_color = vec3(0.99, 0.96, 0.88);
// top-to-bottom gradient (object space), 0 = off
uniform float grad_strength : hint_range(0.0, 1.0) = 0.0;
uniform float grad_height = 1.0;
uniform float sway : hint_range(0.0, 0.3) = 0.0;
uniform int finish : hint_enum("Plain", "Glazed tile", "Pegboard", "Enamel rail", "Frost deck", "Orbit deck", "Lunar tile") = 0;

varying vec3 obj_pos;
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 inst_col;

void vertex() {
	obj_pos = VERTEX;
	inst_col = mix(vec3(1.0), COLOR.rgb, use_vcol);
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float k = clamp(VERTEX.y / max(grad_height, 0.01), 0.0, 1.0);
		VERTEX.x += sin(TIME * 1.4 + wp.x * 0.7 + wp.z * 0.5) * sway * k;
		VERTEX.z += cos(TIME * 1.1 + wp.z * 0.6) * sway * 0.6 * k;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// All trim is drawn in metres. Fade undersampled marks before they shimmer.
vec3 glazed_tile(vec3 base, vec2 p, vec3 eye) {
	vec2 tile = fract(p);
	vec2 inset = min(tile, 1. - tile);
	float edge = min(inset.x, inset.y);
	float aa = max(.0005, .5 * fwidth(edge));
	float glaze = smoothstep(.013-aa, .013+aa, edge);
	float lip = glaze * (1. - smoothstep(.022-aa, .022+aa, edge));
	float side = inset.x < inset.y ? tile.x : tile.y;
	base *= 1. + lip * mix(.24, -.14, step(.5, side));

	// Irregular chips in the glaze over the original painted checkerboard.
	vec2 g = p * 9.;
	vec3 h = fract(floor(g).xyx * vec3(.1031, .11369, .13787));
	h += dot(h, h.yzx + 19.19);
	h = fract((h.xxy + h.yzz) * h.zyx);
	vec2 chip = abs(fract(g) - (.24 + .52*h.xy));
	float d = max(max(chip.x, chip.y), dot(chip, vec2(.68, .82)));
	float pixel = max(.003, length(fwidth(g)));
	float mark = 1. - smoothstep(.074-pixel*.45,.074+pixel*.45,d);
	base *= 1. + mark * (1.-smoothstep(.12,.38,pixel)) * (h.z-.53) * .65 * glaze;

	// Project the two rows of split skylights onto the waxed surface.
	vec2 sky = p + (p - eye.xz) * (4.7 / max(.1, eye.y));
	vec2 pane = abs(sky - vec2(clamp(round(sky.x / 5.9), -1., 1.) * 5.9, sky.y < -1.7 ? -5.4 : 2.));
	float light = 1. - smoothstep(-.24, .24, max(pane.x - 1.6, pane.y - .96));
	light *= smoothstep(.0, .16, pane.x);
	return base + vec3(.23, .26, .27) * light * glaze;
}

vec3 frost_deck(vec3 base, vec2 p, vec3 eye) {
	vec2 q = p * .70;
	vec2 tile = fract(q);
	vec2 inset = min(tile, 1. - tile);
	float edge = min(inset.x, inset.y);
	float aa = max(.0006, .5 * fwidth(edge));
	float plate = smoothstep(.016-aa, .016+aa, edge);
	float lip = plate * (1. - smoothstep(.030-aa, .030+aa, edge));
	base *= mix(.84, 1.0, plate) + lip * .16;
	// Soft crystalline ice sheen from cold overhead strips
	vec2 refl = p + (p - eye.xz) * (5.2 / max(.15, eye.y));
	float strip = 1. - smoothstep(.25, 1.45, abs(mod(refl.z + 2.7, 5.4) - 2.7));
	float spark = pow(max(0., sin(p.x * 5.3 + p.y * 4.1) * cos(p.x * 3.7 - p.y * 6.2)), 6.);
	float far_fade = 1. - smoothstep(.08, .30, length(fwidth(q)));
	return base + vec3(.14, .24, .30) * strip * plate + vec3(.22, .32, .36) * spark * far_fade * plate;
}

vec3 orbit_deck(vec3 base, vec2 p, vec3 eye) {
	vec2 q = p * .84;
	vec2 tile = fract(q);
	vec2 inset = min(tile, 1. - tile);
	float edge = min(inset.x, inset.y);
	float aa = max(.0008, .5 * fwidth(edge));
	float plate = smoothstep(.022-aa, .022+aa, edge);
	float bevel = plate * (1. - smoothstep(.042-aa, .042+aa, edge));
	// Recessed corner bolts + metallic brushed sheen
	vec2 corner = abs(tile - .5) - .40;
	float bolt = 1. - smoothstep(.020, .032, length(corner));
	float far_fade = 1. - smoothstep(.08, .28, length(fwidth(q)));
	float sheen = .5 + .5 * sin((p.x + p.y) * 1.15 + length(p - eye.xz) * .25);
	base *= mix(.74, 1.0, plate) + bevel * .14 - bolt * far_fade * .18;
	return base + vec3(.07, .11, .18) * sheen * plate;
}

vec3 lunar_tile(vec3 base, vec2 p, vec3 eye) {
	vec2 q = p * .90;
	vec2 tile = fract(q);
	vec2 inset = min(tile, 1. - tile);
	float edge = min(inset.x, inset.y);
	float aa = max(.0006, .5 * fwidth(edge));
	float glaze = smoothstep(.016-aa, .016+aa, edge);
	float lip = glaze * (1. - smoothstep(.028-aa, .028+aa, edge));
	base *= mix(.88, 1.0, glaze) + lip * .18;
	// Subtle pastel soap-film sheen across wet laundrette tiles
	vec2 view_dir = normalize(p - eye.xz + vec2(.001));
	float ripple = sin(p.x * 1.8 - p.y * 1.3 + view_dir.x * 2.2) * cos(p.y * 1.5 + view_dir.y * 2.0);
	float puddle = smoothstep(.35, .85, ripple);
	vec3 soap = mix(vec3(.12, .24, .26), vec3(.24, .14, .22), .5 + .5 * sin(p.x * .9 + p.y * .7));
	return base + soap * puddle * .55 * glaze;
}

vec3 perforated_back(vec3 base, vec2 p) {
	vec2 grid = p / .064;
	vec2 hole = fract(grid+.5) - .5;
	float aa = max(.008, .5 * length(fwidth(grid)));
	float weight = 1. - smoothstep(.13, .39, aa);
	float pit = 1. - smoothstep(.108-aa, .108+aa, length(hole));
	float bevel = 1. - smoothstep(.134-aa, .134+aa, length(hole+vec2(0.,.032)));
	// A pale wash falls off below the light under each shelf.
	float falloff = clamp((p.y+.24)/.44, 0., 1.);
	base = base * (.83 + .27*falloff) + vec3(.038,.118,.105)*pow(falloff, 3.);
	base += bevel * weight * vec3(.052,.086,.089);
	return base * (1. - pit * weight * .88);
}

vec3 enamel_rail(vec3 base, vec2 p) {
	float aa = max(.0002, fwidth(p.y)*.58);
	float lip = 1.-smoothstep(.003-aa,.003+aa,abs(p.y-.032));
	float groove = 1.-smoothstep(.002-aa,.002+aa,abs(p.y+.029));
	base *= .8+.25*smoothstep(-.036,.027,p.y)-.35*groove;
	return base + vec3(.4,.37,.28)*lip;
}

void fragment() {
	vec3 base = albedo_color.rgb * inst_col;
	if (use_tex > 0.5) {
		if (triplanar > 0.5) {
			vec3 an = abs(wnrm);
			vec2 tuv = an.y > 0.6 ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
			base *= texture(albedo_tex, tuv * uv_scale).rgb;
		} else {
			base *= texture(albedo_tex, UV * uv_scale).rgb;
		}
	}
	if (finish == 1 && wnrm.y > .8) {
		base = glazed_tile(base, wpos.xz, CAMERA_POSITION_WORLD);
	} else if (finish == 2) {
		base = perforated_back(base, obj_pos.zy);
	} else if (finish == 3) {
		base = enamel_rail(base, obj_pos.zy);
	} else if (finish == 4 && wnrm.y > .8) {
		base = frost_deck(base, wpos.xz, CAMERA_POSITION_WORLD);
	} else if (finish == 5 && wnrm.y > .8) {
		base = orbit_deck(base, wpos.xz, CAMERA_POSITION_WORLD);
	} else if (finish == 6 && wnrm.y > .8) {
		base = lunar_tile(base, wpos.xz, CAMERA_POSITION_WORLD);
	}
	if (band_hi > band_lo) {
		// Small citrus cuts and painted caps for the background stock. The
		// interactive packs use their own hand-authored print materials.
		float t = (obj_pos.y - band_lo) / max(0.001, band_hi - band_lo);
		vec2 q = vec2(obj_pos.x / (band_hi - band_lo), t - .5);
		float aa = max(.003, .48 * length(fwidth(q)));
		float r = length(q);
		float rind = 1. - smoothstep(.346-aa,.346+aa,r);
		float flesh = 1. - smoothstep(.246-aa,.246+aa,r);
		float split = min(abs(q.x), abs(abs(q.y)*.5-abs(q.x)*.866));
		float pulp = smoothstep(.022-aa,.022+aa,split);
		float stripes = smoothstep(.35-aa,.35+aa,abs(q.y));
		vec3 dye = max(vec3(.023), inst_col*1.32 - vec3(.102));
		vec3 paper = mix(band_color, dye * .58, stripes);
		paper = mix(paper, vec3(.42,.135,.056), rind);
		paper = mix(paper, mix(vec3(1.,.92,.52),vec3(1.,.47,.036),pulp), flesh);
		base = mix(dye, paper, 1.-smoothstep(.5-aa,.5+aa,abs(q.y)));
		base = mix(base, mix(vec3(.14,.077,.125),dye,.46), smoothstep(1.60-aa,1.60+aa,t));
		base *= .62 + .38*smoothstep(0.,.032,obj_pos.y);
	}
	if (grad_strength > 0.0) {
		float g = clamp(obj_pos.y / max(grad_height, 0.01), 0.0, 1.0);
		base *= mix(1.0 - grad_strength * 0.55, 1.0 + grad_strength * 0.18, g);
	}
	// Even in the roof's shadow, sky light falls across the curved forms.
	float wrap = dot(normalize(wnrm), vec3(0.37, 0.82, 0.43));
	float hemi = .44 * smoothstep(-.31, -.23, wrap) + .56 * smoothstep(.27, .35, wrap);
	vec3 bounce = mix(vec3(0.58, 0.56, 0.74), vec3(1.06, 1.04, 1.0), hemi);
	ALBEDO = base * bounce;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.35;
	EMISSION = emission_col * emission_str;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float cel = smoothstep(-0.02, 0.07, ndl);
	float half_band = smoothstep(0.42, 0.50, ndl);
	float ramp = cel * (0.80 + 0.20 * half_band);
	const float INV_PI = 0.31831;

	if (LIGHT_IS_DIRECTIONAL) {
		float sh = smoothstep(0.10, 0.55, ATTENUATION);
		float lit = ramp * sh;
		vec3 shade = mix(shadow_tint * shadow_strength, vec3(0.72, 0.66, 0.57), lit);
		DIFFUSE_LIGHT += LIGHT_COLOR * shade * INV_PI;
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
		DIFFUSE_LIGHT += rim_color * fresnel * rim_strength * (0.48 + 0.52 * lit) * INV_PI;
		vec3 half_v = normalize(LIGHT + VIEW);
		float spec = smoothstep(0.955, 0.975, dot(NORMAL, half_v)) * lit;
		SPECULAR_LIGHT += LIGHT_COLOR * spec * (1.0 - roughness_val) * 0.13 * INV_PI;
	} else {
		float soft = smoothstep(-0.25, 0.55, ndl);
		DIFFUSE_LIGHT += LIGHT_COLOR * soft * ATTENUATION * INV_PI;
	}
}
