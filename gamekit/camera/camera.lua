local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")
local orthographic = require("orthographic.camera")
local tweener = require("tweener.tweener")

local M = {}

local function default_set_position(position, url)
	msg.post(url, "gamekit_camera_position", { position = position })
end

local function default_set_zoom(camera_id, zoom)
	orthographic.set_zoom(camera_id, zoom)
end

local function default_follow(camera_id, target, options)
	orthographic.follow(camera_id, target, options)
end

local function default_unfollow(camera_id)
	orthographic.unfollow(camera_id)
end

local function default_shake(camera_id, intensity, duration, direction)
	orthographic.shake(camera_id, intensity, duration, direction)
end

local function default_stop_shaking(camera_id)
	orthographic.stop_shaking(camera_id)
end

local function default_screen_to_world(camera_id, position)
	return orthographic.screen_to_world(camera_id, position)
end

local function default_world_to_screen(camera_id, position)
	return orthographic.world_to_screen(camera_id, position)
end

local function make_backend(backend)
	backend = backend or {}
	return {
		set_position = backend.set_position or default_set_position,
		set_zoom = backend.set_zoom or default_set_zoom,
		follow = backend.follow or default_follow,
		unfollow = backend.unfollow or default_unfollow,
		shake = backend.shake or default_shake,
		stop_shaking = backend.stop_shaking or default_stop_shaking,
		screen_to_world = backend.screen_to_world or default_screen_to_world,
		world_to_screen = backend.world_to_screen or default_world_to_screen,
	}
end

local function active_camera(camera_state)
	debug.check(camera_state.active_id ~= nil, "no active camera")
	local camera = camera_state.cameras[camera_state.active_id]
	debug.check(camera ~= nil, "active camera is not registered")
	return camera
end

