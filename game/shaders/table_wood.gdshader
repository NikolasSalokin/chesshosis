shader_type spatial;
// Процедурная древесина столешницы 2D-сцены: доски, волокна, швы, стыки.
// Верхняя грань — доски вдоль X по мировым X/Z; торцы/боковины — по X/Y.

uniform vec3 wood_dark : source_color = vec3(0.16, 0.08, 0.04);
uniform vec3 wood_mid : source_color = vec3(0.30, 0.16, 0.08);
uniform vec3 wood_light : source_color = vec3(0.47, 0.28, 0.14);
uniform float plank_width = 0.075;
uniform float joint_width = 0.004;
uniform float grain_scale = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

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
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(normalize(wnrm));
	// Верхняя грань: доски поперёк Z (вдоль X). Боковина: то же по X/Y.
	vec2 p = (an.y > 0.7) ? vec2(wpos.x, wpos.z) : vec2(wpos.x, wpos.y * 1.6);

	float rowf = p.y / plank_width + 0.5;
	float row = floor(rowf);
	float fy = fract(rowf);
	float gap = min(fy, 1.0 - fy) * plank_width;

	float tone = hash21(vec2(row, 4.3));
	// Торцевой стык у каждой доски, со своим сдвигом по X.
	float joint_x = (hash21(vec2(row, 9.7)) - 0.5) * 0.9;
	float jx = abs(fract((p.x - joint_x) / 0.9 + 0.5) - 0.5) * 0.9;

	// Волокна, вытянутые вдоль X, с лёгкой волной.
	float warp = fbm(vec2(p.x * 2.5 + tone * 7.0, p.y * 10.0 + row * 3.1));
	float g1 = fbm(vec2(p.x * 4.0 * grain_scale + row * 13.0, p.y * 46.0 + warp * 5.0));
	float g2 = fbm(vec2(p.x * 11.0 * grain_scale + row * 29.0, p.y * 120.0 + warp * 9.0));
	float streaks = smoothstep(0.34, 0.74, g1 * 0.7 + g2 * 0.3);

	vec3 col = mix(wood_dark, wood_mid, 0.3 + tone * 0.45);
	col = mix(col, wood_light, streaks * (0.35 + tone * 0.35));
	// Редкие тёмные прожилки.
	float dark = smoothstep(0.62, 0.9, g2);
	col *= 1.0 - dark * 0.35;

	// Швы между досками и торцевой стык.
	float seam = smoothstep(joint_width * 1.6, joint_width * 0.4, gap);
	seam = max(seam, smoothstep(joint_width * 1.6, joint_width * 0.4, jx));
	col *= 1.0 - seam * 0.65;

	ALBEDO = col;
	ROUGHNESS = mix(0.72, 0.42, streaks);
	SPECULAR = 0.35;
	NORMAL_MAP_DEPTH = 1.0;
}
