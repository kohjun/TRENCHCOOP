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
	if (band_hi > band_lo) {
		// Wrap a small citrus seal and two fine stripes around each stock item.
		// Object-space masks keep all of this in one MultiMesh per shelf product.
		float t = (obj_pos.y - band_lo) / max(0.001, band_hi - band_lo);
		vec2 q = vec2(obj_pos.x, (t - 0.5) * (band_hi - band_lo));
		float aa = max(0.0005, fwidth(q.x) + fwidth(q.y));
		float radius = (band_hi - band_lo) * 0.315;
		float stamp = 1.0 - smoothstep(radius-aa, radius+aa, length(q));
		float stripes = smoothstep(0.33, 0.39, abs(t - 0.5));
		vec3 paper = mix(band_color, inst_col * 0.6, stripes * 0.64);
		paper = mix(paper, mix(vec3(0.95, 0.35, 0.015), inst_col, 0.45), stamp);
		base = mix(base, paper, step(0.0, t) * step(t, 1.0));
		base *= mix(1.0, 0.54, step(2.4, t));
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
