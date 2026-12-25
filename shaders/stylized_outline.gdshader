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

// Torso only. Draw the lining behind the near-field glove model so neither
// the placket nor the stitching passes in front of the player's fingertips.
uniform sampler2D coat_lining : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 coat_dye : source_color = vec3(.36,.22,.18);

float stitch_line(float across, float along, float aa) {
	vec2 stitch = vec2(across, max(0.,abs(mod(along,15.)-7.5)-3.5));
	return 1.-smoothstep(.7-aa,1.05+aa,length(stitch));
}

vec3 coat_button(vec3 base, vec2 p, float aa) {
	float r = length(p);
	if (r > 32.) { return base; }
	// Recessed horn button with a turned lip and two crossed stitches.
	base *= .44+.56*smoothstep(23.,28.,length(p-vec2(2.,4.)));
	float glint = smoothstep(-21.,21.,-p.y-.55*p.x);
	vec3 horn = mix(vec3(.028,.016,.023),vec3(.17,.093,.054),glint);
	horn += vec3(.28,.20,.11)*glint*(1.-smoothstep(.4,1.8,abs(r-19.)));
	horn *= .4+.6*smoothstep(14.,16.,r);
	vec2 q = abs(mat2(vec2(.97,.24),vec2(-.24,.97))*p);
	horn *= .15+.85*smoothstep(3.,4.,length(q-5.9));
	float thread = length(q-clamp(dot(q,vec2(.5)),0.,5.9));
	horn = mix(horn,vec3(.43,.31,.20),1.-smoothstep(.75,1.45+aa,thread));
	horn *= 1.-.76*smoothstep(20.,22.,r);
	return mix(base,horn,1.-smoothstep(23.-aa,23.+aa,r));
}

vec3 through_cloth(vec2 uv, vec2 viewport, float light) {
	float aa = clamp(540./viewport.y,.4,1.2);
	vec2 size = vec2(viewport.x/viewport.y,1.)*768.;
	vec2 p = (uv-.5)*size;
	// The only exterior signal is diffuse luminance through continuous fabric.
	float glimmer = .023+.114*smoothstep(.025,.87,light);
	float side = smoothstep(.22,.55,abs(uv.x-.5));
	float shade = smoothstep(.22,.54,abs(uv.y-.48));
	float pleat = p.x+.075*p.y+13.*sin(p.y*.009+p.x*.004);
	float fold = cos(pleat*.029)*.138+sin(pleat*.054)*.065;
	vec2 weave = vec2(pleat,p.y+fold*29.)/236.;
	float nap = texture(coat_lining,weave).g;
	float diagonal = cos((p.x+p.y)*1.36)*cos((p.x-p.y)*.76);
	float grain = (nap-.15)*.40 + .054*diagonal;
	vec3 fabric = vec3(glimmer)*(1.+grain+fold);
	vec3 dye = mix(vec3(.027,.013,.021),coat_dye,.23);
	float edge = clamp(.93*side+.6*shade,0.,1.);
	fabric = mix(fabric,dye*(.84+fold*2.+grain),edge);

	// One continuous overlapping panel with an inset seam and fasteners.
	float x = p.x+.345*size.x+.047*p.y+8.*sin(.014*p.y);
	float hem = abs(x)-44.;
	fabric *= 1.-.5*exp(-abs(hem)*.078);
	float facing = 1.-smoothstep(-aa,aa,hem);
	fabric = mix(fabric,dye*(.88+grain+fold+.23*cos(x*.092)),facing*.9);
	fabric += dye*(1.-smoothstep(1.,3.,abs(hem+3.)));
	fabric += vec3(.18,.11,.049)*stitch_line(hem+10.,p.y,aa);
	float seam = p.x-.416*size.x+.09*p.y-17.*sin(p.y*.009);
	fabric *= 1.-.54*exp(-abs(seam)*.092);
	fabric += vec3(.13,.082,.047)*stitch_line(seam-9.,p.y,aa);
	return coat_button(fabric,vec2(x,mod(p.y+121.,230.)-115.),aa);
}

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
	// Keep a single fine stroke on distant props. Nearest depth samples
	// must stay at least a texel apart, even on a small window.
	float near_object = 1. - smoothstep(1.6, 7.5, d_c);
	float stroke = mix(.72, outline_px * .78, near_object);
	vec2 px = max(1., stroke * min(VIEWPORT_SIZE.y / 900., 2.)) / VIEWPORT_SIZE;
	float edge = 0.0;
	if (tactile_view && d_c > .27) {
		// Keep the diffusion radius constant relative to screen height.
		float lod = 5.15 + log2(VIEWPORT_SIZE.y/768.);
		col = textureLod(screen_tex, uv, lod).rgb;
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
		edge = max(depth_edge, norm_edge * mix(.43, .78, near_object)) * dist_fade * mix(.54, .98, near_object);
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

	if (tactile_view && d_c > .27) {
		col = through_cloth(uv, VIEWPORT_SIZE, luma);
	}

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
