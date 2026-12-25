shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

uniform sampler2D lining : source_color, repeat_enable, filter_linear_mipmap;
uniform float draw_in = 1.;
uniform vec3 dye : source_color = vec3(.43,.23,.18);

// Draw the inner pocket over the distant shelf as the hands pull in.
void fragment() {
	vec2 p = (SCREEN_UV - vec2(.5, .53))*vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.);
	float x = p.x + .085*p.y + .016*sin(14.*p.y);
	float fold = .045*cos(16.*x-2.*p.y)+.025*cos(29.*x+6.*p.y);
	vec2 cloth = vec2(x+fold*.27,p.y-fold*.18);
	vec3 grain = texture(lining,cloth*3.2).rgb;
	float pool = exp(-dot(p,p)*6.);
	float shadow = .56 + .44*smoothstep(-.065,.055,fold);
	vec3 shade = mix(vec3(.042,.017,.036),dye,.32);
	vec3 fabric = shade*(.56+.95*pool)*shadow*(.92+.53*grain);
	// Bias-cut lining, two inset lines of stitching on a curved seam.
	float seam = abs(x) - (.365 + .22*p.y*p.y - .10*p.y);
	fabric *= 1.-.40*exp(-abs(seam)*76.);
	float thread = 1.-smoothstep(.001,.0027,abs(abs(seam)-.014));
	thread *= smoothstep(.1,.28,fract(p.y*41.+x*3.)) * (1.-smoothstep(.62,.8,fract(p.y*41.+x*3.)));
	fabric += thread*vec3(.11,.065,.033);
	fabric += vec3(.12,.066,.027)*pool*max(0.,.5-p.y);
	ALBEDO = fabric;
	ALPHA = draw_in;
}
