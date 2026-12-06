shader_type canvas_item;

uniform vec4 clr : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform int type : hint_range(0, 2) = 2;
uniform float thickness = 1.0;
// Optional quad expansion + frame clamping for tight AtlasTexture sprite sheets.
// Leave expand_px at 0.0 for sprites that already have transparent padding.
uniform float expand_px = 0.0;
uniform vec2 frame_size = vec2(0.0);
uniform bool flip_h = false;
// Hit flash (Juice.flash): mixes the sprite pixels, not the outline, towards flash_color.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);

varying vec2 v_uv_min;
varying vec2 v_uv_max;
varying vec4 v_modulate;

const vec2[8] DIRECTIONS = {
	vec2(1.0, 0.0),
	vec2(0.0, 1.0),
	vec2(-1.0, 0.0),
	vec2(0.0, -1.0),
	vec2(1.0, 1.0),
	vec2(-1.0, 1.0),
	vec2(-1.0, -1.0),
	vec2(1.0, -1.0)
};

void vertex() {
	v_modulate = COLOR;
	if (expand_px > 0.0 && frame_size.x > 0.0 && frame_size.y > 0.0) {
		vec2 dir = sign(VERTEX);
		vec2 uv_dir = vec2(flip_h ? -dir.x : dir.x, dir.y);
		vec2 frame_uv = frame_size * TEXTURE_PIXEL_SIZE;
		v_uv_min = UV - max(uv_dir, vec2(0.0)) * frame_uv;
		v_uv_max = v_uv_min + frame_uv;
		VERTEX += dir * expand_px;
		UV += uv_dir * expand_px * TEXTURE_PIXEL_SIZE;
	} else {
		v_uv_min = vec2(0.0);
		v_uv_max = vec2(1.0);
	}
}

float gtz(float input) { return max(0, sign(input)); }
// returns 1 if input > 0, else 0

vec4 sample_frame(sampler2D tex, vec2 uv) {
	if (expand_px > 0.0) {
		if (uv.x < v_uv_min.x || uv.x > v_uv_max.x || uv.y < v_uv_min.y || uv.y > v_uv_max.y) {
			return vec4(0.0);
		}
	}
	return texture(tex, uv);
}

float check(sampler2D tex, vec2 from, vec2 size) {
	if (thickness <= 0.0) {
		return 0.0;
	}
	float result = 0.0;
	for (int i = 0; i < 4 * type; i++) {
		result += sample_frame(tex, from + DIRECTIONS[i] * size * thickness).a;
	}
	return gtz(result);
}

void fragment() {
	vec4 base = expand_px > 0.0 ? sample_frame(TEXTURE, UV) * v_modulate : COLOR;
	COLOR = mix( base, clr, check(TEXTURE, UV, TEXTURE_PIXEL_SIZE) * (1.0 - gtz(base.a)) );
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash * gtz(base.a));
}
