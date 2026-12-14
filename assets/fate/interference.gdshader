shader_type canvas_item;
uniform bool loss = false;

float hash(float n) {
	return fract(sin(mod(n, 913.0) * 47.31) * 1327.51);
}

void fragment() {
	vec2 p = UV * vec2(1280.0,720.0);
	float tick = floor(TIME * (loss ? 15.0 : 9.0));
	float row = floor(p.y / 5.0) + tick * 167.0;
	float noise = hash(row);
	float edge = smoothstep(450.0,530.0,abs(p.x - 640.0));
	float shift = step(loss ? 0.63 : 0.85,noise) * (hash(row+12.0)-0.5);
	vec2 uv = UV + vec2(shift * (loss ? 0.085 : 0.054),0.0);
	vec3 rgb = texture(TEXTURE,clamp(uv,vec2(0.0),vec2(1.0))).rgb;
	float line = hash(floor(p.y) + tick*37.0);
	float grain = hash(row + floor(p.x/32.0)*3.0);
	float strength = loss ? 0.45 : 0.09;
	float bars = step(0.81,noise)*step(0.55,grain)*(0.35+0.65*line);
	rgb += vec3(bars * (strength+edge*0.43) + 0.022*line);
	rgb *= 1.0 - 0.16 * step(3.0,mod(p.y,4.0));
	COLOR = vec4(rgb,1.0);
}
