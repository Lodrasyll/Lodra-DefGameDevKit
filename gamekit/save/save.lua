local debug = require("gamekit.core.debug")
local event = require("gamekit.core.event")
local log = require("gamekit.core.log")

local M = {}

local GENERATIONS = { "a", "b" }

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

local function default_path(application_id, filename)
	return sys.get_save_file(application_id, filename)
end

local function default_read(path)
	local ok, result = pcall(sys.load, path)
	if not ok then
		return nil, tostring(result)
	end
	if not next(result) then
		return nil, "not_found"
	end
	return result
end

local function default_write(path, data)
	local ok, failure = pcall(sys.save, path, data)
	if not ok then
		return false, tostring(failure)
	end
	return true
end

local function default_validate_payload(payload)
	if type(payload) ~= "table" then
		return false, "payload must be a table"
	end
	return true
end

local function validate_payload(save_state, payload)
	local ok, valid, validation_error = pcall(save_state.validate_payload, payload)
	if not ok then
		return false, "payload validator failed: " .. tostring(valid)
	end
	if not valid then
		return false, tostring(validation_error or "payload is invalid")
	end
	return true
end

local function normalize_slot(slot)
	local slot_type = type(slot)
	debug.check(slot_type == "string" or slot_type == "number", "slot must be a string or number")
	local slot_name = tostring(slot)
	debug.check(string.match(slot_name, "^[%w_-]+$") ~= nil, "slot contains unsupported characters: " .. slot_name)
	return slot_name
end

local function generation_filename(save_state, slot_name, generation)
	return string.format("%s_%s_%s", save_state.file_prefix, slot_name, generation)
end

local function generation_path(save_state, slot_name, generation)
	return save_state.storage.path(
		save_state.application_id,
		generation_filename(save_state, slot_name, generation)
	)
end

local function validate_envelope(envelope, slot_name)
	if type(envelope) ~= "table" then
		return false, "save root is not a table"
	end
	if type(envelope.save_version) ~= "number" then
		return false, "save_version is missing or invalid"
	end
	if type(envelope.revision) ~= "number" or envelope.revision < 1 then
		return false, "revision is missing or invalid"
	end
	if envelope.slot ~= slot_name then
		return false, "slot metadata does not match"
	end
	if type(envelope.game_version) ~= "string" then
		return false, "game_version is missing or invalid"
	end
	if type(envelope.saved_at) ~= "number" then
		return false, "saved_at is missing or invalid"
	end
	if type(envelope.payload) ~= "table" then
		return false, "payload is missing or invalid"
	end
	return true
end

local function inspect_generation(save_state, slot_name, generation)
	local path_ok, path_or_error = pcall(generation_path, save_state, slot_name, generation)
	if not path_ok then
		return {
			generation = generation,
			path = "",
			error = "path_failed: " .. tostring(path_or_error),
		}
	end

	local path = path_or_error
	local read_ok, data, read_error = pcall(save_state.storage.read, path)
	if not read_ok then
		return {
			generation = generation,
			path = path,
			error = "read_failed: " .. tostring(data),
		}
	end
	if not data then
		return {
			generation = generation,
			path = path,
			error = read_error or "not_found",
		}
	end

	local valid, validation_error = validate_envelope(data, slot_name)
	return {
		generation = generation,
		path = path,
		data = valid and data or nil,
		error = valid and nil or validation_error,
	}
end

local function inspect_slot(save_state, slot_name)
	return {
		inspect_generation(save_state, slot_name, GENERATIONS[1]),
		inspect_generation(save_state, slot_name, GENERATIONS[2]),
	}
end

local function latest_valid(inspections)
	local latest = nil
	for index = 1, #inspections do
		local inspection = inspections[index]
		if inspection.data and (not latest or inspection.data.revision > latest.data.revision) then
			latest = inspection
		end
	end
	return latest
end

local function slot_failure(inspections)
	for index = 1, #inspections do
		local read_error = inspections[index].error
		if read_error and read_error ~= "not_found" then
			return "corrupt_save: " .. tostring(read_error)
		end
	end
	return "not_found"
end

