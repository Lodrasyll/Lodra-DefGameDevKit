local debug = require("gamekit.core.debug")
local lighting = require("gamekit.fx.lighting")
local log = require("gamekit.core.log")
local postprocess = require("gamekit.fx.postprocess")
local sequence = require("gamekit.sequence.sequence")

local M = {}

local DEFAULT_MODEL = {
	tint = vmath.vector4(1, 1, 1, 1),
	grayscale = 0,
	palette = 0,
	palette_levels = 4,
	outline = 0,
	outline_width = 1,
	outline_color = vmath.vector4(0.08, 0.1, 0.18, 1),
	dissolve = 0,
	dissolve_softness = 0.04,
	dissolve_scale = 12,
	dissolve_color = vmath.vector4(1, 0.45, 0.08, 0.08),
	flash = 0,
	flash_color = vmath.vector4(1, 1, 1, 0),
}

local NUMERIC_RULES = {
	grayscale = { 0, 1 },
	palette = { 0, 1 },
	palette_levels = { 2, 32 },
	outline = { 0, 1 },
	outline_width = { 0, 4 },
	dissolve = { 0, 1 },
	dissolve_softness = { 0.0001, 0.5 },
	dissolve_scale = { 1, 64 },
	flash = { 0, 1 },
}

local COLOR_FIELDS = {
	tint = true,
	outline_color = true,
	dissolve_color = true,
	flash_color = true,
}

local EFFECT_FIELDS = {
	grayscale = "grayscale",
	palette = "palette",
	outline = "outline",
	dissolve = "dissolve",
	fade = "alpha",
}

local function copy_color(color)
	return vmath.vector4(color.x, color.y, color.z, color.w)
end

local function copy_model(model)
	return {
		tint = copy_color(model.tint),
		grayscale = model.grayscale,
		palette = model.palette,
		palette_levels = model.palette_levels,
		outline = model.outline,
		outline_width = model.outline_width,
		outline_color = copy_color(model.outline_color),
		dissolve = model.dissolve,
		dissolve_softness = model.dissolve_softness,
		dissolve_scale = model.dissolve_scale,
		dissolve_color = copy_color(model.dissolve_color),
		flash = model.flash,
		flash_color = copy_color(model.flash_color),
	}
end

local function default_backend()
	return {
		apply = function(target, model)
			msg.post(target.url, "gamekit_fx_apply", {
				tint = model.tint,
				amounts = vmath.vector4(
					model.grayscale,
					model.palette,
					model.outline,
					model.dissolve
				),
				settings = vmath.vector4(
					model.palette_levels,
					model.outline_width,
					model.dissolve_softness,
					model.dissolve_scale
				),
				outline_color = model.outline_color,
				dissolve_color = model.dissolve_color,
				flash_color = vmath.vector4(
					model.flash_color.x,
					model.flash_color.y,
					model.flash_color.z,
					model.flash
				),
			})
		end,
		reset = function(target)
			msg.post(target.url, "gamekit_fx_reset")
		end,
		flash_screen = function(screen_url, color, duration)
			msg.post(screen_url, "screen_flash", {
				color = color,
				duration = duration,
			})
		end,
		cancel_screen_flash = function(screen_url)
			msg.post(screen_url, "screen_flash_cancel")
		end,
	}
end

local function require_target(fx_state, target_id)
	local target = fx_state.targets[target_id]
	debug.check(target ~= nil, "unknown FX target: " .. tostring(target_id))
	return target
end

local function apply_model(fx_state, target)
	fx_state.backend.apply(target, target.model)
end

local function validate_number(field_name, value)
	debug.expect_type(value, "number", "FX parameter " .. field_name)
	local rule = NUMERIC_RULES[field_name]
	debug.check(
		value >= rule[1] and value <= rule[2],
		string.format("FX parameter %s must be between %s and %s", field_name, rule[1], rule[2])
	)
end

