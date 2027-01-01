shader_type spatial;
uniform sampler2D face : source_color, filter_nearest;
uniform bool mask = false;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}
void fragment(){
	vec3 p = floor(world * 9.);
	float fleck = fract(sin(dot(p,vec3(53.7,91.3,39.6)))*4187.);
	float stain = sin(p.y*.23 + sin(p.x*.14)+cos(p.z*.19));
	vec3 stone = mix(vec3(.13,.17,.18), vec3(.4,.43,.42), floor((stain+1.)*2.)*.25);
	if(mask){
		vec3 c = texture(face, (floor(UV*96.)+.5)/96.).rgb;
		stone = floor(c*12.)/12. + vec3(.025,.023,.04);
	}else if(world.y < .4+fleck*.55){
		stone *= vec3(.44,.68,.42);
	}
	ALBEDO = stone * (.84+.23*step(.65,fleck));
	ROUGHNESS = .95;
}