local function emit_save_event(save_state, event_name, payload)
	if save_state.events then
		event.emit(save_state.events, event_name, payload)
	end
end

local function migrate_payload(save_state, envelope)
	if envelope.save_version > save_state.current_version then
		return nil, "future_version"
	end

	local payload = copy_value(envelope.payload)
	local version = envelope.save_version
	while version < save_state.current_version do
		local migration = save_state.migrations[version]
		if not migration then
			return nil, "missing_migration_" .. version .. "_to_" .. (version + 1)
		end
		local ok, migrated_or_error = pcall(migration, payload, copy_value(envelope))
		if not ok then
			return nil, "migration_failed: " .. tostring(migrated_or_error)
		end
		if type(migrated_or_error) ~= "table" then
			return nil, "migration_failed: migration must return a table"
		end
		payload = migrated_or_error
		version = version + 1
	end
	return payload
end

---@param options table
---@return table
function M.new(options)
	debug.expect_type(options, "table", "options")
	debug.expect_non_empty_string(options.application_id, "options.application_id")
	local current_version = options.current_version or 1
	debug.expect_type(current_version, "number", "options.current_version")
	debug.check(current_version >= 1 and current_version % 1 == 0, "options.current_version must be a positive integer")
	local file_prefix = options.file_prefix or "gamekit_save"
	debug.expect_non_empty_string(file_prefix, "options.file_prefix")
	debug.check(string.match(file_prefix, "^[%w_-]+$") ~= nil, "options.file_prefix contains unsupported characters")
	local game_version = options.game_version or "0.1.0"
	debug.expect_non_empty_string(game_version, "options.game_version")
	local migrations = options.migrations or {}
	debug.expect_type(migrations, "table", "options.migrations")
	local validate_callback = options.validate_payload or default_validate_payload
	debug.expect_type(validate_callback, "function", "options.validate_payload")
	local dependencies = options.dependencies or {}
	debug.expect_type(dependencies, "table", "options.dependencies")
	if options.capture then
		debug.expect_type(options.capture, "function", "options.capture")
	end
	if options.restore then
		debug.expect_type(options.restore, "function", "options.restore")
	end
	local storage = options.storage or {
		path = default_path,
		read = default_read,
		write = default_write,
	}
	debug.expect_type(storage, "table", "options.storage")
	debug.expect_type(storage.path, "function", "options.storage.path")
	debug.expect_type(storage.read, "function", "options.storage.read")
	debug.expect_type(storage.write, "function", "options.storage.write")

	return {
		application_id = options.application_id,
		file_prefix = file_prefix,
		game_version = game_version,
		current_version = current_version,
		migrations = migrations,
		storage = storage,
		validate_payload = validate_callback,
		capture = options.capture,
		restore = options.restore,
		dependencies = dependencies,
		events = nil,
		logger = log.new("Save", options.log_level or "debug"),
	}
end

---@param save_state table
---@return table
function M.service(save_state)
	return {
		name = "save",
		dependencies = save_state.dependencies,
		api = {
			save_slot = function(slot, payload)
				if payload == nil then
					debug.check(save_state.capture ~= nil, "save payload is required when no capture callback is configured")
					payload = save_state.capture()
				end
				return M.write(save_state, slot, payload)
			end,
			load_slot = function(slot)
				local payload, metadata_or_error = M.load(save_state, slot)
				if payload and save_state.restore then
					save_state.restore(payload)
				end
				return payload, metadata_or_error
			end,
			quick_save = function()
				debug.check(save_state.capture ~= nil, "quick_save requires a capture callback")
				return M.write(save_state, "quick", save_state.capture())
			end,
			quick_load = function()
				local payload, metadata_or_error = M.load(save_state, "quick")
				if payload and save_state.restore then
					save_state.restore(payload)
				end
				return payload, metadata_or_error
			end,
			metadata = function(slot)
				return M.metadata(save_state, slot)
			end,
		},
		init = function(context)
			save_state.events = context.events
			log.info(save_state.logger, "initialized", "schema", save_state.current_version)
		end,
		shutdown = function()
			save_state.events = nil
			log.info(save_state.logger, "shutdown")
		end,
	}
