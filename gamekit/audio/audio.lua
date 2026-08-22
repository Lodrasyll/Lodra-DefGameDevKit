local debug = require("gamekit.core.debug")
local log = require("gamekit.core.log")

local M = {}

M.CATEGORY = {
	MUSIC = "music",
	SFX = "sfx",
	VOICE = "voice",
	UI = "ui",
	AMBIENCE = "ambience",
}

local DEFAULT_CATEGORIES = {
	music = 1,
	sfx = 1,
	voice = 1,
	ui = 1,
	ambience = 1,
}

local function default_play(url, properties, callback)
	sound.play(url, properties, callback)
end

local function default_stop(url)
	sound.stop(url)
end

local function default_set_gain(url, gain)
	sound.set_gain(url, gain)
end

local function default_pause(url, paused)
	sound.pause(url, paused)
end

local function make_backend(backend)
	backend = backend or {}
	return {
		play = backend.play or default_play,
		stop = backend.stop or default_stop,
		set_gain = backend.set_gain or default_set_gain,
		pause = backend.pause or default_pause,
	}
end

local function effective_gain(audio_state, playback)
	if audio_state.muted then
		return 0
	end
	local category = audio_state.categories[playback.category]
	if category.muted then
		return 0
	end
	return audio_state.master_volume * category.volume * playback.gain * playback.fade_gain
end

local function apply_gain(audio_state, playback)
	audio_state.backend.set_gain(playback.url, effective_gain(audio_state, playback))
end

local function finish_playback(audio_state, playback, reason)
	if not audio_state.active[playback.id] then
		return
	end
	audio_state.active[playback.id] = nil
	if playback.on_complete then
		playback.on_complete(playback.id, reason)
	end
end

local function on_backend_complete(audio_state, playback_id)
	local playback = audio_state.active[playback_id]
	if playback then
		finish_playback(audio_state, playback, "completed")
	end
end

local function update_fade(audio_state, playback, dt)
	local fade = playback.fade
	if not fade then
		return
	end
	fade.elapsed = math.min(fade.duration, fade.elapsed + dt)
	local progress = fade.duration == 0 and 1 or fade.elapsed / fade.duration
	playback.fade_gain = fade.from + (fade.to - fade.from) * progress
	apply_gain(audio_state, playback)
	if progress >= 1 then
		playback.fade = nil
		if fade.stop_on_complete then
			audio_state.backend.stop(playback.url)
			finish_playback(audio_state, playback, "faded_out")
		end
	end
end

---@param options? table
---@return table
function M.new(options)
	options = options or {}
	local categories = {}
	for category_name, volume in pairs(DEFAULT_CATEGORIES) do
		categories[category_name] = { volume = volume, muted = false }
	end
	return {
		clips = {},
		categories = categories,
		active = {},
		next_id = 1,
		master_volume = options.master_volume or 1,
		muted = false,
		backend = make_backend(options.backend),
		logger = log.new("Audio", options.log_level or "debug"),
	}
end

---@param audio_state table
---@param clip_id string
---@param definition table
function M.register_clip(audio_state, clip_id, definition)
	debug.expect_non_empty_string(clip_id, "clip_id")
	debug.expect_type(definition, "table", "clip definition")
	debug.check(definition.url ~= nil, "clip.url is required")
	local category = definition.category or M.CATEGORY.SFX
	debug.check(audio_state.categories[category] ~= nil, "unknown audio category: " .. tostring(category))
	debug.check(audio_state.clips[clip_id] == nil, "audio clip already registered: " .. clip_id)
	audio_state.clips[clip_id] = {
		url = definition.url,
		category = category,
		gain = definition.gain or 1,
		loop = definition.loop == true,
		pan = definition.pan,
		speed = definition.speed,
	}
end

---@param audio_state table
---@param clip_id string
---@param options? table
---@return number playback_id
function M.play(audio_state, clip_id, options)
	options = options or {}
	local clip = audio_state.clips[clip_id]
	debug.check(clip ~= nil, "unknown audio clip: " .. tostring(clip_id))
	local playback_id = audio_state.next_id
	audio_state.next_id = playback_id + 1
	local playback = {
		id = playback_id,
		clip_id = clip_id,
		url = clip.url,
		category = clip.category,
		gain = options.gain or clip.gain,
		fade_gain = options.fade_in and 0 or 1,
		on_complete = options.on_complete,
		owner = options.owner,
		paused = false,
	}
	audio_state.active[playback_id] = playback
	if options.fade_in then
		playback.fade = {
			from = 0,
			to = 1,
			duration = options.fade_in,
			elapsed = 0,
			stop_on_complete = false,
		}
	end
	local properties = {
		gain = effective_gain(audio_state, playback),
	}
	if clip.pan ~= nil then
		properties.pan = clip.pan
	end
	if clip.speed ~= nil then
		properties.speed = clip.speed
	end
	audio_state.backend.play(clip.url, properties, function()
		on_backend_complete(audio_state, playback_id)
	end)
	log.debug(audio_state.logger, "play", clip_id, "id", playback_id)
	return playback_id
end

---@param audio_state table
---@param playback_id number
---@param fade_duration? number
---@return boolean
function M.stop(audio_state, playback_id, fade_duration)
	local playback = audio_state.active[playback_id]
	if not playback then
		return false
	end
	if fade_duration and fade_duration > 0 then
		playback.fade = {
			from = playback.fade_gain,
			to = 0,
			duration = fade_duration,
			elapsed = 0,
			stop_on_complete = true,
		}
	else
		audio_state.backend.stop(playback.url)
		finish_playback(audio_state, playback, "stopped")
	end
	return true
end

