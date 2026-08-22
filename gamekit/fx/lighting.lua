local debug = require("gamekit.core.debug")
local sequence = require("gamekit.sequence.sequence")

local M = {}

local MAX_LIGHTS = 4

local QUALITY_LIMIT = {
	low = 1,
	medium = 2,
	high = 4,
}

local function copy_color(color)
	return vmath.vector4(color.x, color.y, color.z, color.w)
end

local function copy_position(position)
	return vmath.vector3(position.x, position.y, position.z)
end

local function validate_number(value, minimum, maximum, label)
	debug.expect_type(value, "number", label)
	debug.check(
		value >= minimum and value <= maximum,
		string.format("%s must be between %s and %s", label, minimum, maximum)
	)
end

local function validate_space(space)
	debug.check(space == "world" or space == "screen", "light space must be world or screen")
end

local function default_backend()
	return {
		apply = function(model)
			msg.post("@render:", "gamekit_lighting_model", {
				active = model.active,
				settings = model.settings,
				ambient_color = model.ambient_color,
				light_position_0 = model.light_position_0,
				light_position_1 = model.light_position_1,
				light_position_2 = model.light_position_2,
				light_position_3 = model.light_position_3,
				light_color_0 = model.light_color_0,
				light_color_1 = model.light_color_1,
				light_color_2 = model.light_color_2,
				light_color_3 = model.light_color_3,
			})
		end,
		clear = function()
			msg.post("@render:", "gamekit_lighting_clear")
		end,
	}
end

local function default_viewport_size()
	return window.get_size()
end

local function require_light(lighting_state, light_id)
	local light = lighting_state.lights[light_id]
	debug.check(light ~= nil, "unknown light: " .. tostring(light_id))
	return light
end

local function screen_light(lighting_state, light)
	if light.space == "screen" then
		return light.position.x, light.position.y, light.radius
	end
	debug.check(lighting_state.world_to_screen ~= nil, "world-space lights require world_to_screen")
	local width, height = lighting_state.viewport_size()
	debug.check(width > 0 and height > 0, "lighting viewport must have positive size")
	local center = lighting_state.world_to_screen(light.position)
	local radius_point = lighting_state.world_to_screen(
		light.position + vmath.vector3(light.radius, 0, 0)
	)
	local radius_pixels = math.abs(radius_point.x - center.x)
	return center.x / width, center.y / height, radius_pixels / height
end

