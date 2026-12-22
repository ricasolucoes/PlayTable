shader_type canvas_item;

// A pintura tem três faixas: a sala com a borda distante, o tampo e o descanso
// de couro. Sala e couro mantêm a proporção; só o tampo estica com a tela.
uniform vec2 extent = vec2(720.0, 1060.0);
uniform float room_px = 200.0;
uniform float rail_px = 70.0;
uniform float view = 0.6;
uniform float room_top = 0.0;
uniform vec4 felt : source_color = vec4(0.0);
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 grain_tint : source_color = vec4(1.0);
uniform float grain_mix = 0.0;
uniform float grain_scale = 3.0;

const float RIM = 0.36;
const float RAIL = 0.90;
// Verde médio do feltro na pintura: a luz original vira multiplicador.
const float FELT_LEVEL = 0.36;

void fragment() {
	float y = UV.y * extent.y;
	float bottom = extent.y - rail_px;
	float v;
	if (y < room_px) {
		v = mix(room_top, RIM, y / max(room_px, 1.0));
	} else if (y < bottom) {
		v = mix(RIM, RAIL, (y - room_px) / max(bottom - room_px, 1.0));
	} else {
		v = mix(RAIL, 1.0, (y - bottom) / max(rail_px, 1.0));
	}
	vec4 paint = textureLod(TEXTURE, vec2(0.5 + (UV.x - 0.5) * view, v), 0.0);
	// O tampo é a única parte em que o verde domina, fora as palmeiras do alto.
	float cloth = smoothstep(0.015, 0.07, paint.g - max(paint.r, paint.b) * 1.02) * step(0.285, v);
	float light = paint.g / FELT_LEVEL;
	vec3 surface = mix(paint.rgb, felt.rgb * light, felt.a);
	if (grain_mix > 0.0) {
		float depth = 1.0 / mix(0.42, 1.0, clamp((v - 0.28) / 0.65, 0.0, 1.0));
		vec2 at = vec2((UV.x - 0.5) * extent.x / 720.0 * depth, depth * 2.6) * grain_scale;
		vec3 wood = texture(grain, at).rgb * grain_tint.rgb;
		// A luz quente da pintura continua no centro, sem estourar o veio.
		surface = mix(surface, min(wood * (0.30 + 0.85 * light), vec3(0.62, 0.48, 0.36)), grain_mix);
	}
	COLOR = vec4(mix(paint.rgb, surface, cloth), 1.0);
}
