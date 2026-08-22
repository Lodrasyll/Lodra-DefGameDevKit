local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local log = require("gamekit.core.log")

local M = {}

M.CONTEXT = {
	GAMEPLAY = "gameplay",
	DIALOGUE = "dialogue",
	MENU = "menu",
	CUTSCENE = "cutscene",
	DEBUG = "debug",
}

local DEFAULT_ACTIONS = {
	"confirm",
	"cancel",
	"interact",
	"menu",
	"skip",
	"pause",
	"debug",
	"up",
	"down",
	"left",
	"right",
}

local DEFAULT_CONTEXTS = {
	gameplay = { "confirm", "cancel", "interact", "menu", "pause" },
	dialogue = { "confirm", "cancel", "skip", "pause", "up", "down" },
	menu = { "confirm", "cancel", "menu", "pause", "up", "down", "left", "right" },
	cutscene = { "skip", "pause" },
	debug = { "debug", "cancel" },
}

local function clear_pressed(input_state)
	input_state.pressed = {}
end

local function add_action(input_state, action_name)
	debug.expect_non_empty_string(action_name, "action_name")
	debug.check(input_state.action_ids[action_name] == nil, "action already registered: " .. action_name)
	local action_id = hash(action_name)
	input_state.action_ids[action_name] = action_id
	input_state.action_names[action_id] = action_name
end

local function add_context(input_state, context_name, actions)
	debug.expect_non_empty_string(context_name, "context_name")
	debug.expect_type(actions, "table", "context actions")
	debug.check(input_state.contexts[context_name] == nil, "context already registered: " .. context_name)

	local allowed = {}
	for index = 1, #actions do
		local action_name = actions[index]
		debug.expect_non_empty_string(action_name, "context action")
		debug.check(input_state.action_ids[action_name] ~= nil, "unknown context action: " .. action_name)
		allowed[action_name] = true
	end
	input_state.contexts[context_name] = allowed
end

local function top_entry(input_state)
	return input_state.stack[#input_state.stack]
end

local function emit_action(input_state, action_name, action)
	if not input_state.events then
		return
	end
	event.emit(input_state.events, "input.action", {
		name = action_name,
		context = M.current_context(input_state),
		action = action,
		pressed = action.pressed == true,
		released = action.released == true,
		repeated = action.repeated == true,
		value = action.value,
		x = action.x,
		y = action.y,
	})
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")

	local input_state = {
		action_ids = {},
		action_names = {},
		contexts = {},
		stack = {},
		pressed = {},
		next_token = 1,
		events = nil,
		logger = log.new("Input", options.log_level or "debug"),
	}

	local actions = options.actions or DEFAULT_ACTIONS
	for index = 1, #actions do
		add_action(input_state, actions[index])
	end

	local contexts = options.contexts or DEFAULT_CONTEXTS
	for context_name, context_actions in pairs(contexts) do
		add_context(input_state, context_name, context_actions)
	end

	return input_state
end

---@param input_state table
---@return table
function M.service(input_state)
	return {
		name = "input",
		dependencies = {},
		api = {
			push_context = function(context_name, owner)
				return M.push_context(input_state, context_name, owner)
			end,
			pop_context = function(token, owner)
				return M.pop_context(input_state, token, owner)
			end,
			release_owner = function(owner)
				return M.release_owner(input_state, owner)
			end,
			current_context = function()
				return M.current_context(input_state)
			end,
			is_pressed = function(action_name)
				return M.is_pressed(input_state, action_name)
			end,
		},
		init = function(context)
			input_state.events = context.events
			log.info(input_state.logger, "initialized")
		end,
		shutdown = function()
			input_state.events = nil
			input_state.stack = {}
			clear_pressed(input_state)
			log.info(input_state.logger, "shutdown")
		end,
	}
end

---@param input_state table
---@param context_name string
---@param owner string
---@return number token
function M.push_context(input_state, context_name, owner)
	debug.expect_non_empty_string(context_name, "context_name")
	debug.expect_non_empty_string(owner, "owner")
	debug.check(input_state.contexts[context_name] ~= nil, "unknown input context: " .. context_name)

	local token = input_state.next_token
	input_state.next_token = token + 1
	input_state.stack[#input_state.stack + 1] = {
		token = token,
		name = context_name,
		owner = owner,
	}
	clear_pressed(input_state)
	log.debug(input_state.logger, "push", context_name, "owner", owner)
	return token
end

---@param input_state table
---@param token number
---@param owner? string
---@return boolean
function M.pop_context(input_state, token, owner)
	local entry = top_entry(input_state)
	debug.check(entry ~= nil, "input context stack is empty")
	debug.check(entry.token == token, "input contexts must be popped in stack order")
	if owner then
		debug.expect_non_empty_string(owner, "owner")
		debug.check(entry.owner == owner, "input context owner mismatch")
	end

	input_state.stack[#input_state.stack] = nil
	clear_pressed(input_state)
	log.debug(input_state.logger, "pop", entry.name, "owner", entry.owner)
	return true
end

---@param input_state table
---@param owner string
---@return number removed
function M.release_owner(input_state, owner)
	debug.expect_non_empty_string(owner, "owner")
	local retained = {}
	local removed = 0
	for index = 1, #input_state.stack do
		local entry = input_state.stack[index]
		if entry.owner == owner then
			removed = removed + 1
		else
			retained[#retained + 1] = entry
		end
	end
	input_state.stack = retained
	if removed > 0 then
		clear_pressed(input_state)
		log.debug(input_state.logger, "released", removed, "contexts for", owner)
	end
	return removed
end

---@param input_state table
---@return string|nil
function M.current_context(input_state)
	local entry = top_entry(input_state)
	return entry and entry.name or nil
end

---@param input_state table
---@param action_name string
---@return boolean
function M.is_allowed(input_state, action_name)
	local context_name = M.current_context(input_state)
	if not context_name then
		return false
	end
	return input_state.contexts[context_name][action_name] == true
end

---@param input_state table
---@param action_name string
---@return boolean
function M.is_pressed(input_state, action_name)
	debug.expect_non_empty_string(action_name, "action_name")
	return M.is_allowed(input_state, action_name) and input_state.pressed[action_name] == true
end

---@param input_state table
---@param action_id userdata
---@param action table
---@return boolean recognized
---@return boolean dispatched
function M.on_input(input_state, action_id, action)
	local action_name = input_state.action_names[action_id]
	if not action_name then
		return false, false
	end

	if action.released then
		input_state.pressed[action_name] = nil
	elseif action.pressed then
		input_state.pressed[action_name] = true
	end

	if not M.is_allowed(input_state, action_name) then
		return true, false
	end

	emit_action(input_state, action_name, action)
	return true, true
end

return M
