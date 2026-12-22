shader_type spatial;

// Madeira torneada. As 33 cavidades são calculadas no próprio tampo: o raio da
// câmera bate numa calota esférica, com a sombra que a borda projeta dentro.

uniform sampler2D wood : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 stain : source_color = vec3(1.0);
uniform float cell = 0.75;
uniform float hole = 0.30;
uniform float depth = 0.14;
uniform float top = 0.22;
uniform vec3 to_light = vec3(0.3, 0.9, 0.2);

varying vec3 local;
varying vec3 eye;
varying vec3 local_normal;

void vertex() {
	local = VERTEX;
	local_normal = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 grain = texture(wood, local.xz * 0.14 + vec2(0.5)).rgb;
	vec3 color = grain * stain * 1.25;
	float shine = 0.42;
	float polish = 0.45;

	vec2 g = round(local.xz / cell);
	vec2 a = abs(g);
	vec2 d = local.xz - g * cell;
	float r = length(d);
	bool on_cross = max(a.x, a.y) < 3.5 && min(a.x, a.y) < 1.5;
	if (on_cross && local.y > top - 0.004 && local_normal.y > 0.9) {
		float soft = fwidth(r);
		float inside = 1.0 - smoothstep(hole - soft, hole + soft, r);
		float lip = 1.0 - smoothstep(hole, hole + 0.035, r);
		vec3 n = normalize(vec3(d.x, 0.0, d.y) * lip * 1.6 + vec3(0.0, 1.0, 0.0));
		color *= 1.0 + 0.35 * lip;
		if (inside > 0.0) {
			float s = (hole * hole + depth * depth) / (2.0 * depth);
			vec3 center = vec3(0.0, s - depth, 0.0);
			vec3 ray = normalize(local - eye);
			vec3 o = vec3(d.x, 0.0, d.y) - center;
			float b = dot(o, ray);
			float t = -b + sqrt(max(0.0, b * b - dot(o, o) + s * s));
			vec3 hit = o + ray * t;
			vec3 bowl = -hit / s;
			vec3 p = hit + center;
			float down = clamp(-p.y / depth, 0.0, 1.0);
			// Luz mais rasante que a da sala: com ela a pino o furo rente parece um círculo pintado.
			vec2 leave = p.xz + to_light.xz * (-p.y / to_light.y) * 2.4;
			float lit = 1.0 - smoothstep(hole - 0.03, hole + 0.02, length(leave));
			vec3 carved = grain * stain * mix(0.80, 0.38, down) * mix(0.30, 1.7, lit);
			color = mix(color, carved, inside);
			n = normalize(mix(n, bowl, inside));
			// Fosca por dentro: um ponto de brilho no fundo faria o furo parecer uma bola escura.
			shine = mix(shine, 1.0, inside);
			polish = mix(polish, 0.0, inside);
		}
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	}
	// Canaleta: a normal sai da elipse do perfil, senão os degraus da malha aparecem.
	float across = (length(local.xz) - 3.02) / 0.29;
	if (abs(across) < 0.985 && local.y > top - 0.16) {
		vec2 out_dir = normalize(local.xz);
		float up = sqrt(1.0 - across * across);
		vec3 n = normalize(vec3(-out_dir.x * across / 0.29, up / 0.15, -out_dir.y * across / 0.29));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
		color *= mix(0.62, 1.0, abs(across));
	}
	ALBEDO = color;
	ROUGHNESS = shine;
	SPECULAR = polish;
}
