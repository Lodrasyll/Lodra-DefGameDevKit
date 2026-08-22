local context = require("gamekit.narrative.context")
local narrative = require("gamekit.narrative.narrative")

local M = {}

local CAMERA_ACTIONS = {
	move = true,
	zoom = true,
	follow = true,
	shake = true,
	reset = true,
}

local AUDIO_ACTIONS = {
	play = true,
	stop = true,
	crossfade = true,
}

local function require_string(command, field_name, report, location)
	if type(command[field_name]) ~= "string" or command[field_name] == "" then
		report.error(location .. "." .. field_name .. " must be a non-empty string")
		return nil
	end
	return command[field_name]
end

local function validate_duration(command, report, location)
	if command.duration ~= nil and (type(command.duration) ~= "number" or command.duration < 0) then
		report.error(location .. ".duration must be a non-negative number when provided")
	end
end

local function validate_audio(command, report, location)
	local action = command.action or "play"
	if not AUDIO_ACTIONS[action] then
		report.error(location .. ".action is unknown: " .. tostring(action))
		return
	end
	if action == "play" or action == "crossfade" then
		require_string(command, "clip_id", report, location)
	end
	if action == "stop" and type(command.playback_id) ~= "number" then
		report.error(location .. ".playback_id must be a number for stop")
	end
	if action == "crossfade" then
		require_string(command, "category", report, location)
	end
	validate_duration(command, report, location)
end

local function execute_audio(narrative_context, command)
	context.signal(narrative_context, "narrative.audio", command)
	return { status = "continue" }
end

local function validate_camera(command, report, location)
	local action = require_string(command, "action", report, location)
	if not action or not CAMERA_ACTIONS[action] then
		if action then
			report.error(location .. ".action is unknown: " .. action)
		end
		return
	end
	if action == "move" then
		if type(command.x) ~= "number" or type(command.y) ~= "number" then
			report.error(location .. ".x and .y must be numbers for move")
		end
	elseif action == "zoom" and (type(command.zoom) ~= "number" or command.zoom <= 0) then
		report.error(location .. ".zoom must be a positive number for zoom")
	elseif action == "follow" then
		require_string(command, "target", report, location)
	elseif action == "shake" then
		if command.intensity ~= nil and type(command.intensity) ~= "number" then
			report.error(location .. ".intensity must be a number when provided")
		end
	end
	validate_duration(command, report, location)
end

local function execute_camera(narrative_context, command)
	context.signal(narrative_context, "narrative.camera", command)
	return { status = "continue" }
end

local function validate_sequence(command, report, location)
	require_string(command, "id", report, location)
end

local function execute_sequence(narrative_context, command)
	local external_id = "sequence:" .. command.id
	context.signal(narrative_context, "narrative.sequence", {
		id = command.id,
		external_id = external_id,
	})
	return {
		status = "wait",
		kind = "external",
		external_id = external_id,
		sequence_id = command.id,
	}
end

local function validate_interaction(command, report, location)
	require_string(command, "id", report, location)
	if type(command.enabled) ~= "boolean" then
		report.error(location .. ".enabled must be a boolean")
	end
end

local function execute_interaction(narrative_context, command)
	context.signal(narrative_context, "narrative.interaction", command)
	return { status = "continue" }
end

local function validate_fx(command, report, location)
	require_string(command, "id", report, location)
end

local function execute_fx(narrative_context, command)
	context.signal(narrative_context, "narrative.fx", command)
	return { status = "continue" }
end

---@param narrative_state table
function M.register(narrative_state)
	narrative.register_command(narrative_state, "audio", {
		execute = execute_audio,
		validate = validate_audio,
	})
	narrative.register_command(narrative_state, "camera", {
		execute = execute_camera,
		validate = validate_camera,
	})
	narrative.register_command(narrative_state, "sequence", {
		execute = execute_sequence,
		validate = validate_sequence,
	})
	narrative.register_command(narrative_state, "interaction", {
		execute = execute_interaction,
		validate = validate_interaction,
	})
	narrative.register_command(narrative_state, "fx", {
		execute = execute_fx,
		validate = validate_fx,
	})
end

return M
