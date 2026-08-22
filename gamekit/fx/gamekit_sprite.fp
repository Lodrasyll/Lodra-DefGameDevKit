#version 140

in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D texture_sampler;
uniform fs_uniforms
{
	mediump vec4 tint;
	mediump vec4 fx_amounts;
	mediump vec4 fx_settings;
	mediump vec4 fx_outline_color;
	mediump vec4 fx_dissolve_color;
	mediump vec4 fx_flash_color;
	mediump vec4 fx_texel_step;
};

mediump float random_value(mediump vec2 point)
{
	return fract(sin(dot(point, vec2(12.9898, 78.233))) * 43758.5453);
}

mediump float neighbor_alpha(mediump vec2 uv, mediump vec2 step_size)
{
	mediump float alpha_value = texture(texture_sampler, uv + vec2(step_size.x, 0.0)).a;
	alpha_value = max(alpha_value, texture(texture_sampler, uv - vec2(step_size.x, 0.0)).a);
	alpha_value = max(alpha_value, texture(texture_sampler, uv + vec2(0.0, step_size.y)).a);
	alpha_value = max(alpha_value, texture(texture_sampler, uv - vec2(0.0, step_size.y)).a);
	return alpha_value;
}

void main()
{
	mediump vec4 source = texture(texture_sampler, var_texcoord0);
	mediump float source_alpha = source.a;
	mediump vec3 straight_color = source.rgb / max(source_alpha, 0.0001);

	mediump float luminance = dot(straight_color, vec3(0.299, 0.587, 0.114));
	straight_color = mix(straight_color, vec3(luminance), clamp(fx_amounts.x, 0.0, 1.0));

	mediump float palette_levels = max(fx_settings.x, 2.0);
	mediump vec3 palette_color = floor(straight_color * (palette_levels - 1.0) + 0.5) / (palette_levels - 1.0);
	straight_color = mix(straight_color, palette_color, clamp(fx_amounts.y, 0.0, 1.0));

	mediump float outline_alpha = 0.0;
	if (fx_amounts.z > 0.0001 && fx_settings.y > 0.0)
	{
		mediump vec2 outline_step = fx_texel_step.xy * fx_settings.y;
		mediump float nearby_alpha = neighbor_alpha(var_texcoord0, outline_step);
		outline_alpha = max(nearby_alpha - source_alpha, 0.0)
			* clamp(fx_amounts.z, 0.0, 1.0)
			* fx_outline_color.a;
	}
	mediump float composed_alpha = max(source_alpha, outline_alpha);
	mediump vec3 composed_rgb = straight_color * source_alpha
		+ fx_outline_color.rgb * outline_alpha;

	mediump float flash_amount = clamp(fx_flash_color.a, 0.0, 1.0);
	composed_rgb = mix(composed_rgb, fx_flash_color.rgb * composed_alpha, flash_amount);

	mediump float dissolve_amount = clamp(fx_amounts.w, 0.0, 1.0);
	mediump float dissolve_softness = max(fx_settings.z, 0.0001);
	mediump float noise_scale = max(fx_settings.w, 1.0);
	mediump float noise_value = random_value(floor(var_texcoord0 * noise_scale * 128.0));
	mediump float dissolve_threshold = mix(-dissolve_softness, 1.0 + dissolve_softness, dissolve_amount);
	mediump float visibility = smoothstep(
		dissolve_threshold - dissolve_softness,
		dissolve_threshold + dissolve_softness,
		noise_value
	);
	mediump float edge_width = max(fx_dissolve_color.a, 0.0);
	mediump float edge = visibility * (1.0 - smoothstep(
		dissolve_threshold + edge_width,
		dissolve_threshold + edge_width + dissolve_softness,
		noise_value
	));
	composed_rgb = mix(composed_rgb, fx_dissolve_color.rgb * composed_alpha, edge);
	composed_rgb *= visibility;
	composed_alpha *= visibility;

	mediump vec4 tint_pm = vec4(tint.xyz * tint.w, tint.w);
	out_fragColor = vec4(composed_rgb, composed_alpha) * tint_pm;
}