---@param audio_state table
---@param category string
---@param clip_id string
---@param duration? number
---@param options? table
---@return number
function M.crossfade(audio_state, category, clip_id, duration, options)
	duration = duration or 0.5
	for playback_id, playback in pairs(audio_state.active) do
		if playback.category == category then
			M.stop(audio_state, playback_id, duration)
		end
	end
	options = options or {}
	options.fade_in = duration
	return M.play(audio_state, clip_id, options)
end

---@param audio_state table
---@param category string
---@param volume number
function M.set_category_volume(audio_state, category, volume)
	debug.check(audio_state.categories[category] ~= nil, "unknown audio category: " .. tostring(category))
	debug.check(type(volume) == "number" and volume >= 0 and volume <= 1, "volume must be in [0, 1]")
	audio_state.categories[category].volume = volume
	for _, playback in pairs(audio_state.active) do
		if playback.category == category then
			apply_gain(audio_state, playback)
		end
	end
end

---@param audio_state table
---@param category string
---@param muted boolean
function M.set_category_muted(audio_state, category, muted)
	debug.check(audio_state.categories[category] ~= nil, "unknown audio category: " .. tostring(category))
	audio_state.categories[category].muted = muted == true
	for _, playback in pairs(audio_state.active) do
		if playback.category == category then
			apply_gain(audio_state, playback)
		end
	end
end

---@param audio_state table
---@param volume number
function M.set_master_volume(audio_state, volume)
	debug.check(type(volume) == "number" and volume >= 0 and volume <= 1, "volume must be in [0, 1]")
	audio_state.master_volume = volume
	for _, playback in pairs(audio_state.active) do
		apply_gain(audio_state, playback)
	end
end

---@param audio_state table
---@param muted boolean
function M.set_muted(audio_state, muted)
	audio_state.muted = muted == true
	for _, playback in pairs(audio_state.active) do
		apply_gain(audio_state, playback)
	end
end

---@param audio_state table
---@param category string
---@param paused boolean
function M.pause_category(audio_state, category, paused)
	debug.check(audio_state.categories[category] ~= nil, "unknown audio category: " .. tostring(category))
	for _, playback in pairs(audio_state.active) do
		if playback.category == category and playback.paused ~= paused then
			playback.paused = paused
			audio_state.backend.pause(playback.url, paused)
		end
	end
end

---@param audio_state table
---@param owner string
---@param fade_duration? number
---@return number
function M.stop_owner(audio_state, owner, fade_duration)
	local stopped = 0
	local ids = {}
	for playback_id, playback in pairs(audio_state.active) do
		if playback.owner == owner then
			ids[#ids + 1] = playback_id
		end
	end
	for index = 1, #ids do
		if M.stop(audio_state, ids[index], fade_duration) then
			stopped = stopped + 1
		end
	end
	return stopped
end

---@param audio_state table
---@param dt number
function M.update(audio_state, dt)
	local active = {}
	for playback_id in pairs(audio_state.active) do
		active[#active + 1] = playback_id
	end
	for index = 1, #active do
		local playback = audio_state.active[active[index]]
		if playback and not playback.paused then
			update_fade(audio_state, playback, dt)
		end
	end
end

---@param audio_state table
---@return table
function M.snapshot_settings(audio_state)
	local categories = {}
	for category_name, category in pairs(audio_state.categories) do
		categories[category_name] = {
			volume = category.volume,
			muted = category.muted,
		}
	end
	return {
		master_volume = audio_state.master_volume,
		muted = audio_state.muted,
		categories = categories,
	}
end

---@param audio_state table
---@param snapshot table
function M.restore_settings(audio_state, snapshot)
	M.set_master_volume(audio_state, snapshot.master_volume)
	M.set_muted(audio_state, snapshot.muted)
	for category_name, category in pairs(snapshot.categories or {}) do
		if audio_state.categories[category_name] then
			M.set_category_volume(audio_state, category_name, category.volume)
			M.set_category_muted(audio_state, category_name, category.muted)
		end
	end
end

---@param audio_state table
---@return table
function M.service(audio_state)
	return {
		name = "audio",
		dependencies = {},
		api = {
			play = function(clip_id, options)
				return M.play(audio_state, clip_id, options)
			end,
			stop = function(playback_id, fade_duration)
				return M.stop(audio_state, playback_id, fade_duration)
			end,
			crossfade = function(category, clip_id, duration, options)
				return M.crossfade(audio_state, category, clip_id, duration, options)
			end,
			set_category_volume = function(category, volume)
				M.set_category_volume(audio_state, category, volume)
			end,
			set_category_muted = function(category, muted)
				M.set_category_muted(audio_state, category, muted)
			end,
			set_master_volume = function(volume)
				M.set_master_volume(audio_state, volume)
			end,
			set_muted = function(muted)
				M.set_muted(audio_state, muted)
			end,
			pause_category = function(category, paused)
				M.pause_category(audio_state, category, paused)
			end,
			stop_owner = function(owner, fade_duration)
				return M.stop_owner(audio_state, owner, fade_duration)
			end,
			snapshot_settings = function()
				return M.snapshot_settings(audio_state)
			end,
			restore_settings = function(snapshot)
				M.restore_settings(audio_state, snapshot)
			end,
		},
		init = function()
			log.info(audio_state.logger, "initialized")
		end,
		update = function(_, dt)
			M.update(audio_state, dt)
		end,
		shutdown = function()
			local ids = {}
			for playback_id in pairs(audio_state.active) do
				ids[#ids + 1] = playback_id
			end
			for index = 1, #ids do
				M.stop(audio_state, ids[index])
			end
			log.info(audio_state.logger, "shutdown")
		end,
	}
end

return M
