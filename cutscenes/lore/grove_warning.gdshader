shader_type canvas_item;
render_mode unshaded;

uniform sampler2D forest : source_color, filter_nearest, repeat_enable;
uniform sampler2D shadow : source_color, filter_nearest, repeat_disable;
uniform bool summit = false;
uniform float seconds;
uniform float aspect;
uniform float exposure;
uniform float rupture;
uniform vec3 figure;
uniform vec3 echo_pose;
uniform float echo_strength;

float noise(vec2 p) {
	return fract(sin(dot(p, vec2(37.1, 91.7))) * 4375.54);
}

// The eye cluster anchors the pose. Break up the square edges in coarse pixels.
vec4 apparition(vec2 uv, vec3 pose) {
	vec2 p = (uv - pose.xy) * vec2(1., 1. / aspect) / pose.z + vec2(.5, .224);
	if (summit) {
		p.y += .126;
	}
	if (min(p.x,p.y) <= 0. || max(p.x,p.y) >= 1.) {
		return vec4(0.);
	}
	vec4 body = texture(shadow, p);
	if (summit) {
		body.rgb *= vec3(.94,.85,1.);
		return body;
	}
	float ragged = noise(floor(p * 90.));
	float edge = min(p.x, 1. - p.x) - .045 * ragged;
	float top = p.y - .038 * ragged - .29 * (p.x - .5) * (p.x - .5);
	body.a *= smoothstep(.0, .135, edge) * smoothstep(.005, .12, top);
	body.a *= 1. - smoothstep(.31, .88, p.y + .24 * ragged);
	body.rgb *= vec3(1.15, 1.03, 1.02);
	return body;
}

void fragment() {
	float tick = floor(seconds * 12.);
	vec2 u = UV;
	float band = noise(vec2(floor(u.y * 44.), tick));
	u.x += step(.74, band) * (band - .86) * rupture * .55;
	vec2 woods = vec2(UV.x * aspect * 350. / 1024. + floor(seconds * 17.) / 1024., UV.y);
	if (summit) {
		float span = min(1., aspect * 350. / 1024.);
		woods.x = UV.x * span + (1. - span) * smoothstep(0., 24., seconds);
	}
	vec3 bg = texture(forest, woods).rgb;
	bg *= summit ? vec3(1.08,1.12,1.14) : vec3(.55,.64,.70);
	// Brief horizontal dropouts between held positions, then a clean final threat.
	float dropout = 0.;
	if (summit && seconds < 26.5) {
		float glitch = noise(vec2(tick, 13.));
		dropout = step(.86, glitch);
		u.x += dropout * (band - .5) * .15;
	}
	vec4 boss = apparition(u, figure);
	boss.a *= 1. - dropout * (.68 + .32 * step(.5, band));
	vec3 col = mix(bg, boss.rgb, boss.a);
	if (echo_strength > 0.) {
		vec4 ghost = apparition(u, echo_pose);
		vec4 fringe = apparition(u + vec2(.031, -.012), echo_pose);
		col += echo_strength * (ghost.a * ghost.rgb * vec3(1.,.24,.25)
			+ fringe.a * fringe.rgb * vec3(.15,.54,.76));
	}
	col += rupture * (boss.rgb * boss.a * .6 + vec3(.07,.005,.008));
	col *= 1. - .86 * smoothstep(.29,.75,length(UV - .5));
	col *= .95 + .05 * step(.5,fract(FRAGCOORD.y / 3.));
	COLOR = vec4(col * exposure, 1.);
}
