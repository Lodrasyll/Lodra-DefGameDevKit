local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")
local tweener = require("tweener.tweener")

local M = {}

local PHASE_PENDING = "pending"
local PHASE_RUNNING = "running"
local PHASE_COMPLETED = "completed"
local PHASE_CANCELLED = "cancelled"

M.PHASE = {
	PENDING = PHASE_PENDING,
	RUNNING = PHASE_RUNNING,
	COMPLETED = PHASE_COMPLETED,
	CANCELLED = PHASE_CANCELLED,
}

local function copy_array(values)
	local result = {}
	for index = 1, #values do
		result[index] = values[index]
	end
	return result
end

local function validate_spec(spec)
	debug.expect_type(spec, "table", "sequence spec")
	debug.expect_non_empty_string(spec.type, "sequence spec.type")
	if spec.type == "wait" then
		debug.expect_type(spec.duration, "number", "wait.duration")
		debug.check(spec.duration >= 0, "wait.duration must be non-negative")
	elseif spec.type == "call" then
		debug.expect_type(spec.callback, "function", "call.callback")
	elseif spec.type == "tween" then
		debug.expect_type(spec.from, "number", "tween.from")
		debug.expect_type(spec.to, "number", "tween.to")
		debug.expect_type(spec.duration, "number", "tween.duration")
		debug.check(spec.duration >= 0, "tween.duration must be non-negative")
		debug.expect_type(spec.on_value, "function", "tween.on_value")
	elseif spec.type == "serial" or spec.type == "parallel" then
		debug.expect_type(spec.children, "table", spec.type .. ".children")
		for index = 1, #spec.children do
			validate_spec(spec.children[index])
		end
	elseif spec.type == "custom" then
		debug.expect_type(spec.on_update, "function", "custom.on_update")
	else
		error("[GameKit] unknown sequence node type: " .. tostring(spec.type), 0)
	end
end

local function create_runtime(spec)
	local runtime = {
		spec = spec,
		phase = PHASE_PENDING,
		elapsed = 0,
		children = {},
		child_index = 1,
		finish_called = false,
		cancel_called = false,
	}
	for index = 1, #(spec.children or {}) do
		runtime.children[index] = create_runtime(spec.children[index])
	end
	return runtime
end

local function finish_node(runtime, context)
	if runtime.phase == PHASE_COMPLETED then
		return
	end
	runtime.phase = PHASE_COMPLETED
	if runtime.spec.on_finish and not runtime.finish_called then
		runtime.finish_called = true
		runtime.spec.on_finish(context)
	end
end

local function start_node(runtime, context)
	if runtime.phase ~= PHASE_PENDING then
		return
	end
	runtime.phase = PHASE_RUNNING
	local spec = runtime.spec
	if spec.on_start then
		spec.on_start(context)
	end

	if spec.type == "call" then
		spec.callback(context)
		finish_node(runtime, context)
	elseif spec.type == "tween" then
		spec.on_value(spec.from, false, context)
		if spec.duration == 0 then
			spec.on_value(spec.to, true, context)
			finish_node(runtime, context)
		end
	elseif spec.type == "wait" then
		if spec.duration == 0 then
			finish_node(runtime, context)
		end
	elseif spec.type == "serial" then
		if #runtime.children == 0 then
			finish_node(runtime, context)
		else
			local child = runtime.children[1]
			start_node(child, context)
			while child.phase == PHASE_COMPLETED do
				runtime.child_index = runtime.child_index + 1
				child = runtime.children[runtime.child_index]
				if not child then
					finish_node(runtime, context)
					break
				end
				start_node(child, context)
			end
		end
	elseif spec.type == "parallel" then
		if #runtime.children == 0 then
			finish_node(runtime, context)
		else
			local completed = 0
			for index = 1, #runtime.children do
				start_node(runtime.children[index], context)
				if runtime.children[index].phase == PHASE_COMPLETED then
					completed = completed + 1
				end
			end
			if completed == #runtime.children then
				finish_node(runtime, context)
			end
		end
	elseif spec.type == "custom" and spec.on_start_custom then
		local completed = spec.on_start_custom(context) == true
		if completed then
			finish_node(runtime, context)
		end
	end
end

local function update_serial(runtime, dt, context)
	local child = runtime.children[runtime.child_index]
	if child.phase == PHASE_PENDING then
		start_node(child, context)
	end
	if child.phase == PHASE_RUNNING then
		M.update_node(child, dt, context)
	end
	while child.phase == PHASE_COMPLETED do
		runtime.child_index = runtime.child_index + 1
		child = runtime.children[runtime.child_index]
		if not child then
			finish_node(runtime, context)
			return
		end
		start_node(child, context)
		if child.phase == PHASE_RUNNING then
			return
		end
	end
