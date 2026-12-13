shader_type spatial;
render_mode unshaded;

// A fixed studio key in view space keeps the clue swatches readable in every
// aisle and lets the animated lobes, cheeks and sleeves turn through the cels.
uniform vec4 pigment : source_color = vec4(1.);
uniform bool use_vertex = false;
// Negative keeps flat UI and clue chips independent of surface gloss.
uniform float paint_roughness = -1.;
uniform bool dress_up = false;
uniform vec4 cloth : source_color = vec4(1.);
uniform vec4 lapel : source_color = vec4(1.);
uniform vec4 trim : source_color = vec4(1.);

// The joined sleeve and shoe meshes have baked linear vertex colours. Select
// the warm cloth, orange trim and dark welts, preserving laces, skin and pins.
void vertex() {
	if (dress_up) {
		vec3 c = COLOR.rgb;
		if (c.r > .11 && c.r > c.g*1.7 && c.b < .105) {
			if (c.g > .26) COLOR.rgb = lapel.rgb;
			else if (c.r > .50) COLOR.rgb = cloth.rgb;
			else COLOR.rgb = trim.rgb;
		}
	}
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
	ALBEDO = paint;
}
