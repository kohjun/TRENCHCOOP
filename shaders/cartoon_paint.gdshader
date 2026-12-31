shader_type spatial;
render_mode unshaded;

// A fixed studio key in view space keeps the clue swatches readable in every
// aisle and lets the animated lobes, cheeks and sleeves turn through the cels.
uniform vec4 pigment : source_color = vec4(1.);
uniform bool use_vertex = false;
// Negative keeps flat UI and clue chips independent of surface gloss.
uniform float paint_roughness = -1.;
uniform bool dress_up = false;
// Nonzero only on the first-person TrenchSleeve meshes.
instance uniform float cuff_side = 0.;
// Only the first-person cotton gloves use this signed contact response.
uniform float contact_heat = 0.;
varying vec3 hand_point;
uniform vec4 cloth : source_color = vec4(1.);
uniform vec4 lapel : source_color = vec4(1.);
uniform vec4 trim : source_color = vec4(1.);
uniform bool custom_shin = false;
uniform vec4 shin_color : source_color = vec4(1.);

// The joined sleeve and shoe meshes have baked linear vertex colours. Select
// the warm cloth, orange trim and dark welts, preserving laces, skin and pins.
void vertex() {
	hand_point = VERTEX;
	if (cuff_side != 0. && VERTEX.z > .133) {
		// Anchor the sleeve opening below the frame. Leave the wrist, buckle
		// and fingers rigid as the palms reach up or across to a high shelf.
		vec3 shoulder = vec3(cuff_side*.088,-.098,-.078);
		vec3 anchor = inverse(mat3(MODELVIEW_MATRIX)) * (shoulder-MODELVIEW_MATRIX[3].xyz);
		float along = (VERTEX.z-.133)/(.400-.133);
		vec3 shift = anchor-vec3(0.,0.,.400);
		VERTEX += shift*along;
		// Inverse transpose of the lengthwise shear.
		NORMAL.z -= dot(NORMAL,shift)/max(.03,anchor.z-.133);
		NORMAL = normalize(NORMAL);
	}
	if (dress_up) {
		vec3 c = COLOR.rgb;
		if (c.r > .11 && c.r > c.g*1.7 && c.b < .105) {
			if (c.g > .26) COLOR.rgb = lapel.rgb;
			else if (c.r > .50) COLOR.rgb = cloth.rgb;
			else COLOR.rgb = trim.rgb;
		}
	}
	if (custom_shin) {
		vec3 cs = COLOR.rgb;
		if (cs.b > .45 && cs.r < .30) {
			COLOR.rgb = shin_color.rgb;
		}
	}
}

// Work in glove space so the edge advances from the curled fingertips
// towards the cuff and follows the hand when a parcel is turned.
vec3 contact_dye(vec3 paint, vec3 light, vec3 point, float heat) {
	float reach = abs(heat);
	float depth = -point.z-.23*point.x;
	vec2 p = point.xy + vec2(point.y*.34,-point.z);
	float ripple = sin(68.*p.x+11.*p.y)*sin(56.*p.y)*.011;
	float band = depth + ripple - mix(.30,-.012,reach);
	float mask = smoothstep(-.036,.027,band);
	vec3 dye;
	if (heat < 0.) {
		// Pale blue ice facets and a white, broken frost line.
		vec2 lattice = p*29. + sin(p.yx*74.)*.25;
		vec2 tile = fract(lattice);
		float facet = step(1.,tile.x+tile.y);
		float edge = min(min(tile.x,tile.y),abs(1.-tile.x-tile.y));
		float crystal = (1.-smoothstep(.012,.075,edge)) * smoothstep(.065,.22,band);
		float ice = smoothstep(.045,.245,band+.024*facet);
		dye = mix(vec3(.025,.27,.76),vec3(.40,.91,1.),ice);
		dye += vec3(.37,.27,.13)*(crystal+1.-smoothstep(.002,.014,abs(band-.02)));
	} else {
		// Smooth amber flush with the cotton shading preserved.
		dye = mix(vec3(1.,.55,.16),vec3(1.,.073,.024),smoothstep(.018,.147,band));
		dye += vec3(.16,.21,.058)*smoothstep(.19,.27,band);
	}
	float cotton = smoothstep(.055,.22,paint.g);
	return mix(paint,dye*light,mask*cotton*.97);
}

void fragment() {
	vec3 base = pigment.rgb * (use_vertex ? COLOR.rgb : vec3(1.));
	vec3 n = normalize(NORMAL);
	float key = dot(n, normalize(vec3(-.48, .85, .53)));
	float aa = min(.075, .009 + fwidth(key)*.7);
	float mid = smoothstep(-.26-aa,-.26+aa,key);
	float light = smoothstep(.18-aa,.18+aa,key);
	vec3 tint = mix(vec3(.53,.39,.58),vec3(.84,.69,.79),mid);
	tint = mix(tint,vec3(1.09,1.045,.97),light);
	vec3 paint = base * tint;
	// Tiny hard highlights, with a second band along the backlit rim.
	float rim = (1. - smoothstep(.215,.26,dot(n,VIEW))) * smoothstep(.05,.17, n.y + n.x*.75);
	float gleam = smoothstep(.964,.978,dot(n, normalize(vec3(-.48,.61,.64))));
	float brightness = smoothstep(.025,.15,max(base.r,max(base.g,base.b)));
	if (paint_roughness < 0.) {
		paint += brightness * (rim*.26 + gleam*.20) * vec3(1., .88, .59);
	} else {
		// A small amber key on enamel, broader and softer on the cotton.
		float r = clamp(paint_roughness, .12, 1.);
		vec3 half_vec = normalize(VIEW + normalize(vec3(-.57, .82, .46)));
		float reflection = dot(n, half_vec);
		float width = .005 + .125*r*r;
		float lens = smoothstep(1.-width-aa*.25, 1.-width*.28, reflection);
		paint += vec3(1., .89, .68) * lens * (.045+.33*(1.-r)) * (.17+.83*brightness);
		paint += vec3(.55,.82,1.) * rim * (.25-.12*r) * brightness;
		paint += base * vec3(.15,.075,.05) * max(0.,-n.y);
	}
	// Printed dots are confined to large shadow areas.
	vec2 dots = fract(mat2(vec2(.12,.06), vec2(-.06,.12))*FRAGCOORD.xy) - .5;
	paint *= 1. - (1.-smoothstep(.105,.255,length(dots))) * .16 * (1.-mid) * brightness;
	if (abs(contact_heat) > .0001) {
		paint = contact_dye(paint,tint,hand_point,contact_heat);
	}
	ALBEDO = paint;
}
