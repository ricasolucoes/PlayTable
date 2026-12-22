shader_type canvas_item;
render_mode blend_mix;

// Arredonda a capa sem recorte por camada: `clip_children` pede um desenho à
// parte para cada cartão, e a lista tem dezenas.

uniform vec2 extent = vec2(100.0);
// Cantos: alto esquerdo, alto direito, baixo direito, baixo esquerdo.
uniform vec4 corners = vec4(18.0);
uniform float zoom = 1.0;

varying vec2 spot;
varying vec4 tint;

void vertex() {
	spot = VERTEX;
	tint = COLOR;
}

void fragment() {
	COLOR = texture(TEXTURE, (UV - 0.5) / zoom + 0.5) * tint;
	vec2 p = spot - extent * 0.5;
	vec2 pair = p.x < 0.0 ? corners.xw : corners.yz;
	float r = min(p.y < 0.0 ? pair.x : pair.y, min(extent.x, extent.y) * 0.5);
	vec2 q = abs(p) - extent * 0.5 + r;
	float gap = min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
	COLOR.a *= clamp(0.5 - gap / max(fwidth(gap), 0.0001), 0.0, 1.0);
}
