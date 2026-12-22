shader_type canvas_item;
render_mode unshaded;

// Mão esculpida por distância: punho fechado que abre com a palma para cima.
// Os dedos chegam prontos em `joints`, calculados uma vez por quadro no Hand.gd.
uniform float aspect = 1.0;
uniform float facing = 1.0;
uniform float open = 0.0;
uniform int sticks = 0;
uniform vec3 joints[16];
uniform vec3 thumb[3];
uniform vec3 skin : source_color = vec3(0.85, 0.64, 0.48);
uniform vec3 sleeve : source_color = vec3(0.12, 0.16, 0.28);

float segment(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	vec3 pa = p - a;
	vec3 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - mix(ra, rb, h);
}

float join(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float palm(vec3 p) {
	vec3 q = abs(p - vec3(0.0, 0.02, 0.0)) - vec3(0.30 + 0.05 * p.y, 0.34, 0.02);
	float d = length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.125;
	// Os dois montes da palma e o vale entre eles.
	d = join(d, segment(p, vec3(0.24, -0.26, 0.04), vec3(0.32, 0.02, 0.04), 0.15, 0.12), 0.10);
	d = join(d, segment(p, vec3(-0.27, -0.28, 0.02), vec3(-0.30, 0.10, 0.02), 0.13, 0.11), 0.10);
	return join(d, segment(p * vec3(1.0, 1.0, 1.25), vec3(0.0, -0.36, -0.02), vec3(0.0, -1.0, -0.03), 0.235, 0.215), 0.16);
}

float flesh(vec3 p) {
	float d = palm(p);
	float fingers = 9.0;
	for (int i = 0; i < 4; i++) {
		int j = i * 4;
		float r = i == 3 ? 0.088 : 0.102;
		float f = segment(p, joints[j], joints[j + 1], r * 1.08, r);
		f = join(f, segment(p, joints[j + 1], joints[j + 2], r, r * 0.94), 0.03);
		f = join(f, segment(p, joints[j + 2], joints[j + 3], r * 0.94, r * 0.84), 0.03);
		fingers = join(fingers, f, 0.018);
	}
	d = join(d, fingers, 0.06);
	float t = segment(p, thumb[0], thumb[1], 0.135, 0.112);
	t = join(t, segment(p, thumb[1], thumb[2], 0.112, 0.092), 0.03);
	return join(d, t, 0.07);
}

// x: distância, y: matéria (0 pele, 1 manga, 2 punho da camisa, 3 palito, 4 cabeça).
vec2 scene(vec3 p) {
	p.xy *= facing;
	vec2 hit = vec2(flesh(p), 0.0);
	vec3 arm = p * vec3(1.0, 1.0, 1.15);
	float coat = max(length(arm.xz) - 0.36, abs(p.y + 1.55) - 0.55) - 0.02;
	if (coat < hit.x) hit = vec2(coat, 1.0);
	float cuff = max(length(arm.xz) - 0.315, abs(p.y + 1.45) - 0.60) - 0.02;
	if (cuff < hit.x) hit = vec2(cuff, 2.0);
	float reach = smoothstep(0.35, 0.95, open);
	if (reach > 0.01) {
		for (int i = 0; i < sticks; i++) {
			float x = (float(i) - float(sticks - 1) * 0.5);
			vec3 a = vec3(x * 0.17 - 0.02, -0.42 * reach, 0.215);
			vec3 b = vec3(x * 0.25 + 0.02, 0.62 * reach, 0.235);
			float s = segment(p, a, b, 0.036, 0.036);
			if (s < hit.x) hit = vec2(s, 3.0);
			float head = segment(p, b, b + vec3(0.0, 0.05, 0.0), 0.058, 0.050);
			if (head < hit.x) hit = vec2(head, 4.0);
		}
	}
	return hit;
}

void fragment() {
	vec2 uv = (UV - 0.5) * vec2(aspect, -1.0) * 2.50;
	const float tilt = 1.02;
	vec3 toward = vec3(0.0, cos(tilt), -sin(tilt));
	vec3 up = vec3(0.0, sin(tilt), cos(tilt));
	vec3 at = vec3(0.0, facing * -0.02, 0.06) + vec3(uv.x, 0.0, 0.0) + up * uv.y;
	vec3 from = at - toward * 3.0;
	float t = 1.2;
	vec2 hit = vec2(1.0, 0.0);
	bool found = false;
	for (int i = 0; i < 56; i++) {
		hit = scene(from + toward * t);
		if (hit.x < 0.003) {
			found = true;
			break;
		}
		t += hit.x * 0.92;
		if (t > 5.4) break;
	}
	if (!found) {
		// Sombra no feltro, deslocada para longe da luz.
		vec3 ground = from + toward * ((from.z + 0.24) / -toward.z);
		float near = scene(ground + vec3(-0.07, 0.07, 0.10)).x;
		COLOR = vec4(0.0, 0.0, 0.0, 0.55 * (1.0 - smoothstep(-0.05, 0.34, near)));
	} else {
		vec3 p = from + toward * t;
		vec2 e = vec2(1.0, -1.0) * 0.004;
		vec3 n = normalize(e.xyy * scene(p + e.xyy).x + e.yyx * scene(p + e.yyx).x
			+ e.yxy * scene(p + e.yxy).x + e.xxx * scene(p + e.xxx).x);
		vec3 sun = normalize(vec3(-0.45, 0.35, 0.95));
		float lit = clamp(dot(n, sun) * 0.62 + 0.38, 0.0, 1.0);
		float hollow = clamp(scene(p + n * 0.09).x / 0.09, 0.0, 1.0);
		vec3 base = skin;
		float gloss = 0.10;
		if (hit.y > 3.5) { base = vec3(0.70, 0.13, 0.10); gloss = 0.25; }
		else if (hit.y > 2.5) { base = vec3(0.93, 0.76, 0.47); gloss = 0.12; }
		else if (hit.y > 1.5) { base = vec3(0.95, 0.92, 0.86); gloss = 0.02; }
		else if (hit.y > 0.5) { base = sleeve; gloss = 0.05; }
		vec3 shade = mix(base * base * 0.55, base, 0.35 + 0.65 * hollow);
		vec3 color = mix(shade * vec3(0.52, 0.40, 0.42), shade * vec3(1.10, 1.05, 0.98), lit);
		color += gloss * pow(max(dot(reflect(toward, n), sun), 0.0), 18.0);
		COLOR = vec4(color, 1.0);
	}
}
