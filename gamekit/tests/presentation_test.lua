local audio = require("gamekit.audio.audio")
local camera = require("gamekit.camera.camera")
local fx = require("gamekit.fx.fx")
local interaction = require("gamekit.interaction.interaction")
local screen = require("gamekit.ui.screen")
local sequence = require("gamekit.sequence.sequence")

local M = {}

local function assert_equal(actual, expected, label)
	if actual ~= expected then
		error(string.format(
			"[GameKit][Test] %s: expected %s, got %s",
			label,
			tostring(expected),
			tostring(actual)
		), 2)
	end
end

local function assert_near(actual, expected, label)
	if math.abs(actual - expected) > 0.0001 then
		error(string.format(
			"[GameKit][Test] %s: expected %.4f, got %.4f",
			label,
			expected,
			actual
		), 2)
	end
end

local function expect_failure(callback, expected_fragment)
	local ok, failure = pcall(callback)
	if ok then
		error("[GameKit][Test] expected failure containing: " .. expected_fragment, 2)
	end
	if not string.find(tostring(failure), expected_fragment, 1, true) then
		error("[GameKit][Test] unexpected failure: " .. tostring(failure), 2)
	end
end

local function test_sequence()
	local sequence_state = sequence.new()
	local calls = {}
	local tween_value = 0
	local cancelled = 0
	local completed = 0
	local spec = sequence.serial({
		sequence.call(function()
			calls[#calls + 1] = "start"
		end),
		sequence.parallel({
			sequence.wait(0.2),
			sequence.tween(0, 10, 0.2, function(value)
				tween_value = value
			end),
		}),
		sequence.call(function()
			calls[#calls + 1] = "finish"
		end),
	})
	local handle = sequence.play(sequence_state, spec, {
		owner = "test.sequence",
		on_complete = function()
			completed = completed + 1
		end,
	})
	assert_equal(sequence.is_active(sequence_state, handle), true, "sequence active")
	sequence.update(sequence_state, 0.1)
	assert_near(tween_value, 5, "sequence tween midpoint")
	sequence.update(sequence_state, 0.1)
	assert_equal(sequence.is_active(sequence_state, handle), false, "sequence completes")
	assert_equal(table.concat(calls, ","), "start,finish", "sequence serial order")
	assert_equal(completed, 1, "sequence completion callback once")

	local cancel_handle = sequence.play(sequence_state, sequence.serial({
		sequence.wait(1),
	}, {
		on_cancel = function()
			cancelled = cancelled + 1
		end,
	}), { owner = "test.cancel" })
	assert_equal(sequence.cancel(sequence_state, cancel_handle, "scene_change"), true, "sequence cancels")
	assert_equal(cancelled, 1, "sequence cancellation callback once")

	local final_value = 0
	local skipped = sequence.play(sequence_state, sequence.tween(0, 3, 1, function(value)
		final_value = value
	end))
	assert_equal(sequence.skip(sequence_state, skipped), true, "sequence skips")
	assert_near(final_value, 3, "sequence skip applies final value")

	local owner_a = sequence.play(sequence_state, sequence.wait(1), { owner = "owner" })
	local owner_b = sequence.play(sequence_state, sequence.wait(1), { owner = "owner" })
	assert_equal(sequence.cancel_owner(sequence_state, "owner"), 2, "sequence owner cleanup")
	assert_equal(sequence.is_active(sequence_state, owner_a), false, "first owner sequence removed")
	assert_equal(sequence.is_active(sequence_state, owner_b), false, "second owner sequence removed")
end

local function test_audio()
	local played = {}
	local stopped = {}
	local gains = {}
	local paused = {}
	local audio_state = audio.new({
		backend = {
			play = function(url, properties, callback)
				played[#played + 1] = { url = url, gain = properties.gain, callback = callback }
			end,
			stop = function(url)
				stopped[#stopped + 1] = url
			end,
			set_gain = function(url, gain)
				gains[url] = gain
			end,
			pause = function(url, value)
				paused[url] = value
			end,
		},
	})
	audio.register_clip(audio_state, "music_a", {
		url = "#music_a",
		category = audio.CATEGORY.MUSIC,
	})
	audio.register_clip(audio_state, "music_b", {
		url = "#music_b",
		category = audio.CATEGORY.MUSIC,
	})
	local first = audio.play(audio_state, "music_a")
	assert_equal(played[1].url, "#music_a", "audio backend play")
	audio.set_category_volume(audio_state, audio.CATEGORY.MUSIC, 0.5)
	assert_near(gains["#music_a"], 0.5, "audio category gain")
	local second = audio.crossfade(audio_state, audio.CATEGORY.MUSIC, "music_b", 0.2)
	audio.update(audio_state, 0.1)
	assert_near(gains["#music_a"], 0.25, "audio crossfade out midpoint")
	assert_near(gains["#music_b"], 0.25, "audio crossfade in midpoint")
	audio.update(audio_state, 0.1)
	assert_equal(audio_state.active[first], nil, "old music removed after crossfade")
	assert_equal(stopped[1], "#music_a", "old music stopped after crossfade")
	assert_equal(audio_state.active[second] ~= nil, true, "new music stays active")
	audio.pause_category(audio_state, audio.CATEGORY.MUSIC, true)
	assert_equal(paused["#music_b"], true, "audio category paused")
	audio.set_category_muted(audio_state, audio.CATEGORY.MUSIC, true)
	assert_near(gains["#music_b"], 0, "audio category muted")
	local settings = audio.snapshot_settings(audio_state)
	assert_equal(settings.categories.music.muted, true, "audio settings snapshot")
end

local function test_camera()
	local position = vmath.vector3(0, 0, 0)
	local zoom = 1
	local followed = nil
	local shaken = 0
	local camera_state = camera.new({
		backend = {
			set_position = function(value)
				position = value
			end,
			set_zoom = function(_, value)
				zoom = value
			end,
			follow = function(_, target)
				followed = target
			end,
			unfollow = function()
				followed = nil
			end,
			shake = function()
				shaken = shaken + 1
			end,
			stop_shaking = function()
			end,
			screen_to_world = function(_, value)
				return value + vmath.vector3(1, 1, 0)
			end,
			world_to_screen = function(_, value)
				return value - vmath.vector3(1, 1, 0)
			end,
		},
	})
	camera.register(camera_state, "main", {
		adapter_id = hash("camera"),
		object_url = "camera",
		zoom = 1,
		position = vmath.vector3(0, 0, 0),
	})
	local base_token = camera.push_state(camera_state, {
		zoom = 2,
		position = vmath.vector3(10, 0, 0),
	}, "story")
	assert_near(zoom, 2, "camera pushed zoom")
	local modal_token = camera.push_state(camera_state, { zoom = 3 }, "modal")
	assert_near(zoom, 3, "camera nested zoom")
	expect_failure(function()
		camera.pop_state(camera_state, base_token, "story")
	end, "stack order")
	camera.pop_state(camera_state, modal_token, "modal")
	assert_near(zoom, 2, "camera restores prior zoom")
	camera.pop_state(camera_state, base_token, "story")
	assert_near(zoom, 1, "camera restores base zoom")
	camera.move_to(camera_state, vmath.vector3(20, 0, 0), 0.2)
	camera.update(camera_state, 0.1)
	assert_near(position.x, 10, "camera move midpoint")
	camera.update(camera_state, 0.1)
	assert_near(position.x, 20, "camera move complete")
	camera.follow(camera_state, hash("player"))
	assert_equal(followed, hash("player"), "camera follows target")
	camera.shake(camera_state, 0.1, 0.2)
	assert_equal(shaken, 1, "camera shakes")
	local world = camera.screen_to_world(camera_state, vmath.vector3(2, 3, 0))
	assert_near(world.x, 3, "camera screen to world")
end

local function test_screen_stack()
	local input_stack = {}
	local shown = {}
	local hidden = {}
	local screen_state = screen.new({
		push_input_context = function(context, owner)
			local token = #input_stack + 1
			input_stack[#input_stack + 1] = { token = token, context = context, owner = owner }
			return token
		end,
		pop_input_context = function(token, owner)
			local entry = input_stack[#input_stack]
			assert_equal(entry.token, token, "screen input token")
			assert_equal(entry.owner, owner, "screen input owner")
			input_stack[#input_stack] = nil
		end,
		backend = {
			show = function(definition)
				shown[#shown + 1] = definition.id
			end,
			hide = function(definition)
				hidden[#hidden + 1] = definition.id
			end,
			update = function()
			end,
		},
	})
	screen.register(screen_state, "pause", { url = "#pause", context = "menu", modal = true })
	screen.register(screen_state, "settings", { url = "#settings", context = "menu", modal = true })
	screen.show(screen_state, "pause")
	screen.show(screen_state, "settings")
	assert_equal(screen.current(screen_state), "settings", "screen stack top")
	assert_equal(screen.is_modal(screen_state), true, "screen modal")
	expect_failure(function()
		screen.hide(screen_state, "pause")
	end, "stack order")
	screen.hide(screen_state, "settings")
	assert_equal(screen.current(screen_state), "pause", "screen restores previous")
	screen.hide(screen_state, "pause")
	assert_equal(table.concat(shown, ","), "pause,settings", "screen show order")
	assert_equal(table.concat(hidden, ","), "settings,pause", "screen hide order")
end

local function test_interaction()
	local activated = nil
	local interaction_state = interaction.new()
	interaction.register_kind(interaction_state, "door", {
		can_activate = function(instance)
			return instance.locked ~= true
		end,
		activate = function(instance, actor)
			activated = instance.id
			return { actor = actor.id }
		end,
	})
	interaction.register(interaction_state, {
		id = "far_high_priority",
		kind = "door",
		position = vmath.vector3(50, 0, 0),
		radius = 100,
		priority = 2,
	})
	interaction.register(interaction_state, {
		id = "near_low_priority",
		kind = "door",
		position = vmath.vector3(10, 0, 0),
		radius = 100,
		priority = 1,
	})
	local actor = { id = "player", position = vmath.vector3(), radius = 100 }
	local best = interaction.find_best(interaction_state, actor)
	assert_equal(best.id, "far_high_priority", "interaction priority wins")
	local accepted, result = interaction.activate_best(interaction_state, actor)
	assert_equal(accepted, true, "interaction activates")
	assert_equal(activated, "far_high_priority", "interaction selected instance")
	assert_equal(result.actor, "player", "interaction result")
	interaction.set_enabled(interaction_state, "far_high_priority", false)
	best = interaction.find_best(interaction_state, actor)
	assert_equal(best.id, "near_low_priority", "disabled interaction excluded")
	assert_equal(interaction.unregister(interaction_state, "near_low_priority"), true, "interaction unregister")
	assert_equal(interaction.find_best(interaction_state, actor), nil, "no available interaction")
end

local function test_fx()
	local sequence_state = sequence.new()
	local applied = {}
	local flashes = {}
	local resets = 0
	local post_models = {}
	local post_clears = 0
	local lighting_models = {}
	local lighting_clears = 0
	local fx_state = fx.new({
		sequence_state = sequence_state,
		screen_url = "#screen",
		backend = {
			apply = function(_, model)
				applied[#applied + 1] = {
					grayscale = model.grayscale,
					dissolve = model.dissolve,
					alpha = model.tint.w,
				}
			end,
			reset = function()
				resets = resets + 1
			end,
			flash_screen = function(screen_url, color, duration)
				flashes[#flashes + 1] = {
					screen_url = screen_url,
					color = color,
					duration = duration,
				}
			end,
			cancel_screen_flash = function()
			end,
		},
		postprocess_backend = {
			apply = function(model)
				post_models[#post_models + 1] = {
					active = model.active,
					vignette = model.vignette,
					blur = model.blur,
					glitch = model.glitch,
					quality = model.quality,
					time = model.time,
				}
			end,
			clear = function()
				post_clears = post_clears + 1
			end,
		},
		lighting_backend = {
			apply = function(model)
				lighting_models[#lighting_models + 1] = model
			end,
			clear = function()
				lighting_clears = lighting_clears + 1
			end,
		},
		world_to_screen = function(position)
			return vmath.vector3(position.x * 2, position.y * 2, position.z)
		end,
		viewport_size = function()
			return 200, 100
		end,
	})
	fx.register(fx_state, "hero", { url = "#effect" })
	fx.set(fx_state, "hero", {
		grayscale = 0.25,
		palette = 0.5,
		palette_levels = 6,
		outline = 1,
		outline_width = 2,
	})
	local configured = fx.model(fx_state, "hero")
	assert_near(configured.grayscale, 0.25, "FX immediate grayscale")
	assert_equal(configured.palette_levels, 6, "FX palette levels")
	assert_equal(configured.outline_width, 2, "FX outline width")

	local handle = fx.play(fx_state, "hero", "dissolve", {
		from = 0,
		to = 1,
		duration = 0.2,
		owner = "scene",
	})
	sequence.update(sequence_state, 0.1)
	assert_near(fx.model(fx_state, "hero").dissolve, 0.5, "FX dissolve midpoint")
	assert_equal(sequence.is_active(sequence_state, handle), true, "FX sequence active")
	assert_equal(fx.cancel_owner(fx_state, "scene"), 1, "FX owner cancellation")
	assert_near(fx.model(fx_state, "hero").dissolve, 0, "FX cancellation restores model")
	assert_near(fx.model(fx_state, "hero").grayscale, 0.25, "FX cancellation preserves prior model")

	fx.play(fx_state, "hero", "fade", { to = 0, duration = 0.1 })
	sequence.update(sequence_state, 0.1)
	assert_near(fx.model(fx_state, "hero").tint.w, 0, "FX fade")
	fx.flash_screen(fx_state, vmath.vector4(0.5, 0.75, 1, 1), 0.15)
	assert_equal(flashes[1].screen_url, "#screen", "FX screen target")
	assert_near(flashes[1].duration, 0.15, "FX screen duration")
	expect_failure(function()
		fx.set(fx_state, "hero", { outline_width = 5 })
	end, "must be between")

	fx.post_set(fx_state, { vignette = 0.2, vignette_softness = 0.5 })
	assert_equal(fx.post_model(fx_state).active, true, "post FX activates")
	fx.post_play(fx_state, "blur", {
		to = 1,
		duration = 0.2,
		owner = "post_scene",
		radius = 2,
	})
	sequence.update(sequence_state, 0.1)
	assert_near(fx.post_model(fx_state).blur, 0.5, "post FX blur midpoint")
	assert_equal(fx.cancel_owner(fx_state, "post_scene"), 1, "post FX owner cancellation")
	assert_near(fx.post_model(fx_state).blur, 0, "post FX cancellation restores model")
	assert_near(fx.post_model(fx_state).vignette, 0.2, "post FX preserves prior model")
	fx.set_quality(fx_state, "low")
	assert_equal(fx.post_model(fx_state).quality, "low", "post FX quality")
	fx.post_set(fx_state, { glitch = 0.4 })
	fx.service(fx_state).update(nil, 0.1)
	assert_near(fx.post_model(fx_state).time, 0.1, "post FX time update")
	fx.set_paused(fx_state, true)
	fx.service(fx_state).update(nil, 0.1)
	assert_near(fx.post_model(fx_state).time, 0.1, "post FX pause")
	fx.set_paused(fx_state, false)
	fx.post_clear(fx_state)
	assert_equal(fx.post_model(fx_state).active, false, "post FX clear deactivates")
	assert_equal(post_clears, 1, "post FX clears render backend")
	assert_equal(#post_models > 5, true, "post FX sends semantic model")

	fx.set_quality(fx_state, "high")
	fx.light_register(fx_state, "world_light", {
		space = "world",
		position = vmath.vector3(50, 25, 0),
		radius = 10,
		intensity = 1.5,
		priority = 2,
		owner = "light_scene",
	})
	fx.light_register(fx_state, "screen_light", {
		space = "screen",
		position = vmath.vector3(0.2, 0.3, 0),
		radius = 0.4,
		priority = 1,
	})
	fx.lighting_set(fx_state, {
		amount = 1,
		ambient_intensity = 0.3,
		ambient_color = vmath.vector4(0.5, 0.6, 0.7, 1),
	})
	local lighting_model = fx.lighting_model(fx_state)
	assert_equal(lighting_model.active, true, "lighting activates composite")
	assert_equal(lighting_model.settings.z, 2, "lighting selects registered lights")
	assert_near(lighting_model.light_position_0.x, 0.5, "world light screen x")
	assert_near(lighting_model.light_position_0.y, 0.5, "world light screen y")
	assert_near(lighting_model.light_position_0.z, 0.2, "world light screen radius")
	fx.set_quality(fx_state, "low")
	assert_equal(fx.lighting_model(fx_state).settings.z, 1, "low lighting tier limit")
	fx.lighting_play(fx_state, {
		from = 1,
		to = 0,
		duration = 0.2,
		owner = "light_scene",
	})
	sequence.update(sequence_state, 0.1)
	assert_near(fx.lighting_model(fx_state).settings.x, 0.5, "lighting animation midpoint")
	assert_equal(fx.cancel_owner(fx_state, "light_scene"), 2, "lighting owner cleanup")
	assert_near(fx.lighting_model(fx_state).settings.x, 1, "lighting cancellation restores amount")
	assert_equal(fx.lighting_model(fx_state).settings.z, 1, "lighting removes owner light")
	expect_failure(function()
		fx.light_set(fx_state, "screen_light", { falloff = 9 })
	end, "must be between")
	fx.lighting_clear(fx_state)
	assert_equal(fx.lighting_model(fx_state).active, false, "lighting clear deactivates")
	assert_equal(lighting_clears, 1, "lighting clears render backend")
	assert_equal(#lighting_models > 5, true, "lighting sends semantic model")
	fx.clear(fx_state, "hero")
	assert_equal(resets, 1, "FX clear resets backend")
	assert_equal(#applied > 5, true, "FX applies semantic model")
	assert_equal(fx.unregister(fx_state, "hero"), true, "FX unregister")
end

function M.run()
	test_sequence()
	test_audio()
	test_camera()
	test_screen_stack()
	test_interaction()
	test_fx()
	print("[GameKit][Test] presentation passed")
end

return M
