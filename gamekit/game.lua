local app = require("gamekit.core.app")
local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")

local M = {}

---@type table|nil
local current_app = nil

local function require_app()
	debug.check(current_app ~= nil, "game.init() must be called first")
	return current_app
end

---@param options? table
---@return table
function M.init(options)
	debug.check(current_app == nil, "game is already initialized")
	options = options or {}
	current_app = app.new(options)

	local services = options.services or {}
	for index = 1, #services do
		app.register_service(current_app, services[index])
	end
	return current_app
end

function M.start()
	app.start(require_app())
end

---@param dt number
function M.update(dt)
	app.update(require_app(), dt)
end

function M.shutdown()
	if not current_app then
		return
	end
	local app_state = current_app
	current_app = nil
	app.shutdown(app_state)
end

---@param event_name string
---@param callback fun(payload: any)
---@return number token
function M.on(event_name, callback)
	return event.on(require_app().events, event_name, callback)
end

---@param token number
---@return boolean
function M.off(token)
	return event.off(require_app().events, token)
end

---@param event_name string
---@param payload? any
---@return number
function M.emit(event_name, payload)
	return event.emit(require_app().events, event_name, payload)
end

---@param service_name string
---@return any
function M.service(service_name)
	return app.get_service(require_app(), service_name)
end

---@return boolean
function M.is_initialized()
	return current_app ~= nil
end

return M
