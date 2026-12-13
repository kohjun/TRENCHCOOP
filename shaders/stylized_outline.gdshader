shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

// Screen-space ink outline (depth + normal Sobel) with storybook colour grading and
// gameplay-driven lens effects (watched tension, cold frost tint, warm heat haze, hit flash).
// Each lens is exclusive to the camera's own render layer.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform bool tactile_view = false;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform vec3 outline_color : source_color = vec3(0.16, 0.09, 0.21);
uniform float outline_opacity : hint_range(0.0, 1.0) = 0.98;
uniform float outline_px : hint_range(0.5, 3.0) = 1.9;
uniform float depth_threshold : hint_range(0.01, 2.0) = 0.105;
uniform float normal_threshold : hint_range(0.05, 2.0) = 0.62;
uniform float fade_start = 14.0;
uniform float fade_end = 34.0;

uniform float saturation : hint_range(0.6, 1.6) = 1.10;
uniform float contrast : hint_range(0.8, 1.4) = 1.035;
uniform vec3 shadow_grade : source_color = vec3(0.93, 0.95, 1.06);
uniform vec3 light_grade : source_color = vec3(1.04, 1.01, 0.95);
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.20;

// Aerial perspective is confined to distant geometry. Leave close labels,
// hands and the space backdrop clear.
uniform vec3 haze_color : source_color = vec3(0.86,0.93,1.0);
uniform float haze_amount : hint_range(0.,0.2) = 0.;

// gameplay lens
uniform float tension : hint_range(0.0, 1.0) = 0.0;   // staff is staring at us
uniform float danger : hint_range(0.0, 1.0) = 0.0;    // suspicion level
uniform float cold : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 1.0, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -view.z / max(abs(view.w), 0.00001);
}

vec3 get_normal(vec2 uv) {
	return normalize(texture(normal_tex, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// warm heat-haze refraction (TORSO feeling a hot item)
	if (heat > 0.001) {
		float wob = sin(uv.y * 46.0 + TIME * 5.0) * 0.0022 + sin(uv.y * 23.0 - TIME * 3.2) * 0.0016;
		uv.x += wob * heat * smoothstep(1.0, 0.25, uv.y);
	}

	vec3 col = textureLod(screen_tex, uv, 0.).rgb;

	float d_c = lin_depth(uv, INV_PROJECTION_MATRIX);
	float near_object = 1. - smoothstep(3.,9., d_c);
	vec2 px = mix(.95, outline_px, near_object) * clamp(VIEWPORT_SIZE.y/768., .9, 1.5) / VIEWPORT_SIZE;
	float edge = 0.0;
	if (tactile_view && d_c > .27) {
		// A hazy impression of the rest of the shelf, even at reading range.
		// Hands are a close view model. Tactile clouds render above this pass.
		float lod = 2.15 + smoothstep(.27, 3.5, d_c) * .94;
		col = textureLod(screen_tex, uv, lod).rgb;
		col = mix(col, vec3(dot(col,vec3(.28,.59,.13))),.38);
	} else if (d_c < fade_end && d_c > 0.05) {
		float d_l = lin_depth(uv + vec2(-px.x, 0.0), INV_PROJECTION_MATRIX);
		float d_r = lin_depth(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
		float d_u = lin_depth(uv + vec2(0.0, -px.y), INV_PROJECTION_MATRIX);
		float d_d = lin_depth(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
		// second derivative (laplacian) ignores smooth slopes like the floor at grazing angles
		float lap = abs(d_l + d_r + d_u + d_d - 4.0 * d_c) / max(d_c, 0.12);
		float depth_edge = smoothstep(depth_threshold * 0.5, depth_threshold * 1.5, lap);

		vec3 n_c = get_normal(uv);
		float nd = 0.0;
		nd += 1.0 - dot(n_c, get_normal(uv + vec2(-px.x, 0.0)));
		nd += 1.0 - dot(n_c, get_normal(uv + vec2(px.x, 0.0)));
		nd += 1.0 - dot(n_c, get_normal(uv + vec2(0.0, -px.y)));
		nd += 1.0 - dot(n_c, get_normal(uv + vec2(0.0, px.y)));
		float norm_edge = smoothstep(normal_threshold * 0.6, normal_threshold * 1.4, nd);

		float dist_fade = 1.0 - smoothstep(fade_start, fade_end, d_c);
		edge = max(depth_edge, norm_edge * .87) * dist_fade * mix(.68,1.,near_object);
	}

	// colour grade: split-tone, gentle S-curve, saturation
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col *= mix(shadow_grade, light_grade, smoothstep(0.08, 0.75, luma));
	col = mix(vec3(luma), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	col = max(col, vec3(0.0));

	// ink line: multiply toward tinted ink so lines pick up local colour (reads hand-drawn)
	vec3 ink = outline_color + col * .016;
	col = mix(col, ink, edge * outline_opacity);
	float air = smoothstep(4.5,19.,d_c) * (1.0 - smoothstep(31.,42.,d_c));
	col = mix(col, haze_color, air * haze_amount);

	vec2 cen = uv - vec2(0.5);
	float rad = length(cen * vec2(1.0, 0.82));

	// cold: icy blue edge wash / warm: amber edge glow
	col = mix(col, col * vec3(0.78, 0.94, 1.12) + vec3(0.02, 0.05, 0.09), cold * smoothstep(0.18, 0.62, rad) * 0.75);
	col += vec3(0.20, 0.09, 0.00) * heat * smoothstep(0.20, 0.70, rad) * (0.75 + 0.25 * sin(TIME * 6.0));

	// watched: the world tightens — cool desaturated edges + pulsing dark iris
	float t_pulse = 0.82 + 0.18 * sin(TIME * 7.5);
	float iris = smoothstep(0.30, 0.74, rad);
	col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(0.82, 0.80, 0.95), tension * iris * 0.55);
	col *= 1.0 - tension * iris * 0.38 * t_pulse;
	// danger: coral heartbeat rim
	float beat = pow(0.5 + 0.5 * sin(TIME * (5.0 + danger * 6.0)), 2.0);
	col = mix(col, vec3(0.98, 0.24, 0.20), danger * smoothstep(0.42, 0.80, rad) * (0.22 + 0.30 * beat));

	// soft warm vignette
	col *= 1.0 - smoothstep(0.38, 0.92, rad) * vignette_strength;

	col = mix(col, flash_color, flash);
	ALBEDO = col;
}
