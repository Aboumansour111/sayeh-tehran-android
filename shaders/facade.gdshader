shader_type spatial;
// Building facades: the instance colour is the plaster, windows are drawn in a grid by floor.

varying vec3 lpos;
varying vec3 lnorm;
varying float bld_h;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lpos = VERTEX * sc;
	lnorm = NORMAL;
	bld_h = sc.y;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	float from_ground = lpos.y + bld_h * 0.5;
	float along = abs(lnorm.x) > 0.5 ? lpos.z : lpos.x;
	float fy = fract(from_ground / 3.2);
	float fx = fract(along / 3.4);
	float win = step(0.30, fy) * step(fy, 0.78) * step(0.22, fx) * step(fx, 0.78);
	float shop = step(from_ground, 3.4) * step(0.12, fx) * step(fx, 0.88) * step(0.15, from_ground / 3.4);
	if (abs(lnorm.y) > 0.5) { win = 0.0; shop = 0.0; col *= 0.78; }
	if (from_ground < 3.4) { win = 0.0; }
	if (from_ground > bld_h - 1.2) { win = 0.0; }
	vec3 glass = vec3(0.035, 0.05, 0.07) + 0.03 * vec3(fract(sin(floor(along / 3.4) * 12.9898 + floor(from_ground / 3.2) * 78.233) * 43758.5453));
	vec3 c = mix(col, glass, win * 0.9);
	c = mix(c, vec3(0.07, 0.08, 0.09), shop * 0.8);
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.25, max(win, shop));
	METALLIC = 0.0;
}
