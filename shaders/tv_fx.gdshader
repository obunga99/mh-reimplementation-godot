shader_type canvas_item;
render_mode unshaded;
// TV / camcorder post-processing: grain, scanlines, static, vignette,
// low-health desaturation, damage flash and fade-to-black.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float grain = 0.35;
uniform float scanlines = 0.22;
uniform float static_amount = 0.06;
uniform float master = 1.0;
uniform float low_health = 0.0;
uniform float damage_flash = 0.0;
uniform float fade_black = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float frame = floor(TIME * 24.0);
	// Horizontal tearing bands when static is active.
	float band = step(0.985, hash21(vec2(floor(uv.y * 90.0), frame)));
	uv.x += band * static_amount * 0.02 * (hash21(vec2(frame, uv.y)) - 0.5);
	vec3 col = texture(screen_texture, clamp(uv, vec2(0.0), vec2(1.0))).rgb;

	// Vignette (+ stronger when hurt).
	vec2 c = SCREEN_UV - 0.5;
	float edge = length(c * vec2(1.0, 0.86));
	float vig = 1.0 - smoothstep(0.34, 0.78, edge) * (0.42 + low_health * 0.45);
	col *= vig;

	// Low-health desaturation and slight darkening.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum) * vec3(1.02, 0.95, 0.95), low_health * 0.72);
	col *= mix(1.0, 0.74, low_health * 0.5);

	// Film grain.
	float n = hash21(floor(SCREEN_UV * vec2(640.0, 360.0)) + vec2(frame * 1.37, frame * 0.71));
	col += (n - 0.5) * grain * master * 0.34;

	// Scanlines.
	float line = 0.5 + 0.5 * sin(SCREEN_UV.y * 900.0);
	col *= 1.0 - scanlines * master * 0.5 * line;

	// Occasional static roll/bands.
	float roll = step(0.965, hash21(vec2(floor(SCREEN_UV.y * 22.0 - frame * 0.37), frame * 0.61)));
	float specks = step(0.992, hash21(floor(SCREEN_UV * vec2(800.0, 450.0)) + frame));
	col += (roll * 0.3 + specks) * static_amount * master * (0.55 + 0.45 * n);

	// Red edge wash on damage.
	col = mix(col, vec3(0.62, 0.05, 0.04), damage_flash * (0.1 + 0.42 * smoothstep(0.18, 0.72, edge)));

	// Fade to black (gore off execution, screen fades).
	col = mix(col, vec3(0.0), clamp(fade_black, 0.0, 1.0));

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
