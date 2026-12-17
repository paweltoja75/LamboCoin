// Długie pasy drogi (asfalt, trawa, linie, bariery) wyginane w zakręt:
// x += curve * z^2 (z = odległość od gracza). Gracz jest w z = 0, więc tam droga jest prosta.
shader_type spatial;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform float emission_energy = 0.0;
uniform float curve = 0.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += curve * w.z * w.z;
	UV = UV * uv_scale + uv_offset;
}

void fragment() {
	vec4 c = albedo * texture(tex, UV);
	ALBEDO = c.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = c.rgb * emission_energy;
}
