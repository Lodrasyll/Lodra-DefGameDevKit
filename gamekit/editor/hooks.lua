local target_state = require("gamekit.editor.target_state")

local M = {}

local function validate_assets_or_error(operation)
	local response = http.request(http.server.local_url .. "/gamekit/validate_assets", {
		method = "POST",
		headers = { ["content-type"] = "application/json" },
		body = "{}",
		as = "json",
	})
	if response.status ~= 200 then
		error(string.format("GameKit %s validation route failed with HTTP %d", operation, response.status))
	end
	if not response.body or not response.body.valid then
		local errors = response.body and response.body.errors or { "validation returned no result" }
		error("GameKit " .. operation .. " validation failed:\n" .. table.concat(errors, "\n"))
	end
	print(string.format(
		"[GameKit][EditorTools][Hook] %s validation passed checked=%d stories=%d characters=%d",
		operation,
		response.body.checked,
		response.body.story_count,
		response.body.character_count
	))
	editor.prefs.set("gamekit_tools.last_hook_validation", string.format(
		"%s:%d:%d:%d",
		operation,
		response.body.checked,
		response.body.story_count,
		response.body.character_count
	))
end

function M.on_build_started(opts)
	validate_assets_or_error("build")
	print("[GameKit][EditorTools][Hook] build started platform=" .. tostring(opts.platform))
end

function M.on_build_finished(opts)
	print(string.format(
		"[GameKit][EditorTools][Hook] build finished platform=%s success=%s",
		tostring(opts.platform),
		tostring(opts.success)
	))
end

function M.on_bundle_started(opts)
	validate_assets_or_error("bundle")
	print(string.format(
		"[GameKit][EditorTools][Hook] bundle started platform=%s variant=%s output=%s",
		tostring(opts.platform),
		tostring(opts.variant),
		tostring(opts.output_directory)
	))
end

function M.on_bundle_finished(opts)
	print(string.format(
		"[GameKit][EditorTools][Hook] bundle finished platform=%s variant=%s success=%s",
		tostring(opts.platform),
		tostring(opts.variant),
		tostring(opts.success)
	))
end

function M.on_target_launched(opts)
	target_state.set("running", opts.url)
	print("[GameKit][EditorTools][Hook] target launched url=" .. tostring(opts.url))
end

function M.on_target_terminated(opts)
	target_state.set("stopped", nil)
	print("[GameKit][EditorTools][Hook] target terminated url=" .. tostring(opts.url))
end

return M
