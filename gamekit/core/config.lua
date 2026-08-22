local debug = require("gamekit.core.debug")

local M = {}

local function copy(source)
	local result = {}
	for key, value in pairs(source) do
		result[key] = value
	end
	return result
end

---@param defaults? table
---@return table
function M.new(defaults)
	defaults = defaults or {}
	debug.expect_type(defaults, "table", "defaults")
	return {
		values = copy(defaults),
	}
end

---@param config_state table
---@param key string
---@param fallback? any
---@return any
function M.get(config_state, key, fallback)
	debug.expect_non_empty_string(key, "key")
	local value = config_state.values[key]
	if value == nil then
		return fallback
	end
	return value
end

---@param config_state table
---@param key string
---@param value any
function M.set(config_state, key, value)
	debug.expect_non_empty_string(key, "key")
	config_state.values[key] = value
end

---@param config_state table
---@param key string
---@return boolean
function M.has(config_state, key)
	debug.expect_non_empty_string(key, "key")
	return config_state.values[key] ~= nil
end

---@param config_state table
---@param values table
function M.merge(config_state, values)
	debug.expect_type(values, "table", "values")
	for key, value in pairs(values) do
		M.set(config_state, key, value)
	end
end

---@param config_state table
---@return table
function M.snapshot(config_state)
	return copy(config_state.values)
end

return M