end

local function update_parallel(runtime, dt, context)
	local completed = 0
	for index = 1, #runtime.children do
		local child = runtime.children[index]
		if child.phase == PHASE_PENDING then
			start_node(child, context)
		end
		if child.phase == PHASE_RUNNING then
			M.update_node(child, dt, context)
		end
		if child.phase == PHASE_COMPLETED then
			completed = completed + 1
		end
	end
	if completed == #runtime.children then
		finish_node(runtime, context)
	end
end

---@param runtime table
---@param dt number
---@param context any
function M.update_node(runtime, dt, context)
	if runtime.phase ~= PHASE_RUNNING then
		return
	end
	local spec = runtime.spec
	if spec.type == "wait" then
		runtime.elapsed = math.min(spec.duration, runtime.elapsed + dt)
		if runtime.elapsed >= spec.duration then
			finish_node(runtime, context)
		end
	elseif spec.type == "tween" then
		runtime.elapsed = math.min(spec.duration, runtime.elapsed + dt)
		local value = tweener.ease(
			spec.easing or "linear",
			spec.from,
			spec.to,
			spec.duration,
			runtime.elapsed
		)
		local completed = runtime.elapsed >= spec.duration
		spec.on_value(value, completed, context)
		if completed then
			finish_node(runtime, context)
		end
	elseif spec.type == "serial" then
		update_serial(runtime, dt, context)
	elseif spec.type == "parallel" then
		update_parallel(runtime, dt, context)
	elseif spec.type == "custom" then
		runtime.elapsed = runtime.elapsed + dt
		if spec.on_update(dt, runtime.elapsed, context) == true then
			finish_node(runtime, context)
		end
	end
end

local function cancel_node(runtime, context, reason)
	if runtime.phase == PHASE_COMPLETED or runtime.phase == PHASE_CANCELLED then
		return
	end
	local was_running = runtime.phase == PHASE_RUNNING
	for index = 1, #runtime.children do
		cancel_node(runtime.children[index], context, reason)
	end
	runtime.phase = PHASE_CANCELLED
	if was_running and runtime.spec.on_cancel and not runtime.cancel_called then
		runtime.cancel_called = true
		runtime.spec.on_cancel(context, reason)
	end
end

local function skip_node(runtime, context)
	if runtime.phase == PHASE_COMPLETED or runtime.phase == PHASE_CANCELLED then
		return
	end
	if runtime.phase == PHASE_PENDING then
		start_node(runtime, context)
	end
	local spec = runtime.spec
	if runtime.phase == PHASE_COMPLETED then
		return
	end
	if spec.type == "tween" then
		spec.on_value(spec.to, true, context)
	elseif spec.type == "serial" or spec.type == "parallel" then
		for index = 1, #runtime.children do
			skip_node(runtime.children[index], context)
		end
	elseif spec.type == "custom" and spec.on_skip then
		spec.on_skip(context)
	end
	finish_node(runtime, context)
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	return {
		active = {},
		order = {},
		next_id = 1,
		paused = false,
		logger = log.new("Sequence", options.log_level or "debug"),
	}
end

