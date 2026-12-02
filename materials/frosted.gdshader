shader_type canvas_item;

// iOS "material" glass: whatever is behind is blurred (screen mipmaps) and washed with a tint.
// Only the opaque body of the shape is frosted; its soft shadow is drawn as is.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 6.0) = 3.5;
uniform vec4 tint : source_color = vec4(0.98, 0.98, 0.99, 0.62);

void fragment() {
	vec4 shape = COLOR;
	if (shape.a >= 0.3) {
		vec3 behind = textureLod(screen_tex, SCREEN_UV, blur).rgb;
		// A touch of extra saturation, like UIKit's vibrancy.
		float grey = dot(behind, vec3(0.299, 0.587, 0.114));
		behind = mix(vec3(grey), behind, 1.25);
		COLOR = vec4(mix(behind, tint.rgb, tint.a), 1.0);
	}
}
