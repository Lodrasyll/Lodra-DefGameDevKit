local debug = require("gamekit.core.debug")

local M = {}

local WARMUP_FRAMES = 90
local SAMPLE_FRAMES = 180

local PROFILES = {
	{
		id = "baseline_direct",
		quality = "high",
		quality_scale = 1,
		light_count = 0,
		composite = false,
	},
	{
		id = "high_full",
		quality = "high",
		quality_scale = 1,
		light_count = 4,
		composite = true,
	},
	{
		id = "low_full",
		quality = "low",
		quality_scale = 0.5,
		light_count = 1,
		composite = true,
	},
}

local LIGHTS = {
	{ position = vmath.vector3(0.25, 0.3, 0), color = vmath.vector4(1, 0.3, 0.2, 1) },
	{ position = vmath.vector3(0.75, 0.3, 0), color = vmath.vector4(0.2, 0.5, 1, 1) },
	{ position = vmath.vector3(0.35, 0.75, 0), color = vmath.vector4(0.4, 1, 0.45, 1) },
	{ position = vmath.vector3(0.72, 0.72, 0), color = vmath.vector4(0.85, 0.35, 1, 1) },
}

local function reset_samples(benchmark_state)
	benchmark_state.warmup_frames = 0
	benchmark_state.sample_frames = 0
	benchmark_state.total_dt = 0
	benchmark_state.minimum_dt = math.huge
	benchmark_state.maximum_dt = 0
end

local function apply_profile(benchmark_state, profile)
	local fx_api = benchmark_state.fx_api
	fx_api.post_clear()
	fx_api.lighting_clear()
	fx_api.set_quality(profile.quality)
	if profile.composite then
		fx_api.post_set({
			vignette = 0.45,
			blur = 1,
			blur_radius = 2,
			glitch = 0.35,
			glitch_bands = 28,
			glitch_speed = 14,
			chromatic = 0.65,
			chromatic_offset = 3,
			pixelate = 0.3,
			pixel_size = 5,
		})
		for index = 1, #LIGHTS do
			local definition = LIGHTS[index]
			fx_api.light_register("benchmark_light_" .. index, {
				space = "screen",
				position = definition.position,
				radius = 0.42,
				color = definition.color,
				intensity = 1.15,
				falloff = 2,
				priority = #LIGHTS - index,
				owner = "benchmark.fx",
			})
		end
		fx_api.lighting_set({
			amount = 0.75,
			ambient_color = vmath.vector4(0.32, 0.36, 0.48, 1),
			ambient_intensity = 0.35,
		})
	end
	reset_samples(benchmark_state)
	print("[GameKit][FXBenchmark] warmup " .. profile.id)
end

local function report_profile(benchmark_state, profile)
	local window_width, window_height = window.get_size()
	local target_width = math.max(1, math.floor(window_width * profile.quality_scale))
	local target_height = math.max(1, math.floor(window_height * profile.quality_scale))
	local average_dt = benchmark_state.total_dt / benchmark_state.sample_frames
	local average_fps = average_dt > 0 and 1 / average_dt or 0
	local worst_fps = benchmark_state.maximum_dt > 0 and 1 / benchmark_state.maximum_dt or 0
	local system_info = sys.get_sys_info()
	local cpu_usage = -1
	local memory_mb = -1
	if system_info.system_name ~= "HTML5" then
		cpu_usage = profiler.get_cpu_usage()
		memory_mb = profiler.get_memory_usage() / (1024 * 1024)
	end
	print(string.format(
		"[GameKit][FXBenchmark] profile=%s frames=%d avg_dt_ms=%.3f avg_fps=%.2f max_dt_ms=%.3f worst_fps=%.2f cpu_pct=%.2f memory_mb=%.2f window=%dx%d target=%dx%d lights=%d composite=%s",
		profile.id,
		benchmark_state.sample_frames,
		average_dt * 1000,
		average_fps,
		benchmark_state.maximum_dt * 1000,
		worst_fps,
		cpu_usage,
		memory_mb,
		window_width,
		window_height,
		target_width,
		target_height,
		profile.light_count,
		tostring(profile.composite)
	))
	profiler.dump_frame()
end

---@return table
function M.new()
	return {
		running = false,
		completed = false,
		profile_index = 0,
		fx_api = nil,
		warmup_frames = 0,
		sample_frames = 0,
		total_dt = 0,
		minimum_dt = math.huge,
		maximum_dt = 0,
	}
end

---@param benchmark_state table
---@param fx_api table
function M.start(benchmark_state, fx_api)
	debug.check(not benchmark_state.running, "FX benchmark is already running")
	debug.expect_type(fx_api, "table", "fx_api")
	benchmark_state.running = true
	benchmark_state.completed = false
	benchmark_state.profile_index = 1
	benchmark_state.fx_api = fx_api
	profiler.enable(true)
	apply_profile(benchmark_state, PROFILES[benchmark_state.profile_index])
end

---@param benchmark_state table
---@param dt number
function M.update(benchmark_state, dt)
	if not benchmark_state.running then
		return
	end
	if benchmark_state.warmup_frames < WARMUP_FRAMES then
		benchmark_state.warmup_frames = benchmark_state.warmup_frames + 1
		return
	end
	benchmark_state.sample_frames = benchmark_state.sample_frames + 1
	benchmark_state.total_dt = benchmark_state.total_dt + dt
	benchmark_state.minimum_dt = math.min(benchmark_state.minimum_dt, dt)
	benchmark_state.maximum_dt = math.max(benchmark_state.maximum_dt, dt)
	if benchmark_state.sample_frames < SAMPLE_FRAMES then
		return
	end
	local profile = PROFILES[benchmark_state.profile_index]
	report_profile(benchmark_state, profile)
	benchmark_state.profile_index = benchmark_state.profile_index + 1
	if benchmark_state.profile_index <= #PROFILES then
		apply_profile(benchmark_state, PROFILES[benchmark_state.profile_index])
		return
	end
	benchmark_state.fx_api.post_clear()
	benchmark_state.fx_api.lighting_clear()
	benchmark_state.running = false
	benchmark_state.completed = true
	profiler.enable(false)
	print("[GameKit][FXBenchmark] completed")
end

return M
