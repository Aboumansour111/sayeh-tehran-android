shader_type spatial;
// Building facades from the owner's Muse facade atlas (four 5-storey Tehran elevations).
// Ground floor, repeating upper floors and the cornice are mapped by height, so any building height works.

uniform sampler2D fac0 : source_color, filter_linear_mipmap, repeat_enable; // travertine
uniform sampler2D fac1 : source_color, filter_linear_mipmap, repeat_enable; // light brick
uniform sampler2D fac2 : source_color, filter_linear_mipmap, repeat_enable; // red brick
uniform sampler2D fac3 : source_color, filter_linear_mipmap, repeat_enable; // grey stone
uniform sampler2D tex_roof : source_color, filter_linear_mipmap, repeat_enable;

const float FAC_W = 15.9;   // metres covered by one facade image
const float GROUND = 3.8;   // ground floor height
const float FLOOR = 3.2;    // upper floor height
const float CORNICE = 1.65;

varying vec3 lpos;
varying vec3 lnorm;
varying float bld_h;
varying float seed;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lpos = VERTEX * sc;
	lnorm = NORMAL;
	bld_h = sc.y;
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float fg = lpos.y + bld_h * 0.5;
	bool roof = abs(lnorm.y) > 0.5;
	if (roof) {
		ALBEDO = texture(tex_roof, lpos.xz / 6.0).rgb * 0.6;
		ROUGHNESS = 0.9;
	} else {
		bool side_x = abs(lnorm.x) > 0.5;
		float along = side_x ? lpos.z : lpos.x;
		float u = fract(along / FAC_W + seed);
		float v;
		if (fg < GROUND) {
			v = 1.0 - 0.21 * (fg / GROUND);
		} else if (fg > bld_h - CORNICE) {
			v = 0.09 * clamp((bld_h - fg) / CORNICE, 0.0, 1.0);
		} else {
			float k = (fg - GROUND) / FLOOR;
			v = 0.79 - 0.175 * (mod(floor(k), 4.0) + fract(k));
		}
		vec2 uv = vec2(u, v);
		float kind = COLOR.a;
		vec3 c;
		if (kind < 0.25) { c = seed < 0.6 ? texture(fac0, uv).rgb : texture(fac1, uv).rgb; }
		else if (kind < 0.75) { c = seed < 0.5 ? texture(fac2, uv).rgb : texture(fac1, uv).rgb; }
		else { c = texture(fac3, uv).rgb; }
		c *= mix(vec3(1.0), COLOR.rgb, 0.2);
		float rough = 0.8;
		float spec = 0.4;
		// v9.5 A5: shop fronts on the ground floor of most buildings: 4.2 m bays with a pier between,
		// a coloured sign band over each, then a dark shop window or a rolled-down grey shutter.
		float shop_seed = fract(seed * 7.31 + 0.17);
		if (fg < GROUND && shop_seed < 0.75) {
			float bx = along / 4.2 + seed * 7.0;
			float bi = floor(bx);
			float fx = fract(bx);
			float h = fract(sin(bi * 91.7 + seed * 311.0) * 43758.5453);
			if (fx > 0.07 && fx < 0.93) {
				if (fg > 2.95 && fg < 3.6) {
					vec3 sc = h < 0.2 ? vec3(0.70, 0.12, 0.10) : (h < 0.4 ? vec3(0.10, 0.32, 0.62) : (h < 0.6 ? vec3(0.12, 0.45, 0.22) : (h < 0.8 ? vec3(0.85, 0.62, 0.10) : vec3(0.92, 0.90, 0.86))));
					float letters = step(0.45, fract(fx * 11.0 + h * 3.0)) * step(3.12, fg) * step(fg, 3.42) * step(0.2, fx) * step(fx, 0.8);
					c = mix(sc, vec3(1.0) - sc * 0.8, letters * 0.8);
					rough = 0.5;
				} else if (fg > 0.22 && fg < 2.85) {
					if (h < 0.22) {
						c = vec3(0.50, 0.51, 0.53) * (0.82 + 0.18 * step(0.5, fract(fg * 7.0)));
						rough = 0.6;
					} else {
						float frame = step(fx, 0.10) + step(0.90, fx) + step(fg, 0.32) + step(2.72, fg);
						c = frame > 0.0 ? vec3(0.16, 0.16, 0.17) : mix(vec3(0.07, 0.09, 0.11), vec3(0.42, 0.33, 0.20), 0.35 * h + 0.25 * smoothstep(0.3, 2.6, fg));
						rough = frame > 0.0 ? 0.5 : 0.12;
						spec = frame > 0.0 ? 0.4 : 0.7;
					}
				}
			}
		}
		c *= mix(0.7, 1.0, smoothstep(0.0, 2.0, fg)); // ground contact
		ALBEDO = c;
		ROUGHNESS = rough;
		SPECULAR = spec;
	}
	METALLIC = 0.0;
}