local function set_parameter(model, field_name, value)
	if field_name == "alpha" then
		validate_number("grayscale", value)
		model.tint.w = value
		return
	end
	if NUMERIC_RULES[field_name] then
		validate_number(field_name, value)
		model[field_name] = value
		return
	end
	debug.check(COLOR_FIELDS[field_name] == true, "unknown FX parameter: " .. tostring(field_name))
	debug.expect_type(value, "userdata", "FX parameter " .. field_name)
	model[field_name] = copy_color(value)
end

local function prepare_effect_model(target, effect_id, options)
	if effect_id == "palette" then
		set_parameter(target.model, "palette_levels", options.levels or target.model.palette_levels)
	elseif effect_id == "outline" then
		set_parameter(target.model, "outline_width", options.width or target.model.outline_width)
		if options.color then
			set_parameter(target.model, "outline_color", options.color)
		end
	elseif effect_id == "dissolve" then
		set_parameter(target.model, "dissolve_softness", options.softness or target.model.dissolve_softness)
		set_parameter(target.model, "dissolve_scale", options.scale or target.model.dissolve_scale)
		if options.color then
			set_parameter(target.model, "dissolve_color", options.color)
		end
	end
end

local function make_owner(owner)
	return "fx:" .. (owner or "anonymous")
end

---@param options table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")
	return {
		targets = {},
		sequence_state = options.sequence_state,
		postprocess_state = postprocess.new({
			sequence_state = options.sequence_state,
			backend = options.postprocess_backend,
		}),
		lighting_state = lighting.new({
			sequence_state = options.sequence_state,
			backend = options.lighting_backend,
			world_to_screen = options.world_to_screen,
			viewport_size = options.viewport_size,
		}),
		screen_url = options.screen_url,
		backend = options.backend or default_backend(),
		logger = log.new("FX", options.log_level or "debug"),
	}
end

---@param fx_state table
---@param target_id string|userdata
---@param definition table
function M.register(fx_state, target_id, definition)
	debug.check(target_id ~= nil, "target_id is required")
	debug.expect_type(definition, "table", "definition")
	debug.check(definition.url ~= nil, "definition.url is required")
	debug.check(fx_state.targets[target_id] == nil, "FX target is already registered: " .. tostring(target_id))
	local target = {
		id = target_id,
		url = definition.url,
		owner = definition.owner,
		model = copy_model(DEFAULT_MODEL),
	}
	fx_state.targets[target_id] = target
	apply_model(fx_state, target)
	log.debug(fx_state.logger, "registered", target_id)
end

---@param fx_state table
---@param target_id string|userdata
---@return boolean
function M.unregister(fx_state, target_id)
	local target = fx_state.targets[target_id]
	if not target then
		return false
	end
	fx_state.targets[target_id] = nil
	log.debug(fx_state.logger, "unregistered", target_id)
	return true
end

---@param fx_state table
---@param target_id string|userdata
---@param parameters table
function M.set(fx_state, target_id, parameters)
	debug.expect_type(parameters, "table", "parameters")
	local target = require_target(fx_state, target_id)
	for field_name, value in pairs(parameters) do
		set_parameter(target.model, field_name, value)
	end
	apply_model(fx_state, target)
end

---@param fx_state table
---@param target_id string|userdata
function M.clear(fx_state, target_id)
	local target = require_target(fx_state, target_id)
	target.model = copy_model(DEFAULT_MODEL)
	fx_state.backend.reset(target)
	apply_model(fx_state, target)
end

