shader_type canvas_item;

// Painel de pé sobre a mesa. Medidas na unidade do ConnectFourLayout. A luz é a
// do salão: vem do alto, um pouco da esquerda.
uniform vec4 area = vec4(-28.0, -34.0, 672.0, 614.0);
uniform float cell = 88.0;
uniform float hole = 35.0;
uniform vec2 grid = vec2(7.0, 6.0);
uniform bool front = true;

const vec3 LAMP = vec3(-0.295, -0.787, 0.541);
const vec3 LACQUER = vec3(0.095, 0.255, 0.600);
const vec3 BRASS = vec3(0.860, 0.620, 0.310);

float box(vec2 p, vec2 a, vec2 b, float r) {
	vec2 q = abs(p - (a + b) * 0.5) - (b - a) * 0.5 + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 9157.31);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// `p.x` corre no sentido do veio.
vec3 wood(vec2 p) {
	float broad = noise(vec2(p.x * 0.011, p.y * 0.23));
	float fine = noise(vec2(p.x * 0.045, p.y * 1.3));
	return mix(vec3(0.225, 0.085, 0.045), vec3(0.500, 0.235, 0.120), broad * 0.68 + fine * 0.32);
}

vec3 lit(vec3 base, vec3 n, float gloss) {
	n = normalize(n);
	float d = max(dot(n, LAMP), 0.0);
	float s = pow(max(reflect(-LAMP, n).z, 0.0), 18.0) * gloss;
	return base * (0.40 + 0.86 * d) + vec3(1.0, 0.92, 0.78) * s;
}

void over(inout vec4 below, vec3 c, float a) {
	float total = a + below.a * (1.0 - a);
	below.rgb = (c * a + below.rgb * below.a * (1.0 - a)) / max(total, 0.0001);
	below.a = total;
}

