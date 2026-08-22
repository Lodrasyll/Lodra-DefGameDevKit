local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local lang = require("lang.lang")
local log = require("gamekit.core.log")

local M = {}

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	debug.expect_type(options.languages, "table", "options.languages")
	debug.check(#options.languages > 0, "options.languages must not be empty")
	return {
		languages = options.languages,
		initial_language = options.initial_language,
		events = nil,
		logger = log.new("Localization", options.log_level or "debug"),
	}
end

---@param localization_state table
---@return table
function M.service(localization_state)
	return {
		name = "localization",
		dependencies = {},
		api = {
			text = function(text_key)
				return M.text(localization_state, text_key)
			end,
			format = function(text_key, ...)
				return M.format(localization_state, text_key, ...)
			end,
			has = function(text_key)
				return M.has(localization_state, text_key)
			end,
			language = function()
				return lang.get_lang()
			end,
			set_language = function(language_id)
				return M.set_language(localization_state, language_id)
			end,
		},
		init = function(app_context)
			localization_state.events = app_context.events
			lang.on_lang_changed = function()
				event.emit(localization_state.events, "localization.changed", {
					language = lang.get_lang(),
				})
			end
			lang.init(localization_state.languages, localization_state.initial_language)
			log.info(localization_state.logger, "initialized", lang.get_lang())
		end,
		shutdown = function()
			lang.on_lang_changed = function() end
			localization_state.events = nil
			log.info(localization_state.logger, "shutdown")
		end,
	}
end

---@param localization_state table
---@param text_key string
---@return string
function M.text(localization_state, text_key)
	debug.expect_non_empty_string(text_key, "text_key")
	return lang.txt(text_key)
end

---@param localization_state table
---@param text_key string
---@param ... any
---@return string
function M.format(localization_state, text_key, ...)
	debug.expect_non_empty_string(text_key, "text_key")
	return lang.txp(text_key, ...)
end

---@param localization_state table
---@param text_key string
---@return boolean
function M.has(localization_state, text_key)
	debug.expect_non_empty_string(text_key, "text_key")
	return lang.is_exist(text_key)
end

---@param localization_state table
---@param language_id string
function M.set_language(localization_state, language_id)
	debug.expect_non_empty_string(language_id, "language_id")
	debug.check(lang.is_lang_available(language_id), "unknown language: " .. language_id)
	lang.set_lang(language_id)
end

return M