---@param fx_state table
---@param target_id string|userdata
---@param effect_id string
---@param options? table
---@return number handle
function M.play(fx_state, target_id, effect_id, options)
	debug.expect_non_empty_string(effect_id, "effect_id")
	options = options or {}
	debug.expect_type(options, "table", "options")
	debug.check(fx_state.sequence_state ~= nil, "FX animation requires a sequence_state")
	local target = require_target(fx_state, target_id)
	local snapshot = copy_model(target.model)
	local duration = options.duration or 0.25
	debug.expect_type(duration, "number", "options.duration")
	debug.check(duration >= 0, "options.duration must not be negative")

	if effect_id == "flash" then
		if options.color then
			set_parameter(target.model, "flash_color", options.color)
		end
		local peak = options.amount or 1
		validate_number("flash", peak)
		local half_duration = duration * 0.5
		return sequence.play(fx_state.sequence_state, sequence.serial({
			sequence.tween(target.model.flash, peak, half_duration, function(value)
				target.model.flash = value
				apply_model(fx_state, target)
			end, { easing = options.easing or "outquad" }),
			sequence.tween(peak, 0, half_duration, function(value)
				target.model.flash = value
				apply_model(fx_state, target)
			end, { easing = options.easing or "inquad" }),
		}), {
			owner = make_owner(options.owner),
			on_cancel = function()
				target.model = snapshot
				apply_model(fx_state, target)
			end,
			on_complete = options.on_complete,
		})
	end

	local field_name = EFFECT_FIELDS[effect_id]
	debug.check(field_name ~= nil, "unknown FX effect: " .. effect_id)
	prepare_effect_model(target, effect_id, options)
	local current_value = field_name == "alpha" and target.model.tint.w or target.model[field_name]
	local from_value = options.from
	if from_value ~= nil then
		set_parameter(target.model, field_name, from_value)
		current_value = from_value
	end
	local to_value = options.to
	if to_value == nil then
		to_value = effect_id == "fade" and 0 or 1
	end
	set_parameter(copy_model(target.model), field_name, to_value)
	apply_model(fx_state, target)

	return sequence.play(fx_state.sequence_state, sequence.tween(
		current_value,
		to_value,
		duration,
		function(value)
			set_parameter(target.model, field_name, value)
			apply_model(fx_state, target)
		end,
		{ easing = options.easing or "inoutquad" }
	), {
		owner = make_owner(options.owner),
		on_cancel = function()
			if options.restore_on_cancel ~= false then
				target.model = snapshot
				apply_model(fx_state, target)
			end
			if options.on_cancel then
				options.on_cancel()
			end
		end,
		on_complete = options.on_complete,
	})
end

---@param fx_state table
---@param color? userdata
---@param duration? number
function M.flash_screen(fx_state, color, duration)
	debug.check(fx_state.screen_url ~= nil, "screen_url is required for screen flash")
	color = color or vmath.vector4(1, 1, 1, 1)
	duration = duration or 0.12
	debug.expect_type(color, "userdata", "color")
	debug.expect_type(duration, "number", "duration")
	debug.check(duration >= 0, "duration must not be negative")
	fx_state.backend.flash_screen(fx_state.screen_url, color, duration)
end

---@param fx_state table
---@param owner string
---@return number
function M.cancel_owner(fx_state, owner)
	debug.expect_non_empty_string(owner, "owner")
	if not fx_state.sequence_state then
		return 0
	end
	local component_count = sequence.cancel_owner(
		fx_state.sequence_state,
		make_owner(owner),
		"fx_owner_cancelled"
	)
	local post_count = postprocess.cancel_owner(fx_state.postprocess_state, owner)
	local lighting_count = lighting.cancel_owner(fx_state.lighting_state, owner)
	local light_count = lighting.clear_owner(fx_state.lighting_state, owner)
	return component_count + post_count + lighting_count + light_count
end

---@param fx_state table
---@param target_id string|userdata
---@return table
function M.model(fx_state, target_id)
	return copy_model(require_target(fx_state, target_id).model)
end

---@param fx_state table
---@param parameters table
function M.post_set(fx_state, parameters)
	postprocess.set(fx_state.postprocess_state, parameters)
end

---@param fx_state table
---@param effect_id string
---@param options? table
---@return number handle
function M.post_play(fx_state, effect_id, options)
	return postprocess.play(fx_state.postprocess_state, effect_id, options)
end

---@param fx_state table
function M.post_clear(fx_state)
	postprocess.clear(fx_state.postprocess_state)
end

---@param fx_state table
---@param quality string
function M.set_quality(fx_state, quality)
	postprocess.set_quality(fx_state.postprocess_state, quality)
	lighting.set_quality(fx_state.lighting_state, quality)
end

---@param fx_state table
---@return table
function M.post_model(fx_state)
	return postprocess.model(fx_state.postprocess_state)
