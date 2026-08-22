local debug = require("gamekit.core.debug")

local M = {}

local function compact(bus, event_name)
	local listeners = bus.listeners[event_name]
	if not listeners then
		return
	end

	local active = {}
	for index = 1, #listeners do
		local listener = listeners[index]
		if listener.active then
			active[#active + 1] = listener
		else
			bus.tokens[listener.token] = nil
		end
	end

	if #active == 0 then
		bus.listeners[event_name] = nil
	else
		bus.listeners[event_name] = active
	end
	bus.pending_compaction[event_name] = nil
end

local function compact_pending(bus)
	for event_name in pairs(bus.pending_compaction) do
		compact(bus, event_name)
	end
end

---@return table
function M.new()
	return {
		next_token = 1,
		listeners = {},
		tokens = {},
		emitting = 0,
		pending_compaction = {},
	}
end

---@param bus table
---@param event_name string
---@param callback fun(payload: any)
---@return number token
function M.on(bus, event_name, callback)
	debug.expect_non_empty_string(event_name, "event_name")
	debug.expect_type(callback, "function", "callback")

	local token = bus.next_token
	bus.next_token = token + 1

	local listener = {
		token = token,
		callback = callback,
		active = true,
	}
	local listeners = bus.listeners[event_name]
	if not listeners then
		listeners = {}
		bus.listeners[event_name] = listeners
	end
	listeners[#listeners + 1] = listener
	bus.tokens[token] = {
		event_name = event_name,
		listener = listener,
	}
	return token
end

---@param bus table
---@param token number
---@return boolean removed
function M.off(bus, token)
	local registration = bus.tokens[token]
	if not registration then
		return false
	end

	registration.listener.active = false
	bus.pending_compaction[registration.event_name] = true
	if bus.emitting == 0 then
		compact(bus, registration.event_name)
	end
	return true
end

---@param bus table
---@param event_name string
---@param payload? any
---@return number delivered
function M.emit(bus, event_name, payload)
	debug.expect_non_empty_string(event_name, "event_name")
	local listeners = bus.listeners[event_name]
	if not listeners then
		return 0
	end

	bus.emitting = bus.emitting + 1
	local delivered = 0
	local callback_error = nil
	for index = 1, #listeners do
		local listener = listeners[index]
		if listener.active then
			local ok, failure = pcall(listener.callback, payload)
			if not ok then
				callback_error = failure
				break
			end
			delivered = delivered + 1
		end
	end
	bus.emitting = bus.emitting - 1

	if bus.emitting == 0 then
		compact_pending(bus)
	end
	if callback_error then
		error(string.format("[GameKit] event '%s' listener failed: %s", event_name, tostring(callback_error)), 2)
	end
	return delivered
end

---@param bus table
---@param event_name? string
function M.clear(bus, event_name)
	if event_name then
		debug.expect_non_empty_string(event_name, "event_name")
		local listeners = bus.listeners[event_name]
		if listeners then
			for index = 1, #listeners do
				listeners[index].active = false
			end
			bus.pending_compaction[event_name] = true
		end
	else
		for name, listeners in pairs(bus.listeners) do
			for index = 1, #listeners do
				listeners[index].active = false
			end
			bus.pending_compaction[name] = true
		end
	end

	if bus.emitting == 0 then
		compact_pending(bus)
	end
end

---@param bus table
---@param event_name string
---@return number
function M.listener_count(bus, event_name)
	local listeners = bus.listeners[event_name]
	if not listeners then
		return 0
	end

	local count = 0
	for index = 1, #listeners do
		if listeners[index].active then
			count = count + 1
		end
	end
	return count
end

return M
