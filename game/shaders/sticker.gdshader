shader_type spatial;
render_mode unshaded, cull_disabled;
// Наклейка-полоса на пешке: картинка с прозрачностью, которую можно
// поворачивать в плоскости вокруг центра (uniform rot, радианы).
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float rot = 0.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float c = cos(rot);
	float s = sin(rot);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y) + vec2(0.5);
	if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) {
		discard;
	}
	vec4 col = texture(tex, q);
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
