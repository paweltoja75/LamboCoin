shader_type spatial;
// Lakier auta: kolor + udawane odbicie otoczenia (niebo / jasna linia horyzontu / ciemna ziemia)
// liczone z wektora odbicia. Tanie (bez sond odbić), działa w rendererze Compatibility.
uniform vec4 paint_color : source_color = vec4(0.3, 0.72, 0.08, 1.0);
uniform vec4 sky_color : source_color = vec4(0.45, 0.62, 0.92, 1.0);
uniform vec4 horizon_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 ground_color : source_color = vec4(0.05, 0.05, 0.06, 1.0);
uniform float reflect_strength = 1.0;
uniform float metal = 0.35;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r = reflect(-v, n);
	float y = r.y;
	vec3 env = mix(ground_color.rgb, horizon_color.rgb * 0.7, smoothstep(-0.3, 0.0, y));
	env = mix(env, sky_color.rgb, smoothstep(0.03, 0.4, y));
	// ostra, jasna linia horyzontu - typowy "błysk" na boku lakieru
	env += horizon_color.rgb * 0.55 * (1.0 - smoothstep(0.0, 0.06, abs(y - 0.015)));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float k = mix(0.3, 1.0, fres) * reflect_strength;
	ALBEDO = paint_color.rgb * (1.0 - 0.6 * k);
	METALLIC = metal;
	ROUGHNESS = 0.32;
	SPECULAR = 0.7;
	EMISSION = env * k;
}
