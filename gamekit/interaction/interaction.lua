local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")

local M = {}

local function get_position(instance)
	if instance.get_position then
		return instance.get_position()
	end
	return instance.position
end

local function squared_distance(a, b)
	local x = a.x - b.x
	local y = a.y - b.y
	local z = a.z - b.z
	return x * x + y * y + z * z
end

local function can_activate(interaction_state, instance, actor)
	if not instance.enabled then
		return false
	end
	local kind = interaction_state.kinds[instance.kind]
	if not kind then
		return false
	end
	if kind.can_activate then
		return kind.can_activate(instance, actor) == true
	end
	return true
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	return {
		kinds = {},
		instances = {},
		order = {},
		on_activated = options.on_activated,
		logger = log.new("Interaction", options.log_level or "debug"),
	}
end

---@param interaction_state table
---@param kind_id any
---@param definition table
function M.register_kind(interaction_state, kind_id, definition)
	debug.check(kind_id ~= nil, "kind_id is required")
	debug.expect_type(definition, "table", "interaction kind")
	debug.expect_type(definition.activate, "function", "interaction kind.activate")
	debug.check(interaction_state.kinds[kind_id] == nil, "interaction kind already registered")
	interaction_state.kinds[kind_id] = definition
end

---@param interaction_state table
---@param instance table
function M.register(interaction_state, instance)
	debug.expect_type(instance, "table", "interaction instance")
	debug.check(instance.id ~= nil, "interaction instance.id is required")
	debug.check(instance.kind ~= nil, "interaction instance.kind is required")
	debug.check(interaction_state.kinds[instance.kind] ~= nil, "unknown interaction kind")
	debug.check(interaction_state.instances[instance.id] == nil, "interaction instance already registered")
	debug.check(instance.position ~= nil or instance.get_position ~= nil, "interaction position is required")
	instance.radius = instance.radius or 96
	instance.priority = instance.priority or 0
	instance.enabled = instance.enabled ~= false
	interaction_state.instances[instance.id] = instance
	interaction_state.order[#interaction_state.order + 1] = instance.id
	log.debug(interaction_state.logger, "register", tostring(instance.id))
end

---@param interaction_state table
---@param instance_id any
---@return boolean
function M.unregister(interaction_state, instance_id)
	if not interaction_state.instances[instance_id] then
		return false
	end
	interaction_state.instances[instance_id] = nil
	for index = #interaction_state.order, 1, -1 do
		if interaction_state.order[index] == instance_id then
			table.remove(interaction_state.order, index)
			break
		end
	end
	log.debug(interaction_state.logger, "unregister", tostring(instance_id))
	return true
end

---@param interaction_state table
---@param instance_id any
---@param enabled boolean
---@return boolean
function M.set_enabled(interaction_state, instance_id, enabled)
	local instance = interaction_state.instances[instance_id]
	if not instance then
		return false
	end
	instance.enabled = enabled == true
	return true
end

---@param interaction_state table
---@param actor table
---@param filter? table
---@return table|nil
function M.find_best(interaction_state, actor, filter)
	debug.expect_type(actor, "table", "actor")
	debug.check(actor.position ~= nil, "actor.position is required")
	filter = filter or {}
	local best = nil
	local best_distance = math.huge
	for index = 1, #interaction_state.order do
		local instance = interaction_state.instances[interaction_state.order[index]]
		if instance and (not filter.kind or instance.kind == filter.kind) and can_activate(interaction_state, instance, actor) then
			local distance = squared_distance(actor.position, get_position(instance))
			local radius = math.min(actor.radius or math.huge, instance.radius)
			if distance <= radius * radius then
				local has_priority = not best or instance.priority > best.priority
				local same_priority_nearer = best and instance.priority == best.priority and distance < best_distance
				if has_priority or same_priority_nearer then
					best = instance
					best_distance = distance
				end
			end
		end
	end
	return best
end

---@param interaction_state table
---@param instance_id any
---@param actor table
---@return boolean
---@return any
function M.activate(interaction_state, instance_id, actor)
	local instance = interaction_state.instances[instance_id]
	if not instance then
		return false, "unknown interaction"
	end
	if not can_activate(interaction_state, instance, actor) then
		return false, "interaction is unavailable"
	end
	local result = interaction_state.kinds[instance.kind].activate(instance, actor)
	if interaction_state.on_activated then
		interaction_state.on_activated(instance, actor, result)
	end
	log.info(interaction_state.logger, "activate", tostring(instance_id))
	return true, result
end

---@param interaction_state table
---@param actor table
---@param filter? table
---@return boolean
---@return any
function M.activate_best(interaction_state, actor, filter)
	local instance = M.find_best(interaction_state, actor, filter)
	if not instance then
		return false, "no interaction in range"
	end
	return M.activate(interaction_state, instance.id, actor)
end

---@param interaction_state table
---@return table
function M.service(interaction_state)
	return {
		name = "interaction",
		dependencies = { "state" },
		api = {
			register = function(instance)
				M.register(interaction_state, instance)
			end,
			unregister = function(instance_id)
				return M.unregister(interaction_state, instance_id)
			end,
			set_enabled = function(instance_id, enabled)
				return M.set_enabled(interaction_state, instance_id, enabled)
			end,
			find_best = function(actor, filter)
				return M.find_best(interaction_state, actor, filter)
			end,
			activate = function(instance_id, actor)
				return M.activate(interaction_state, instance_id, actor)
			end,
			activate_best = function(actor, filter)
				return M.activate_best(interaction_state, actor, filter)
			end,
		},
		init = function()
			log.info(interaction_state.logger, "initialized")
		end,
		shutdown = function()
			interaction_state.instances = {}
			interaction_state.order = {}
			log.info(interaction_state.logger, "shutdown")
		end,
	}
end

return M
