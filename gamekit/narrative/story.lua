local debug = require("gamekit.core.debug")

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

---@param story_data table
---@return table
function M.load(story_data)
	debug.expect_type(story_data, "table", "story_data")
	local loaded = copy_value(story_data)
	if type(loaded.nodes) == "table" then
		for _, commands in pairs(loaded.nodes) do
			if type(commands) == "table" then
				for index = 1, #commands do
					local command = commands[index]
					if type(command) == "table" and type(command.type) == "string" then
						command.type = string.lower(command.type)
					end
				end
			end
		end
	end
	return loaded
end

---@param loaded_story table
---@param node_id string
---@return table|nil
function M.node(loaded_story, node_id)
	return loaded_story.nodes and loaded_story.nodes[node_id] or nil
end

return M
