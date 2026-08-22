local context = require("gamekit.narrative.context")
local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")
local registry = require("gamekit.narrative.command_registry")

local M = {}

local function copy_value(value, seen)
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, child in pairs(value) do
		result[copy_value(key, seen)] = copy_value(child, seen)
	end
	return result
end

local function fail_runner(runner_state, failure)
	runner_state.phase = "error"
	runner_state.failure = tostring(failure)
	context.clear_presentation(runner_state.context)
	log.error(runner_state.logger, runner_state.failure)
	return false, runner_state.failure
end

local function set_cursor(runner_state, node_id, command_index)
	runner_state.node_id = node_id
	runner_state.command_index = command_index or 1
end

local function continue_cursor(runner_state)
	runner_state.command_index = runner_state.command_index + 1
end

local function present_wait(runner_state, result)
	runner_state.phase = "waiting"
	runner_state.waiting = copy_value(result)
	if result.presentation then
		context.present(runner_state.context, result.presentation)
	end
end

local function handle_end(runner_state)
	local return_cursor = runner_state.call_stack[#runner_state.call_stack]
	if return_cursor then
		runner_state.call_stack[#runner_state.call_stack] = nil
		set_cursor(runner_state, return_cursor.node_id, return_cursor.command_index)
		return
	end
	runner_state.phase = "completed"
	runner_state.waiting = nil
	context.clear_presentation(runner_state.context)
	log.info(runner_state.logger, "completed", runner_state.story.id)
end

local function apply_result(runner_state, result)
	if type(result) ~= "table" or type(result.status) ~= "string" then
		return fail_runner(runner_state, "command returned an invalid result")
	end
	if result.status == "continue" then
		continue_cursor(runner_state)
	elseif result.status == "jump" then
		set_cursor(runner_state, result.target, 1)
	elseif result.status == "call" then
		runner_state.call_stack[#runner_state.call_stack + 1] = {
			node_id = runner_state.node_id,
			command_index = runner_state.command_index + 1,
		}
		set_cursor(runner_state, result.target, 1)
	elseif result.status == "wait" then
		if result.kind == "timer" and result.remaining <= 0 then
			continue_cursor(runner_state)
		else
			present_wait(runner_state, result)
		end
	elseif result.status == "end" then
		handle_end(runner_state)
	else
		return fail_runner(runner_state, "unknown command result status: " .. result.status)
	end
	return true
end

local function current_command(runner_state)
	local node = runner_state.story.nodes[runner_state.node_id]
	if not node then
		return nil, "unknown narrative node: " .. tostring(runner_state.node_id)
	end
	local command = node[runner_state.command_index]
	if not command then
		return nil, string.format(
			"narrative node '%s' fell off at command %d",
			runner_state.node_id,
			runner_state.command_index
		)
	end
	return command
end

local function pump(runner_state)
	local steps = 0
	while runner_state.phase == "running" do
		steps = steps + 1
		if steps > runner_state.max_immediate_steps then
			return fail_runner(runner_state, "immediate command limit exceeded; possible loop")
		end

		local command, command_error = current_command(runner_state)
		if not command then
			return fail_runner(runner_state, command_error)
		end
		local command_spec = registry.get(runner_state.registry, command.type)
		if not command_spec then
			return fail_runner(runner_state, "unknown narrative command: " .. tostring(command.type))
		end
		local ok, result_or_error = pcall(command_spec.execute, runner_state.context, command, runner_state)
		if not ok then
			return fail_runner(runner_state, result_or_error)
		end
		local applied, apply_error = apply_result(runner_state, result_or_error)
		if not applied then
			return false, apply_error
		end
	end
	return runner_state.phase ~= "error", runner_state.failure
end

local function finish_wait(runner_state)
	context.clear_presentation(runner_state.context)
	runner_state.waiting = nil
	runner_state.phase = "running"
	continue_cursor(runner_state)
	return pump(runner_state)
end

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	debug.expect_type(options.registry, "table", "options.registry")
	debug.expect_type(options.context, "table", "options.context")
	return {
		registry = options.registry,
		context = options.context,
		logger = log.new("Narrative", options.log_level or "debug"),
		max_immediate_steps = options.max_immediate_steps or 1000,
		story = nil,
		node_id = nil,
		command_index = 1,
		call_stack = {},
		phase = "idle",
		resume_phase = nil,
		waiting = nil,
		failure = nil,
	}
end

---@param runner_state table
---@param story_data table
---@return boolean
---@return string|nil
function M.start(runner_state, story_data)
	debug.expect_type(story_data, "table", "story_data")
	debug.check(
		runner_state.phase == "idle"
			or runner_state.phase == "completed"
			or runner_state.phase == "cancelled",
		"runner is already active"
	)
	runner_state.story = story_data
	set_cursor(runner_state, story_data.entry, 1)
	runner_state.call_stack = {}
	runner_state.waiting = nil
	runner_state.failure = nil
	runner_state.phase = "running"
	log.info(runner_state.logger, "start", story_data.id)
	return pump(runner_state)
end

---@param runner_state table
---@return boolean
---@return string|nil
function M.advance(runner_state)
	if runner_state.phase ~= "waiting" or not runner_state.waiting or runner_state.waiting.kind ~= "say" then
		return false, "runner is not waiting for Say confirmation"
	end
	return finish_wait(runner_state)
end

---@param runner_state table
---@param option_id string
---@return boolean
---@return string|nil
function M.choose(runner_state, option_id)
	debug.expect_non_empty_string(option_id, "option_id")
	if runner_state.phase ~= "waiting" or not runner_state.waiting or runner_state.waiting.kind ~= "choice" then
		return false, "runner is not waiting for a Choice"
	end

	local selected = nil
	for index = 1, #runner_state.waiting.options do
		local option = runner_state.waiting.options[index]
		if option.id == option_id then
			selected = option
			break
		end
	end
	if not selected then
		return false, "unknown choice option: " .. option_id
	end

	local ok, failure = pcall(
		context.commit_choice,
		runner_state.context,
		runner_state.waiting.choice_id,
		selected.id
	)
	if not ok then
		return false, tostring(failure)
	end
	if runner_state.waiting.variable then
		context.set(runner_state.context, runner_state.waiting.variable, selected.id)
	end
	context.clear_presentation(runner_state.context)
	runner_state.waiting = nil
	runner_state.phase = "running"
	set_cursor(runner_state, selected.target, 1)
	return pump(runner_state)
end

---@param runner_state table
---@param external_id string
---@return boolean
---@return string|nil
function M.complete_external(runner_state, external_id)
	debug.expect_non_empty_string(external_id, "external_id")
	if runner_state.phase ~= "waiting"
		or not runner_state.waiting
		or runner_state.waiting.kind ~= "external"
	then
		return false, "runner is not waiting for an external command"
	end
	if runner_state.waiting.external_id ~= external_id then
		return false, "external wait id does not match"
	end
	return finish_wait(runner_state)
end

---@param runner_state table
---@param dt number
function M.update(runner_state, dt)
	if runner_state.phase ~= "waiting" or not runner_state.waiting or runner_state.waiting.kind ~= "timer" then
		return
	end
	runner_state.waiting.remaining = runner_state.waiting.remaining - dt
	if runner_state.waiting.remaining <= 0 then
		finish_wait(runner_state)
	end
end

---@param runner_state table
---@return boolean
function M.skip(runner_state)
	if runner_state.phase ~= "waiting" or not runner_state.waiting then
		return false
	end
	if runner_state.waiting.kind == "choice" then
		return false
	end
	finish_wait(runner_state)
	return true
end

---@param runner_state table
---@return boolean
function M.pause(runner_state)
	if runner_state.phase ~= "running" and runner_state.phase ~= "waiting" then
		return false
	end
	runner_state.resume_phase = runner_state.phase
	runner_state.phase = "paused"
	return true
end

---@param runner_state table
---@return boolean
function M.resume(runner_state)
	if runner_state.phase ~= "paused" then
		return false
	end
	runner_state.phase = runner_state.resume_phase
	runner_state.resume_phase = nil
	if runner_state.phase == "running" then
		pump(runner_state)
	end
	return true
end

---@param runner_state table
function M.cancel(runner_state)
	context.clear_presentation(runner_state.context)
	runner_state.waiting = nil
	runner_state.resume_phase = nil
	runner_state.phase = "cancelled"
end

---@param runner_state table
---@return table
function M.snapshot(runner_state)
	debug.check(runner_state.story ~= nil, "runner has no story")
	return {
		story_id = runner_state.story.id,
		node_id = runner_state.node_id,
		command_index = runner_state.command_index,
		call_stack = copy_value(runner_state.call_stack),
		phase = runner_state.phase,
		resume_phase = runner_state.resume_phase,
		waiting = copy_value(runner_state.waiting),
		context = context.snapshot(runner_state.context),
	}
end

---@param runner_state table
---@param story_data table
---@param snapshot table
---@return boolean
---@return string|nil
function M.restore(runner_state, story_data, snapshot)
	debug.expect_type(snapshot, "table", "runner snapshot")
	if snapshot.story_id ~= story_data.id then
		return false, "snapshot story_id does not match"
	end
	if not story_data.nodes[snapshot.node_id] then
		return false, "snapshot node_id is unknown"
	end
	if type(snapshot.command_index) ~= "number" or snapshot.command_index < 1 then
		return false, "snapshot command_index is invalid"
	end
	if type(snapshot.call_stack) ~= "table" or type(snapshot.context) ~= "table" then
		return false, "snapshot stack or context is invalid"
	end

	local ok, failure = pcall(context.restore, runner_state.context, snapshot.context)
	if not ok then
		return false, tostring(failure)
	end
	runner_state.story = story_data
	runner_state.node_id = snapshot.node_id
	runner_state.command_index = snapshot.command_index
	runner_state.call_stack = copy_value(snapshot.call_stack)
	runner_state.phase = snapshot.phase
	runner_state.resume_phase = snapshot.resume_phase
	runner_state.waiting = copy_value(snapshot.waiting)
	runner_state.failure = nil

	if runner_state.phase == "waiting" and runner_state.waiting and runner_state.waiting.presentation then
		context.present(runner_state.context, runner_state.waiting.presentation)
	elseif runner_state.phase == "running" then
		return pump(runner_state)
	end
	return true
end

---@param runner_state table
---@return string
function M.phase(runner_state)
	return runner_state.phase
end

return M
