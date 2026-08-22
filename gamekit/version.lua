local M = {}

M.MAJOR = 1
M.MINOR = 0
M.PATCH = 0
M.STRING = "1.0.0"
M.API_LEVEL = 1

---@param required_major number
---@param required_minor? number
---@return boolean compatible
function M.is_compatible(required_major, required_minor)
	assert(type(required_major) == "number", "required_major must be a number")
	assert(required_minor == nil or type(required_minor) == "number", "required_minor must be a number or nil")
	if M.MAJOR ~= required_major then
		return false
	end
	return required_minor == nil or M.MINOR >= required_minor
end

return M
