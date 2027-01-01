shader_type spatial;
// One world-space grain across the old, differently scaled terrain tiles.
varying vec3 pos;
uniform float snow = 0.0;
uniform bool cliff = false;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float drift(vec2 p) {
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	vec2 i = floor(p);
	return mix(mix(grain(i), grain(i+vec2(1,0)), f.x),
		mix(grain(i+vec2(0,1)), grain(i+1.), f.x), f.y);
}

void fragment() {
	vec2 p = floor((pos.xz + pos.y * vec2(.64,1.1))*10.)*.1;
	float fleck = grain(p);
	float patches = drift(p*.25) * .52 + drift(p*.86)*.28 + drift(p*3.)*.13 + fleck*.07;
	vec3 slate = vec3(.105,.145,.21);
	if (cliff) {
		float seam = fract(pos.y * 1.5 + patches * 1.6);
		slate *= .5 + .7 * step(.12,seam) + .35 * step(.83,seam);
	}
	float rime = floor(4.*smoothstep(.54,.82,patches+snow))*.25;
	ALBEDO = mix(slate,vec3(.59,.74,.82),rime) * (.61 + floor(patches*6.)*.1 + fleck*.16);
	ROUGHNESS = .94;
}
