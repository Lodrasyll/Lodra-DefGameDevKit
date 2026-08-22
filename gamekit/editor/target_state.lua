local M = {}

local target_status = "unknown"
local target_url = nil

---@param status "unknown"|"running"|"stopped"
---@param url? string
function M.set(status, url)
	target_status = status
	target_url = url
end

---@return string status
function M.status()
	return target_status
end

---@return string|nil url
function M.url()
	return target_url
end

return M