end

---@param fx_state table
---@param paused boolean
function M.set_paused(fx_state, paused)
	postprocess.set_paused(fx_state.postprocess_state, paused)
	lighting.set_paused(fx_state.lighting_state, paused)
end

---@param fx_state table
---@param light_id string|userdata
---@param definition table
function M.light_register(fx_state, light_id, definition)
	lighting.register(fx_state.lighting_state, light_id, definition)
end

---@param fx_state table
---@param light_id string|userdata
---@param parameters table
function M.light_set(fx_state, light_id, parameters)
	lighting.set(fx_state.lighting_state, light_id, parameters)
end

---@param fx_state table
---@param light_id string|userdata
---@return boolean
function M.light_unregister(fx_state, light_id)
	return lighting.unregister(fx_state.lighting_state, light_id)
end

---@param fx_state table
---@param parameters table
function M.lighting_set(fx_state, parameters)
	lighting.set_environment(fx_state.lighting_state, parameters)
end

---@param fx_state table
---@param options? table
---@return number handle
function M.lighting_play(fx_state, options)
	return lighting.play(fx_state.lighting_state, options)
end

---@param fx_state table
---@return table
function M.lighting_model(fx_state)
	return lighting.model(fx_state.lighting_state)
end

---@param fx_state table
function M.lighting_clear(fx_state)
	lighting.clear(fx_state.lighting_state)
end

---@param fx_state table
---@return table
function M.service(fx_state)
	return {
		name = "fx",
		dependencies = { "sequence", "transition" },
		api = {
			register = function(target_id, definition)
				M.register(fx_state, target_id, definition)
			end,
			unregister = function(target_id)
				return M.unregister(fx_state, target_id)
			end,
			set = function(target_id, parameters)
				M.set(fx_state, target_id, parameters)
			end,
			clear = function(target_id)
				M.clear(fx_state, target_id)
			end,
			play = function(target_id, effect_id, options)
				return M.play(fx_state, target_id, effect_id, options)
			end,
			flash_screen = function(color, duration)
				M.flash_screen(fx_state, color, duration)
			end,
			cancel_owner = function(owner)
				return M.cancel_owner(fx_state, owner)
			end,
			model = function(target_id)
				return M.model(fx_state, target_id)
			end,
			post_set = function(parameters)
				M.post_set(fx_state, parameters)
			end,
			post_play = function(effect_id, options)
				return M.post_play(fx_state, effect_id, options)
			end,
			post_clear = function()
				M.post_clear(fx_state)
			end,
			set_quality = function(quality)
				M.set_quality(fx_state, quality)
			end,
			post_model = function()
				return M.post_model(fx_state)
			end,
			set_paused = function(paused)
				M.set_paused(fx_state, paused)
			end,
			light_register = function(light_id, definition)
				M.light_register(fx_state, light_id, definition)
			end,
			light_set = function(light_id, parameters)
				M.light_set(fx_state, light_id, parameters)
			end,
			light_unregister = function(light_id)
				return M.light_unregister(fx_state, light_id)
			end,
			lighting_set = function(parameters)
				M.lighting_set(fx_state, parameters)
			end,
			lighting_play = function(options)
				return M.lighting_play(fx_state, options)
			end,
			lighting_model = function()
				return M.lighting_model(fx_state)
			end,
			lighting_clear = function()
				M.lighting_clear(fx_state)
			end,
		},
		init = function()
			log.info(fx_state.logger, "initialized")
		end,
		update = function(_, dt)
			postprocess.update(fx_state.postprocess_state, dt)
			lighting.update(fx_state.lighting_state)
		end,
		shutdown = function()
			postprocess.shutdown(fx_state.postprocess_state)
			lighting.shutdown(fx_state.lighting_state)
			if fx_state.screen_url then
				fx_state.backend.cancel_screen_flash(fx_state.screen_url)
			end
			for target_id, target in pairs(fx_state.targets) do
				fx_state.backend.reset(target)
				fx_state.targets[target_id] = nil
			end
			log.info(fx_state.logger, "shutdown")
		end,
	}
end

return M
