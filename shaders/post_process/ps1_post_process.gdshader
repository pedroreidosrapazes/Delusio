shader_type canvas_item;
render_mode unshaded;

// Shader de pós-processamento retrô PS1 / PSX para Godot 4.x.
// Aplica pixelização configurável, dithering ordenado Bayer 4x4,
// quantização de cor (15-bit) e granulação + vinheta atmosférica.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

// Tamanho do bloco de pixel na tela (1.0 = resolução nativa da viewport; 2.0+ = reforça pixels)
uniform float pixel_size : hint_range(1.0, 8.0, 1.0) = 2.0;

// Dithering Bayer 4x4 e profundidade de cor (31.0 ~ 5 bits por canal = 15-bit PS1)
uniform float dither_strength : hint_range(0.0, 1.5, 0.05) = 0.75;
uniform float color_depth : hint_range(4.0, 64.0, 1.0) = 31.0;

// Atmosfera de terror noturno (granulação e vinheta)
uniform float grain_intensity : hint_range(0.0, 0.15, 0.005) = 0.03;
uniform float vignette_intensity : hint_range(0.0, 1.5, 0.05) = 0.45;
uniform float vignette_softness : hint_range(0.1, 1.0, 0.05) = 0.55;

// Matriz Bayer 4x4 normalizada em [0.0, 1.0)
float bayer4x4(ivec2 pos) {
	int x = pos.x & 3;
	int y = pos.y & 3;
	int idx = x + y * 4;
	const float matriz[16] = float[16](
		 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
		12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
		 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
		15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
	);
	return matriz[idx];
}

void fragment() {
	float px = max(1.0, floor(pixel_size));

	// 1. Downscaling / snap de UV para blocos de pixel sem interpolação
	vec2 res_tela = 1.0 / max(SCREEN_PIXEL_SIZE, vec2(0.00001));
	vec2 grade_virtual = max(vec2(1.0), floor(res_tela / px));
	vec2 uv_retro = (floor(SCREEN_UV * grade_virtual) + 0.5) / grade_virtual;
	uv_retro = clamp(uv_retro, vec2(0.0), vec2(1.0));

	vec3 cor = texture(screen_texture, uv_retro).rgb;

	// Coordenada alinhada ao pixel virtual para manter dithering e grão nítidos
	ivec2 coord_virtual = ivec2(floor(FRAGCOORD.xy / px));

	// 2. Dithering ordenado Bayer 4x4 + quantização de cor 15-bit PS1
	float bayer = bayer4x4(coord_virtual) - 0.5;
	float degraus = max(2.0, color_depth);
	vec3 cor_dither = clamp(cor + vec3(bayer * (dither_strength / degraus)), 0.0, 1.0);
	cor = floor(cor_dither * degraus + 0.5) / degraus;

	// 3. Granulação temporal discreta
	vec2 semente_uv = vec2(coord_virtual);
	float ruido = fract(sin(dot(semente_uv, vec2(12.9898, 78.233)) + fract(TIME * 21.37) * 97.13) * 43758.5453);
	cor += (ruido - 0.5) * grain_intensity;

	// 4. Vinheta suave nas bordas para terror noturno
	vec2 delta_centro = SCREEN_UV - vec2(0.5);
	float dist = length(delta_centro);
	float borda_ext = 0.88;
	float borda_int = max(0.05, borda_ext - vignette_softness);
	float vinheta = smoothstep(borda_ext, borda_int, dist * (0.75 + vignette_intensity * 0.55));
	cor *= mix(0.18, 1.0, clamp(vinheta, 0.0, 1.0));

	COLOR = vec4(clamp(cor, 0.0, 1.0), 1.0);
}
