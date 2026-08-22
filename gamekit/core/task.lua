local debug = require("gamekit.core.debug")

local M = {}

local function compact(runner)
	local active = {}
	for index = 1, #runner.tasks do
		local entry = runner.tasks[index]
		if entry.active then
			active[#active + 1] = entry
		else
			runner.by_id[entry.id] = nil
		end
	end
	runner.tasks = active
end

---@return table
function M.new()
	return {
		next_id = 1,
		tasks = {},
		by_id = {},
		updating = false,
		needs_compaction = false,
	}
end

---@param runner table
---@param update_fn fun(dt: number): boolean
---@param cancel_fn? fun()
---@return number task_id
function M.start(runner, update_fn, cancel_fn)
	debug.expect_type(update_fn, "function", "update_fn")
	if cancel_fn ~= nil then
		debug.expect_type(cancel_fn, "function", "cancel_fn")
	end

	local task_id = runner.next_id
	runner.next_id = task_id + 1
	local entry = {
		id = task_id,
		update_fn = update_fn,
		cancel_fn = cancel_fn,
		active = true,
	}
	runner.tasks[#runner.tasks + 1] = entry
	runner.by_id[task_id] = entry
	return task_id
end

---@param runner table
---@param task_id number
---@return boolean cancelled
function M.cancel(runner, task_id)
	local entry = runner.by_id[task_id]
	if not entry or not entry.active then
		return false
	end

	entry.active = false
	runner.needs_compaction = true
	if entry.cancel_fn then
		entry.cancel_fn()
	end
	if not runner.updating then
		compact(runner)
		runner.needs_compaction = false
	end
	return true
end

---@param runner table
---@param dt number
function M.update(runner, dt)
	runner.updating = true
	local task_error = nil

	for index = 1, #runner.tasks do
		local entry = runner.tasks[index]
		if entry.active then
			local ok, completed = pcall(entry.update_fn, dt)
			if not ok then
				entry.active = false
				runner.needs_compaction = true
				task_error = completed
				break
			end
			if completed then
				entry.active = false
				runner.needs_compaction = true
			end
		end
	end

	runner.updating = false
	if runner.needs_compaction then
		compact(runner)
		runner.needs_compaction = false
	end
	if task_error then
		error("[GameKit] task failed: " .. tostring(task_error), 2)
	end
end

---@param runner table
function M.clear(runner)
	for index = 1, #runner.tasks do
		local entry = runner.tasks[index]
		if entry.active then
			entry.active = false
			if entry.cancel_fn then
				entry.cancel_fn()
			end
		end
	end
	compact(runner)
	runner.needs_compaction = false
end

---@param runner table
---@return number
function M.count(runner)
	return #runner.tasks
end

---@param duration number
---@return fun(dt: number): boolean
function M.wait(duration)
	debug.check(type(duration) == "number" and duration >= 0, "duration must be a non-negative number")
	local elapsed = 0
	return function(dt)
		elapsed = elapsed + dt
		return elapsed >= duration
	end
end

return M
