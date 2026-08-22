return {
	id = "demo_chapter",
	entry = "intro",
	nodes = {
		intro = {
			{ type = "audio", action = "play", clip_id = "ui_select" },
			{
				type = "say",
				speaker_id = "guide",
				text_key = "story.demo.intro",
			},
			{
				type = "choice",
				id = "demo_route",
				variable = "route",
				options = {
					{
						id = "explore",
						text_key = "story.demo.choice_explore",
						target = "explore_route",
					},
					{
						id = "stay",
						text_key = "story.demo.choice_stay",
						target = "stay_route",
					},
				},
			},
		},
		explore_route = {
			{ type = "set", variable = "explored", value = true },
			{ type = "camera", action = "shake", intensity = 0.012, duration = 0.2 },
			{ type = "fx", id = "screen_flash", duration = 0.12 },
			{
				type = "say",
				speaker_id = "guide",
				text_key = "story.demo.explore",
			},
			{ type = "scene", scene_id = "scene_b" },
			{ type = "jump", target = "arrived" },
		},
		stay_route = {
			{
				type = "say",
				speaker_id = "guide",
				text_key = "story.demo.stay",
			},
			{ type = "wait", duration = 0.25 },
			{ type = "scene", scene_id = "scene_b" },
			{ type = "jump", target = "arrived" },
		},
		arrived = {
			{ type = "sequence", id = "arrival" },
			{
				type = "say",
				speaker_id = "guide",
				text_key = "story.demo.arrived",
			},
			{ type = "end" },
		},
	},
}
