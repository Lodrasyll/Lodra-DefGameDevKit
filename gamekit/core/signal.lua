local event = require("gamekit.core.event")

local M = {}

local SIGNAL_EVENT = "signal"

---@return table
function M.new()
	return {
		bus = event.new(),
	}
end

---@param signal_state table
---@param callback fun(payload: any)
---@return number token
function M.connect(signal_state, callback)
	return event.on(signal_state.bus, SIGNAL_EVENT, callback)
end

---@param signal_state table
---@param token number
---@return boolean
function M.disconnect(signal_state, token)
	return event.off(signal_state.bus, token)
end

---@param signal_state table
---@param payload? any
---@return number
function M.emit(signal_state, payload)
	return event.emit(signal_state.bus, SIGNAL_EVENT, payload)
end

---@param signal_state table
function M.clear(signal_state)
	event.clear(signal_state.bus)
end

return M
