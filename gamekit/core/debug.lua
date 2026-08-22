local M = {}

local function fail(message, level)
	error("[GameKit] " .. message, level or 3)
end

---@generic T
---@param value T
---@param expected_type string
---@param value_name string
---@return T
function M.expect_type(value, expected_type, value_name)
	if type(value) ~= expected_type then
		fail(string.format("%s must be a %s, got %s", value_name, expected_type, type(value)))
	end
	return value
end

---@param value string
---@param value_name string
---@return string
function M.expect_non_empty_string(value, value_name)
	M.expect_type(value, "string", value_name)
	if value == "" then
		fail(value_name .. " must not be empty")
	end
	return value
end

---@param condition boolean
---@param message string
function M.check(condition, message)
	if not condition then
		fail(message)
	end
end

return M
