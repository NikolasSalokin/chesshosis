shader_type spatial;
// Процедурная каменная кладка замка: стены (XY) и пол (XZ).

uniform vec3 stone_dark : source_color = vec3(0.13, 0.13, 0.15);
uniform vec3 stone_mid : source_color = vec3(0.27, 0.26, 0.27);
uniform vec3 stone_light : source_color = vec3(0.42, 0.40, 0.39);
uniform vec3 mortar_color : source_color = vec3(0.035, 0.035, 0.045);
uniform int plane_mode = 0; // 0 — стена XY, 1 — пол XZ
uniform float block_w = 0.22;
uniform float block_h = 0.105;
uniform float mortar_w = 0.012;

varying vec3 wpos;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (plane_mode == 1) ? vec2(wpos.x, wpos.z) : vec2(wpos.x, wpos.y);

	float rowf = p.y / block_h;
	float row = floor(rowf);
	float fy = fract(rowf);
	float off = mod(row, 2.0) * 0.5;
	float colf = p.x / block_w + off;
	float col = floor(colf);
	float fx = fract(colf);

	float dx = min(fx, 1.0 - fx) * block_w;
	float dy = min(fy, 1.0 - fy) * block_h;
	float d = min(dx, dy);

	float tone = hash21(vec2(col, row) + vec2(2.3, 8.1));
	float n = fbm(p * 11.0 + vec2(tone * 9.0, row * 4.0));
	float n2 = fbm(p * 42.0);

	vec3 colr = mix(stone_dark, stone_mid, 0.35 + tone * 0.5);
	colr = mix(colr, stone_light, smoothstep(0.45, 0.85, n) * (0.35 + tone * 0.35));
	colr *= 0.85 + n2 * 0.3;

	// Раствор в швах и тёмная фаска у краёв блока.
	float m = smoothstep(mortar_w, mortar_w * 0.45, d);
	colr = mix(colr, mortar_color, m);
	float bevel = smoothstep(mortar_w * 3.0, mortar_w, d) * (1.0 - m);
	colr *= 1.0 - bevel * 0.35;

	ALBEDO = colr;
	ROUGHNESS = mix(0.95, 0.82, n);
	SPECULAR = 0.25;
}
