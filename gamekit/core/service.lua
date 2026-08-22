local debug = require("gamekit.core.debug")

local M = {}

local function call_phase(service_spec, phase, context, dt)
	local callback = service_spec[phase]
	if not callback then
		return
	end

	local ok, failure
	if phase == "update" then
		ok, failure = pcall(callback, context, dt)
	else
		ok, failure = pcall(callback, context)
	end
	if not ok then
		error(string.format(
			"[GameKit] service '%s' failed during %s: %s",
			service_spec.name,
			phase,
			tostring(failure)
		), 0)
	end
end

local function visit(registry, service_name, marks, order, path)
	local mark = marks[service_name]
	if mark == "visited" then
		return
	end
	if mark == "visiting" then
		path[#path + 1] = service_name
		error("[GameKit] service dependency cycle: " .. table.concat(path, " -> "), 0)
	end

	local service_spec = registry.by_name[service_name]
	if not service_spec then
		error("[GameKit] unknown service dependency: " .. service_name, 0)
	end

	marks[service_name] = "visiting"
	path[#path + 1] = service_name
	for index = 1, #service_spec.dependencies do
		visit(registry, service_spec.dependencies[index], marks, order, path)
	end
	path[#path] = nil
	marks[service_name] = "visited"
	order[#order + 1] = service_name
end

local function resolve_order(registry)
	local marks = {}
	local order = {}
	for index = 1, #registry.registration_order do
		visit(registry, registry.registration_order[index], marks, order, {})
	end
	return order
end

local function initialize_and_start(registry, context, order)
	for index = 1, #order do
		local service_spec = registry.by_name[order[index]]
		print("[GameKit][Service] init " .. service_spec.name)
		call_phase(service_spec, "init", context)
		registry.initialized_order[#registry.initialized_order + 1] = service_spec.name
	end

	for index = 1, #order do
		local service_spec = registry.by_name[order[index]]
		print("[GameKit][Service] start " .. service_spec.name)
		call_phase(service_spec, "start", context)
	end
end

local function shutdown_initialized(registry)
	local first_error = nil
	for index = #registry.initialized_order, 1, -1 do
		local service_spec = registry.by_name[registry.initialized_order[index]]
		print("[GameKit][Service] shutdown " .. service_spec.name)
		local ok, failure = pcall(call_phase, service_spec, "shutdown", registry.context)
		if not ok and not first_error then
			first_error = failure
		end
	end
	registry.initialized_order = {}
	registry.running = false
	if first_error then
		error(first_error, 0)
	end
end

---@return table
function M.new()
	return {
		by_name = {},
		registration_order = {},
		resolved_order = {},
		initialized_order = {},
		context = nil,
		running = false,
	}
end

---@param registry table
---@param service_spec table
function M.register(registry, service_spec)
	debug.check(not registry.running, "cannot register services while the registry is running")
	debug.expect_type(service_spec, "table", "service_spec")
	debug.expect_non_empty_string(service_spec.name, "service_spec.name")
	debug.check(registry.by_name[service_spec.name] == nil, "service already registered: " .. service_spec.name)

	service_spec.dependencies = service_spec.dependencies or {}
	debug.expect_type(service_spec.dependencies, "table", "service_spec.dependencies")
	for index = 1, #service_spec.dependencies do
		debug.expect_non_empty_string(service_spec.dependencies[index], "service dependency")
	end

	registry.by_name[service_spec.name] = service_spec
	registry.registration_order[#registry.registration_order + 1] = service_spec.name
end

---@param registry table
---@param service_name string
---@return table
function M.get(registry, service_name)
	debug.expect_non_empty_string(service_name, "service_name")
	local service_spec = registry.by_name[service_name]
	debug.check(service_spec ~= nil, "unknown service: " .. service_name)
	return service_spec
end

---@param registry table
---@param service_name string
---@return any
function M.get_api(registry, service_name)
	local service_spec = M.get(registry, service_name)
	return service_spec.api
end

---@param registry table
---@param context table
function M.start_all(registry, context)
	debug.check(not registry.running, "service registry is already running")
	registry.context = context
	registry.resolved_order = resolve_order(registry)

	local ok, failure = pcall(initialize_and_start, registry, context, registry.resolved_order)
	if not ok then
		local cleanup_ok, cleanup_failure = pcall(shutdown_initialized, registry)
		if not cleanup_ok then
			print("[GameKit][Service] cleanup failed: " .. tostring(cleanup_failure))
		end
		error(failure, 0)
	end
	registry.running = true
end

---@param registry table
---@param dt number
function M.update_all(registry, dt)
	debug.check(registry.running, "service registry is not running")
	for index = 1, #registry.resolved_order do
		local service_spec = registry.by_name[registry.resolved_order[index]]
		call_phase(service_spec, "update", registry.context, dt)
	end
end

---@param registry table
function M.shutdown_all(registry)
	if #registry.initialized_order == 0 then
		registry.running = false
		return
	end
	shutdown_initialized(registry)
end

---@param registry table
---@return boolean
function M.is_running(registry)
	return registry.running
end

return M
