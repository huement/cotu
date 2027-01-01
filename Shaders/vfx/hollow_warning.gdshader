shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float progress : hint_range(0.,1.) = 0.;

void fragment() {
	vec2 p = (floor(UV*192.)/192. - .5)*2.;
	float r = length(p);
	float wave = .5+.5*sin(TIME*12.);
	float edge = 1.-smoothstep(.014,.032,abs(r-.966));
	float ring = 1.-smoothstep(.03,.055,abs(r-.94*(1.-progress)));
	float spokes = step(.75,cos(atan(p.y,p.x)*16.))*step(.82,r)*step(r,.98);
	float heat = max(ring, max(spokes, edge*.65));
	ALBEDO = mix(vec3(1.,.028,.002),vec3(1.,.85,.14),heat);
	ALPHA = max(heat,step(r,.96)*(.16+wave*.12+progress*.16));
}
