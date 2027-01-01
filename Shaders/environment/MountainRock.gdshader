// res://Shaders/environment/MountainRock.gdshader
// Stone Trail: one world-space pixel skin for the path, the rock walls, the peaks and the props cut
// from the same stone, so no tile seams show anywhere. Same grain and colours as GloomRime.gdshader
// (Gloom Reach), plus:
//   - moss and soil where the trail starts in the forest, fading out as the mountain takes over,
//   - snow that grows toward the top of the trail (north, -Z) and on high ledges,
//   - flat facets computed from the surface, so rock meshes need no normals.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 pos;

/** World Z where moss is thickest (south) and where it is gone (north). */
uniform float moss_from = 176.0;
uniform float moss_to = 122.0;
/** World Z where snow starts to settle and where it is deepest. */
uniform float snow_from = 110.0;
uniform float snow_to = 20.0;
/** Flattens snow / moss to one value for scenes that are not part of the trail (battle room). -1 = use the ranges. */
uniform float fixed_snow = -1.0;
/** Trodden ground: brighter, smoother, less growth. */
uniform bool path = false;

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
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	// Toward the camera. (Testing facet.z alone flickers on a floor seen edge-on.)
	if (dot(facet, VERTEX) > 0.0) facet = -facet;
	NORMAL = facet;
	float up = (INV_VIEW_MATRIX * vec4(facet, 0.0)).y;

	vec2 p = floor((pos.xz + pos.y * vec2(.64,1.1))*10.)*.1;
	// Single pixels turn into flicker and streaks when far away or seen edge-on, so they fade out.
	float far = clamp(length(VERTEX) / 16., 0., 1.);
	float fleck = mix(grain(p), .5, far);
	float patches = drift(p*.25) * .52 + drift(p*.86)*.28 + drift(p*3.)*.13 + fleck*.07;
	float climb = clamp((snow_from - pos.z) / (snow_from - snow_to), 0., 1.);
	float growth = clamp((pos.z - moss_to) / (moss_from - moss_to), 0., 1.);
	if (fixed_snow >= 0.) { climb = fixed_snow; growth = 0.; }

	vec3 stone = mix(vec3(.205,.20,.215), vec3(.15,.20,.285), climb);
	bool steep = up < .62;
	if (steep) {
		float seam = fract(pos.y * .75 + patches * 1.9);
		stone *= .55 + .62 * step(.1,seam) + .32 * step(.84,seam);
	} else if (path) {
		stone = mix(stone, vec3(.31,.285,.26), .6 - climb*.3);
		// Broken flagstones and ruts.
		stone *= mix(.84 + .26 * step(.47, drift(p*1.1)), .97, far*.8);
	}

	// Moss and wet soil.
	float moss = floor(4.*smoothstep(.62,.3,patches + (path ? .1 : 0.) - growth*.55))*.25 * step(.02, growth);
	if (steep) moss *= .45;
	stone = mix(stone, mix(vec3(.08,.17,.095), vec3(.14,.26,.11), fleck), moss);

	// Snow: everywhere flat near the top, only on ledges lower down.
	float ledge = steep ? -.24 : .05;
	float height = clamp(pos.y * .018, 0., .2);
	float rime = floor(4.*smoothstep(.54,.82,patches + ledge + climb*.33 - .12 + height*(1.-growth)))*.25;
	if (path) rime *= .75;
	ALBEDO = mix(stone,vec3(.59,.74,.82),rime) * (.66 + floor(patches*6.)*.1 + fleck*.16);
	ROUGHNESS = .94;
}
