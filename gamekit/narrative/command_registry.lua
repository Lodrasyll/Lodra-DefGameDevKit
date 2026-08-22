local debug = require("gamekit.core.debug")

local M = {}

---@return table
function M.new()
	return {
		by_name = {},
		order = {},
	}
end

---@param registry table
---@param command_name string
---@param command_spec table
function M.register(registry, command_name, command_spec)
	debug.expect_non_empty_string(command_name, "command_name")
	debug.expect_type(command_spec, "table", "command_spec")
	debug.expect_type(command_spec.execute, "function", "command_spec.execute")
	debug.check(registry.by_name[command_name] == nil, "narrative command already registered: " .. command_name)
	registry.by_name[command_name] = command_spec
	registry.order[#registry.order + 1] = command_name
end

---@param registry table
---@param command_name string
---@return table|nil
function M.get(registry, command_name)
	return registry.by_name[command_name]
end

---@param registry table
---@param command_name string
---@return boolean
function M.has(registry, command_name)
	return registry.by_name[command_name] ~= nil
end

return M
