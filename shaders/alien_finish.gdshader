shader_type spatial;
render_mode unshaded, cull_disabled;

// View-space softboxes for the portrait and backstage viewports. The glTF
// roughness, metal and tangent maps respond as the characters turn.
uniform vec4 pigment : source_color = vec4(1.);
uniform sampler2D color_map : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D material_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float relief = 1.0;
uniform vec2 finish = vec2(1.);
void fragment() {
	vec3 base = pigment.rgb * texture(color_map,UV).rgb;
	vec2 mr = texture(material_map,UV).gb * finish;
	vec2 xy = (texture(bump,UV).rg*2. - 1.) * relief;
	vec3 n = normalize(NORMAL + TANGENT*xy.x + BINORMAL*xy.y);
	if (!FRONT_FACING) n = -n;
	float key = dot(n,normalize(vec3(-.51,.72,.58)));
	float fresnel = pow(1.-max(0.,dot(n,VIEW)),3.);
	float soft = smoothstep(-.42,.95,key);
	vec3 tint = mix(vec3(.48,.32,.55),vec3(1.12,1.085,1.01),soft);
	tint += vec3(.13,.11,.08)*(smoothstep(.035,.13,key)-.48);
	tint += max(0.,-n.y)*vec3(.20,.09,.05);
	float light = max(0.,dot(n,normalize(vec3(-.36,.48,.81))));
	float smoothness = 1.-mr.x;
	float gloss = pow(light,9.+190.*smoothness*smoothness);
	float strip = smoothstep(.68,.8,dot(n,normalize(vec3(.9,.56,.14))));
	vec3 color = base*tint*(1.-.21*mr.y);
	vec3 spec = mix(vec3(.032+.26*pow(smoothness,3.)),base,mr.y);
	color += spec * (gloss + strip*mix(.18,.67,mr.y));
	color += fresnel * smoothstep(-.05,.55,n.y+n.x*.75)*vec3(.37,.51,.61);
	color += mr.y*base*vec3(.97,.78,.39)*smoothstep(.88,.94,light);
	ALBEDO = color;
}
