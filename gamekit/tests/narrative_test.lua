local command_registry = require("gamekit.narrative.command_registry")
local commands = require("gamekit.narrative.commands")
local context = require("gamekit.narrative.context")
local runner = require("gamekit.narrative.runner")
local story = require("gamekit.narrative.story")
local validator = require("gamekit.narrative.validator")

local M = {}

local LOCALIZATION = {
	["story.intro.hello"] = true,
	["story.intro.kind"] = true,
	["story.intro.rude"] = true,
}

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

local function assert_contains(value, fragment, label)
	if not string.find(tostring(value), fragment, 1, true) then
		error(string.format(
			"[GameKit][Test] %s: expected '%s' in '%s'",
			label,
			fragment,
			tostring(value)
		), 2)
	end
end

local function has_localization(key)
	return LOCALIZATION[key] == true
end

local function create_registry()
	local result = command_registry.new()
	commands.register_all(result)
	return result
end

local function create_story()
	return story.load({
		id = "test_story",
		entry = "intro",
		nodes = {
			intro = {
				{
					type = "Say",
					speaker_id = "guide",
					text_key = "story.intro.hello",
				},
				{
					type = "Choice",
					id = "route_choice",
					variable = "selected_route",
					options = {
						{
							id = "kind",
							text_key = "story.intro.kind",
							target = "kind_route",
						},
						{
							id = "rude",
							text_key = "story.intro.rude",
							target = "rude_route",
						},
					},
				},
			},
			kind_route = {
				{ type = "Set", variable = "route", value = "kind" },
				{
					type = "If",
					variable = "route",
					equals = "kind",
					then_node = "call_branch",
					else_node = "bad_end",
				},
			},
			rude_route = {
				{ type = "Jump", target = "bad_end" },
			},
			call_branch = {
				{ type = "Call", target = "sidequest" },
				{ type = "Signal", name = "reward_ready", payload = { amount = 1 } },
				{ type = "Jump", target = "finish" },
			},
			sidequest = {
				{ type = "Wait", duration = 0.1 },
				{ type = "Set", variable = "reward", value = true },
				{ type = "End" },
			},
			bad_end = {
				{ type = "End" },
			},
			finish = {
				{ type = "End" },
			},
		},
	})
end

