local app = require("gamekit.core.app")
local config = require("gamekit.core.config")
local event = require("gamekit.core.event")
local service = require("gamekit.core.service")
local signal = require("gamekit.core.signal")
local task = require("gamekit.core.task")

local M = {}

local function assert_equal(actual, expected, label)
	if actual ~= expected then
		error(string.format(
			"[GameKit][Test] %s: expected %s, got %s",
			label,
			tostring(expected),
			tostring(actual)
		), 2)
	end
end

local function expect_failure(callback, expected_fragment)
	local ok, failure = pcall(callback)
	if ok then
		error("[GameKit][Test] expected failure containing: " .. expected_fragment, 2)
	end
	if not string.find(tostring(failure), expected_fragment, 1, true) then
		error(string.format(
			"[GameKit][Test] expected failure containing '%s', got '%s'",
			expected_fragment,
			tostring(failure)
		), 2)
	end
end

local function test_config_instances()
	local first = config.new({ mode = "first" })
	local second = config.new({ mode = "second" })
	config.set(first, "mode", "changed")
	assert_equal(config.get(first, "mode"), "changed", "first config")
	assert_equal(config.get(second, "mode"), "second", "second config isolation")
end

local function test_event_bus()
	local bus = event.new()
	local received = 0
	local second_token = nil
	event.on(bus, "value", function(payload)
		received = received + payload
		event.off(bus, second_token)
	end)
	second_token = event.on(bus, "value", function(payload)
		received = received + payload * 100
	end)

	assert_equal(event.emit(bus, "value", 3), 1, "event delivery count")
	assert_equal(received, 3, "event removal during dispatch")
	assert_equal(event.listener_count(bus, "value"), 1, "event listener count")
	event.clear(bus)
	assert_equal(event.listener_count(bus, "value"), 0, "event clear")
end

local function test_signal()
	local signal_state = signal.new()
	local received = nil
	local token = signal.connect(signal_state, function(payload)
		received = payload
	end)
	assert_equal(signal.emit(signal_state, "ready"), 1, "signal delivery count")
	assert_equal(received, "ready", "signal payload")
	assert_equal(signal.disconnect(signal_state, token), true, "signal disconnect")
end

local function test_tasks()
	local runner = task.new()
	task.start(runner, task.wait(0.1))
	task.update(runner, 0.05)
	assert_equal(task.count(runner), 1, "waiting task remains active")
	task.update(runner, 0.05)
	assert_equal(task.count(runner), 0, "waiting task completes")

	local cancelled = false
	local task_id = task.start(runner, task.wait(1.0), function()
		cancelled = true
	end)
	assert_equal(task.cancel(runner, task_id), true, "task cancellation")
	assert_equal(cancelled, true, "task cancellation callback")
	assert_equal(task.count(runner), 0, "cancelled task removed")
end

local function test_services()
	local registry = service.new()
	local order = {}
	service.register(registry, {
		name = "second",
		dependencies = { "first" },
		init = function()
			order[#order + 1] = "second.init"
		end,
		start = function()
			order[#order + 1] = "second.start"
		end,
		shutdown = function()
			order[#order + 1] = "second.shutdown"
		end,
	})
	service.register(registry, {
		name = "first",
		dependencies = {},
		init = function()
			order[#order + 1] = "first.init"
		end,
		start = function()
			order[#order + 1] = "first.start"
		end,
		shutdown = function()
			order[#order + 1] = "first.shutdown"
		end,
	})

	service.start_all(registry, {})
	assert_equal(
		table.concat(order, ","),
		"first.init,second.init,first.start,second.start",
		"service dependency order"
	)
	service.shutdown_all(registry)
	assert_equal(
		table.concat(order, ","),
		"first.init,second.init,first.start,second.start,second.shutdown,first.shutdown",
		"service reverse shutdown"
	)

	expect_failure(function()
		service.register(registry, { name = "first" })
	end, "service already registered")

	local cycle = service.new()
	service.register(cycle, { name = "a", dependencies = { "b" } })
	service.register(cycle, { name = "b", dependencies = { "a" } })
	expect_failure(function()
		service.start_all(cycle, {})
	end, "service dependency cycle")

	local missing = service.new()
	service.register(missing, { name = "dependent", dependencies = { "missing" } })
	expect_failure(function()
		service.start_all(missing, {})
	end, "unknown service dependency")
end

local function test_app_instances()
	local first = app.new({ config = { identity = "first" } })
	local second = app.new({ config = { identity = "second" } })
	config.set(first.config, "identity", "changed")
	assert_equal(config.get(first.config, "identity"), "changed", "first app config")
	assert_equal(config.get(second.config, "identity"), "second", "app state isolation")
end

function M.run()
	test_config_instances()
	test_event_bus()
	test_signal()
	test_tasks()
	test_services()
	test_app_instances()
	print("[GameKit][Test] core passed")
end

return M
