#version 140

in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D scene_sampler;
uniform fs_uniforms
{
	mediump vec4 post_amounts;
	mediump vec4 post_secondary;
	mediump vec4 post_settings_0;
	mediump vec4 post_settings_1;
	mediump vec4 post_vignette_color;
	mediump vec4 post_resolution;
	mediump vec4 lighting_settings;
	mediump vec4 lighting_ambient;
	mediump vec4 light_position_0;
	mediump vec4 light_position_1;
	mediump vec4 light_position_2;
	mediump vec4 light_position_3;
	mediump vec4 light_color_0;
	mediump vec4 light_color_1;
	mediump vec4 light_color_2;
	mediump vec4 light_color_3;
};

mediump float random_value(mediump vec2 point)
{
	return fract(sin(dot(point, vec2(12.9898, 78.233))) * 43758.5453);
}

mediump vec2 apply_pixelation(mediump vec2 uv)
{
	mediump float pixel_size = max(post_secondary.y, 1.0);
	mediump vec2 pixelated_uv = (floor(uv * post_resolution.xy / pixel_size) + 0.5)
		* pixel_size / post_resolution.xy;
	return mix(uv, pixelated_uv, clamp(post_secondary.x, 0.0, 1.0));
}

mediump vec2 apply_glitch(mediump vec2 uv)
{
	mediump float glitch_amount = clamp(post_amounts.z, 0.0, 1.0);
	if (glitch_amount <= 0.0001)
	{
		return uv;
	}
	mediump float tick = floor(post_secondary.z * post_settings_1.x);
	mediump float band = floor(uv.y * post_settings_0.w);
	mediump float gate = step(0.76, random_value(vec2(band, tick)));
	mediump float shift = (random_value(vec2(tick, band + 17.0)) - 0.5)
		* 0.09 * glitch_amount * gate;
	return vec2(clamp(uv.x + shift, 0.0, 1.0), uv.y);
}

mediump vec4 sample_blur(mediump vec2 uv)
{
	mediump float blur_amount = clamp(post_amounts.y, 0.0, 1.0);
	mediump vec4 center = texture(scene_sampler, uv);
	if (blur_amount <= 0.0001 || post_settings_0.y <= 0.0)
	{
		return center;
	}
	mediump vec2 step_size = post_settings_0.y / post_resolution.xy;
	mediump vec4 blurred = center * 0.2;
	blurred += texture(scene_sampler, uv + vec2(step_size.x, 0.0)) * 0.1;
	blurred += texture(scene_sampler, uv - vec2(step_size.x, 0.0)) * 0.1;
	blurred += texture(scene_sampler, uv + vec2(0.0, step_size.y)) * 0.1;
	blurred += texture(scene_sampler, uv - vec2(0.0, step_size.y)) * 0.1;
	blurred += texture(scene_sampler, uv + step_size) * 0.1;
	blurred += texture(scene_sampler, uv - step_size) * 0.1;
	blurred += texture(scene_sampler, uv + vec2(step_size.x, -step_size.y)) * 0.1;
	blurred += texture(scene_sampler, uv + vec2(-step_size.x, step_size.y)) * 0.1;
	return mix(center, blurred, blur_amount);
}

mediump vec3 radial_light(
	mediump vec2 uv,
	mediump vec4 position_radius,
	mediump vec4 color_intensity,
	mediump float aspect
)
{
	mediump vec2 delta = (uv - position_radius.xy) * vec2(aspect, 1.0);
	mediump float radius = max(position_radius.z, 0.0001);
	mediump float attenuation = pow(
		clamp(1.0 - length(delta) / radius, 0.0, 1.0),
		max(position_radius.w, 0.1)
	);
	return color_intensity.rgb * color_intensity.w * attenuation;
}

mediump vec3 apply_lighting(mediump vec2 uv, mediump vec3 source, mediump float aspect)
{
	mediump float amount = clamp(lighting_settings.x, 0.0, 1.0);
	if (amount <= 0.0001)
	{
		return source;
	}
	mediump vec3 light_factor = lighting_ambient.rgb * lighting_settings.y;
	if (lighting_settings.z > 0.5)
	{
		light_factor += radial_light(uv, light_position_0, light_color_0, aspect);
	}
	if (lighting_settings.z > 1.5)
	{
		light_factor += radial_light(uv, light_position_1, light_color_1, aspect);
	}
	if (lighting_settings.z > 2.5)
	{
		light_factor += radial_light(uv, light_position_2, light_color_2, aspect);
	}
	if (lighting_settings.z > 3.5)
	{
		light_factor += radial_light(uv, light_position_3, light_color_3, aspect);
	}
	mediump vec3 lit = source * clamp(light_factor, vec3(0.0), vec3(4.0));
	return mix(source, lit, amount);
}

void main()
{
	mediump vec2 uv = apply_glitch(apply_pixelation(var_texcoord0));
	mediump vec4 color = sample_blur(uv);

	mediump float chromatic_amount = clamp(post_amounts.w, 0.0, 1.0);
	if (chromatic_amount > 0.0001 && post_settings_0.z > 0.0)
	{
		mediump vec2 offset = vec2(
			post_settings_0.z * chromatic_amount / post_resolution.x,
			0.0
		);
		mediump float red = texture(scene_sampler, clamp(uv + offset, 0.0, 1.0)).r;
		mediump float blue = texture(scene_sampler, clamp(uv - offset, 0.0, 1.0)).b;
		color.rgb = vec3(red, color.g, blue);
	}

	mediump float aspect = post_resolution.x / max(post_resolution.y, 1.0);
	color.rgb = apply_lighting(var_texcoord0, color.rgb, aspect);
	mediump vec2 centered = (var_texcoord0 - 0.5) * vec2(aspect, 1.0);
	mediump float edge = smoothstep(
		0.28,
		0.28 + max(post_settings_0.x, 0.01),
		length(centered)
	);
	mediump float vignette = edge * clamp(post_amounts.x, 0.0, 1.0);
	color.rgb = mix(color.rgb, post_vignette_color.rgb * color.a, vignette);
	out_fragColor = vec4(color.rgb, 1.0);
}
