local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local log = require("gamekit.core.log")

local M = {}

M.DOMAIN = {
	GLOBAL = "global",
	SCENE = "scene",
	RUNTIME = "runtime",
}

local function copy_value(value, seen)
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, child in pairs(value) do
		result[copy_value(key, seen)] = copy_value(child, seen)
	end
	return result
end

local function split_path(path)
	debug.expect_non_empty_string(path, "path")
	local segments = {}
	for segment in string.gmatch(path, "[^.]+") do
		segments[#segments + 1] = segment
	end
	debug.check(#segments > 0, "path must contain at least one segment")
	return segments
end

local function require_domain(state_state, domain_name)
	debug.expect_non_empty_string(domain_name, "domain_name")
	local domain = state_state.domains[domain_name]
	debug.check(domain ~= nil, "unknown state domain: " .. domain_name)
	return domain
end

local function resolve_parent(domain, segments, create)
	local current = domain
	for index = 1, #segments - 1 do
		local key = segments[index]
		local child = current[key]
		if child == nil then
			if not create then
				return nil
			end
			child = {}
			current[key] = child
		end
		debug.check(type(child) == "table", "state path crosses a non-table value at: " .. key)
		current = child
	end
	return current
end

local function emit_changed(state_state, domain_name, path, value, previous)
	if not state_state.events then
		return
	end
	event.emit(state_state.events, "state.changed", {
		domain = domain_name,
		path = path,
		value = value,
		previous = previous,
	})
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")
	local defaults = options.defaults or {}
	debug.expect_type(defaults, "table", "defaults")

	local normalized_defaults = {
		global = copy_value(defaults.global or {}),
		scene = copy_value(defaults.scene or {}),
		runtime = copy_value(defaults.runtime or {}),
	}
	return {
		domains = copy_value(normalized_defaults),
		defaults = normalized_defaults,
		events = nil,
		track_play_time = options.track_play_time == true,
		paused = false,
		logger = log.new("State", options.log_level or "debug"),
	}
end

---@param state_state table
---@return table
function M.service(state_state)
	return {
		name = "state",
		dependencies = {},
		api = {
			get = function(domain_name, path, default_value)
				return M.get(state_state, domain_name, path, default_value)
			end,
			set = function(domain_name, path, value)
				return M.set(state_state, domain_name, path, value)
			end,
			has = function(domain_name, path)
				return M.has(state_state, domain_name, path)
			end,
			remove = function(domain_name, path)
				return M.remove(state_state, domain_name, path)
			end,
			snapshot_persistent = function()
				return M.snapshot_persistent(state_state)
			end,
			restore_persistent = function(snapshot)
				return M.restore_persistent(state_state, snapshot)
			end,
			set_paused = function(paused)
				M.set_paused(state_state, paused)
			end,
		},
		init = function(context)
			state_state.events = context.events
			log.info(state_state.logger, "initialized")
		end,
		update = function(_, dt)
			if state_state.track_play_time and not state_state.paused then
				local play_time = state_state.domains.global.play_time or 0
				state_state.domains.global.play_time = play_time + dt
			end
		end,
		shutdown = function()
			state_state.events = nil
			state_state.paused = false
			log.info(state_state.logger, "shutdown")
		end,
	}
end

---@param state_state table
---@param paused boolean
function M.set_paused(state_state, paused)
	state_state.paused = paused == true
end

---@param state_state table
---@param domain_name string
---@param path string
---@param default_value? any
---@return any
function M.get(state_state, domain_name, path, default_value)
	local domain = require_domain(state_state, domain_name)
	local segments = split_path(path)
	local parent = resolve_parent(domain, segments, false)
	if not parent then
		return default_value
	end
	local value = parent[segments[#segments]]
	if value == nil then
		return default_value
	end
	return value
end

---@param state_state table
---@param domain_name string
---@param path string
---@param value any
---@return any previous
function M.set(state_state, domain_name, path, value)
	debug.check(value ~= nil, "state.set value must not be nil; use state.remove")
	local domain = require_domain(state_state, domain_name)
	local segments = split_path(path)
	local parent = resolve_parent(domain, segments, true)
	local key = segments[#segments]
	local previous = parent[key]
	parent[key] = value
	emit_changed(state_state, domain_name, path, value, previous)
	return previous
end

---@param state_state table
---@param domain_name string
---@param path string
---@return boolean
function M.has(state_state, domain_name, path)
	local marker = {}
	return M.get(state_state, domain_name, path, marker) ~= marker
end

---@param state_state table
---@param domain_name string
---@param path string
---@return any previous
function M.remove(state_state, domain_name, path)
	local domain = require_domain(state_state, domain_name)
	local segments = split_path(path)
	local parent = resolve_parent(domain, segments, false)
	if not parent then
		return nil
	end
	local key = segments[#segments]
	local previous = parent[key]
	parent[key] = nil
	if previous ~= nil then
		emit_changed(state_state, domain_name, path, nil, previous)
	end
	return previous
end

---@param state_state table
---@param domain_name string
function M.reset_domain(state_state, domain_name)
	require_domain(state_state, domain_name)
	state_state.domains[domain_name] = copy_value(state_state.defaults[domain_name])
	if state_state.events then
		event.emit(state_state.events, "state.domain_reset", { domain = domain_name })
	end
end

---@param state_state table
---@return table
function M.snapshot_persistent(state_state)
	return {
		global = copy_value(state_state.domains.global),
		scene = copy_value(state_state.domains.scene),
	}
end

---@param state_state table
---@param snapshot table
function M.restore_persistent(state_state, snapshot)
	debug.expect_type(snapshot, "table", "snapshot")
	debug.expect_type(snapshot.global, "table", "snapshot.global")
	debug.expect_type(snapshot.scene, "table", "snapshot.scene")
	state_state.domains.global = copy_value(snapshot.global)
	state_state.domains.scene = copy_value(snapshot.scene)
	state_state.domains.runtime = copy_value(state_state.defaults.runtime)
	if state_state.events then
		event.emit(state_state.events, "state.restored", {
			global = state_state.domains.global,
			scene = state_state.domains.scene,
		})
	end
end

return M
