// res://Shaders/environment/CaveDread.gdshader
// Second pass over the cave walls (StoneTrailCave.gd): claw marks and dried blood near the dens, a few
// stray scratches elsewhere, and pairs of eyes that blink in the dark and shut when you come close.
// Everything is drawn in world space on a 16 px/m grid, so it runs across wall pieces.
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, shadows_disabled;

const int DENS = 8;
uniform vec3 dens[DENS];
uniform float eyes : hint_range(0.0, 1.0) = 0.3;
varying vec3 pos;
varying vec3 face;

void vertex() {
	VERTEX += NORMAL * .012;
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec3 a = abs(face);
	vec2 uv = a.x > a.z ? pos.zy : pos.xy;
	uv = floor(uv * 16. + .5) / 16.;
	float near_den = 0.;
	for (int i = 0; i < DENS; i++) near_den = max(near_den, 1. - smoothstep(4., 11., distance(pos.xz, dens[i].xz)));

	// Claws: three or four slanted gashes per mark, blood running from the lower ends.
	vec2 size = vec2(1.9, 2.3);
	vec2 cell = floor(uv / size);
	vec2 at = uv - (cell + .5) * size;
	float pick = hash(cell + 3.7);
	float marked = step(pick, .08 + near_den * .34);
	float lean = (hash(cell + 9.1) - .5) * 1.5;
	float across = at.x - at.y * lean + .36;
	float gash = floor(across / .24);
	float long = .42 + hash(cell + gash) * .42;
	float claw = marked * step(0., gash) * step(gash, 3.) * step(abs(fract(across / .24) - .5), .17) * step(abs(at.y), long);
	float drip_long = hash(vec2(gash, cell.x * 7. + cell.y)) * 1.1;
	float drip = marked * near_den * step(0., gash) * step(gash, 3.) * step(abs(fract((at.x + long * lean + .36) / .24) - .5), .13)
		* step(at.y, -long + .1) * step(-long - drip_long, at.y);
	// Smears in the dens.
	float smear = step(.80 - near_den * .2, hash(floor(uv * 2.3)) * .5 + hash(floor(uv * vec2(7., 3.))) * .5) * near_den * step(pos.y, .5 + near_den * 1.6 * hash(vec2(floor(uv.x * 5.), 3.)));

	vec3 color = vec3(.012, .01, .012);
	float alpha = claw * .85;
	float blood = max(drip, smear * .8);
	color = mix(color, vec3(.19, .012, .01) * (.7 + .5 * hash(floor(uv * 16.))), step(.01, blood));
	alpha = max(alpha, blood * .85);

	// Eyes.
	vec2 nest = vec2(2.6, 1.7);
	vec2 home = floor(uv / nest);
	float who = hash(home + 41.3);
	vec2 eye = uv - (home + .5) * nest - (vec2(hash(home + 5.), hash(home + 6.)) - .5) * vec2(1.2, .5);
	float away = length(VERTEX);
	float there = step(1. - eyes * .55, who) * smoothstep(4.5, 6.5, away) * (1. - smoothstep(17., 24., away)) * step(.7, pos.y) * step(pos.y, 3.4);
	float blink = step(.07, fract(TIME * (.13 + who * .09) + who * 17.));
	float wide = .11 + hash(home + 8.) * .07;
	vec2 e = vec2(abs(eye.x) - wide, eye.y + (abs(eye.x) - wide) * -.45);
	float lit = step(length(e * vec2(1., 1.7)), .075) * there * blink;
	float slit = step(abs(e.x), .016) * lit;
	EMISSION = mix(vec3(1., .16, .05), vec3(1., .78, .16), step(.5, hash(home + 77.))) * (lit - slit) * 1.8;
	ALBEDO = color * (1. - lit);
	ALPHA = max(alpha, lit);
}
