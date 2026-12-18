shader_type spatial;
// Building facades: PBR texture picked by instance colour alpha, tinted by instance rgb,
// with a window grid by floor, ground-floor shops, a parapet band and ground contact darkening.

uniform sampler2D tex_stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_brick : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_stone : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_brick : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_plaster : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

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
	float from_ground = lpos.y + bld_h * 0.5;
	bool side_x = abs(lnorm.x) > 0.5;
	float along = side_x ? lpos.z : lpos.x;
	bool roof = abs(lnorm.y) > 0.5;
	vec2 uv = roof ? lpos.xz / 6.0 : vec2(along, -from_ground) / 3.0;
	float kind = COLOR.a;
	vec3 tex; vec3 nrm;
	if (kind < 0.25) { tex = texture(tex_stone, uv).rgb; nrm = texture(nor_stone, uv).rgb; }
	else if (kind < 0.75) { tex = texture(tex_brick, uv * 1.5).rgb; nrm = texture(nor_brick, uv * 1.5).rgb; }
	else { tex = texture(tex_plaster, uv).rgb; nrm = texture(nor_plaster, uv).rgb; }
	vec3 col = tex * COLOR.rgb;
	float fh = 3.2;
	float fw = 3.4 + seed * 0.8;
	float fy = fract(from_ground / fh);
	float fx = fract(along / fw + seed);
	float win = step(0.30, fy) * step(fy, 0.80) * step(0.24, fx) * step(fx, 0.76);
	float frame = step(0.26, fy) * step(fy, 0.84) * step(0.20, fx) * step(fx, 0.80) - win;
	float shop = step(from_ground, 3.6) * step(0.10, fx) * step(fx, 0.90) * step(0.25, from_ground);
	float parapet = step(bld_h - 0.9, from_ground);
	if (roof) { win = 0.0; shop = 0.0; frame = 0.0; col = tex * vec3(0.55); }
	if (from_ground < 3.8) { win = 0.0; frame = 0.0; }
	if (parapet > 0.5) { win = 0.0; frame = 0.0; col *= 0.8; }
	float cell = fract(sin(floor(along / fw + seed) * 12.9898 + floor(from_ground / fh) * 78.233) * 43758.5453);
	vec3 glass = mix(vec3(0.05, 0.07, 0.09), vec3(0.18, 0.24, 0.30), cell * 0.6);
	if (cell > 0.82) glass = vec3(0.30, 0.26, 0.20); // curtains
	vec3 c = mix(col, glass, win);
	c = mix(c, vec3(0.85, 0.84, 0.80), frame * 0.8);
	c = mix(c, vec3(0.06, 0.07, 0.08) + 0.15 * vec3(seed, 0.6, 0.3) * step(0.5, fract(along * 0.13)), shop * 0.9);
	if (!roof) c *= mix(0.55, 1.0, smoothstep(0.0, 2.5, from_ground)); // ground contact
	ALBEDO = c;
	if (win + shop < 0.5) { NORMAL_MAP = nrm; NORMAL_MAP_DEPTH = 0.8; }
	ROUGHNESS = mix(0.88, 0.12, max(win, shop));
	SPECULAR = mix(0.4, 0.8, win);
	METALLIC = 0.0;
}
