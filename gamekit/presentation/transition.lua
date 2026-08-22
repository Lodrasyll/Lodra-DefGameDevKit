local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")

local M = {}

local TRANSITION_FINISHED = hash("transition_finished")

local function start_transition(transition_state, phase, callback)
	debug.expect_type(callback, "function", "callback")
	debug.check(transition_state.callback == nil, "transition is already running")
	transition_state.phase = phase
	transition_state.callback = callback
	msg.post(transition_state.gui_url, "transition_" .. phase, {
		duration = transition_state.duration,
	})
	log.debug(transition_state.logger, phase)
end

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	debug.check(options.gui_url ~= nil, "options.gui_url is required")
	local duration = options.duration or 0.25
	debug.expect_type(duration, "number", "options.duration")
	debug.check(duration >= 0, "options.duration must not be negative")
	return {
		gui_url = options.gui_url,
		duration = duration,
		phase = "idle",
		callback = nil,
		logger = log.new("Transition", options.log_level or "debug"),
	}
end

---@param transition_state table
---@return table
function M.service(transition_state)
	return {
		name = "transition",
		dependencies = {},
		api = {
			phase = function()
				return transition_state.phase
			end,
		},
		init = function()
			log.info(transition_state.logger, "initialized")
		end,
		shutdown = function()
			msg.post(transition_state.gui_url, "transition_cancel")
			transition_state.phase = "idle"
			transition_state.callback = nil
			log.info(transition_state.logger, "shutdown")
		end,
	}
end

---@param transition_state table
---@return table
function M.adapter(transition_state)
	return {
		fade_out = function(callback)
			M.fade_out(transition_state, callback)
		end,
		fade_in = function(callback)
			M.fade_in(transition_state, callback)
		end,
	}
end

---@param transition_state table
---@param callback function
function M.fade_out(transition_state, callback)
	start_transition(transition_state, "fade_out", callback)
end

---@param transition_state table
---@param callback function
function M.fade_in(transition_state, callback)
	start_transition(transition_state, "fade_in", callback)
end

---@param transition_state table
---@param message_id userdata
---@param message table
---@return boolean handled
function M.on_message(transition_state, message_id, message)
	if message_id ~= TRANSITION_FINISHED then
		return false
	end
	if message.phase ~= transition_state.phase or not transition_state.callback then
		return true
	end

	local callback = transition_state.callback
	transition_state.callback = nil
	transition_state.phase = "idle"
	callback()
	return true
end

return M
