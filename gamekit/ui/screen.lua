local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")

local M = {}

local function make_message(screen, model)
	local message = { screen_id = screen.id }
	for key, value in pairs(model or {}) do
		message[key] = value
	end
	return message
end

local function default_show(screen, model)
	msg.post(screen.url, "screen_show", make_message(screen, model))
end

local function default_hide(screen)
	msg.post(screen.url, "screen_hide", { screen_id = screen.id })
end

local function default_update(screen, model)
	msg.post(screen.url, "screen_model", make_message(screen, model))
end

local function make_backend(backend)
	backend = backend or {}
	return {
		show = backend.show or default_show,
		hide = backend.hide or default_hide,
		update = backend.update or default_update,
	}
end

local function top_entry(screen_state)
	return screen_state.stack[#screen_state.stack]
end

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	debug.expect_type(options.push_input_context, "function", "push_input_context")
	debug.expect_type(options.pop_input_context, "function", "pop_input_context")
	return {
		screens = {},
		stack = {},
		push_input_context = options.push_input_context,
		pop_input_context = options.pop_input_context,
		backend = make_backend(options.backend),
		logger = log.new("Screen", options.log_level or "debug"),
	}
end

---@param screen_state table
---@param screen_id string
---@param definition table
function M.register(screen_state, screen_id, definition)
	debug.expect_non_empty_string(screen_id, "screen_id")
	debug.expect_type(definition, "table", "screen definition")
	debug.check(definition.url ~= nil, "screen.url is required")
	debug.expect_non_empty_string(definition.context, "screen.context")
	debug.check(screen_state.screens[screen_id] == nil, "screen already registered: " .. screen_id)
	screen_state.screens[screen_id] = {
		id = screen_id,
		url = definition.url,
		context = definition.context,
		modal = definition.modal == true,
		owner = definition.owner or ("screen." .. screen_id),
	}
end

---@param screen_state table
---@param screen_id string
---@param model? table
---@return table entry
function M.show(screen_state, screen_id, model)
	local screen = screen_state.screens[screen_id]
	debug.check(screen ~= nil, "unknown screen: " .. tostring(screen_id))
	local current = top_entry(screen_state)
	if current and current.screen.id == screen_id then
		current.model = model or current.model
		screen_state.backend.update(screen, current.model)
		return current
	end
	local token = screen_state.push_input_context(screen.context, screen.owner)
	local entry = {
		screen = screen,
		input_token = token,
		model = model or {},
	}
	screen_state.stack[#screen_state.stack + 1] = entry
	screen_state.backend.show(screen, entry.model)
	log.debug(screen_state.logger, "show", screen_id)
	return entry
end

---@param screen_state table
---@param screen_id? string
---@return boolean
function M.hide(screen_state, screen_id)
	local entry = top_entry(screen_state)
	if not entry then
		return false
	end
	if screen_id then
		debug.check(entry.screen.id == screen_id, "screens must be hidden in stack order")
	end
	screen_state.backend.hide(entry.screen)
	screen_state.pop_input_context(entry.input_token, entry.screen.owner)
	screen_state.stack[#screen_state.stack] = nil
	log.debug(screen_state.logger, "hide", entry.screen.id)
	return true
end

---@param screen_state table
---@param screen_id string
---@param model table
---@return boolean
function M.update_model(screen_state, screen_id, model)
	for index = #screen_state.stack, 1, -1 do
		local entry = screen_state.stack[index]
		if entry.screen.id == screen_id then
			entry.model = model
			screen_state.backend.update(entry.screen, model)
			return true
		end
	end
	return false
end

---@param screen_state table
---@return string|nil
function M.current(screen_state)
	local entry = top_entry(screen_state)
	return entry and entry.screen.id or nil
end

---@param screen_state table
---@return boolean
function M.is_modal(screen_state)
	local entry = top_entry(screen_state)
	return entry and entry.screen.modal or false
end

---@param screen_state table
---@return table
function M.service(screen_state)
	return {
		name = "screen",
		dependencies = { "input" },
		api = {
			show = function(screen_id, model)
				return M.show(screen_state, screen_id, model)
			end,
			hide = function(screen_id)
				return M.hide(screen_state, screen_id)
			end,
			update_model = function(screen_id, model)
				return M.update_model(screen_state, screen_id, model)
			end,
			current = function()
				return M.current(screen_state)
			end,
			is_modal = function()
				return M.is_modal(screen_state)
			end,
		},
		init = function()
			log.info(screen_state.logger, "initialized")
		end,
		shutdown = function()
			while M.hide(screen_state) do
			end
			log.info(screen_state.logger, "shutdown")
		end,
	}
end

return M
