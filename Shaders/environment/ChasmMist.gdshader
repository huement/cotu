// res://Shaders/environment/ChasmMist.gdshader
// A flat sheet of slow mist that hides the bottom of a chasm (Stone Trail). Lit, so it darkens at night.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, shadows_disabled;

uniform float thickness : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tint : source_color = vec3(.50,.57,.66);
varying vec3 pos;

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
	vec2 p = floor(pos.xz * 4.) * .25;
	float swirl = drift(p*.09 + TIME*.03) * .6 + drift(p*.24 - TIME*.05) * .4;
	float step_up = floor(swirl * 5.) * .2;
	ALBEDO = tint * (.62 + step_up * .5);
	ROUGHNESS = 1.0;
	ALPHA = thickness >= 1.0 ? 1.0 : thickness * smoothstep(.3, .7, swirl);
}
