local context = require("gamekit.narrative.context")
local narrative = require("gamekit.narrative.narrative")

local M = {}

local function validate_scene(command, report, location)
	if type(command.scene_id) ~= "string" or command.scene_id == "" then
		report.error(location .. ".scene_id must be a non-empty string")
	end
end

local function execute_scene(narrative_context, command)
	local external_id = "scene:" .. command.scene_id
	context.signal(narrative_context, "narrative.scene_requested", {
		scene_id = command.scene_id,
		external_id = external_id,
	})
	return {
		status = "wait",
		kind = "external",
		external_id = external_id,
		scene_id = command.scene_id,
	}
end

---@param narrative_state table
function M.register(narrative_state)
	narrative.register_command(narrative_state, "scene", {
		execute = execute_scene,
		validate = validate_scene,
	})
end

return M
