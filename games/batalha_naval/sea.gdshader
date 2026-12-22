shader_type spatial;
render_mode unshaded, cull_back;

uniform vec2 origin;
uniform float pitch = 0.56;
uniform vec2 target = vec2(-1.);
uniform vec2 last = vec2(-1.);
uniform bool blocked;
uniform bool allied;
uniform bool motion;
uniform float scan = -1.;

varying flat vec2 cell;
varying vec2 surface;

void vertex() {
	cell = floor((MODEL_MATRIX[3].xz - origin) / pitch + 5.0);
	surface = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - origin) / pitch;
}

void fragment() {
	vec2 p = surface;
	vec2 size = max(fwidth(p), vec2(0.002));
	vec2 d = abs(fract(p) - 0.5);
	vec2 edge = (0.5 - d) / size;
	float stroke = 1.0 - smoothstep(0.0, 1.05, min(edge.x, edge.y));
	float t = motion ? TIME * 0.55 : 0.0;

	// Ondulação contínua entre casas e linhas de profundidade de uma carta náutica.
	float depth = sin(p.x * 0.87 + sin(p.y * 1.1)) + cos(p.y * 0.74 - p.x * 0.58);
	float contours = 1.0 - smoothstep(0.0, 0.055, abs(fract(depth * 1.65) - 0.5));
	float wave = sin(8.5 * p.y + 2.8 * sin(p.x * 1.7 + p.y + t) + t);
	float swell = 0.48 + depth * 0.135 + wave * 0.022 + contours * 0.072;
	vec3 shallow = allied ? vec3(0.014, 0.222, 0.238) : vec3(0.013, 0.155, 0.265);
	vec3 sea = mix(vec3(0.003, 0.038, 0.099), shallow, swell);
	sea *= 1.0 - 0.11 * mod(cell.x + cell.y, 2.0);
	sea = mix(sea, vec3(0.19, 0.53, 0.63), stroke * 0.50);
	if (scan >= 0.) {
		float front = scan - length(p - vec2(0., 5.));
		sea += vec3(0.08, 0.35, 0.38) * smoothstep(-0.06, 0.0, front) * (1.0 - smoothstep(0.0, 1.35, front));
	}
	// Cruzetas finas nos encontros da grade.
	if (max(edge.x, edge.y) < 3.4) {
		sea += vec3(0.12, 0.22, 0.22) * stroke;
	}

	// A borda do tanque faz sombra na água, mais larga do lado da luz.
	float shade = min(smoothstep(-0.05, 0.42, p.y + 5.0), smoothstep(-0.05, 0.34, p.x + 5.0));
	shade = min(shade, smoothstep(-0.05, 0.16, 5.0 - max(p.x, p.y)));
	sea *= mix(0.42, 1.0, shade);

	vec2 delta = abs(target - cell);
	bool aiming = target.x >= 0.;
	vec3 ink = blocked ? vec3(1.0, 0.18, 0.08) : vec3(1.0, 0.67, 0.15);
	if (aiming && min(delta.x, delta.y) < 0.5) {
		sea += vec3(0.028, 0.075, 0.075);
	}
	bool focus = aiming && max(delta.x, delta.y) < 0.5;
	if (focus || cell == last) {
		float corners = 1.0 - smoothstep(1.5, 3.2, min(edge.x, edge.y));
		corners *= smoothstep(0.18, 0.24, min(d.x, d.y));
		sea = mix(sea, focus ? ink : vec3(0.39, 0.95, 1.0), corners);
		if (focus) {
			float ring = abs(length(d) - 0.29) / size.x;
			sea = mix(sea, ink, 1.0 - smoothstep(0.5, 1.9, ring));
		}
	}
	ALBEDO = sea;
}
