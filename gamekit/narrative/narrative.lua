local command_registry = require("gamekit.narrative.command_registry")
local commands = require("gamekit.narrative.commands")
local context = require("gamekit.narrative.context")
local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")
local runner = require("gamekit.narrative.runner")
local story = require("gamekit.narrative.story")
local validator = require("gamekit.narrative.validator")

local M = {}

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	local registry_state = options.registry or command_registry.new()
	if not options.registry then
		commands.register_all(registry_state)
	end
	local context_state = options.context or context.new()
	local narrative_state = {
		registry = registry_state,
		context = context_state,
		runner = nil,
		stories = {},
		has_localization = options.has_localization,
		dependencies = options.dependencies or {},
		logger = log.new("NarrativeService", options.log_level or "debug"),
	}
	narrative_state.runner = runner.new({
		registry = registry_state,
		context = context_state,
		log_level = options.log_level,
	})
	return narrative_state
end

---@param narrative_state table
---@param story_data table
---@return table loaded_story
function M.register_story(narrative_state, story_data)
	local loaded_story = story.load(story_data)
	debug.expect_non_empty_string(loaded_story.id, "story.id")
	debug.check(narrative_state.stories[loaded_story.id] == nil, "story already registered: " .. loaded_story.id)
	narrative_state.stories[loaded_story.id] = loaded_story
	return loaded_story
end

---@param narrative_state table
---@param command_name string
---@param command_spec table
function M.register_command(narrative_state, command_name, command_spec)
	command_registry.register(narrative_state.registry, command_name, command_spec)
end

---@param narrative_state table
---@param story_id string
---@return table
function M.validate_story(narrative_state, story_id)
	local story_data = narrative_state.stories[story_id]
	debug.check(story_data ~= nil, "unknown story: " .. tostring(story_id))
	return validator.validate(narrative_state.registry, story_data, {
		has_localization = narrative_state.has_localization,
	})
end

---@param narrative_state table
---@param story_id string
---@return boolean
---@return string|nil
function M.start(narrative_state, story_id)
	local story_data = narrative_state.stories[story_id]
	debug.check(story_data ~= nil, "unknown story: " .. tostring(story_id))
	local validation = M.validate_story(narrative_state, story_id)
	if not validation.valid then
		return false, table.concat(validation.errors, "\n")
	end
	return runner.start(narrative_state.runner, story_data)
end

---@param narrative_state table
---@return table
function M.service(narrative_state)
	return {
		name = "narrative",
		dependencies = narrative_state.dependencies,
		api = {
			start = function(story_id)
				return M.start(narrative_state, story_id)
			end,
			advance = function()
				return runner.advance(narrative_state.runner)
			end,
			choose = function(option_id)
				return runner.choose(narrative_state.runner, option_id)
			end,
			skip = function()
				return runner.skip(narrative_state.runner)
			end,
			pause = function()
				return runner.pause(narrative_state.runner)
			end,
			resume = function()
				return runner.resume(narrative_state.runner)
			end,
			cancel = function()
				return runner.cancel(narrative_state.runner)
			end,
			complete_external = function(external_id)
				return runner.complete_external(narrative_state.runner, external_id)
			end,
			snapshot = function()
				return runner.snapshot(narrative_state.runner)
			end,
			restore = function(story_id, snapshot)
				local story_data = narrative_state.stories[story_id]
				debug.check(story_data ~= nil, "unknown story: " .. tostring(story_id))
				return runner.restore(narrative_state.runner, story_data, snapshot)
			end,
			phase = function()
				return runner.phase(narrative_state.runner)
			end,
		},
		init = function()
			for story_id in pairs(narrative_state.stories) do
				local validation = M.validate_story(narrative_state, story_id)
				debug.check(validation.valid, table.concat(validation.errors, "\n"))
			end
			log.info(narrative_state.logger, "initialized")
		end,
		update = function(_, dt)
			runner.update(narrative_state.runner, dt)
		end,
		shutdown = function()
			runner.cancel(narrative_state.runner)
			log.info(narrative_state.logger, "shutdown")
		end,
	}
end

return M
