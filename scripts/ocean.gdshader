shader_type spatial;
// Océan léger pour mobile : houle en vertex, normales procédurales, fresnel vers le ciel.
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.02, 0.22, 0.38);
uniform vec3 shallow : source_color = vec3(0.1, 0.62, 0.66);
uniform vec3 sky_tint : source_color = vec3(1.0, 0.62, 0.55);

varying vec3 wpos;

float wave(vec2 p, vec2 d, float f, float s) { return sin(dot(p, d) * f + TIME * s); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += 0.18 * wave(wpos.xz, vec2(0.8, 0.6), 0.12, 1.1) + 0.1 * wave(wpos.xz, vec2(-0.3, 0.95), 0.21, 1.7);
}

void fragment() {
	vec2 p = wpos.xz;
	float dx = cos(p.x * 0.9 + TIME * 1.3) * 0.5 + cos(p.x * 2.3 - p.y * 1.1 + TIME * 2.1) * 0.25;
	float dz = cos(p.y * 1.1 + TIME * 1.1) * 0.5 + cos(p.y * 2.7 + p.x * 0.7 + TIME * 1.9) * 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-dx * 0.12, 1.0, -dz * 0.12)), 0.0)).xyz);
	float shore = clamp((p.x - 205.0) / 40.0, 0.0, 1.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(mix(shallow, deep, shore), sky_tint * 0.6, fres * 0.6);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	METALLIC = 0.0;
}
