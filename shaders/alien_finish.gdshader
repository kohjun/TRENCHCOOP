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
void fragment() {
	vec3 base = pigment.rgb * texture(color_map,UV).rgb * (use_vertex ? COLOR.rgb : vec3(1.));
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
