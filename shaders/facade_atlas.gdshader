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
		c *= mix(0.7, 1.0, smoothstep(0.0, 2.0, fg)); // ground contact
		ALBEDO = c;
		ROUGHNESS = 0.8;
		SPECULAR = 0.4;
	}
	METALLIC = 0.0;
}
