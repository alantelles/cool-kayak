shader_type canvas_item;
// Chão pseudo-3D (estilo Mode 7): mar aberto e praias reais do mapa da Baía de Itacuruçá.
uniform vec2 cam_pos = vec2(0.0);
uniform float cam_heading = 0.0;
uniform float time = 0.0;
uniform vec2 world_size = vec2(68000.0, 46000.0);
uniform sampler2D land_map : filter_linear, repeat_disable;

const float HORIZON = 84.0;
const float CAM_H = 22.0;
const float FOCAL = 100.0;
const vec3 SKY_TOP = vec3(0.32, 0.62, 0.92);
const vec3 SKY_MID = vec3(0.58, 0.80, 0.95);
const vec3 SKY_LOW = vec3(0.84, 0.94, 0.96);
const vec3 SEA_DEEP = vec3(0.12, 0.40, 0.70);
const vec3 SEA_LIGHT = vec3(0.22, 0.58, 0.85);
const vec3 SEA_ROUGH = vec3(0.07, 0.24, 0.46);
const vec3 SHALLOW = vec3(0.35, 0.80, 0.80);
const vec3 FOAM = vec3(0.88, 0.96, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 px = floor(UV * vec2(256.0, 224.0));
	if (px.y < HORIZON) {
		float t = (HORIZON - px.y) / HORIZON;
		float dither = mod(px.x + px.y, 2.0) * 0.03;
		float qt = floor((t + dither) * 12.0) / 12.0;
		vec3 sky = qt < 0.45 ? mix(SKY_LOW, SKY_MID, qt / 0.45) : mix(SKY_MID, SKY_TOP, (qt - 0.45) / 0.55);
		float ang = px.x - 128.0 + cam_heading * 100.0;
		float sun_dx = mod(ang - 40.0 + 440.0, 880.0) - 440.0;
		float sun_d = length(vec2(sun_dx, px.y - 34.0));
		if (sun_d < 9.0) sky = vec3(1.0, 0.96, 0.78);
		else if (sun_d < 15.0) sky = mix(sky, vec3(1.0, 0.95, 0.82), 0.35);
		float cx = mod(px.x + cam_heading * 100.0 - time * 1.4, 384.0);
		float cy = px.y;
		float c1 = length(vec2((cx - 90.0) * 0.35, cy - 28.0));
		float c2 = length(vec2((cx - 108.0) * 0.4, cy - 31.0));
		float c3 = length(vec2((cx - 72.0) * 0.45, cy - 32.0));
		float c4 = length(vec2((cx - 250.0) * 0.32, cy - 46.0));
		float c5 = length(vec2((cx - 270.0) * 0.42, cy - 48.0));
		if (min(min(c1, c2), c3) < 8.5 && cy < 35.0) sky = mix(sky, vec3(0.97, 0.98, 1.0), 0.85);
		else if (min(c4, c5) < 7.0 && cy < 52.0) sky = mix(sky, vec3(0.95, 0.97, 1.0), 0.75);
		COLOR = vec4(sky, 1.0);
	} else {
		float s = (px.y - HORIZON + 0.5) / CAM_H;
		float d = FOCAL / s;
		float lat = (px.x - 128.0) / s;
		vec2 fwd = vec2(sin(cam_heading), -cos(cam_heading));
		vec2 right = vec2(cos(cam_heading), sin(cam_heading));
		vec2 w = cam_pos + fwd * d + right * lat;
		float wv = sin(w.x * 0.11 + time * 0.12) + sin(w.y * 0.09 - time * 0.10) + sin((w.x + w.y) * 0.06 + time * 0.07);
		wv = floor(wv * 2.0) / 5.0;
		vec3 col = mix(SEA_DEEP, SEA_LIGHT, smoothstep(-1.0, 1.0, wv));
		// Mar bravo perto dos limites externos do mapa
		float edge = min(min(w.x, world_size.x - w.x), min(w.y, world_size.y - w.y));
		if (edge < 450.0) {
			float rf = 1.0 - clamp(edge / 450.0, 0.0, 1.0);
			col = mix(col, SEA_ROUGH, rf * 0.85);
			if (edge < 120.0 && sin(w.x * 0.15 + w.y * 0.15 + time * 2.5) > 0.75) col = FOAM;
		}
		// Brilhos finos e arredondados na crista das ondas
		vec2 cell = floor(w * 0.22);
		float h = hash(cell);
		vec2 f = fract(w * 0.22) - 0.5;
		float glint = (f.x * f.x) / 0.12 + (f.y * f.y) / 0.008;
		if (d > 38.0 && h > 0.91 && glint < 1.0 && sin(time * 0.25 + h * 40.0) > -0.2) {
			col = mix(col, FOAM, 0.75 * smoothstep(38.0, 90.0, d));
		}
		// Praias, enseadas e ilhas reais vindas do mapa (bay_land.png)
		vec2 muv = clamp(w / world_size, vec2(0.0), vec2(1.0));
		float land = texture(land_map, muv).r;
		float ripple = 0.012 * sin(w.x * 0.015 + w.y * 0.015);
		float lv = land + ripple;
		if (lv > 0.50) {
			if (lv < 0.54) col = vec3(0.80, 0.70, 0.48);          // areia molhada
			else if (lv < 0.66) col = vec3(0.94, 0.85, 0.62);     // areia
			else col = mix(vec3(0.33, 0.60, 0.27), vec3(0.28, 0.52, 0.24), step(0.5, hash(floor(w * 0.08))));
		} else if (lv > 0.12) {
			float sh = smoothstep(0.12, 0.50, lv);
			col = mix(col, SHALLOW, sh);
			float wave_off = 0.012 * (0.5 + 0.5 * sin(time * 0.3));
			if (lv > 0.492 || abs(lv - (0.465 + wave_off)) < 0.005) {
				col = FOAM;
			}
		}
		// Névoa no horizonte
		col = mix(col, SKY_LOW, clamp((d - 300.0) / 1500.0, 0.0, 1.0));
		COLOR = vec4(col, 1.0);
	}
}
