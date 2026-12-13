shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_always;

// A softly animated, opaque cloud. No item data enters this shader.
varying float height;
void vertex() {
	vec3 p = VERTEX;
	float roll = sin(p.x * 21.0 + p.z * 10.0 + TIME * 2.0);
	float puff = cos(p.y * 32.0 - TIME * 2.4);
	VERTEX += NORMAL * (.008 * roll + .004 * puff);
	height = p.y;
}

void fragment() {
	float lit = dot(normalize(NORMAL), normalize(vec3(-.54,.83,.23)));
	float lobe = smoothstep(-.65,.65,lit) * .58 + smoothstep(-.17,.18,height) * .42;
	float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.), 2.);
	vec3 base = mix(vec3(.33,.18,.72),vec3(.67,.56,1.),smoothstep(.19,.25,lobe));
	base = mix(base,vec3(.98,.96,1.),smoothstep(.45,.53,lobe));
	ALBEDO = mix(base,vec3(.34,.24,.71), smoothstep(.46,.78,rim));
	ALPHA = 1.0 - .10 * rim;
}
