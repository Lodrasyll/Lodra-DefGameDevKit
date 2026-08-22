local debug = require("gamekit.core.debug")
local druid = require("druid.druid")

local M = {}

---@param options? table
function M.configure(options)
	options = options or {}
	if options.text then
		debug.expect_type(options.text, "function", "options.text")
		druid.set_text_function(options.text)
	end
	if options.sound then
		debug.expect_type(options.sound, "function", "options.sound")
		druid.set_sound_function(options.sound)
	end
end

---@param gui_context table
---@param style? table
---@return table
function M.new(gui_context, style)
	return druid.new(gui_context, style)
end

---@param instance table
---@param action_id userdata
---@param action table
---@return boolean
function M.on_input(instance, action_id, action)
	return instance:on_input(action_id, action)
end

---@param instance table
function M.final(instance)
	instance:final()
end

return M
