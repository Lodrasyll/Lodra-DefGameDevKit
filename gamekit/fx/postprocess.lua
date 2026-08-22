local debug = require("gamekit.core.debug")
local sequence = require("gamekit.sequence.sequence")

local M = {}

local DEFAULT_MODEL = {
	vignette = 0,
	vignette_softness = 0.45,
	vignette_color = vmath.vector4(0.015, 0.02, 0.04, 1),
	blur = 0,
	blur_radius = 1.5,
	glitch = 0,
	glitch_bands = 24,
	glitch_speed = 12,
	chromatic = 0,
	chromatic_offset = 2,
	pixelate = 0,
	pixel_size = 6,
	quality = "high",
	time = 0,
	active = false,
}

local NUMERIC_RULES = {
	vignette = { 0, 1 },
	vignette_softness = { 0.01, 1 },
	blur = { 0, 1 },
	blur_radius = { 0, 4 },
	glitch = { 0, 1 },
	glitch_bands = { 4, 128 },
	glitch_speed = { 0.1, 60 },
	chromatic = { 0, 1 },
	chromatic_offset = { 0, 8 },
	pixelate = { 0, 1 },
	pixel_size = { 1, 64 },
}

local EFFECT_FIELDS = {
	vignette = true,
	blur = true,
	glitch = true,
	chromatic = true,
	pixelate = true,
}

local QUALITY_SCALE = {
	low = 0.5,
	medium = 0.75,
	high = 1,
}

local function copy_color(color)
	return vmath.vector4(color.x, color.y, color.z, color.w)
end

local function copy_model(model)
	return {
		vignette = model.vignette,
		vignette_softness = model.vignette_softness,
		vignette_color = copy_color(model.vignette_color),
		blur = model.blur,
		blur_radius = model.blur_radius,
		glitch = model.glitch,
		glitch_bands = model.glitch_bands,
		glitch_speed = model.glitch_speed,
		chromatic = model.chromatic,
		chromatic_offset = model.chromatic_offset,
		pixelate = model.pixelate,
		pixel_size = model.pixel_size,
		quality = model.quality,
		time = model.time,
		active = model.active,
	}
end

local function refresh_active(model)
	model.active = model.vignette > 0
		or model.blur > 0
		or model.glitch > 0
		or model.chromatic > 0
		or model.pixelate > 0
end

local function validate_number(field_name, value)
	debug.expect_type(value, "number", "post-process parameter " .. field_name)
	local rule = NUMERIC_RULES[field_name]
	debug.check(
		value >= rule[1] and value <= rule[2],
		string.format(
			"post-process parameter %s must be between %s and %s",
			field_name,
			rule[1],
			rule[2]
		)
	)
end

local function set_parameter(model, field_name, value)
	if NUMERIC_RULES[field_name] then
		validate_number(field_name, value)
		model[field_name] = value
	elseif field_name == "vignette_color" then
		debug.expect_type(value, "userdata", "post-process parameter vignette_color")
		model.vignette_color = copy_color(value)
	else
		debug.check(false, "unknown post-process parameter: " .. tostring(field_name))
	end
	refresh_active(model)
end

local function default_backend()
	return {
		apply = function(model)
			msg.post("@render:", "gamekit_post_model", {
				active = model.active,
				quality_scale = QUALITY_SCALE[model.quality],
				amounts = vmath.vector4(
					model.vignette,
					model.blur,
					model.glitch,
					model.chromatic
				),
				secondary = vmath.vector4(
					model.pixelate,
					model.pixel_size,
					model.time,
					0
				),
				settings_0 = vmath.vector4(
					model.vignette_softness,
					model.blur_radius,
					model.chromatic_offset,
					model.glitch_bands
				),
				settings_1 = vmath.vector4(model.glitch_speed, 0, 0, 0),
				vignette_color = model.vignette_color,
			})
		end,
		clear = function()
			msg.post("@render:", "gamekit_post_clear")
		end,
	}
end

local function apply_model(post_state)
	post_state.backend.apply(post_state.model)
end

local function make_owner(owner)
	return "postfx:" .. (owner or "anonymous")
end

