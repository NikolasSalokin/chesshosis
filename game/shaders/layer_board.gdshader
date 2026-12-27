shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// Полупрозрачная шахматная плита одного слоя 8x8 (для 3D-режима).
// Активный слой показывает сетку и лёгкую заливку клеток; неактивные слои —
// только тонкая внешняя рамка, чтобы стопка слоёв не затягивала сцену «туманом».
uniform vec3 light_color : source_color = vec3(0.72, 0.78, 0.95);
uniform vec3 dark_color : source_color = vec3(0.16, 0.19, 0.38);
uniform vec3 line_color : source_color = vec3(0.55, 0.63, 0.95);
uniform float parity_offset = 0.0;
uniform float alpha = 0.10;       // оставлено для совместимости
uniform float fill_alpha = 0.10;
uniform float grid_alpha = 0.75;
uniform float border_alpha = 0.95;
uniform float border_width = 0.03;

void fragment() {
	vec2 g = UV * 8.0;
	vec2 cell = floor(g);
	float parity = mod(cell.x + cell.y + parity_offset, 2.0);
	vec3 col = mix(light_color, dark_color, parity);
	vec2 f = fract(g);
	float grid = 0.0;
	grid += step(f.x, 0.045) + step(0.955, f.x);
	grid += step(f.y, 0.045) + step(0.955, f.y);
	grid = clamp(grid, 0.0, 1.0);
	float border = 0.0;
	border += step(UV.x, border_width) + step(1.0 - border_width, UV.x);
	border += step(UV.y, border_width) + step(1.0 - border_width, UV.y);
	border = clamp(border, 0.0, 1.0);

	float fill = fill_alpha;
	float lines = grid * grid_alpha;
	float edge = border * border_alpha;
	float a = clamp(max(max(fill, lines), edge), 0.0, 1.0);
	if (a < 0.002) {
		discard;
	}
	vec3 line_col = mix(col, line_color, max(grid, border) * 0.85);
	col = mix(col, line_col, clamp((lines + edge) / max(a, 0.001), 0.0, 1.0));
	ALBEDO = col;
	ALPHA = a;
}
