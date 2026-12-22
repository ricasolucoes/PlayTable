shader_type canvas_item;

// Ficha com relevo, vista de frente, sob a mesma luz do painel. Cada lado tem
// cor, número de encaixes e marca próprios: dá para jogar em tons de cinza.
uniform vec3 body : source_color = vec3(0.75, 0.13, 0.17);
uniform vec3 inlay : source_color = vec3(0.98, 0.93, 0.82);
uniform float inserts = 6.0;
uniform float insert_half = 0.17;
uniform bool star = true;

const vec3 LAMP = vec3(-0.295, -0.787, 0.541);
const float FULL = 1.04;

float star_edge(vec2 p) {
	const float R = 0.44;
	const vec2 K1 = vec2(0.809016994, -0.587785252);
	const vec2 K2 = vec2(-0.809016994, -0.587785252);
	p = vec2(abs(p.x), -p.y);
	p -= 2.0 * max(dot(K1, p), 0.0) * K1;
	p -= 2.0 * max(dot(K2, p), 0.0) * K2;
	p.x = abs(p.x);
	p.y -= R;
	vec2 side = 0.46 * vec2(0.587785252, 0.809016994) - vec2(0.0, 1.0);
	float along = clamp(dot(p, side) / dot(side, side), 0.0, R);
	return length(p - side * along) * sign(p.y * side.x - p.x * side.y);
}

float mark(vec2 p) {
	return star ? star_edge(p) : abs(length(p) - 0.31) - 0.075;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * FULL;
	float px = max(fwidth(p.x), 0.0001);
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);

	float turn = TAU / inserts;
	float angle = mod(atan(p.x, -p.y) + turn * 0.5, turn) - turn * 0.5;
	float d_insert = max(abs(r * sin(angle)) - insert_half, 0.74 - r);
	float d_mark = mark(p);
	float d_ring = abs(r - 0.655) - 0.022;
	float pale = clamp(0.5 - min(min(d_insert, d_mark), d_ring) / px, 0.0, 1.0);

	// Relevo: borda arredondada, aba alta, degrau para o miolo e marca saltada.
	float slope = -1.5 * smoothstep(0.90, 1.0, r);
	slope += 1.15 * smoothstep(0.045, 0.0, abs(r - 0.735));
	slope -= 0.55 * smoothstep(0.03, 0.0, abs(r - 0.61));
	vec3 n = vec3(-slope * dir, 1.0);
	vec2 e = vec2(0.012, 0.0);
	vec2 grad = vec2(mark(p + e.xy) - mark(p - e.xy), mark(p + e.yx) - mark(p - e.yx)) / (2.0 * e.x);
	n.xy += grad * 0.95 * smoothstep(0.05, 0.0, abs(d_mark));
	n = normalize(n);

	vec3 base = mix(body, inlay, pale);
	float d = max(dot(n, LAMP), 0.0);
	float s = pow(max(reflect(-LAMP, n).z, 0.0), 14.0);
	vec3 c = base * (0.46 + 0.98 * d) * (1.05 - 0.13 * p.y);
	c += vec3(1.0, 0.95, 0.85) * s * 0.40;
	COLOR *= vec4(c, clamp(0.5 - (r - 1.0) / px, 0.0, 1.0));
}