---@param sequence_state table
---@param spec table
---@param options? table
---@return number handle
function M.play(sequence_state, spec, options)
	options = options or {}
	validate_spec(spec)
	local handle = sequence_state.next_id
	sequence_state.next_id = handle + 1
	local playback = {
		id = handle,
		runtime = create_runtime(spec),
		context = options.context,
		on_complete = options.on_complete,
		on_cancel = options.on_cancel,
		owner = options.owner,
	}
	sequence_state.active[handle] = playback
	sequence_state.order[#sequence_state.order + 1] = handle
	start_node(playback.runtime, playback.context)
	log.debug(sequence_state.logger, "play", handle)
	return handle
end

local function remove_playback(sequence_state, order_index, playback)
	sequence_state.active[playback.id] = nil
	table.remove(sequence_state.order, order_index)
end

---@param sequence_state table
---@param dt number
function M.update(sequence_state, dt)
	debug.expect_type(dt, "number", "dt")
	if sequence_state.paused then
		return
	end
	for order_index = #sequence_state.order, 1, -1 do
		local playback = sequence_state.active[sequence_state.order[order_index]]
		M.update_node(playback.runtime, dt, playback.context)
		if playback.runtime.phase == PHASE_COMPLETED then
			remove_playback(sequence_state, order_index, playback)
			if playback.on_complete then
				playback.on_complete(playback.context)
			end
		end
	end
end

---@param sequence_state table
---@param handle number
---@param reason? string
---@return boolean
function M.cancel(sequence_state, handle, reason)
	local playback = sequence_state.active[handle]
	if not playback then
		return false
	end
	cancel_node(playback.runtime, playback.context, reason or "cancelled")
	for order_index = #sequence_state.order, 1, -1 do
		if sequence_state.order[order_index] == handle then
			remove_playback(sequence_state, order_index, playback)
			break
		end
	end
	if playback.on_cancel then
		playback.on_cancel(playback.context, reason or "cancelled")
	end
	log.debug(sequence_state.logger, "cancel", handle, reason or "cancelled")
	return true
end

---@param sequence_state table
---@param handle number
---@return boolean
function M.skip(sequence_state, handle)
	local playback = sequence_state.active[handle]
	if not playback then
		return false
	end
	skip_node(playback.runtime, playback.context)
	for order_index = #sequence_state.order, 1, -1 do
		if sequence_state.order[order_index] == handle then
			remove_playback(sequence_state, order_index, playback)
			break
		end
	end
	if playback.on_complete then
		playback.on_complete(playback.context)
	end
	log.debug(sequence_state.logger, "skip", handle)
	return true
end

---@param sequence_state table
---@param owner string
---@param reason? string
---@return number
function M.cancel_owner(sequence_state, owner, reason)
	debug.expect_non_empty_string(owner, "owner")
	local handles = copy_array(sequence_state.order)
	local cancelled = 0
	for index = 1, #handles do
		local playback = sequence_state.active[handles[index]]
		if playback and playback.owner == owner and M.cancel(sequence_state, playback.id, reason) then
			cancelled = cancelled + 1
		end
	end
	return cancelled
end

---@param sequence_state table
---@param handle number
---@return boolean
function M.is_active(sequence_state, handle)
	return sequence_state.active[handle] ~= nil
end

---@param sequence_state table
---@param paused boolean
function M.set_paused(sequence_state, paused)
	sequence_state.paused = paused == true
end

---@param sequence_state table
---@return table
function M.service(sequence_state)
	return {
		name = "sequence",
		dependencies = {},
		api = {
			play = function(spec, options)
				return M.play(sequence_state, spec, options)
			end,
			cancel = function(handle, reason)
				return M.cancel(sequence_state, handle, reason)
			end,
			skip = function(handle)
				return M.skip(sequence_state, handle)
			end,
			cancel_owner = function(owner, reason)
				return M.cancel_owner(sequence_state, owner, reason)
			end,
			is_active = function(handle)
				return M.is_active(sequence_state, handle)
			end,
			set_paused = function(paused)
				M.set_paused(sequence_state, paused)
			end,
		},
		init = function()
			log.info(sequence_state.logger, "initialized")
		end,
		update = function(_, dt)
			M.update(sequence_state, dt)
		end,
		shutdown = function()
			sequence_state.paused = false
			local handles = copy_array(sequence_state.order)
			for index = 1, #handles do
				M.cancel(sequence_state, handles[index], "shutdown")
			end
			log.info(sequence_state.logger, "shutdown")
		end,
	}
end

---@param number number
---@return table
function M.wait(number)
	return { type = "wait", duration = number }
end

---@param callback function
---@param options? table
---@return table
function M.call(callback, options)
	options = options or {}
	return {
		type = "call",
		callback = callback,
		on_start = options.on_start,
		on_finish = options.on_finish,
		on_cancel = options.on_cancel,
	}
end

---@param children table
---@param options? table
---@return table
function M.serial(children, options)
	options = options or {}
	return {
		type = "serial",
		children = children,
		on_start = options.on_start,
		on_finish = options.on_finish,
		on_cancel = options.on_cancel,
	}
end

---@param children table
---@param options? table
---@return table
function M.parallel(children, options)
	options = options or {}
	return {
		type = "parallel",
		children = children,
		on_start = options.on_start,
		on_finish = options.on_finish,
		on_cancel = options.on_cancel,
	}
end

---@param from number
---@param to number
---@param duration number
---@param on_value function
---@param options? table
---@return table
function M.tween(from, to, duration, on_value, options)
	options = options or {}
	return {
		type = "tween",
		from = from,
		to = to,
		duration = duration,
		on_value = on_value,
		easing = options.easing,
		on_start = options.on_start,
		on_finish = options.on_finish,
		on_cancel = options.on_cancel,
	}
end

return M