end

---@param save_state table
---@param slot string|number
---@param payload table
---@return boolean saved
---@return table|string metadata_or_error
function M.write(save_state, slot, payload)
	debug.expect_type(payload, "table", "payload")
	local payload_valid, payload_error = validate_payload(save_state, payload)
	if not payload_valid then
		return false, "invalid_payload: " .. payload_error
	end
	local slot_name = normalize_slot(slot)
	local inspections = inspect_slot(save_state, slot_name)
	local latest = latest_valid(inspections)
	if latest and latest.data.save_version > save_state.current_version then
		return false, "future_version"
	end

	local revision = latest and latest.data.revision + 1 or 1
	local target_generation = latest and (latest.generation == "a" and "b" or "a") or "a"
	local path_ok, target_path_or_error = pcall(generation_path, save_state, slot_name, target_generation)
	if not path_ok then
		local failure = "path_failed: " .. tostring(target_path_or_error)
		emit_save_event(save_state, "save.failed", { slot = slot_name, error = failure })
		return false, failure
	end
	local target_path = target_path_or_error
	local envelope = {
		save_version = save_state.current_version,
		game_version = save_state.game_version,
		slot = slot_name,
		revision = revision,
		saved_at = os.time(),
		payload = copy_value(payload),
	}

	local write_ok, written, write_error = pcall(save_state.storage.write, target_path, envelope)
	if not write_ok then
		write_error = written
		written = false
	end
	if not written then
		local failure = "write_failed: " .. tostring(write_error or "unknown error")
		emit_save_event(save_state, "save.failed", { slot = slot_name, error = failure })
		return false, failure
	end

	local verification = inspect_generation(save_state, slot_name, target_generation)
	if not verification.data or verification.data.revision ~= revision then
		local failure = "verification_failed: " .. tostring(verification.error or "revision mismatch")
		emit_save_event(save_state, "save.failed", { slot = slot_name, error = failure })
		return false, failure
	end

	local metadata = M.metadata(save_state, slot_name)
	log.info(save_state.logger, "saved", slot_name, "revision", revision, "generation", target_generation)
	emit_save_event(save_state, "save.completed", metadata)
	return true, metadata
end

---@param save_state table
---@param slot string|number
---@return table|nil payload
---@return table|string metadata_or_error
function M.load(save_state, slot)
	local slot_name = normalize_slot(slot)
	local inspections = inspect_slot(save_state, slot_name)
	local latest = latest_valid(inspections)
	if not latest then
		local failure = slot_failure(inspections)
		emit_save_event(save_state, "save.load_failed", { slot = slot_name, error = failure })
		return nil, failure
	end

	local payload, migration_error = migrate_payload(save_state, latest.data)
	if not payload then
		emit_save_event(save_state, "save.load_failed", { slot = slot_name, error = migration_error })
		return nil, migration_error
	end
	local payload_valid, payload_error = validate_payload(save_state, payload)
	if not payload_valid then
		local failure = "invalid_payload: " .. payload_error
		emit_save_event(save_state, "save.load_failed", { slot = slot_name, error = failure })
		return nil, failure
	end

	local metadata = {
		slot = slot_name,
		save_version = latest.data.save_version,
		loaded_version = save_state.current_version,
		game_version = latest.data.game_version,
		revision = latest.data.revision,
		saved_at = latest.data.saved_at,
		generation = latest.generation,
	}
	log.info(save_state.logger, "loaded", slot_name, "revision", metadata.revision, "generation", metadata.generation)
	emit_save_event(save_state, "save.loaded", metadata)
	return payload, metadata
end

---@param save_state table
---@param slot string|number
---@return table|nil
function M.metadata(save_state, slot)
	local slot_name = normalize_slot(slot)
	local latest = latest_valid(inspect_slot(save_state, slot_name))
	if not latest then
		return nil
	end
	return {
		slot = slot_name,
		save_version = latest.data.save_version,
		game_version = latest.data.game_version,
		revision = latest.data.revision,
		saved_at = latest.data.saved_at,
		generation = latest.generation,
	}
end

return M
