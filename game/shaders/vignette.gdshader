shader_type canvas_item;
// Мягкая тёмная виньетка по краям экрана для атмосферы 2D-сцены.

uniform vec4 tint : source_color = vec4(0.02, 0.016, 0.03, 1.0);
uniform float inner = 0.55;
uniform float outer = 1.15;
uniform float strength = 0.62;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	uv.x *= 1.1;
	float d = length(uv) * 1.6;
	float v = smoothstep(inner, outer, d);
	COLOR = vec4(tint.rgb, v * strength * tint.a);
}
