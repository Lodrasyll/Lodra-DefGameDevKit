local debug = require("gamekit.core.debug")

local M = {}

local LEVELS = {
	debug = 1,
	info = 2,
	warn = 3,
	error = 4,
	none = 5,
}

local function write(logger, level, ...)
	if LEVELS[level] < logger.minimum_level then
		return
	end

	local parts = {}
	for index = 1, select("#", ...) do
		parts[index] = tostring(select(index, ...))
	end

	print(string.format(
		"[GameKit][%s][%s] %s",
		string.upper(level),
		logger.scope,
		table.concat(parts, " ")
	))
end

---@param scope string
---@param minimum_level? "debug"|"info"|"warn"|"error"|"none"
---@return table
function M.new(scope, minimum_level)
	debug.expect_non_empty_string(scope, "scope")
	minimum_level = minimum_level or "debug"
	debug.check(LEVELS[minimum_level] ~= nil, "unknown log level: " .. tostring(minimum_level))

	return {
		scope = scope,
		minimum_level = LEVELS[minimum_level],
	}
end

---@param logger table
---@param ... any
function M.debug(logger, ...)
	write(logger, "debug", ...)
end

---@param logger table
---@param ... any
function M.info(logger, ...)
	write(logger, "info", ...)
end

---@param logger table
---@param ... any
function M.warn(logger, ...)
	write(logger, "warn", ...)
end

---@param logger table
---@param ... any
function M.error(logger, ...)
	write(logger, "error", ...)
end

return M
