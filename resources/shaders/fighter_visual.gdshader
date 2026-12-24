shader_type canvas_item;
// Шейдер визуальных эффектов бойца (Office Kombat — KOF 2002 UM стиль):
// 1. Palette Swap / Mirror Tint (для зеркальных матчей P1 vs P2 с сохранением тона кожи).
// 2. Hit Flash (белая вспышка при попадании, голубая при блоке, красно-золотая на фаталити).
// 3. Tint & Darken (оттенок блока, оглушения Dizzy и затемнение поверженного Dead).
// 4. Progressive Battle Wear (нарастающие пиксельные потертости и пыль при падении HP).

uniform bool use_mirror_tint = false;
uniform vec3 mirror_shift_color : source_color = vec3(0.35, 0.72, 1.0);

uniform bool use_palette_swap = false;
uniform vec3 swap_src_1 : source_color = vec3(0.0, 0.0, 0.0);
uniform vec3 swap_dst_1 : source_color = vec3(0.0, 0.0, 0.0);
uniform vec3 swap_src_2 : source_color = vec3(0.0, 0.0, 0.0);
uniform vec3 swap_dst_2 : source_color = vec3(0.0, 0.0, 0.0);
uniform float swap_tolerance : hint_range(0.0, 0.5) = 0.08;

uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;
uniform float darken_amount : hint_range(0.0, 0.85) = 0.0;

uniform float wear_amount : hint_range(0.0, 1.0) = 0.0;

float pixel_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.01) {
		discard;
	}

	vec3 col = tex.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));

	// 1a. Точный Palette Swap (если заданы 2 ключевых цвета в FighterData).
	if (use_palette_swap) {
		if (distance(col, swap_src_1) <= swap_tolerance) {
			col = swap_dst_1;
		} else if (distance(col, swap_src_2) <= swap_tolerance) {
			col = swap_dst_2;
		}
	}

	// 1b. Мягкая перекраска для зеркальных матчей (сохраняем контур и теплые тона кожи!).
	if (use_mirror_tint && luma > 0.12 && luma < 0.88) {
		bool is_skin = (col.r > col.g && col.g > col.b && (col.r - col.b) > 0.14 && col.r > 0.45);
		if (!is_skin) {
			vec3 tinted = vec3(luma) * mirror_shift_color * 1.45;
			col = mix(col, tinted, 0.42);
		}
	}

	// 2. Легкие нарастающие потертости/пыль при потере HP (только по светлым/средним пикселям).
	if (wear_amount > 0.18 && luma > 0.14) {
		vec2 cell = floor(UV * vec2(220.0, 220.0));
		float h = pixel_hash(cell);
		float h2 = pixel_hash(floor(cell * vec2(0.5, 1.0)));
		float threshold = 1.0 - (wear_amount - 0.18) * 0.16;
		if (h > threshold && h2 > 0.65) {
			// Пыльная царапина/потертость (светлее на темном, темнее на светлом).
			col = mix(col, vec3(0.42, 0.36, 0.32), 0.45);
		}
	}

	// 3. Оттенок состояния (блок / Dizzy) и затемнение (Dead).
	col = mix(col, tint_color.rgb, tint_amount);
	col *= (1.0 - darken_amount);

	// 4. Вспышка при попадании (Hit Flash) — поверх всего.
	col = mix(col, flash_color.rgb, flash_amount);

	COLOR = vec4(col, tex.a * COLOR.a);
}
