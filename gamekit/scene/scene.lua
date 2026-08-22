local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local log = require("gamekit.core.log")

local M = {}

local PROXY_LOADED = hash("proxy_loaded")
local PROXY_UNLOADED = hash("proxy_unloaded")

local begin_fade_out

local function urls_equal(first, second)
	return first
		and second
		and first.socket == second.socket
		and first.path == second.path
		and first.fragment == second.fragment
end

local function begin_load(scene_state, scene_id)
	local proxy = scene_state.registry[scene_id]
	debug.check(proxy ~= nil, "unknown scene: " .. tostring(scene_id))

	scene_state.phase = "loading"
	scene_state.loading_id = scene_id
	scene_state.loading_proxy = proxy
	log.info(scene_state.logger, "loading", scene_id)
	msg.post(proxy, "async_load")
end

local function begin_unload(scene_state)
	scene_state.phase = "unloading"
	scene_state.unloading_id = scene_state.current_id
	scene_state.unloading_proxy = scene_state.current_proxy
	scene_state.current_id = nil
	scene_state.current_proxy = nil
	log.info(scene_state.logger, "unloading", scene_state.unloading_id)
	msg.post(scene_state.unloading_proxy, "unload")
end

local function finish_activation(scene_state, loaded_id, loaded_proxy)
	if scene_state.current_id ~= loaded_id or not urls_equal(scene_state.current_proxy, loaded_proxy) then
		return
	end

	scene_state.phase = "active"
	log.info(scene_state.logger, "active", loaded_id)
	event.emit(scene_state.events, "scene.changed", {
		current = loaded_id,
		previous = scene_state.previous_id,
	})
	scene_state.previous_id = loaded_id

	if scene_state.requested_id and scene_state.requested_id ~= loaded_id then
		begin_fade_out(scene_state)
	end
end

local function begin_fade_in(scene_state, loaded_id, loaded_proxy)
	scene_state.phase = "fading_in"
	if scene_state.transition then
		scene_state.transition.fade_in(function()
			finish_activation(scene_state, loaded_id, loaded_proxy)
		end)
	else
		finish_activation(scene_state, loaded_id, loaded_proxy)
	end
end

local function finish_fade_out(scene_state)
	if scene_state.current_id then
		begin_unload(scene_state)
	elseif scene_state.requested_id then
		begin_load(scene_state, scene_state.requested_id)
	else
		scene_state.phase = "idle"
	end
end

begin_fade_out = function(scene_state)
	scene_state.phase = "fading_out"
	log.info(scene_state.logger, "fading out", scene_state.current_id or "empty")
	if scene_state.transition then
		scene_state.transition.fade_out(function()
			finish_fade_out(scene_state)
		end)
	else
		finish_fade_out(scene_state)
	end
end

local function handle_loaded(scene_state, sender)
	if not urls_equal(sender, scene_state.loading_proxy) then
		return false
	end

	local loaded_id = scene_state.loading_id
	scene_state.loading_id = nil
	scene_state.loading_proxy = nil

	if scene_state.requested_id ~= loaded_id then
		scene_state.phase = "unloading"
		scene_state.unloading_id = loaded_id
		scene_state.unloading_proxy = sender
		log.info(scene_state.logger, "discarding superseded scene", loaded_id)
		msg.post(sender, "unload")
		return true
	end

	msg.post(sender, "init")
	msg.post(sender, "enable")
	if scene_state.paused then
		msg.post(sender, "set_time_step", { factor = 0, mode = 0 })
	end
	scene_state.current_id = loaded_id
	scene_state.current_proxy = sender
	scene_state.requested_id = nil
	begin_fade_in(scene_state, loaded_id, sender)
	return true
end

local function handle_unloaded(scene_state, sender)
	if not urls_equal(sender, scene_state.unloading_proxy) then
		return false
	end

	local unloaded_id = scene_state.unloading_id
	scene_state.phase = "idle"
	scene_state.unloading_id = nil
	scene_state.unloading_proxy = nil
	log.info(scene_state.logger, "unloaded", unloaded_id)
	event.emit(scene_state.events, "scene.unloaded", { scene = unloaded_id })

	if scene_state.requested_id then
		begin_load(scene_state, scene_state.requested_id)
	end
	return true
