shader_type spatial;
uniform bool slate = false;
varying vec3 p;
varying vec3 n;
void vertex(){
	p = mat3(MODEL_MATRIX) * VERTEX;
	n = MODEL_NORMAL_MATRIX * NORMAL;
}
float noise_tile(vec2 v){return fract(sin(dot(v,vec2(41.3,289.1)))*43758.54);}
void fragment(){
	vec3 a = abs(n);
	vec2 uv = a.y > .85 ? p.xz : (a.x > a.z ? p.zy : p.xy);
	vec2 px = floor(uv*12.);
	float h = slate ? 4. : 7.;
	float row = floor(px.y/h);
	px.x += mod(row,2.)*6.;
	vec2 tile = vec2(floor(px.x/12.),row);
	vec2 edge = mod(px,vec2(12.,h));
	float shade = .78 + .36*noise_tile(tile) + .09*noise_tile(floor(px/2.));
	if(edge.y==0. || edge.x==0.) shade *= .49;
	else if(edge.y==h-1.) shade *= 1.23;
	ALBEDO = (slate ? vec3(.055,.105,.21) : vec3(.31,.345,.405))*shade;
	ROUGHNESS = .94;
}