local function selected_lights(lighting_state)
	local selected = {}
	for _, light in pairs(lighting_state.lights) do
		if light.enabled then
			selected[#selected + 1] = light
		end
	end
	table.sort(selected, function(left, right)
		if left.priority == right.priority then
			return left.order < right.order
		end
		return left.priority > right.priority
	end)
	local limit = QUALITY_LIMIT[lighting_state.quality]
	while #selected > limit do
		selected[#selected] = nil
	end
	return selected
end

local function build_model(lighting_state)
	local selected = selected_lights(lighting_state)
	local model = {
		active = lighting_state.amount > 0,
		settings = vmath.vector4(
			lighting_state.amount,
			lighting_state.ambient_intensity,
			#selected,
			0
		),
		ambient_color = copy_color(lighting_state.ambient_color),
		light_position_0 = vmath.vector4(),
		light_position_1 = vmath.vector4(),
		light_position_2 = vmath.vector4(),
		light_position_3 = vmath.vector4(),
		light_color_0 = vmath.vector4(),
		light_color_1 = vmath.vector4(),
		light_color_2 = vmath.vector4(),
		light_color_3 = vmath.vector4(),
		quality = lighting_state.quality,
		light_ids = {},
	}
	for index = 1, #selected do
		local light = selected[index]
		local x, y, radius = screen_light(lighting_state, light)
		model["light_position_" .. (index - 1)] = vmath.vector4(x, y, radius, light.falloff)
		model["light_color_" .. (index - 1)] = vmath.vector4(
			light.color.x,
			light.color.y,
			light.color.z,
			light.intensity
		)
		model.light_ids[index] = light.id
	end
	return model
end

local function apply_model(lighting_state)
	local model = build_model(lighting_state)
	lighting_state.backend.apply(model)
	lighting_state.last_model = model
end

local function make_owner(owner)
	return "lighting:" .. (owner or "anonymous")
end

local function cancel_all(lighting_state, reason)
	local handles = {}
	for handle in pairs(lighting_state.handles) do
		handles[#handles + 1] = handle
	end
	for index = 1, #handles do
		sequence.cancel(lighting_state.sequence_state, handles[index], reason)
	end
	lighting_state.handles = {}
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")
	return {
		lights = {},
		next_order = 1,
		amount = 0,
		ambient_color = vmath.vector4(1, 1, 1, 1),
		ambient_intensity = 0.25,
		quality = "high",
		paused = false,
		sequence_state = options.sequence_state,
		world_to_screen = options.world_to_screen,
		viewport_size = options.viewport_size or default_viewport_size,
		backend = options.backend or default_backend(),
		handles = {},
		last_model = nil,
	}
end

---@param lighting_state table
---@param light_id string|userdata
---@param definition table
function M.register(lighting_state, light_id, definition)
	debug.check(light_id ~= nil, "light_id is required")
	debug.expect_type(definition, "table", "light definition")
	debug.check(lighting_state.lights[light_id] == nil, "light is already registered: " .. tostring(light_id))
	local space = definition.space or "world"
	validate_space(space)
	local position = definition.position or vmath.vector3(0.5, 0.5, 0)
	local radius = definition.radius or 0.25
	local intensity = definition.intensity or 1
	local falloff = definition.falloff or 2
	local priority = definition.priority or 0
	debug.expect_type(position, "userdata", "light position")
	validate_number(radius, 0.0001, 1000000, "light radius")
	validate_number(intensity, 0, 4, "light intensity")
	validate_number(falloff, 0.1, 8, "light falloff")
	validate_number(priority, -1000000, 1000000, "light priority")
	local color = definition.color or vmath.vector4(1, 1, 1, 1)
	debug.expect_type(color, "userdata", "light color")
	lighting_state.lights[light_id] = {
		id = light_id,
		space = space,
		position = copy_position(position),
		radius = radius,
		color = copy_color(color),
		intensity = intensity,
		falloff = falloff,
		priority = priority,
		enabled = definition.enabled ~= false,
		owner = definition.owner,
		order = lighting_state.next_order,
	}
	lighting_state.next_order = lighting_state.next_order + 1
	apply_model(lighting_state)
end

---@param lighting_state table
---@param light_id string|userdata
---@param parameters table
function M.set(lighting_state, light_id, parameters)
	local light = require_light(lighting_state, light_id)
	debug.expect_type(parameters, "table", "light parameters")
	for field_name, value in pairs(parameters) do
		if field_name == "position" then
			debug.expect_type(value, "userdata", "light position")
			light.position = copy_position(value)
		elseif field_name == "color" then
			debug.expect_type(value, "userdata", "light color")
			light.color = copy_color(value)
		elseif field_name == "space" then
			validate_space(value)
			light.space = value
		elseif field_name == "radius" then
			validate_number(value, 0.0001, 1000000, "light radius")
			light.radius = value
		elseif field_name == "intensity" then
			validate_number(value, 0, 4, "light intensity")
			light.intensity = value
		elseif field_name == "falloff" then
			validate_number(value, 0.1, 8, "light falloff")
			light.falloff = value
		elseif field_name == "priority" then
			validate_number(value, -1000000, 1000000, "light priority")
			light.priority = value
		elseif field_name == "enabled" then
			debug.expect_type(value, "boolean", "light enabled")
			light.enabled = value
		elseif field_name == "owner" then
			light.owner = value
		else
			debug.check(false, "unknown light parameter: " .. tostring(field_name))
		end
	end
	apply_model(lighting_state)
end

---@param lighting_state table
---@param light_id string|userdata
---@return boolean
function M.unregister(lighting_state, light_id)
	if not lighting_state.lights[light_id] then
		return false
	end
	lighting_state.lights[light_id] = nil
	apply_model(lighting_state)
	return true
end

---@param lighting_state table
---@param owner string
---@return number
function M.clear_owner(lighting_state, owner)
	debug.expect_non_empty_string(owner, "owner")
	local removed = 0
	for light_id, light in pairs(lighting_state.lights) do
		if light.owner == owner then
			lighting_state.lights[light_id] = nil
			removed = removed + 1
		end
	end
	if removed > 0 then
		apply_model(lighting_state)
	end
	return removed
end

---@param lighting_state table
---@param parameters table
function M.set_environment(lighting_state, parameters)
	debug.expect_type(parameters, "table", "lighting parameters")
	for field_name, value in pairs(parameters) do
		if field_name == "amount" then
			validate_number(value, 0, 1, "lighting amount")
			lighting_state.amount = value
		elseif field_name == "ambient_intensity" then
			validate_number(value, 0, 4, "ambient intensity")
			lighting_state.ambient_intensity = value
		elseif field_name == "ambient_color" then
			debug.expect_type(value, "userdata", "ambient color")
			lighting_state.ambient_color = copy_color(value)
		else
			debug.check(false, "unknown lighting parameter: " .. tostring(field_name))
		end
	end
	apply_model(lighting_state)
end

---@param lighting_state table
---@param options? table
---@return number handle
function M.play(lighting_state, options)
	debug.check(lighting_state.sequence_state ~= nil, "lighting animation requires a sequence_state")
	options = options or {}
	debug.expect_type(options, "table", "options")
	local snapshot = lighting_state.amount
	local from_value = options.from == nil and lighting_state.amount or options.from
	local to_value = options.to == nil and 1 or options.to
	local duration = options.duration or 0.25
	validate_number(from_value, 0, 1, "lighting from")
	validate_number(to_value, 0, 1, "lighting to")
	debug.expect_type(duration, "number", "lighting duration")
	debug.check(duration >= 0, "lighting duration must not be negative")
	lighting_state.amount = from_value
	apply_model(lighting_state)
	local handle
	handle = sequence.play(lighting_state.sequence_state, sequence.tween(
		from_value,
		to_value,
		duration,
		function(value)
			lighting_state.amount = value
			apply_model(lighting_state)
		end,
		{ easing = options.easing or "inoutquad" }
	), {
		owner = make_owner(options.owner),
		on_cancel = function()
			lighting_state.handles[handle] = nil
			if options.restore_on_cancel ~= false then
				lighting_state.amount = snapshot
				apply_model(lighting_state)
			end
			if options.on_cancel then
				options.on_cancel()
			end
		end,
		on_complete = function()
			lighting_state.handles[handle] = nil
			if options.on_complete then
				options.on_complete()
			end
		end,
	})
	lighting_state.handles[handle] = true
	return handle
end

---@param lighting_state table
---@param owner string
---@return number
function M.cancel_owner(lighting_state, owner)
	debug.expect_non_empty_string(owner, "owner")
	return sequence.cancel_owner(lighting_state.sequence_state, make_owner(owner), "lighting_owner_cancelled")
end

---@param lighting_state table
---@param quality string
function M.set_quality(lighting_state, quality)
	debug.expect_non_empty_string(quality, "quality")
	debug.check(QUALITY_LIMIT[quality] ~= nil, "unknown lighting quality: " .. quality)
	lighting_state.quality = quality
	apply_model(lighting_state)
end

---@param lighting_state table
---@param paused boolean
function M.set_paused(lighting_state, paused)
	lighting_state.paused = paused == true
end

---@param lighting_state table
function M.update(lighting_state)
	if lighting_state.paused or lighting_state.amount <= 0 then
		return
	end
	for _, light in pairs(lighting_state.lights) do
		if light.enabled and light.space == "world" then
			apply_model(lighting_state)
			return
		end
	end
end

---@param lighting_state table
---@return table
function M.model(lighting_state)
	return build_model(lighting_state)
end

---@param lighting_state table
function M.clear(lighting_state)
	cancel_all(lighting_state, "lighting_clear")
	lighting_state.lights = {}
	lighting_state.amount = 0
	lighting_state.ambient_color = vmath.vector4(1, 1, 1, 1)
	lighting_state.ambient_intensity = 0.25
	lighting_state.backend.clear()
	apply_model(lighting_state)
end

---@param lighting_state table
function M.shutdown(lighting_state)
	cancel_all(lighting_state, "lighting_shutdown")
	lighting_state.backend.clear()
end

return M