void fragment() {
	vec2 p = area.xy + UV * area.zw;
	float px = max(fwidth(p.x), 0.0001);
	vec2 extent = grid * cell;
	vec2 center = (floor(clamp(p / cell, vec2(0.0), grid - 0.001)) + 0.5) * cell;
	vec2 away = p - center;
	float d_hole = length(away) - hole;
	float d_face = box(p, vec2(-8.0, -12.0), extent + vec2(8.0, 6.0), 5.0);
	float d_slot = box(p, vec2(center.x - hole - 5.0, -24.0), vec2(center.x + hole + 5.0, -16.0), 4.0);
	// Os dois lados são espelhados; a luz, não.
	bool right = p.x > extent.x * 0.5;
	vec2 m = vec2(right ? extent.x - p.x : p.x, p.y);
	vec4 ink = vec4(0.0);

	// O alto do painel, visto de cima: some para trás com um pouco de perspectiva.
	float inset = (-12.0 - p.y) * 0.45;
	float d_top = max(max(-28.0 - p.y, p.y + 12.0), max(-8.0 + inset - p.x, p.x - extent.x - 8.0 + inset));
	vec3 top = lit(LACQUER, vec3(0.0, -0.95, 0.5), 0.10);

	if (!front) {
		float d_foot = box(p, vec2(-24.0, 556.0), vec2(extent.x + 24.0, 574.0), 8.0);
		float under = max(d_foot, 0.0);
		over(ink, vec3(0.0), 0.66 * exp(-under / 11.0) + 0.16 * exp(-under / 30.0));
		if (p.y < 0.0) {
			over(ink, vec3(0.0), clamp(0.5 - box(p, vec2(-6.0, -28.0), extent + vec2(6.0, 0.0), 2.0) / px, 0.0, 1.0));
		}
		over(ink, top, clamp(0.5 - d_top / px, 0.0, 1.0));
		over(ink, vec3(0.012, 0.022, 0.055), clamp(0.5 - d_slot / px, 0.0, 1.0));
		// A chapa de trás aparece deslocada para cima dentro de cada furo.
		float d_back = length(away - vec2(0.0, -7.0)) - hole + 1.0;
		float open = clamp(0.5 - d_back / px, 0.0, 1.0);
		vec3 inner = LACQUER * mix(0.22, 0.62, smoothstep(6.0, 36.0, away.y));
		over(ink, mix(inner, vec3(0.010, 0.012, 0.022), open),
			clamp(0.5 - d_face / px, 0.0, 1.0) * mix(1.0, 0.66, open));
		COLOR *= ink;
	} else {
		if (p.y > -20.0) {
			over(ink, top, clamp(0.5 - d_top / px, 0.0, 1.0) * clamp(0.5 + d_slot / px, 0.0, 1.0));
		}

		// Montantes: varas de madeira com ponteira de latão.
		float d_post = box(m, vec2(-26.0, -26.0), vec2(-6.0, 560.0), 4.0);
		float roll = (p.x - (right ? extent.x + 16.0 : -16.0)) / 10.0;
		over(ink, lit(wood(p.yx + vec2(0.0, right ? 91.0 : 0.0)), vec3(roll * 1.1, -0.25, 1.0), 0.30),
			clamp(0.5 - d_post / px, 0.0, 1.0));
		float d_cap = box(m, vec2(-28.0, -34.0), vec2(-4.0, -20.0), 5.0);
		over(ink, lit(BRASS, vec3(roll * 0.8, (p.y + 26.0) / 8.0, 1.0), 0.55), clamp(0.5 - d_cap / px, 0.0, 1.0));

		// A chapa: laca azul com o reflexo largo dos lustres.
		vec3 n = vec3(0.0, 0.0, 1.0);
		float edge = smoothstep(-5.0, 0.0, d_face);
		vec2 out_dir = vec2(p.x < 0.0 ? -1.0 : (p.x > extent.x ? 1.0 : 0.0), p.y < -7.0 ? -1.0 : (p.y > extent.y + 1.0 ? 1.0 : 0.0));
		n.xy += out_dir * edge * 1.3;
		// O chanfro do furo olha para dentro: claro embaixo, escuro em cima.
		float chamfer = smoothstep(5.0, 1.5, d_hole);
		n.xy -= normalize(away + 0.0001) * chamfer * 1.5;
		vec3 paint = LACQUER * mix(1.16, 0.84, (p.y + 12.0) / 546.0);
		paint = lit(paint, n, 0.34);
		paint += vec3(0.075, 0.085, 0.10) * exp(-dot((p - vec2(180.0, 40.0)) / vec2(300.0, 150.0), (p - vec2(180.0, 40.0)) / vec2(300.0, 150.0)));
		float inlay = clamp(0.5 - (abs(d_face + 7.5) - 0.9) / px, 0.0, 1.0);
		paint = mix(paint, lit(BRASS, vec3(0.0, -0.3, 1.0), 0.3), inlay * 0.85);
		float plate = clamp(0.5 - d_face / px, 0.0, 1.0);
		over(ink, paint, plate * clamp(0.5 + d_hole / px, 0.0, 1.0));

		// Dentro do furo: a espessura da chapa embaixo e a sombra dela em cima.
		float inside = plate * clamp(0.5 - d_hole / px, 0.0, 1.0);
		float d_lip = length(away - vec2(0.0, -4.0)) - hole;
		float lip = inside * clamp(0.5 + d_lip / px, 0.0, 1.0);
		float cast = length(away - vec2(3.0, 9.0)) - hole;
		float shade = 0.60 * smoothstep(-12.0, 8.0, cast) + 0.22 * smoothstep(-7.0, 0.0, d_hole);
		over(ink, vec3(0.0, 0.004, 0.02), inside * clamp(shade, 0.0, 0.85));
		over(ink, lit(LACQUER * 1.15, vec3(-away / hole, 0.5), 0.0), lip);

		// Travessa e pés, à frente da chapa.
		float d_rail = box(p, vec2(-26.0, 532.0), vec2(extent.x + 26.0, 566.0), 5.0);
		over(ink, vec3(0.0), plate * 0.45 * smoothstep(9.0, 0.0, d_rail));
		vec3 bar = lit(wood(p), vec3(0.0, (p.y - 545.0) / 21.0, 1.0), 0.26);
		over(ink, bar, clamp(0.5 - d_rail / px, 0.0, 1.0));
		float d_foot = box(m, vec2(-28.0, 546.0), vec2(56.0, 580.0), 9.0);
		over(ink, vec3(0.0), clamp(0.5 - d_rail / px, 0.0, 1.0) * 0.5 * smoothstep(8.0, 0.0, d_foot));
		vec3 toe = lit(wood(p * vec2(1.0, 0.8) + 37.0), vec3(0.0, (p.y - 560.0) / 17.0, 1.0), 0.34);
		float band = clamp(0.5 - (abs(m.x - 44.0) - 3.0) / px, 0.0, 1.0);
		toe = mix(toe, lit(BRASS, vec3(0.0, (p.y - 560.0) / 17.0, 1.0), 0.5), band);
		over(ink, toe, clamp(0.5 - d_foot / px, 0.0, 1.0));
		COLOR *= ink;
	}
}
