local narrative = require("gamekit.narrative.narrative")
local presentation_commands = require("gamekit.narrative.presentation_commands")
local scene_command = require("gamekit.narrative.scene_command")

local M = {}

local function append_unique(values, seen, value)
	if type(value) == "string" and value ~= "" and not seen[value] then
		seen[value] = true
		values[#values + 1] = value
	end
end

local function collect_command_localization(command, values, seen)
	if type(command) ~= "table" then
		return
	end
	append_unique(values, seen, command.text_key)
	if type(command.options) == "table" then
		for index = 1, #command.options do
			local option = command.options[index]
			if type(option) == "table" then
				append_unique(values, seen, option.text_key)
			end
		end
	end
end

local function quoted(value)
	return string.format("%q", value)
end

local function module_path(resource_path)
	local path = string.gsub(resource_path, "^/", "")
	path = string.gsub(path, "%.lua$", "")
	return string.gsub(path, "/", ".")
end

---@param value string
---@return boolean
function M.is_stable_id(value)
	return type(value) == "string" and string.match(value, "^[a-z][a-z0-9_]*$") ~= nil
end

---@param value string
---@return string
function M.generate_id(value)
	if type(value) ~= "string" then
		error("value must be a string", 2)
	end
	local stable_id = string.lower(value)
	stable_id = string.gsub(stable_id, "[^a-z0-9]+", "_")
	stable_id = string.gsub(stable_id, "^_+", "")
	stable_id = string.gsub(stable_id, "_+$", "")
	stable_id = string.gsub(stable_id, "_+", "_")
	if stable_id == "" then
		stable_id = "id"
	elseif not string.match(stable_id, "^[a-z]") then
		stable_id = "id_" .. stable_id
	end
	return stable_id
end

---@param story_data table
---@return string[]
function M.collect_localization_keys(story_data)
	local values = {}
	local seen = {}
	if type(story_data) ~= "table" or type(story_data.nodes) ~= "table" then
		return values
	end
	for _, commands in pairs(story_data.nodes) do
		if type(commands) == "table" then
			for index = 1, #commands do
				collect_command_localization(commands[index], values, seen)
			end
		end
	end
	table.sort(values)
	return values
end

---@param locale table
---@return table result
function M.validate_locale(locale)
	local errors = {}
	if type(locale) ~= "table" then
		return { valid = false, errors = { "locale must return a table" }, warnings = {} }
	end
	for key, value in pairs(locale) do
		if type(key) ~= "string" or key == "" then
			errors[#errors + 1] = "locale keys must be non-empty strings"
		elseif type(value) ~= "string" then
			errors[#errors + 1] = "locale value must be a string: " .. key
		end
	end
	table.sort(errors)
	return { valid = #errors == 0, errors = errors, warnings = {} }
end

---@param story_data table
---@param locale table
---@return table result
function M.validate_story(story_data, locale)
	local locale_result = M.validate_locale(locale)
	if not locale_result.valid then
		return locale_result
	end
	local narrative_state = narrative.new({
		has_localization = function(key)
			return locale[key] ~= nil
		end,
		log_level = "error",
	})
	presentation_commands.register(narrative_state)
	scene_command.register(narrative_state)
	local registered_story = narrative.register_story(narrative_state, story_data)
	return narrative.validate_story(narrative_state, registered_story.id)
end

---@param story_data table
---@param locale table
---@return table result
function M.check_missing_localization(story_data, locale)
	local missing = {}
	local keys = M.collect_localization_keys(story_data)
	for index = 1, #keys do
		if locale[keys[index]] == nil then
			missing[#missing + 1] = keys[index]
		end
	end
	return {
		valid = #missing == 0,
		missing = missing,
		referenced_count = #keys,
	}
end

---@param scene_id string
---@return string
function M.narrative_scene_template(scene_id)
	if not M.is_stable_id(scene_id) then
		error("scene_id must be a stable snake_case id", 2)
	end
	local text_key = "story." .. scene_id .. ".start"
	return table.concat({
		"return {",
		"\tid = " .. quoted(scene_id) .. ",",
		"\tentry = \"start\",",
		"\tnodes = {",
		"\t\tstart = {",
		"\t\t\t{ type = \"say\", speaker_id = \"narrator\", text_key = " .. quoted(text_key) .. " },",
		"\t\t\t{ type = \"end\" },",
		"\t\t},",
		"\t},",
		"}",
		"",
	}, "\n")
end

---@param character_id string
---@return string
function M.character_template(character_id)
	if not M.is_stable_id(character_id) then
		error("character_id must be a stable snake_case id", 2)
	end
	return table.concat({
		"return {",
		"\tid = " .. quoted(character_id) .. ",",
		"\tdisplay_name_key = " .. quoted("character." .. character_id .. ".name") .. ",",
		"\tportrait = \"\",",
		"}",
		"",
	}, "\n")
end

---@param dialogue_id string
---@return string
function M.dialogue_template(dialogue_id)
	if not M.is_stable_id(dialogue_id) then
		error("dialogue_id must be a stable snake_case id", 2)
	end
	return table.concat({
		"return {",
		"\tid = " .. quoted(dialogue_id) .. ",",
		"\tentry = \"start\",",
		"\tnodes = {",
		"\t\tstart = {",
		"\t\t\t{ type = \"say\", speaker_id = \"narrator\", text_key = " .. quoted("dialogue." .. dialogue_id .. ".line_1") .. " },",
		"\t\t\t{ type = \"end\" },",
		"\t\t},",
		"\t},",
		"}",
		"",
	}, "\n")
end

---@param story_entries table[] Array of { path: string, data: table }.
---@return table result
function M.build_story_database(story_entries)
	if type(story_entries) ~= "table" then
		error("story_entries must be a table", 2)
	end
	local errors = {}
	local stories = {}
	local by_id = {}
	for index = 1, #story_entries do
		local entry = story_entries[index]
		if type(entry) ~= "table" or type(entry.path) ~= "string" or type(entry.data) ~= "table" then
			errors[#errors + 1] = "story entry " .. index .. " must contain path and data"
		else
			local story_id = entry.data.id
			if not M.is_stable_id(story_id) then
				errors[#errors + 1] = entry.path .. " has an invalid story id"
			elseif by_id[story_id] then
				errors[#errors + 1] = "duplicate story id " .. story_id .. ": " .. by_id[story_id].path .. " and " .. entry.path
			else
				local story = {
					id = story_id,
					path = entry.path,
					module = module_path(entry.path),
				}
				by_id[story_id] = story
				stories[#stories + 1] = story
			end
		end
	end
	table.sort(errors)
	table.sort(stories, function(left, right)
		return left.id < right.id
	end)
	if #errors > 0 then
		return { valid = false, errors = errors, stories = stories }
	end

	local lines = {
		"-- Generated by GameKit Editor Tools. Do not edit by hand.",
		"return {",
		"\tby_id = {",
	}
	for index = 1, #stories do
		local story = stories[index]
		lines[#lines + 1] = string.format("\t\t[%s] = %s,", quoted(story.id), quoted(story.module))
	end
	lines[#lines + 1] = "\t},"
	lines[#lines + 1] = "\torder = {"
	for index = 1, #stories do
		lines[#lines + 1] = "\t\t" .. quoted(stories[index].id) .. ","
	end
	lines[#lines + 1] = "\t},"
	lines[#lines + 1] = "}"
	lines[#lines + 1] = ""
	return {
		valid = true,
		errors = {},
		stories = stories,
		content = table.concat(lines, "\n"),
	}
end

---@param shader_id string
---@param shader_directory? string Absolute project resource directory.
---@return table[] resources Array of { path: string, content: string }.
function M.sprite_shader_material_template(shader_id, shader_directory)
	if not M.is_stable_id(shader_id) then
		error("shader_id must be a stable snake_case id", 2)
	end
	shader_directory = shader_directory or "/game/shaders"
	if type(shader_directory) ~= "string"
		or string.sub(shader_directory, 1, 1) ~= "/"
		or string.sub(shader_directory, -1) == "/"
	then
		error("shader_directory must be an absolute project resource directory", 2)
	end
	local root = shader_directory .. "/" .. shader_id
	local vertex_program = table.concat({
		"#version 140",
		"",
		"in highp vec4 position;",
		"in mediump vec2 texcoord0;",
		"",
		"out mediump vec2 var_texcoord0;",
		"",
		"uniform vs_uniforms",
		"{",
		"\thighp mat4 view_proj;",
		"};",
		"",
		"void main()",
		"{",
		"\tgl_Position = view_proj * vec4(position.xyz, 1.0);",
		"\tvar_texcoord0 = texcoord0;",
		"}",
		"",
	}, "\n")
	local fragment_program = table.concat({
		"#version 140",
		"",
		"in mediump vec2 var_texcoord0;",
		"",
		"out vec4 out_fragColor;",
		"",
		"uniform mediump sampler2D texture_sampler;",
		"uniform fs_uniforms",
		"{",
		"\tmediump vec4 tint;",
		"};",
		"",
		"void main()",
		"{",
		"\tmediump vec4 tint_pm = vec4(tint.xyz * tint.w, tint.w);",
		"\tout_fragColor = texture(texture_sampler, var_texcoord0) * tint_pm;",
		"}",
		"",
	}, "\n")
	local material = table.concat({
		"name: " .. quoted(shader_id),
		"tags: \"tile\"",
		"vertex_program: " .. quoted(root .. ".vp"),
		"fragment_program: " .. quoted(root .. ".fp"),
		"vertex_constants {",
		"  name: \"view_proj\"",
		"  type: CONSTANT_TYPE_VIEWPROJ",
		"}",
		"fragment_constants {",
		"  name: \"tint\"",
		"  type: CONSTANT_TYPE_USER",
		"  value {",
		"    x: 1.0",
		"    y: 1.0",
		"    z: 1.0",
		"    w: 1.0",
		"  }",
		"}",
		"samplers {",
		"  name: \"texture_sampler\"",
		"  wrap_u: WRAP_MODE_CLAMP_TO_EDGE",
		"  wrap_v: WRAP_MODE_CLAMP_TO_EDGE",
		"  filter_min: FILTER_MODE_MIN_DEFAULT",
		"  filter_mag: FILTER_MODE_MAG_DEFAULT",
		"}",
		"",
	}, "\n")
	return {
		{ path = root .. ".vp", content = vertex_program },
		{ path = root .. ".fp", content = fragment_program },
		{ path = root .. ".material", content = material },
	}
end

return M
