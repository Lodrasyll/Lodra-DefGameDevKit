local debug = require("gamekit.core.debug")
local registry = require("gamekit.narrative.command_registry")

local M = {}

local function is_stable_id(value)
	return type(value) == "string" and string.match(value, "^[a-z][a-z0-9_]*$") ~= nil
end

local function collect_reachable(entry_id, adjacency)
	local reachable = {}
	local pending = { entry_id }
	local cursor = 1
	while cursor <= #pending do
		local node_id = pending[cursor]
		cursor = cursor + 1
		if node_id and not reachable[node_id] then
			reachable[node_id] = true
			local targets = adjacency[node_id] or {}
			for index = 1, #targets do
				if targets[index] and not reachable[targets[index]] then
					pending[#pending + 1] = targets[index]
				end
			end
		end
	end
	return reachable
end

local function collect_can_end(story_data, adjacency, terminal_nodes)
	local can_end = {}
	for node_id in pairs(terminal_nodes) do
		can_end[node_id] = true
	end

	local changed = true
	while changed do
		changed = false
		for node_id in pairs(story_data.nodes) do
			if not can_end[node_id] then
				local targets = adjacency[node_id] or {}
				for index = 1, #targets do
					if can_end[targets[index]] then
						can_end[node_id] = true
						changed = true
						break
					end
				end
			end
		end
	end
	return can_end
end

local function validate_command(command_registry, command, report, location, adjacency, node_id)
	if type(command) ~= "table" then
		report.error(location .. " must be a table")
		return nil
	end
	if type(command.type) ~= "string" or command.type == "" then
		report.error(location .. ".type must be a non-empty string")
		return nil
	end

	local command_spec = registry.get(command_registry, command.type)
	if not command_spec then
		report.error(location .. " uses unknown command: " .. command.type)
		return nil
	end
	if command_spec.validate then
		command_spec.validate(command, report, location)
	end
	if command_spec.targets then
		local targets = command_spec.targets(command)
		for index = 1, #targets do
			if type(targets[index]) == "string" then
				adjacency[node_id][#adjacency[node_id] + 1] = targets[index]
			end
		end
	end
	return command_spec
end

---@param command_registry table
---@param story_data table
---@param options? table
---@return table result
function M.validate(command_registry, story_data, options)
	debug.expect_type(command_registry, "table", "command_registry")
	debug.expect_type(story_data, "table", "story_data")
	options = options or {}

	local errors = {}
	local warnings = {}
	local report = {
		story = story_data,
		has_localization = options.has_localization,
		error = function(message)
			errors[#errors + 1] = message
		end,
		warn = function(message)
			warnings[#warnings + 1] = message
		end,
	}

	if not is_stable_id(story_data.id) then
		report.error("story.id must be a stable snake_case id")
	end
	if not is_stable_id(story_data.entry) then
		report.error("story.entry must be a stable snake_case id")
	end
	if type(story_data.nodes) ~= "table" then
		report.error("story.nodes must be a table")
		return { valid = false, errors = errors, warnings = warnings }
	end
	if story_data.entry and not story_data.nodes[story_data.entry] then
		report.error("story.entry targets unknown node: " .. tostring(story_data.entry))
	end

	local adjacency = {}
	local terminal_nodes = {}
	local command_ids = {}
	for node_id, node_commands in pairs(story_data.nodes) do
		adjacency[node_id] = {}
		if not is_stable_id(node_id) then
			report.error("node id must be stable snake_case: " .. tostring(node_id))
		end
		if type(node_commands) ~= "table" or #node_commands == 0 then
			report.error("node " .. tostring(node_id) .. " must contain commands")
		else
			local last_spec = nil
			for index = 1, #node_commands do
				local command = node_commands[index]
				local location = string.format("nodes.%s[%d]", tostring(node_id), index)
				last_spec = validate_command(
					command_registry,
					command,
					report,
					location,
					adjacency,
					node_id
				)
				if type(command) == "table" and type(command.id) == "string" then
					if command_ids[command.id] then
						report.error(location .. ".id duplicates " .. command_ids[command.id] .. ": " .. command.id)
					else
						command_ids[command.id] = location
					end
				end
				if last_spec and last_spec.terminal then
					terminal_nodes[node_id] = true
				end
			end
			if last_spec and not last_spec.terminal and not last_spec.non_fallthrough then
				report.error("node " .. node_id .. " falls off the end without End or a branch")
			end
		end
	end

	if story_data.entry and story_data.nodes[story_data.entry] then
		local reachable = collect_reachable(story_data.entry, adjacency)
		local can_end = collect_can_end(story_data, adjacency, terminal_nodes)
		for node_id in pairs(story_data.nodes) do
			if not reachable[node_id] then
				report.warn("node is unreachable: " .. node_id)
			elseif not can_end[node_id] then
				report.error("node has no path to End (loop risk): " .. node_id)
			end
		end
	end

	return {
		valid = #errors == 0,
		errors = errors,
		warnings = warnings,
	}
end

return M
