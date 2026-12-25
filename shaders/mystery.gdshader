shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_always;

// x = palm compression, yz = internal sway, w = shake impulse.
// contact packs the fingertip position, slide, friction and adhesive pull.
// One shared shelf material. Only the glove's current target gains definition.
// Held clouds retain the default, independent of SKU and shelf position.
instance uniform float reach = 1.0;
uniform vec4 pressure = vec4(0.0);
uniform vec4 contact = vec4(0.0);
const float RADIUS = 0.195;
varying vec3 puff;

// Camera-aligned coordinates in radii. Turning the parcel moves the lobes
// through the hands while the pressure stays at the two points of contact.
vec3 dent(vec3 p) {
	float press = pressure.x;
	vec3 q = p;
	float palms = exp(-4.3*p.y*p.y - 1.35*p.z*p.z);
	q.x *= 1.0 - press * (.15 + .18*palms);
	q.y *= 1.0 + press * (.22 - .12*p.x*p.x);
	q.z *= 1.0 + press * (.16 - .11*p.x*p.x);

	// Motion of the filling trails the grip. The lower half travels further.
	float travel = (1.0 - .65*p.x*p.x) * (.66 - .34*p.y);
	q.xy += pressure.yz * (.16*travel);
	q.y -= pressure.y * p.x * .09;
	q.z += pressure.w * .045 * sin(p.y*8.0 - pressure.y*5.0);

	// A narrow contact patch travels across the front under the fingertip.
	// Rough strokes bunch the skin, tacky ones pull out a short filament.
	vec2 delta = p.xy - vec2(.70*contact.x,.035);
	float front = smoothstep(.0,.45,p.z);
	float pad = exp(-dot(delta,delta)*6.0)*front;
	float grain = sin(delta.x*28.0 + p.y*9.0) * cos(p.y*22.0 - delta.x*6.0);
	q.z += pad * (.055*contact.z*grain - .085*abs(contact.y));
	q.x += pad * .06*contact.y;
	float pull = pad*pad;
	q.x += pull * .21*contact.w;
	q.y += pull * .055*abs(contact.w);
	q.z += pull * .20*abs(contact.w);
	return q;
}

void vertex() {
	mat3 axes = mat3(MODELVIEW_MATRIX) * (1.0 / length(MODELVIEW_MATRIX[0].xyz));
	vec3 p = axes * VERTEX / RADIUS;
	puff = p;
	// The rack and every fresh grip bypass deformation.
	if (dot(pressure,pressure) + dot(contact.yzw,contact.yzw) > .00001) {
		puff = dent(p);
		VERTEX = transpose(axes) * puff * RADIUS;
		// Rotate normals with the local surface for lighting on dents and folds.
		vec3 n = axes * NORMAL;
		vec3 seed = abs(n.y) < .9 ? vec3(0,1,0) : vec3(1,0,0);
		vec3 du = normalize(cross(seed,n)) * .012;
		vec3 dv = cross(n,du);
		vec3 u = dent(p + du) - puff;
		vec3 v = dent(p + dv) - puff;
		NORMAL = transpose(axes) * normalize(cross(u,v));
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float lit = dot(n,normalize(vec3(-.48,.80,.37)));
	float light = .64*lit + .44*puff.y + .10*puff.z;
	float rim = 1.0 - clamp(dot(n,VIEW),0.0,1.0);
	vec3 cloud = mix(vec3(.35,.23,.61),vec3(.69,.61,.95),smoothstep(-.52,-.22,light));
	cloud = mix(cloud,vec3(.99,.90,.92),smoothstep(-.02,.21,light));
	cloud = mix(cloud,vec3(1.0,.99,.93),smoothstep(.36,.79,light));
	// Soft cream key light over a lavender, translucent lower edge.
	float edge = smoothstep(.48,.94,rim);
	vec3 lining = mix(vec3(.42,.27,.69),vec3(1.0,.86,.66),smoothstep(.0,.5,light));
	float soft = 1.-smoothstep(.0,.85,length(puff.xy));
	// The vague shapes behind the closed lining fade out before the seams.
	soft *= 1.-smoothstep(.23,.34,abs(SCREEN_UV.x-.5));
	soft *= 1.-smoothstep(2.6,4.,-VERTEX.z);
	ALBEDO = mix(vec3(.34),mix(cloud,lining,edge),reach);
	ALPHA = mix(.078*soft,.82 + .10*smoothstep(.0,.7,light) - .16*edge,reach);
}
