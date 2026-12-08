shader_type canvas_item;

// Shader escultórico leve para o título "DELUSIO" (Label).
// Aplica degradê vertical (osso claro no topo -> cinza-quente com subtom carmesim na base)
// usando a coordenada local Y do vértice (evitando distorção pelo atlas da fonte)
// e modulação sutil sincronizada com a lâmpada 3D.

uniform vec3 cor_topo : source_color = vec3(0.95, 0.94, 0.90);
uniform vec3 cor_base : source_color = vec3(0.68, 0.56, 0.54);
uniform float altura_texto : hint_range(16.0, 256.0) = 112.0;
uniform float intensidade_luz : hint_range(0.5, 1.3) = 1.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float t = clamp(v_local_y / max(altura_texto, 1.0), 0.0, 1.0);
	vec3 gradiente = mix(cor_topo, cor_base, smoothstep(0.12, 0.92, t));
	COLOR.rgb *= gradiente * intensidade_luz;
}
