shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float phase;
uniform float surge = 0.0;

void fragment() {
	// Esteira curta junto ao costado, com arcos que se afastam após o impacto.
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME * 2.15 + phase;
	float bow = smoothstep(0.13, 0.88, p.x);
	float beam = 0.47 * (1.0 - 0.80 * bow) * (1.0 - 0.32 * smoothstep(0.56, 0.90, -p.x));
	float ripple = sin(21.0 * p.x + t + 2.4 * p.y) + 0.5 * sin(34.0 * p.x - t);
	float edge = abs(p.y) - beam - 0.024 * ripple;
	float aa = max(fwidth(edge), 0.018);
	float line = 1.0 - smoothstep(0.015, 0.045 + aa, abs(edge));
	float broken = smoothstep(-0.25, 0.82, sin(15.0 * p.x + t * 0.8 + 3.0 * p.y) + ripple * 0.46);
	float arc = 1.0 - smoothstep(0.02, 0.09 + aa, abs(edge - 0.4 * (1.0 - surge)));
	float fade = 1.0 - smoothstep(0.75, 0.95, abs(p.x));
	ALBEDO = vec3(0.48, 0.9, 1.0);
	ALPHA = fade * (line * (0.05 + 0.37 * broken) + surge * 0.44 * arc * (0.5 + 0.5 * broken));
}