local function top_state(camera)
	return camera.stack[#camera.stack] or camera.base
end

local function apply_state(camera_state, camera)
	local state = top_state(camera)
	if not state then
		return
	end
	if state.zoom then
		camera.zoom = state.zoom
		camera_state.backend.set_zoom(camera.adapter_id, camera.zoom)
	end
	if state.position then
		camera.position = state.position
		camera_state.backend.set_position(state.position, camera.object_url)
	end
	if state.follow_target then
		camera.follow_target = state.follow_target
		camera_state.backend.follow(camera.adapter_id, state.follow_target, state.follow_options or {})
	else
		camera.follow_target = nil
		camera_state.backend.unfollow(camera.adapter_id)
	end
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	return {
		cameras = {},
		active_id = nil,
		next_token = 1,
		paused = false,
		backend = make_backend(options.backend),
		logger = log.new("Camera", options.log_level or "debug"),
	}
end

---@param camera_state table
---@param camera_id string
---@param definition table
function M.register(camera_state, camera_id, definition)
	debug.expect_non_empty_string(camera_id, "camera_id")
	debug.expect_type(definition, "table", "camera definition")
	debug.check(definition.adapter_id ~= nil, "camera.adapter_id is required")
	debug.check(definition.object_url ~= nil, "camera.object_url is required")
	debug.check(camera_state.cameras[camera_id] == nil, "camera already registered: " .. camera_id)
	camera_state.cameras[camera_id] = {
		id = camera_id,
		adapter_id = definition.adapter_id,
		object_url = definition.object_url,
		zoom = definition.zoom or 1,
		position = definition.position or vmath.vector3(),
		base = {
			zoom = definition.zoom or 1,
			position = definition.position,
			follow_target = definition.follow_target,
			follow_options = definition.follow_options,
		},
		stack = {},
		motion = nil,
		follow_target = nil,
	}
	if not camera_state.active_id then
		camera_state.active_id = camera_id
	end
end

---@param camera_state table
---@param camera_id string
function M.set_active(camera_state, camera_id)
	debug.check(camera_state.cameras[camera_id] ~= nil, "unknown camera: " .. tostring(camera_id))
	camera_state.active_id = camera_id
	apply_state(camera_state, camera_state.cameras[camera_id])
end

---@param camera_state table
---@param state table
---@param owner string
---@return number token
function M.push_state(camera_state, state, owner)
	debug.expect_type(state, "table", "camera state")
	debug.expect_non_empty_string(owner, "owner")
	local camera = active_camera(camera_state)
	local previous = top_state(camera)
	local token = camera_state.next_token
	camera_state.next_token = token + 1
	camera.stack[#camera.stack + 1] = {
		token = token,
		owner = owner,
		zoom = state.zoom or previous.zoom,
		position = state.position or previous.position,
		follow_target = state.follow_target or previous.follow_target,
		follow_options = state.follow_options or previous.follow_options,
	}
	apply_state(camera_state, camera)
	return token
end

---@param camera_state table
---@param token number
---@param owner? string
---@return boolean
function M.pop_state(camera_state, token, owner)
	local camera = active_camera(camera_state)
	local state = top_state(camera)
	debug.check(state ~= nil, "camera state stack is empty")
	debug.check(state.token == token, "camera states must be popped in stack order")
	if owner then
		debug.check(state.owner == owner, "camera state owner mismatch")
	end
	camera.stack[#camera.stack] = nil
	apply_state(camera_state, camera)
	return true
end

---@param camera_state table
---@param owner string
---@return number
function M.release_owner(camera_state, owner)
	local camera = active_camera(camera_state)
	local retained = {}
	local removed = 0
	for index = 1, #camera.stack do
		if camera.stack[index].owner == owner then
			removed = removed + 1
		else
			retained[#retained + 1] = camera.stack[index]
		end
	end
	camera.stack = retained
	if removed > 0 then
		apply_state(camera_state, camera)
	end
	return removed
end

---@param camera_state table
---@param position userdata
---@param duration? number
---@param easing? any
function M.move_to(camera_state, position, duration, easing)
	local camera = active_camera(camera_state)
	if not duration or duration <= 0 then
		camera.motion = nil
		camera_state.backend.set_position(position, camera.object_url)
		return
	end
	camera.motion = {
		from = camera.position,
		to = position,
		duration = duration,
		elapsed = 0,
		easing = easing or "linear",
	}
end

---@param camera_state table
---@param zoom number
function M.set_zoom(camera_state, zoom)
	debug.check(type(zoom) == "number" and zoom > 0, "camera zoom must be positive")
	local camera = active_camera(camera_state)
	camera.zoom = zoom
	camera_state.backend.set_zoom(camera.adapter_id, zoom)
end

---@param camera_state table
---@param target any
---@param options? table
function M.follow(camera_state, target, options)
	local camera = active_camera(camera_state)
	camera.motion = nil
	camera.follow_target = target
	camera_state.backend.follow(camera.adapter_id, target, options or {})
end

---@param camera_state table
function M.unfollow(camera_state)
	local camera = active_camera(camera_state)
	camera.follow_target = nil
	camera_state.backend.unfollow(camera.adapter_id)
end

---@param camera_state table
---@param intensity? number
---@param duration? number
---@param direction? userdata
function M.shake(camera_state, intensity, duration, direction)
	local camera = active_camera(camera_state)
	camera_state.backend.shake(camera.adapter_id, intensity, duration, direction)
end

---@param camera_state table
function M.reset_effects(camera_state)
	local camera = active_camera(camera_state)
	camera.motion = nil
	camera_state.backend.stop_shaking(camera.adapter_id)
	apply_state(camera_state, camera)
end

---@param camera_state table
---@param position userdata
---@return userdata
function M.screen_to_world(camera_state, position)
	local camera = active_camera(camera_state)
	return camera_state.backend.screen_to_world(camera.adapter_id, position)
end

---@param camera_state table
---@param position userdata
---@return userdata
function M.world_to_screen(camera_state, position)
	local camera = active_camera(camera_state)
	return camera_state.backend.world_to_screen(camera.adapter_id, position)
end

---@param camera_state table
---@param dt number
function M.update(camera_state, dt)
	if camera_state.paused or not camera_state.active_id then
		return
	end
	local camera = active_camera(camera_state)
	local motion = camera.motion
	if not motion then
		return
	end
	motion.elapsed = math.min(motion.duration, motion.elapsed + dt)
	local progress = tweener.ease(motion.easing, 0, 1, motion.duration, motion.elapsed)
	local position = vmath.lerp(progress, motion.from, motion.to)
	camera.position = position
	camera_state.backend.set_position(position, camera.object_url)
	if motion.elapsed >= motion.duration then
		camera.motion = nil
	end
end

---@param camera_state table
---@param paused boolean
function M.set_paused(camera_state, paused)
	camera_state.paused = paused == true
end

---@param camera_state table
---@return table
function M.service(camera_state)
	return {
		name = "camera",
		dependencies = {},
		api = {
			set_active = function(camera_id)
				M.set_active(camera_state, camera_id)
			end,
			push_state = function(state, owner)
				return M.push_state(camera_state, state, owner)
			end,
			pop_state = function(token, owner)
				return M.pop_state(camera_state, token, owner)
			end,
			release_owner = function(owner)
				return M.release_owner(camera_state, owner)
			end,
			move_to = function(position, duration, easing)
				M.move_to(camera_state, position, duration, easing)
			end,
			set_zoom = function(zoom)
				M.set_zoom(camera_state, zoom)
			end,
			follow = function(target, options)
				M.follow(camera_state, target, options)
			end,
			unfollow = function()
				M.unfollow(camera_state)
			end,
			shake = function(intensity, duration, direction)
				M.shake(camera_state, intensity, duration, direction)
			end,
			reset_effects = function()
				M.reset_effects(camera_state)
			end,
			screen_to_world = function(position)
				return M.screen_to_world(camera_state, position)
			end,
			world_to_screen = function(position)
				return M.world_to_screen(camera_state, position)
			end,
			set_paused = function(paused)
				M.set_paused(camera_state, paused)
			end,
		},
		init = function()
			log.info(camera_state.logger, "initialized")
		end,
		update = function(_, dt)
			M.update(camera_state, dt)
		end,
		shutdown = function()
			camera_state.paused = false
			if camera_state.active_id then
				local camera = active_camera(camera_state)
				camera.motion = nil
				camera_state.backend.stop_shaking(camera.adapter_id)
			end
			log.info(camera_state.logger, "shutdown")
		end,
	}
end

return M
