shader_type spatial;

// Bola de gude: vidro com fitas torcidas por dentro. As fitas são lidas ao
// longo do raio refratado, e por isso giram e mudam de forma quando ela rola.

uniform vec3 glass : source_color = vec3(0.03, 0.20, 0.50);
uniform vec3 ribbon : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 to_light = vec3(0.3, 0.9, 0.2);

varying vec3 ball;

void vertex() {
	ball = NORMAL;
}

float ribbons(vec3 p) {
	float turn = p.y * 2.6;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p.xz;
	float blade = 1.0 - smoothstep(0.02, 0.10, abs(q.x));
	float core = 1.0 - smoothstep(0.40, 0.62, length(p));
	return blade * core;
}

void fragment() {
	mat3 to_model = transpose(MODEL_NORMAL_MATRIX);
	vec3 n = normalize(ball);
	vec3 v = normalize(to_model * mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 ray = refract(-v, n, 1.0 / 1.45);
	float path = -2.0 * dot(n, ray);
	float seen = 0.0;
	for (int i = 1; i < 8; i++) {
		seen = max(seen, ribbons(n + ray * path * float(i) / 8.0) * (1.0 - float(i) * 0.07));
	}

	vec3 light = normalize((VIEW_MATRIX * vec4(to_light, 0.0)).xyz);
	float facing = max(dot(NORMAL, VIEW), 0.0);
	float rim = pow(1.0 - facing, 3.0);
	// A luz atravessa o vidro e se junta do lado oposto ao da lâmpada.
	float gather = pow(max(dot(normalize(NORMAL - VIEW * 0.55), -light), 0.0), 2.0);
	// Reflexo da luminária, com o tamanho de uma lâmpada de verdade.
	float lamp = smoothstep(0.90, 0.985, dot(reflect(-VIEW, NORMAL), light));
	vec3 body = mix(glass, ribbon, seen * 0.72);

	ALBEDO = body * mix(1.0, 0.45, rim);
	EMISSION = glass * gather * 2.4 + ribbon * rim * 0.10 + vec3(0.85, 0.80, 0.70) * lamp;
	ROUGHNESS = 0.07;
	SPECULAR = 0.75;
}
