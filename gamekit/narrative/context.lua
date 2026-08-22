local debug = require("gamekit.core.debug")

local M = {}

local function copy_value(value, seen)
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, child in pairs(value) do
		result[copy_value(key, seen)] = copy_value(child, seen)
	end
	return result
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	debug.expect_type(options, "table", "options")
	return {
		variables = copy_value(options.variables or {}),
		committed_choices = copy_value(options.committed_choices or {}),
		on_set = options.on_set,
		on_signal = options.on_signal,
		on_present = options.on_present,
		on_clear = options.on_clear,
	}
end

---@param narrative_context table
---@param variable_name string
---@param default_value? any
---@return any
function M.get(narrative_context, variable_name, default_value)
	debug.expect_non_empty_string(variable_name, "variable_name")
	local value = narrative_context.variables[variable_name]
	if value == nil then
		return default_value
	end
	return value
end

---@param narrative_context table
---@param variable_name string
---@param value any
function M.set(narrative_context, variable_name, value)
	debug.expect_non_empty_string(variable_name, "variable_name")
	debug.check(value ~= nil, "narrative variable value must not be nil")
	narrative_context.variables[variable_name] = value
	if narrative_context.on_set then
		narrative_context.on_set(variable_name, value)
	end
end

---@param narrative_context table
---@param signal_name string
---@param payload? table
function M.signal(narrative_context, signal_name, payload)
	debug.expect_non_empty_string(signal_name, "signal_name")
	if narrative_context.on_signal then
		narrative_context.on_signal(signal_name, payload)
	end
end

---@param narrative_context table
---@param presentation table
function M.present(narrative_context, presentation)
	if narrative_context.on_present then
		narrative_context.on_present(copy_value(presentation))
	end
end

---@param narrative_context table
function M.clear_presentation(narrative_context)
	if narrative_context.on_clear then
		narrative_context.on_clear()
	end
end

---@param narrative_context table
---@param choice_id string
---@param option_id string
function M.commit_choice(narrative_context, choice_id, option_id)
	debug.expect_non_empty_string(choice_id, "choice_id")
	debug.expect_non_empty_string(option_id, "option_id")
	debug.check(narrative_context.committed_choices[choice_id] == nil, "choice already committed: " .. choice_id)
	narrative_context.committed_choices[choice_id] = option_id
end

---@param narrative_context table
---@return table
function M.snapshot(narrative_context)
	return {
		variables = copy_value(narrative_context.variables),
		committed_choices = copy_value(narrative_context.committed_choices),
	}
end

---@param narrative_context table
---@param snapshot table
function M.restore(narrative_context, snapshot)
	debug.expect_type(snapshot, "table", "context snapshot")
	debug.expect_type(snapshot.variables, "table", "context snapshot.variables")
	debug.expect_type(snapshot.committed_choices, "table", "context snapshot.committed_choices")
	narrative_context.variables = copy_value(snapshot.variables)
	narrative_context.committed_choices = copy_value(snapshot.committed_choices)
end

return M
