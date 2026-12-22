shader_type canvas_item;

// Projeta a carta girada em torno do eixo vertical: o lado que vem para a
// frente cresce. A conta é a inversa, por pixel, para a face não entortar na
// diagonal do retângulo. Recorta também os cantos.
uniform vec2 extent = vec2(100.0, 145.0);
uniform float turn = 0.0;
varying vec2 local;

void vertex() {
	// Folga para o lado que cresce além da carta parada.
	local = (UV - 0.5) * extent * 1.5;
	VERTEX = extent * 0.5 + local;
}

void fragment() {
	float reach = extent.x * 2.2;
	float x = local.x / (cos(turn) - local.x * sin(turn) / reach);
	vec2 p = vec2(x, local.y * (1.0 + x * sin(turn) / reach));
	float r = extent.x * 0.07;
	vec2 q = abs(p) - extent * 0.5 + r;
	float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	COLOR = texture(TEXTURE, clamp(p / extent + 0.5, 0.0, 1.0));
	COLOR.a *= 1.0 - smoothstep(-0.7, 0.7, edge);
}