local function cancel_all(post_state, reason)
	local handles = {}
	for handle in pairs(post_state.handles) do
		handles[#handles + 1] = handle
	end
	for index = 1, #handles do
		sequence.cancel(post_state.sequence_state, handles[index], reason)
	end
	post_state.handles = {}
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")
	return {
		model = copy_model(DEFAULT_MODEL),
		sequence_state = options.sequence_state,
		backend = options.backend or default_backend(),
		handles = {},
		paused = false,
	}
end

---@param post_state table
---@param parameters table
function M.set(post_state, parameters)
	debug.expect_type(parameters, "table", "parameters")
	for field_name, value in pairs(parameters) do
		set_parameter(post_state.model, field_name, value)
	end
	apply_model(post_state)
end

---@param post_state table
---@param quality string
function M.set_quality(post_state, quality)
	debug.expect_non_empty_string(quality, "quality")
	debug.check(QUALITY_SCALE[quality] ~= nil, "unknown post-process quality: " .. quality)
	post_state.model.quality = quality
	apply_model(post_state)
end

---@param post_state table
function M.clear(post_state)
	cancel_all(post_state, "postfx_clear")
	post_state.model = copy_model(DEFAULT_MODEL)
	post_state.backend.clear()
	apply_model(post_state)
end

---@param post_state table
---@param effect_id string
---@param options? table
---@return number handle
function M.play(post_state, effect_id, options)
	debug.expect_non_empty_string(effect_id, "effect_id")
	debug.check(EFFECT_FIELDS[effect_id] == true, "unknown post-process effect: " .. effect_id)
	debug.check(post_state.sequence_state ~= nil, "post-process animation requires a sequence_state")
	options = options or {}
	debug.expect_type(options, "table", "options")
	local snapshot = copy_model(post_state.model)
	local duration = options.duration or 0.25
	debug.expect_type(duration, "number", "options.duration")
	debug.check(duration >= 0, "options.duration must not be negative")
	local from_value = options.from
	if from_value ~= nil then
		set_parameter(post_state.model, effect_id, from_value)
	end
	local current_value = post_state.model[effect_id]
	local to_value = options.to
	if to_value == nil then
		to_value = 1
	end
	validate_number(effect_id, to_value)

	local configuration = {}
	if effect_id == "vignette" then
		configuration.vignette_softness = options.softness
		configuration.vignette_color = options.color
	elseif effect_id == "blur" then
		configuration.blur_radius = options.radius
	elseif effect_id == "glitch" then
		configuration.glitch_bands = options.bands
		configuration.glitch_speed = options.speed
	elseif effect_id == "chromatic" then
		configuration.chromatic_offset = options.offset
	elseif effect_id == "pixelate" then
		configuration.pixel_size = options.size
	end
	for field_name, value in pairs(configuration) do
		if value ~= nil then
			set_parameter(post_state.model, field_name, value)
		end
	end
	apply_model(post_state)

	local handle
	handle = sequence.play(post_state.sequence_state, sequence.tween(
		current_value,
		to_value,
		duration,
		function(value)
			set_parameter(post_state.model, effect_id, value)
			apply_model(post_state)
		end,
		{ easing = options.easing or "inoutquad" }
	), {
		owner = make_owner(options.owner),
		on_cancel = function()
			post_state.handles[handle] = nil
			if options.restore_on_cancel ~= false then
				post_state.model = snapshot
				apply_model(post_state)
			end
			if options.on_cancel then
				options.on_cancel()
			end
		end,
		on_complete = function()
			post_state.handles[handle] = nil
			if options.on_complete then
				options.on_complete()
			end
		end,
	})
	post_state.handles[handle] = true
	return handle
end

---@param post_state table
---@param owner string
---@return number
function M.cancel_owner(post_state, owner)
	debug.expect_non_empty_string(owner, "owner")
	return sequence.cancel_owner(post_state.sequence_state, make_owner(owner), "postfx_owner_cancelled")
end

---@param post_state table
---@param paused boolean
function M.set_paused(post_state, paused)
	post_state.paused = paused == true
end

---@param post_state table
---@param dt number
function M.update(post_state, dt)
	if post_state.paused or not post_state.model.active or post_state.model.glitch <= 0 then
		return
	end
	post_state.model.time = post_state.model.time + dt
	apply_model(post_state)
end

---@param post_state table
---@return table
function M.model(post_state)
	return copy_model(post_state.model)
end

---@param post_state table
function M.shutdown(post_state)
	cancel_all(post_state, "postfx_shutdown")
	post_state.backend.clear()
end

return M
