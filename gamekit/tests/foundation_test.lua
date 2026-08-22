local input = require("gamekit.input.input")
local save = require("gamekit.save.save")
local save_envelopes = require("gamekit.tests.fixtures.save_envelopes")
local state = require("gamekit.state.state")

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

local function assert_contains(value, fragment, label)
	if not string.find(tostring(value), fragment, 1, true) then
		error(string.format(
			"[GameKit][Test] %s: expected '%s' in '%s'",
			label,
			fragment,
			tostring(value)
		), 2)
	end
end

local function expect_failure(callback, expected_fragment)
	local ok, failure = pcall(callback)
	if ok then
		error("[GameKit][Test] expected failure containing: " .. expected_fragment, 2)
	end
	assert_contains(failure, expected_fragment, "expected failure")
end

local function make_memory_storage()
	local files = {}
	local storage = {
		path = function(_, filename)
			return filename
		end,
		read = function(path)
			if files[path] == nil then
				return nil, "not_found"
			end
			return copy_value(files[path])
		end,
		write = function(path, data)
			files[path] = copy_value(data)
			return true
		end,
	}
	return storage, files
end

local function test_input_contexts()
	local input_state = input.new()
	local recognized, dispatched = input.on_input(input_state, hash("confirm"), { pressed = true })
	assert_equal(recognized, true, "known input recognized")
	assert_equal(dispatched, false, "input blocked without context")

	local gameplay_token = input.push_context(input_state, input.CONTEXT.GAMEPLAY, "test.gameplay")
	recognized, dispatched = input.on_input(input_state, hash("confirm"), { pressed = true })
	assert_equal(dispatched, true, "gameplay confirm dispatched")
	assert_equal(input.is_pressed(input_state, "confirm"), true, "pressed state")

	local menu_token = input.push_context(input_state, input.CONTEXT.MENU, "test.menu")
	local _, down_dispatched = input.on_input(input_state, hash("down"), { pressed = true })
	assert_equal(down_dispatched, true, "menu navigation dispatched")
	local _, interact_dispatched = input.on_input(input_state, hash("interact"), { pressed = true })
	assert_equal(interact_dispatched, false, "menu blocks gameplay action")
	expect_failure(function()
		input.pop_context(input_state, gameplay_token, "test.gameplay")
	end, "stack order")
	input.pop_context(input_state, menu_token, "test.menu")
	assert_equal(input.current_context(input_state), input.CONTEXT.GAMEPLAY, "context restored")
	assert_equal(input.release_owner(input_state, "test.gameplay"), 1, "owner cleanup")
	assert_equal(input.current_context(input_state), nil, "context stack empty")
end

local function test_state_domains()
	local state_state = state.new({
		defaults = {
			global = { play_time = 0 },
			runtime = { temporary = true },
		},
	})
	state.set(state_state, state.DOMAIN.GLOBAL, "player.health", 10)
	state.set(state_state, state.DOMAIN.SCENE, "scene_a.door_open", true)
	state.set(state_state, state.DOMAIN.RUNTIME, "cursor.hover", "door")
	assert_equal(state.get(state_state, state.DOMAIN.GLOBAL, "player.health"), 10, "nested state get")
	assert_equal(state.has(state_state, state.DOMAIN.SCENE, "scene_a.door_open"), true, "state has")

	local snapshot = state.snapshot_persistent(state_state)
	assert_equal(snapshot.runtime, nil, "runtime excluded from save snapshot")
	state.set(state_state, state.DOMAIN.GLOBAL, "player.health", 1)
	state.restore_persistent(state_state, snapshot)
	assert_equal(state.get(state_state, state.DOMAIN.GLOBAL, "player.health"), 10, "persistent state restored")
	assert_equal(state.get(state_state, state.DOMAIN.RUNTIME, "temporary"), true, "runtime reset to defaults")
	assert_equal(state.get(state_state, state.DOMAIN.RUNTIME, "cursor.hover"), nil, "runtime mutation discarded")
end

