shader_type spatial;
render_mode unshaded, cull_disabled;

// View-space softboxes for the portrait and backstage viewports. The glTF
// roughness, metal and tangent maps respond as the characters turn.
uniform vec4 pigment : source_color = vec4(1.);
uniform bool use_vertex = false;
uniform sampler2D color_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D material_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float relief = 1.0;
uniform vec2 finish = vec2(1.);
uniform int custom_mode = 0; // 0 = default, 1 = face complexion tex, 2 = iris tex, 3 = vertex skin
uniform vec4 custom_from : source_color = vec4(1.);
uniform vec4 custom_to : source_color = vec4(1.);

vec3 rgb2hsv_s(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb_s(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 remap_alien_color(vec3 lin_src) {
	if (custom_mode == 0) return lin_src;
	vec3 sp = pow(max(lin_src, vec3(0.00005)), vec3(0.454545));
	vec3 sf = pow(max(custom_from.rgb, vec3(0.00005)), vec3(0.454545));
	vec3 st = pow(max(custom_to.rgb, vec3(0.00005)), vec3(0.454545));
	vec3 hp = rgb2hsv_s(sp);
	vec3 hf = rgb2hsv_s(sf);
	vec3 ht = rgb2hsv_s(st);
	if (custom_mode == 2) {
		// Iris crescent rays: keep dark space-navy pupil dark, recolor glowing lower rays
		float ray_mask = smoothstep(0.16, 0.38, hp.z);
		vec3 iris_s = hsv2rgb_s(vec3(ht.x, clamp(ht.y * 1.06, 0.22, 1.0), clamp(hp.z * 1.16, 0.0, 1.0)));
		return pow(mix(sp, iris_s, ray_mask), vec3(2.2));
	}
	float dh = abs(hp.x - hf.x);
	dh = min(dh, 1.0 - dh);
	float hue_match = 1.0 - smoothstep(0.13, 0.23, dh);
	float sat_match = smoothstep(0.18, 0.30, hp.y);
	// Keep cream/white freckles & forehead glyphs crisp white
	float not_glyph = 1.0 - (1.0 - smoothstep(0.14, 0.26, hp.y)) * smoothstep(0.84, 0.94, hp.z);
	float mask = hue_match * sat_match * not_glyph;
	float new_h = fract(hp.x + (ht.x - hf.x) + 1.0);
	float new_s = clamp(hp.y * (ht.y / max(0.18, hf.y)), 0.0, 1.0);
	float new_v = clamp(hp.z * mix(1.0, ht.z / max(0.25, hf.z), 0.72), 0.0, 1.0);
	vec3 shifted = hsv2rgb_s(vec3(new_h, new_s, new_v));
	if (custom_mode == 1) {
		// On pink-base Moa, preserve a warm coral cheek flush when shifting to cool hues
		float moa_blush = step(0.85, hf.x) * smoothstep(0.56, 0.72, hp.y) * smoothstep(0.72, 0.92, hp.z);
		shifted = mix(shifted, vec3(1.0, 0.44, 0.54), moa_blush * 0.65);
	}
	return pow(mix(sp, shifted, mask), vec3(2.2));
}

void fragment() {
	vec3 raw_col = texture(color_map,UV).rgb * (use_vertex ? COLOR.rgb : vec3(1.));
	vec3 base = pigment.rgb * remap_alien_color(raw_col);
	vec2 mr = clamp(texture(material_map,UV).gb * finish, vec2(.09,0.), vec2(1.));
	vec2 xy = (texture(bump,UV).rg*2. - 1.) * relief;
	vec3 n = normalize(NORMAL + TANGENT*xy.x + BINORMAL*xy.y);
	if (!FRONT_FACING) n = -n;
	vec3 key_dir = normalize(vec3(-.51,.72,.58));
	float key = dot(n,key_dir);
	float grazing = 1. - clamp(dot(n,VIEW),0.,1.);
	float fresnel = grazing*grazing*grazing;
	float soft = smoothstep(-.42,.95,key);
	vec3 tint = mix(vec3(.48,.32,.55),vec3(1.12,1.085,1.01),soft);
	tint += vec3(.13,.11,.08)*(smoothstep(.035,.13,key)-.48);
	tint += max(0.,-n.y)*vec3(.20,.09,.05);
	// Fresnel and the two studio reflections move with the eye, even in
	// close-ups. Widen tiny highlights when normals vary across a pixel.
	float light = clamp(dot(n,normalize(key_dir+VIEW)),0.,1.);
	float smoothness = 1.-mr.x;
	float exponent = 9.+190.*smoothness*smoothness;
	float filtered = 1./(1.+exponent*min(.1,fwidth(light))*.28);
	float gloss = pow(light,exponent*filtered)*filtered;
	float strip = smoothstep(.68,.8,dot(n,normalize(vec3(.9,.56,.14))));
	vec3 color = base*tint*(1.-.21*mr.y);
	vec3 spec = mix(vec3(.032+.26*smoothness*smoothness*smoothness),base,mr.y);
	color += spec * (gloss + strip*mix(.18,.67,mr.y));
	vec3 edge = mix(vec3(.37,.51,.61),base*vec3(1.13,.97,.82),mr.y);
	color += edge * fresnel * smoothstep(-.05,.55,n.y+n.x*.75) * (.68+.46*smoothness);
	color += base * (1.-mr.y) * mr.x * fresnel * vec3(.25,.13,.075);
	color += mr.y*base*vec3(.97,.78,.39)*smoothstep(.88,.94,light);
	ALBEDO = color;
}
