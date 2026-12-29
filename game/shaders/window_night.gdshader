shader_type spatial;
// Ночное небо за окном замка: градиент, звёзды, луна и лунная дымка.

uniform vec3 sky_top : source_color = vec3(0.02, 0.035, 0.09);
uniform vec3 sky_bottom : source_color = vec3(0.08, 0.13, 0.25);
uniform vec3 moon_color : source_color = vec3(0.92, 0.95, 1.0);
uniform vec4 moon_pos = vec4(0.30, 0.20, 0.085, 0.0); // x,y — центр в UV, z — радиус
uniform float emission_energy = 1.1;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = UV;
	float v = 1.0 - uv.y;
	vec3 col = mix(sky_bottom, sky_top, smoothstep(0.0, 1.0, v));

	// Звёзды: редкие светлые точки.
	vec2 cell = floor(uv * vec2(90.0, 60.0));
	float rnd = hash21(cell);
	vec2 f = fract(uv * vec2(90.0, 60.0)) - 0.5;
	float star = step(0.955, rnd) * smoothstep(0.32, 0.02, length(f));
	col += vec3(0.75, 0.82, 1.0) * star * 0.9;

	// Луна с мягким ореолом.
	vec2 muv = vec2(uv.x, v);
	float dm = distance(muv, moon_pos.xy);
	float disc = smoothstep(moon_pos.z, moon_pos.z * 0.82, dm);
	float halo = exp(-dm * 9.0) * 0.35;
	col = mix(col, moon_color, disc * 0.95);
	col += moon_color * halo;

	ALBEDO = vec3(0.0);
	EMISSION = col * emission_energy;
	ROUGHNESS = 1.0;
}
