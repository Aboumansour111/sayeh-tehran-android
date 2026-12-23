shader_type canvas_item;
// Phase 10al: the minimap's baked tiles recoloured to the owner's reference (docs/design):
// dark navy ground, slate blocks, near-white streets, green parks.
void fragment() {
	vec3 c = COLOR.rgb;
	float l = dot(c, vec3(0.30, 0.59, 0.11));
	vec3 o = mix(vec3(0.07, 0.09, 0.13), vec3(0.15, 0.18, 0.24), smoothstep(0.08, 0.25, l));
	o = mix(o, vec3(0.86, 0.88, 0.92), smoothstep(0.38, 0.55, l));
	float green = step(c.r + 0.06, c.g) * step(c.b + 0.02, c.g);
	o = mix(o, vec3(0.17, 0.33, 0.20), green * 0.85);
	COLOR.rgb = o;
}
