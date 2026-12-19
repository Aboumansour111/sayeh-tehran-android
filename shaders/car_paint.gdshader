shader_type spatial;
// v9.3 damaged car paint (Compatibility renderer: no decals). Scratches and bare metal show only round
// the last four hits (model-space centre + radius in `hits`), so they sit on the panel that was hit.
// From stage 3 the bonnet's front edge is lifted (`hood`: hinge z, front z, lowest y, lift in metres)
// and shakes a little with `hood_shake` (the car's speed), so it looks sprung and loose.
uniform vec4 paint : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform float metal = 0.35;
uniform float rough = 0.28;
uniform float wear = 0.0;
uniform sampler2D scratch_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 hits[4];
uniform vec4 hood = vec4(0.0, 0.0, 99.0, 0.0);
uniform float hood_half_w = 0.6;
uniform float hood_shake = 0.0;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	if (hood.w > 0.0 && VERTEX.y > hood.z && VERTEX.z < hood.x && abs(VERTEX.x) < hood_half_w) {
		float t = clamp((hood.x - VERTEX.z) / max(hood.x - hood.y, 0.01), 0.0, 1.0);
		VERTEX.y += hood.w * t * (1.0 + 0.35 * hood_shake * sin(TIME * 23.0));
	}
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 base = paint.rgb;
	if (use_tex) {
		base *= texture(base_tex, UV).rgb;
	}
	float m = 0.0;
	for (int i = 0; i < 4; i++) {
		if (hits[i].w > 0.0) {
			float d = distance(lp, hits[i].xyz);
			m = max(m, 1.0 - smoothstep(hits[i].w * 0.45, hits[i].w, d));
		}
	}
	vec3 an = abs(normalize(ln));
	an /= (an.x + an.y + an.z);
	float s = texture(scratch_tex, lp.zy * 1.6).r * an.x + texture(scratch_tex, lp.xz * 1.6).r * an.y + texture(scratch_tex, lp.xy * 1.6).r * an.z;
	float scr = clamp((1.0 - s) * 4.5 * m, 0.0, 1.0);
	vec3 col = base * (1.0 - 0.05 * wear) * (1.0 - 0.30 * m);
	ALBEDO = mix(col, vec3(0.58, 0.59, 0.61), scr);
	METALLIC = mix(metal, 0.75, scr);
	ROUGHNESS = mix(rough, 0.7, max(m * 0.6, scr));
}