local function test_validator()
	local registry_state = create_registry()
	local valid_story = create_story()
	local result = validator.validate(registry_state, valid_story, {
		has_localization = has_localization,
	})
	assert_equal(result.valid, true, "valid story")
	assert_equal(#result.errors, 0, "valid story error count")

	local invalid_story = story.load({
		id = "invalid_story",
		entry = "entry",
		nodes = {
			entry = {
				{ type = "Say", speaker_id = "guide", text_key = "missing.key" },
				{ type = "Jump", target = "missing_node" },
			},
			loop = {
				{ type = "Jump", target = "loop" },
			},
		},
	})
	result = validator.validate(registry_state, invalid_story, {
		has_localization = has_localization,
	})
	assert_equal(result.valid, false, "invalid story rejected")
	local errors = table.concat(result.errors, "\n")
	assert_contains(errors, "missing localization key", "missing localization validation")
	assert_contains(errors, "targets unknown node", "missing target validation")

	local loop_story = story.load({
		id = "loop_story",
		entry = "loop",
		nodes = {
			loop = {
				{ type = "Jump", target = "loop" },
			},
		},
	})
	result = validator.validate(registry_state, loop_story)
	assert_equal(result.valid, false, "loop story rejected")
	assert_contains(table.concat(result.errors, "\n"), "loop risk", "loop risk validation")

	local unknown_story = story.load({
		id = "unknown_story",
		entry = "entry",
		nodes = {
			entry = {
				{ type = "Mystery" },
			},
		},
	})
	result = validator.validate(registry_state, unknown_story)
	assert_equal(result.valid, false, "unknown command rejected")
	assert_contains(table.concat(result.errors, "\n"), "unknown command", "unknown command validation")
end

local function test_runner_and_restore()
	local registry_state = create_registry()
	local story_data = create_story()
	local presentations = {}
	local cleared = 0
	local signal_count = 0
	local narrative_context = context.new({
		on_present = function(presentation)
			presentations[#presentations + 1] = presentation.kind
		end,
		on_clear = function()
			cleared = cleared + 1
		end,
		on_signal = function(signal_name, payload)
			assert_equal(signal_name, "reward_ready", "signal name")
			assert_equal(payload.amount, 1, "signal payload")
			signal_count = signal_count + 1
		end,
	})
	local runner_state = runner.new({
		registry = registry_state,
		context = narrative_context,
	})

	local started, start_error = runner.start(runner_state, story_data)
	assert_equal(started, true, "runner starts")
	assert_equal(start_error, nil, "runner start error")
	assert_equal(runner.phase(runner_state), "waiting", "Say waits")
	assert_equal(presentations[1], "say", "Say presentation")
	assert_equal(runner.pause(runner_state), true, "runner pauses")
	assert_equal(runner.phase(runner_state), "paused", "paused phase")
	assert_equal(runner.resume(runner_state), true, "runner resumes")
	assert_equal(runner.phase(runner_state), "waiting", "waiting phase restored")

	assert_equal(runner.advance(runner_state), true, "Say advances")
	assert_equal(runner.phase(runner_state), "waiting", "Choice waits")
	assert_equal(presentations[2], "choice", "Choice presentation")
	assert_equal(runner.skip(runner_state), false, "Choice cannot be skipped")
	assert_equal(runner.choose(runner_state, "kind"), true, "Choice submits")
	assert_equal(runner.phase(runner_state), "waiting", "Wait command waits")
	assert_equal(runner_state.waiting.kind, "timer", "timer wait kind")
	assert_equal(context.get(narrative_context, "selected_route"), "kind", "Choice variable")
	local duplicate_choice, duplicate_error = runner.choose(runner_state, "kind")
	assert_equal(duplicate_choice, false, "Choice cannot submit twice")
	assert_contains(duplicate_error, "not waiting for a Choice", "duplicate Choice error")

	local snapshot = runner.snapshot(runner_state)
	local restored_context = context.new({
		on_present = function(presentation)
			presentations[#presentations + 1] = presentation.kind
		end,
		on_clear = function()
			cleared = cleared + 1
		end,
		on_signal = function(signal_name, payload)
			assert_equal(signal_name, "reward_ready", "restored signal name")
			assert_equal(payload.amount, 1, "restored signal payload")
			signal_count = signal_count + 1
		end,
	})
	local restored_runner = runner.new({
		registry = registry_state,
		context = restored_context,
	})
	local restored, restore_error = runner.restore(restored_runner, story_data, snapshot)
	assert_equal(restored, true, "runner restores")
	assert_equal(restore_error, nil, "runner restore error")
	assert_equal(context.get(restored_context, "selected_route"), "kind", "restored Choice variable")
	assert_equal(restored_context.committed_choices.route_choice, "kind", "restored committed Choice")
	assert_equal(runner.pause(restored_runner), true, "restored timer pauses")
	runner.update(restored_runner, 1)
	assert_equal(runner.phase(restored_runner), "paused", "paused timer does not advance")
	assert_equal(runner.resume(restored_runner), true, "restored timer resumes")
	assert_equal(runner.skip(restored_runner), true, "timer can be skipped")
	assert_equal(runner.phase(restored_runner), "completed", "story completes")
	assert_equal(context.get(restored_context, "reward"), true, "called node mutates state")
	assert_equal(signal_count, 1, "signal fires once after restore")
	assert_equal(cleared > 0, true, "presentations cleared")
end

local function test_runtime_loop_guard()
	local registry_state = create_registry()
	local looping_story = story.load({
		id = "runtime_loop",
		entry = "loop",
		nodes = {
			loop = {
				{ type = "Jump", target = "loop" },
			},
		},
	})
	local runner_state = runner.new({
		registry = registry_state,
		context = context.new(),
		max_immediate_steps = 8,
	})
	local started, failure = runner.start(runner_state, looping_story)
	assert_equal(started, false, "runtime loop stopped")
	assert_contains(failure, "possible loop", "runtime loop error")
	assert_equal(runner.phase(runner_state), "error", "runtime loop phase")
end

function M.run()
	test_validator()
	test_runner_and_restore()
	test_runtime_loop_guard()
	print("[GameKit][Test] narrative passed")
end

return M