local function test_safe_save_generations()
	local storage, files = make_memory_storage()
	local save_state = save.new({
		application_id = "gamekit_test",
		file_prefix = "foundation",
		game_version = "test",
		storage = storage,
	})

	local saved = save.write(save_state, "slot_1", { score = 10 })
	assert_equal(saved, true, "first generation saved")
	saved = save.write(save_state, "slot_1", { score = 20 })
	assert_equal(saved, true, "second generation saved")
	local payload, metadata = save.load(save_state, "slot_1")
	assert_equal(payload.score, 20, "latest generation loaded")
	assert_equal(metadata.revision, 2, "save revision")

	files.foundation_slot_1_b = "corrupt"
	payload, metadata = save.load(save_state, "slot_1")
	assert_equal(payload.score, 10, "corrupt latest generation falls back")
	assert_equal(metadata.revision, 1, "fallback revision")

	local migrated_state = save.new({
		application_id = "gamekit_test",
		file_prefix = "foundation",
		game_version = "test",
		current_version = 2,
		storage = storage,
		migrations = {
			[1] = function(old_payload)
				old_payload.migrated = true
				return old_payload
			end,
		},
	})
	payload, metadata = save.load(migrated_state, "slot_1")
	assert_equal(payload.migrated, true, "save migration applied")
	assert_equal(metadata.loaded_version, 2, "loaded schema version")

	local broken_migration_state = save.new({
		application_id = "gamekit_test",
		file_prefix = "foundation",
		game_version = "test",
		current_version = 2,
		storage = storage,
		migrations = {
			[1] = function()
				error("broken migration")
			end,
		},
	})
	local broken_payload, broken_error = save.load(broken_migration_state, "slot_1")
	assert_equal(broken_payload, nil, "migration failure rejected")
	assert_contains(broken_error, "migration_failed", "migration failure error")

	files.foundation_future_a = {
		save_version = 99,
		game_version = "future",
		slot = "future",
		revision = 1,
		saved_at = 1,
		payload = {},
	}
	local future_payload, future_error = save.load(save_state, "future")
	assert_equal(future_payload, nil, "future save rejected")
	assert_equal(future_error, "future_version", "future save error")

	local invalid_save_state = save.new({
		application_id = "gamekit_test",
		storage = storage,
		validate_payload = function(payload_to_validate)
			return type(payload_to_validate.required) == "boolean", "required must be a boolean"
		end,
	})
	local invalid_saved, invalid_error = save.write(invalid_save_state, "invalid", {})
	assert_equal(invalid_saved, false, "invalid payload rejected")
	assert_contains(invalid_error, "invalid_payload", "invalid payload error")
end

local function test_cross_version_save_fixtures()
	local storage, files = make_memory_storage()
	files.fixture_legacy_a = copy_value(save_envelopes.legacy_v1)
	files.fixture_fallback_a = copy_value(save_envelopes.fallback_v1)
	files.fixture_fallback_b = copy_value(save_envelopes.corrupt_newest)
	files.fixture_future_fixture_a = copy_value(save_envelopes.future_v99)

	local current_state = save.new({
		application_id = "gamekit_fixture_test",
		file_prefix = "fixture",
		game_version = "0.6.0",
		current_version = 3,
		storage = storage,
		migrations = {
			[1] = function(old_payload)
				old_payload.stats = { score = old_payload.score }
				old_payload.score = nil
				old_payload.settings = { master_volume = 1 }
				return old_payload
			end,
			[2] = function(old_payload)
				old_payload.current_scene = "title"
				old_payload.inventory = {}
				return old_payload
			end,
		},
		validate_payload = function(payload)
			return type(payload.stats) == "table"
				and type(payload.stats.score) == "number"
				and type(payload.current_scene) == "string",
				"migrated fixture invariant failed"
		end,
	})
	local payload, metadata = save.load(current_state, "legacy")
	assert_equal(payload.player_name, "Ari", "legacy fixture player preserved")
	assert_equal(payload.stats.score, 125, "legacy fixture score migrated")
	assert_equal(payload.score, nil, "legacy fixture old score removed")
	assert_equal(payload.settings.master_volume, 1, "legacy fixture settings defaulted")
	assert_equal(payload.current_scene, "title", "legacy fixture scene defaulted")
	assert_equal(metadata.save_version, 1, "legacy fixture source schema")
	assert_equal(metadata.loaded_version, 3, "legacy fixture loaded schema")
	assert_equal(save_envelopes.legacy_v1.payload.score, 125, "migration does not mutate fixture")

	local schema_one_state = save.new({
		application_id = "gamekit_fixture_test",
		file_prefix = "fixture",
		game_version = "0.6.0",
		storage = storage,
	})
	payload, metadata = save.load(schema_one_state, "fallback")
	assert_equal(payload.score, 10, "corrupt fixture newest generation falls back")
	assert_equal(metadata.revision, 1, "fixture fallback revision")

	local future_payload, future_error = save.load(schema_one_state, "future_fixture")
	assert_equal(future_payload, nil, "future fixture rejected")
	assert_equal(future_error, "future_version", "future fixture error")
end

function M.run()
	test_input_contexts()
	test_state_domains()
	test_safe_save_generations()
	test_cross_version_save_fixtures()
	print("[GameKit][Test] foundation passed")
end

return M
