local config = require("gamekit.core.config")
local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local log = require("gamekit.core.log")
local service = require("gamekit.core.service")
local task = require("gamekit.core.task")

local M = {}

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")

	return {
		config = config.new(options.config),
		events = event.new(),
		logger = log.new("App", options.log_level or "debug"),
		services = service.new(),
		tasks = task.new(),
		started = false,
	}
end

---@param app_state table
---@param service_spec table
function M.register_service(app_state, service_spec)
	debug.check(not app_state.started, "cannot register a service after app start")
	service.register(app_state.services, service_spec)
end

---@param app_state table
function M.start(app_state)
	debug.check(not app_state.started, "app is already started")
	log.info(app_state.logger, "starting")
	service.start_all(app_state.services, app_state)
	app_state.started = true
	event.emit(app_state.events, "app.started", { app = app_state })
	log.info(app_state.logger, "started")
end

---@param app_state table
---@param dt number
function M.update(app_state, dt)
	if not app_state.started then
		return
	end
	service.update_all(app_state.services, dt)
	task.update(app_state.tasks, dt)
end

---@param app_state table
function M.shutdown(app_state)
	if not app_state.started then
		task.clear(app_state.tasks)
		event.clear(app_state.events)
		return
	end

	log.info(app_state.logger, "stopping")
	local event_ok, event_failure = pcall(event.emit, app_state.events, "app.stopping", { app = app_state })
	local service_ok, service_failure = pcall(service.shutdown_all, app_state.services)
	task.clear(app_state.tasks)
	event.clear(app_state.events)
	app_state.started = false
	log.info(app_state.logger, "stopped")

	if not event_ok then
		error(event_failure, 0)
	end
	if not service_ok then
		error(service_failure, 0)
	end
end

---@param app_state table
---@param service_name string
---@return any
function M.get_service(app_state, service_name)
	return service.get_api(app_state.services, service_name)
end

return M
