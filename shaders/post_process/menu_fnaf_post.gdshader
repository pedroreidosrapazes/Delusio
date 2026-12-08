shader_type canvas_item;
render_mode unshaded;

// Pós-processamento comparável para o Menu Principal de Delusio (FNAF 1 x Survival Horror).
// Modos:
// 0 = DITHERING_LEVE (Bayer 4x4 nas sombras + grão fino + vinheta, texto nítido)
// 1 = CRT_ANALOGICO (scanlines, rolling static bar, curvatura sutil, aberração e cintilação)
// 2 = HIBRIDO (dithering leve + scanlines/rolling static sutis sem curvatura)
// 3 = DESLIGADO (imagem limpa para comparação A/B)

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform int modo_filtro : hint_range(0, 3) = 0;

// Dithering Bayer 4x4
uniform float intensidade_dither : hint_range(0.0, 1.0) = 0.28;
uniform float niveis_cor : hint_range(8.0, 64.0) = 36.0;

// CRT Analógico
uniform float intensidade_scanlines : hint_range(0.0, 0.5) = 0.12;
uniform float curvatura_crt : hint_range(0.0, 0.15) = 0.032;
uniform float aberracao_cromatica : hint_range(0.0, 0.015) = 0.0022;
uniform float barra_estatica_velocidade : hint_range(0.0, 2.0) = 0.22;
uniform float barra_estatica_forca : hint_range(0.0, 0.4) = 0.055;
uniform float cintilacao_tubo : hint_range(0.0, 0.1) = 0.015;

// Atmosfera base
uniform float intensidade_grao : hint_range(0.0, 0.15) = 0.030;
uniform float intensidade_vinheta : hint_range(0.0, 2.0) = 1.18;
uniform float suavidade_vinheta : hint_range(0.1, 1.0) = 0.56;

// Controles dinâmicos via script (espasmos FNAF 1, reset de inatividade e Mergulho nas Órbitas)
uniform float pico_glitch : hint_range(0.0, 1.0) = 0.0;
uniform float pico_estatica : hint_range(0.0, 1.0) = 0.0;
uniform float colapso_crt : hint_range(0.0, 1.0) = 0.0;

