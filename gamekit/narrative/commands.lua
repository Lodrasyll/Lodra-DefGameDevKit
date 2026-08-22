local context = require("gamekit.narrative.context")
local registry = require("gamekit.narrative.command_registry")

local M = {}

local function require_string(command, field_name, report, location)
	if type(command[field_name]) ~= "string" or command[field_name] == "" then
		report.error(location .. "." .. field_name .. " must be a non-empty string")
		return nil
	end
	return command[field_name]
end

local function require_target(command, field_name, report, location)
	local target = require_string(command, field_name, report, location)
	if target and not report.story.nodes[target] then
		report.error(location .. "." .. field_name .. " targets unknown node: " .. target)
	end
	return target
end

local function require_localization(command, field_name, report, location)
	local key = require_string(command, field_name, report, location)
	if key and report.has_localization and not report.has_localization(key) then
		report.error(location .. "." .. field_name .. " is missing localization key: " .. key)
	end
end

local function execute_say(_, command)
	return {
		status = "wait",
		kind = "say",
		presentation = {
			kind = "say",
			speaker_id = command.speaker_id,
			text_key = command.text_key,
		},
	}
end

local function validate_say(command, report, location)
	require_string(command, "speaker_id", report, location)
	require_localization(command, "text_key", report, location)
end

local function execute_choice(_, command)
	return {
		status = "wait",
		kind = "choice",
		choice_id = command.id,
		variable = command.variable,
		options = command.options,
		presentation = {
			kind = "choice",
			choice_id = command.id,
			options = command.options,
		},
	}
end

local function validate_choice(command, report, location)
	require_string(command, "id", report, location)
	if command.variable ~= nil then
		require_string(command, "variable", report, location)
	end
	if type(command.options) ~= "table" or #command.options < 2 then
		report.error(location .. ".options must contain at least two options")
		return
	end
	local option_ids = {}
	for index = 1, #command.options do
		local option = command.options[index]
		local option_location = location .. ".options[" .. index .. "]"
		if type(option) ~= "table" then
			report.error(option_location .. " must be a table")
		else
			local option_id = require_string(option, "id", report, option_location)
			if option_id then
				if option_ids[option_id] then
					report.error(option_location .. ".id is duplicated: " .. option_id)
				end
				option_ids[option_id] = true
			end
			require_localization(option, "text_key", report, option_location)
			require_target(option, "target", report, option_location)
		end
	end
end

local function choice_targets(command)
	local targets = {}
	for index = 1, #(command.options or {}) do
		targets[#targets + 1] = command.options[index].target
	end
	return targets
end

local function execute_set(narrative_context, command)
	context.set(narrative_context, command.variable, command.value)
	return { status = "continue" }
end

local function validate_set(command, report, location)
	require_string(command, "variable", report, location)
	if command.value == nil then
		report.error(location .. ".value must not be nil")
	end
end

local function execute_if(narrative_context, command)
	local actual = context.get(narrative_context, command.variable)
	return {
		status = "jump",
		target = actual == command.equals and command.then_node or command.else_node,
	}
end

local function validate_if(command, report, location)
	require_string(command, "variable", report, location)
	if command.equals == nil then
		report.error(location .. ".equals must not be nil")
	end
	require_target(command, "then_node", report, location)
	require_target(command, "else_node", report, location)
end

local function if_targets(command)
	return { command.then_node, command.else_node }
end

local function execute_jump(_, command)
	return { status = "jump", target = command.target }
end

local function validate_jump(command, report, location)
	require_target(command, "target", report, location)
end

local function jump_targets(command)
	return { command.target }
end

local function execute_call(_, command)
	return { status = "call", target = command.target }
end

local function validate_call(command, report, location)
	require_target(command, "target", report, location)
end

local function execute_wait(_, command)
	return {
		status = "wait",
		kind = "timer",
		remaining = command.duration,
	}
end

local function validate_wait(command, report, location)
	if type(command.duration) ~= "number" or command.duration < 0 then
		report.error(location .. ".duration must be a non-negative number")
	end
end

local function execute_signal(narrative_context, command)
	context.signal(narrative_context, command.name, command.payload)
	return { status = "continue" }
end

local function validate_signal(command, report, location)
	require_string(command, "name", report, location)
	if command.payload ~= nil and type(command.payload) ~= "table" then
		report.error(location .. ".payload must be a table when provided")
	end
end

local function execute_end()
	return { status = "end" }
end

---@param command_registry table
function M.register_all(command_registry)
	registry.register(command_registry, "say", {
		execute = execute_say,
		validate = validate_say,
	})
	registry.register(command_registry, "choice", {
		execute = execute_choice,
		validate = validate_choice,
		targets = choice_targets,
		non_fallthrough = true,
	})
	registry.register(command_registry, "set", {
		execute = execute_set,
		validate = validate_set,
	})
	registry.register(command_registry, "if", {
		execute = execute_if,
		validate = validate_if,
		targets = if_targets,
		non_fallthrough = true,
	})
	registry.register(command_registry, "jump", {
		execute = execute_jump,
		validate = validate_jump,
		targets = jump_targets,
		non_fallthrough = true,
	})
	registry.register(command_registry, "call", {
		execute = execute_call,
		validate = validate_call,
		targets = jump_targets,
	})
	registry.register(command_registry, "wait", {
		execute = execute_wait,
		validate = validate_wait,
	})
	registry.register(command_registry, "signal", {
		execute = execute_signal,
		validate = validate_signal,
	})
	registry.register(command_registry, "end", {
		execute = execute_end,
		terminal = true,
	})
end

return M
