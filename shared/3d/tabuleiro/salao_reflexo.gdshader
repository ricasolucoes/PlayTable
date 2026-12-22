shader_type sky;

// O salão que o verniz das peças reflete: penumbra quente, arandelas em volta
// e o lustre no alto. Só entra no reflexo; o fundo da tela é a pintura.
void sky() {
	float up = EYEDIR.y;
	vec3 base = mix(vec3(0.05, 0.028, 0.02), vec3(0.11, 0.065, 0.045), smoothstep(-0.4, 0.5, up));
	float turn = atan(EYEDIR.x, EYEDIR.z);
	float lamp = pow(max(cos(turn * 4.0), 0.0), 10.0) * smoothstep(0.02, 0.12, up) * smoothstep(0.46, 0.30, up);
	vec2 ceiling = EYEDIR.xz / max(up, 0.05) - vec2(-0.45, 0.35);
	float chandelier = smoothstep(0.55, 0.30, max(abs(ceiling.x), abs(ceiling.y))) * step(0.0, up);
	COLOR = base + vec3(1.0, 0.62, 0.28) * lamp * 1.6 + vec3(1.0, 0.86, 0.66) * chandelier * 1.3;
}
