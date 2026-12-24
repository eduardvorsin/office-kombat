shader_type canvas_item;
// «Неоновое золото» для крупных аркадных надписей (ROUND 1, FIGHT!, таймер, заголовки меню) — Шаг 9.1.
//
// Как это работает: Label рисует буквы прямоугольниками-квадами в СВОИХ локальных координатах.
// В vertex() мы запоминаем локальный Y вершины и через varying передаем его во fragment(),
// где по нему считаем вертикальный градиент top -> mid -> bottom (как linear-gradient в CSS).
//
// Label рисует обводку (font_outline_color, темная) и заливку (font_color = белый) отдельными проходами.
// Красим только светлые пиксели заливки — обводка остается черной и держит контраст над ареной.

uniform vec4 top_color : source_color = vec4(1.0, 0.965, 0.76, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.8, 0.2, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.91, 0.4, 0.1, 1.0);
// Локальные Y-координаты (px) верхней и нижней кромки заглавных букв — их считает ArcadeStyle.sync_text_gradient().
uniform float gradient_top = 0.0;
uniform float gradient_bottom = 32.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float t = clamp((v_local_y - gradient_top) / max(gradient_bottom - gradient_top, 1.0), 0.0, 1.0);
	vec3 grad = t < 0.5
		? mix(top_color.rgb, mid_color.rgb, t * 2.0)
		: mix(mid_color.rgb, bottom_color.rgb, (t - 0.5) * 2.0);
	// Тонкая светлая «блик-линия» чуть выше середины — фирменный металлический отлив аркадных шрифтов.
	grad = mix(grad, vec3(1.0), smoothstep(0.06, 0.0, abs(t - 0.42)) * 0.35);
	float is_fill = step(0.6, dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)));
	COLOR.rgb = mix(COLOR.rgb, grad, is_fill);
}