float obter_bayer4x4(ivec2 pos) {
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

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 aplicar_curvatura_crt(vec2 uv, float forca) {
	vec2 cc = uv * 2.0 - 1.0;
	vec2 offset = cc.yx * cc.yx * forca;
	cc = cc + cc * offset;
	return cc * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	bool fora_tela = false;
	vec3 cor_fora = vec3(0.0, 0.0, 0.0);

	// Colapso vertical CRT opcional no corte final
	if (colapso_crt > 0.001) {
		float escala_y = mix(1.0, 0.008, clamp(colapso_crt, 0.0, 1.0));
		uv.y = (uv.y - 0.5) / escala_y + 0.5;
		if (uv.y < 0.0 || uv.y > 1.0) {
			fora_tela = true;
		}
	}

	// Curvatura apenas no modo CRT_ANALOGICO
	if (!fora_tela && modo_filtro == 1 && curvatura_crt > 0.0001) {
		uv = aplicar_curvatura_crt(uv, curvatura_crt);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			fora_tela = true;
			cor_fora = vec3(0.012, 0.012, 0.016);
		}
	}

	if (fora_tela) {
		COLOR = vec4(cor_fora, 1.0);
	} else {
		// Rasgo horizontal de estática/glitch estilo FNAF 1
		if (pico_glitch > 0.001) {
			float faixa = floor(uv.y * 28.0);
			float ruido_faixa = hash12(vec2(faixa, floor(TIME * 45.0)));
			if (ruido_faixa > (0.62 - pico_glitch * 0.42)) {
				float desloc = (hash12(vec2(faixa + 7.0, floor(TIME * 60.0))) - 0.5) * 0.11 * pico_glitch;
				uv.x = clamp(uv.x + desloc, 0.0, 1.0);
			}
		}

		vec2 uv_centrada = uv - vec2(0.5);
		float dist = length(uv_centrada);
		vec2 dir = dist > 0.0001 ? normalize(uv_centrada) : vec2(0.0);

		// Aberração cromática (periférica no CRT/Híbrido ou amplificada por glitch)
		float base_aberr = 0.0;
		if (modo_filtro == 1) {
			base_aberr = aberracao_cromatica;
		} else if (modo_filtro == 2) {
			base_aberr = aberracao_cromatica * 0.55;
		}
		float mascara_borda = smoothstep(0.22, 0.85, dist);
		float desloc_aberr = base_aberr * mascara_borda + pico_glitch * 0.009;

		float r = texture(screen_texture, clamp(uv + dir * desloc_aberr, vec2(0.0), vec2(1.0))).r;
		float g = texture(screen_texture, uv).g;
		float b = texture(screen_texture, clamp(uv - dir * desloc_aberr, vec2(0.0), vec2(1.0))).b;
		vec3 cor = vec3(r, g, b);

		float lum_orig = dot(cor, vec3(0.299, 0.587, 0.114));

		// Dithering Bayer 4x4 (modos DITHERING_LEVE=0 e HIBRIDO=2), focado em sombras/meios-tons para manter texto nítido
		if (modo_filtro == 0 || modo_filtro == 2) {
			float bayer = obter_bayer4x4(ivec2(FRAGCOORD.xy)) - 0.5;
			float peso_sombra = 1.0 - smoothstep(0.45, 0.92, lum_orig);
			float forca_d = (modo_filtro == 0) ? intensidade_dither : (intensidade_dither * 0.78);
			float degraus = max(4.0, niveis_cor);
			vec3 cor_d = clamp(cor + vec3(bayer * (forca_d * peso_sombra / degraus) * 2.2), 0.0, 1.0);
			vec3 quant = floor(cor_d * degraus + 0.5) / degraus;
			cor = mix(cor, quant, 0.45 + 0.55 * peso_sombra);
		}

		// Scanlines, barra de interferência lenta e cintilação (CRT=1 e HIBRIDO=2)
		if (modo_filtro == 1 || modo_filtro == 2) {
			float fator_crt = (modo_filtro == 1) ? 1.0 : 0.55;
			float scan = sin(FRAGCOORD.y * 2.1) * 0.5 + 0.5;
			cor *= 1.0 - scan * intensidade_scanlines * fator_crt;

			// Rolling static bar estilo FNAF 1
			float pos_barra = fract(TIME * barra_estatica_velocidade);
			float dist_barra = abs(uv.y - pos_barra);
			dist_barra = min(dist_barra, 1.0 - dist_barra);
			float mascara_barra = smoothstep(0.09, 0.0, dist_barra);
			float ruido_barra = hash12(vec2(FRAGCOORD.x * 0.4, FRAGCOORD.y + TIME * 120.0));
			cor += vec3((ruido_barra - 0.35) * barra_estatica_forca * fator_crt * mascara_barra);

			if (modo_filtro == 1) {
				float flicker = 1.0 + sin(TIME * 37.0) * cintilacao_tubo * 0.5 + (hash12(vec2(floor(TIME * 24.0), 1.0)) - 0.5) * cintilacao_tubo;
				cor *= flicker;
			}
		}

		// Granulação analógica (todos os modos ativos, exceto DESLIGADO=3)
		if (modo_filtro != 3) {
			float grao = hash12(FRAGCOORD.xy + vec2(fract(TIME * 19.37) * 256.0, fract(TIME * 7.13) * 256.0));
			cor += (grao - 0.5) * intensidade_grao;
		}

		// Estática dinâmica de rádio/TV em espasmos e transições (funciona em todos os modos)
		if (pico_estatica > 0.001) {
			float estatica = hash12(FRAGCOORD.xy * 0.75 + vec2(TIME * 313.7, TIME * 197.3));
			float linha_est = hash12(vec2(floor(FRAGCOORD.y * 0.5), floor(TIME * 60.0)));
			float ru = mix(estatica, linha_est, 0.35);
			cor = mix(cor, vec3(ru * 0.85, ru * 0.82, ru * 0.84), clamp(pico_estatica * 0.58, 0.0, 0.85));
		}

		// Vinheta densa (exceto modo DESLIGADO=3)
		if (modo_filtro != 3) {
			float vinheta = smoothstep(0.92, 0.92 - suavidade_vinheta, dist * intensidade_vinheta);
			cor *= clamp(vinheta, 0.06, 1.0);
		}

		// Brilho branco breve no centro caso colapso_crt esteja quase em 1.0
		if (colapso_crt > 0.65) {
			float flash = smoothstep(0.65, 0.92, colapso_crt) * (1.0 - smoothstep(0.92, 1.0, colapso_crt));
			cor += vec3(flash * 0.85);
		}

		COLOR = vec4(clamp(cor, 0.0, 1.0), 1.0);
	}
}