end

---@param proxy_registry table<string, userdata>
---@param options? table
---@return table
function M.new(proxy_registry, options)
	debug.expect_type(proxy_registry, "table", "proxy_registry")
	options = options or {}

	for scene_id, proxy in pairs(proxy_registry) do
		debug.expect_non_empty_string(scene_id, "scene_id")
		debug.check(proxy ~= nil, "proxy must exist for scene: " .. scene_id)
	end
	if options.transition then
		debug.expect_type(options.transition, "table", "options.transition")
		debug.expect_type(options.transition.fade_out, "function", "options.transition.fade_out")
		debug.expect_type(options.transition.fade_in, "function", "options.transition.fade_in")
	end

	return {
		registry = proxy_registry,
		logger = log.new("Scene", options.log_level or "debug"),
		events = nil,
		transition = options.transition,
		phase = "idle",
		current_id = nil,
		current_proxy = nil,
		previous_id = nil,
		requested_id = nil,
		loading_id = nil,
		loading_proxy = nil,
		unloading_id = nil,
		unloading_proxy = nil,
		paused = false,
	}
end

---@param scene_state table
---@return table
function M.service(scene_state)
	return {
		name = "scene",
		dependencies = scene_state.transition and { "transition" } or {},
		api = {
			go_to = function(scene_id)
				return M.go_to(scene_state, scene_id)
			end,
			current = function()
				return M.current(scene_state)
			end,
			phase = function()
				return scene_state.phase
			end,
			set_paused = function(paused)
				return M.set_paused(scene_state, paused)
			end,
			is_paused = function()
				return scene_state.paused
			end,
		},
		init = function(context)
			scene_state.events = context.events
			log.info(scene_state.logger, "initialized")
		end,
		shutdown = function()
			log.info(scene_state.logger, "shutdown")
			scene_state.events = nil
			scene_state.phase = "idle"
			scene_state.current_id = nil
			scene_state.current_proxy = nil
			scene_state.requested_id = nil
			scene_state.loading_id = nil
			scene_state.loading_proxy = nil
			scene_state.unloading_id = nil
			scene_state.unloading_proxy = nil
			scene_state.paused = false
		end,
	}
end

---@param scene_state table
---@param scene_id string
---@return boolean accepted
function M.go_to(scene_state, scene_id)
	debug.expect_non_empty_string(scene_id, "scene_id")
	debug.check(scene_state.registry[scene_id] ~= nil, "unknown scene: " .. scene_id)

	if scene_state.phase == "active" and scene_state.current_id == scene_id then
		return false
	end

	scene_state.requested_id = scene_id
	if scene_state.phase == "idle" then
		begin_load(scene_state, scene_id)
	elseif scene_state.phase == "active" then
		begin_fade_out(scene_state)
	else
		log.info(scene_state.logger, "queued", scene_id, "during", scene_state.phase)
	end
	return true
end

---@param scene_state table
---@param message_id userdata
---@param sender userdata
---@return boolean handled
function M.on_message(scene_state, message_id, sender)
	if message_id == PROXY_LOADED then
		return handle_loaded(scene_state, sender)
	end
	if message_id == PROXY_UNLOADED then
		return handle_unloaded(scene_state, sender)
	end
	return false
end

---@param scene_state table
---@return string|nil
function M.current(scene_state)
	return scene_state.current_id
end

---@param scene_state table
---@param paused boolean
---@return boolean changed
function M.set_paused(scene_state, paused)
	paused = paused == true
	if scene_state.paused == paused then
		return false
	end
	scene_state.paused = paused
	if scene_state.current_proxy then
		if paused then
			msg.post(scene_state.current_proxy, "set_time_step", { factor = 0, mode = 0 })
		else
			msg.post(scene_state.current_proxy, "set_time_step", { factor = 1, mode = 1 })
		end
	end
	event.emit(scene_state.events, "scene.pause_changed", { paused = paused })
	log.info(scene_state.logger, paused and "paused" or "resumed")
	return true
end

return M
